// SPDX-License-Identifier: MIT OR Apache-2.0
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Runtime.ExceptionServices;
namespace Fluxion.Encoding;
public enum EncodingStatus { Ok, NoSpace, InvalidCharacter, InvalidPadding, Truncated, NonCanonical, OddLength, UnexpectedEnd, Overflow, InvalidArgument, Io }
public sealed class EncodingException : Exception {
    public EncodingStatus Status { get; }
    internal EncodingException(int status) : base($"Fluxion Encoding: {(EncodingStatus)status}") { Status=(EncodingStatus)status; }
}
internal static class Status {
    internal static void Check(int status) { if(status!=0) throw new EncodingException(status); }
    internal static int Length(nuint n) => checked((int)n);
}
public enum PaddingPolicy : uint { Optional, Require, Forbid }
public sealed record Base64EncodeOptions(bool UrlSafe=false, bool Padding=true, nuint LineLength=0, string LineEnding="\r\n");
public sealed record Base64DecodeOptions(bool UrlSafe=false, PaddingPolicy Padding=PaddingPolicy.Optional, bool IgnoreWhitespace=false, bool Canonical=true);
public sealed record HexEncodeOptions(bool Upper=false, string Separator="");
public sealed record HexDecodeOptions(bool IgnoreWhitespace=false, string Separators="");
public sealed record DumpOptions(nuint Columns=16, nuint BaseOffset=0, bool ShowOffset=true, bool ShowAscii=true, bool Upper=false);
internal static unsafe class Codec {
    internal static readonly System.Text.UTF8Encoding Utf8 = new(false,true);
    internal static Native.fx_encoding_base64_encode_options Options(Base64EncodeOptions o,byte* end,nuint n) => new() {url_safe=o.UrlSafe?1u:0u,padding=o.Padding?1u:0u,line_length=o.LineLength,line_ending=end,line_ending_length=n};
    internal static Native.fx_encoding_base64_decode_options Options(Base64DecodeOptions o) => new() {url_safe=o.UrlSafe?1u:0u,padding=(uint)o.Padding,ignore_whitespace=o.IgnoreWhitespace?1u:0u,canonical=o.Canonical?1u:0u};
    internal static Native.fx_encoding_dump_options Options(DumpOptions o) => new() {columns=o.Columns,base_offset=o.BaseOffset,show_offset=o.ShowOffset?1u:0u,show_ascii=o.ShowAscii?1u:0u,upper=o.Upper?1u:0u};
    private sealed class Sink(Stream output) { internal readonly Stream Output=output;internal ExceptionDispatchInfo? Failure; }
    [UnmanagedCallersOnly(CallConvs=[typeof(CallConvCdecl)])]
    private static int Write(nint raw,byte* bytes,nuint length) {
        var sink=(Sink)GCHandle.FromIntPtr(raw).Target!;
        try { sink.Output.Write(new ReadOnlySpan<byte>(bytes,Status.Length(length)));return 0; }
        catch(Exception error) { sink.Failure=ExceptionDispatchInfo.Capture(error);return 1; }
    }
    internal static void Stream(Stream output,ReadOnlySpan<byte> input,Base64EncodeOptions? b64,HexEncodeOptions? hex,DumpOptions? dump) {
        ArgumentNullException.ThrowIfNull(output);var sink=new Sink(output);var handle=GCHandle.Alloc(sink);
        try {
            int rc;
            fixed(byte* p=input) {
                if(b64 is not null) { var end=Utf8.GetBytes(b64.LineEnding);fixed(byte* e=end) {var o=Options(b64,e,(nuint)end.Length);rc=Native.fx_encoding_base64_encode_writer((nint)(delegate* unmanaged[Cdecl]<nint,byte*,nuint,int>)&Write,(void*)GCHandle.ToIntPtr(handle),p,(nuint)input.Length,&o);} }
                else if(hex is not null) {var sep=Utf8.GetBytes(hex.Separator);fixed(byte* s=sep) {var o=new Native.fx_encoding_hex_encode_options {upper=hex.Upper?1u:0u,separator=s,separator_length=(nuint)sep.Length};rc=Native.fx_encoding_hex_encode_writer((nint)(delegate* unmanaged[Cdecl]<nint,byte*,nuint,int>)&Write,(void*)GCHandle.ToIntPtr(handle),p,(nuint)input.Length,&o);} }
                else {var o=Options(dump!);rc=Native.fx_encoding_hex_dump_writer((nint)(delegate* unmanaged[Cdecl]<nint,byte*,nuint,int>)&Write,(void*)GCHandle.ToIntPtr(handle),p,(nuint)input.Length,&o);}
            }
            sink.Failure?.Throw();Status.Check(rc);
        } finally { handle.Free(); }
    }
}
public static unsafe class Base64 {
    public static int EncodedLength(int length,Base64EncodeOptions? options=null) {
        ArgumentOutOfRangeException.ThrowIfNegative(length);options ??=new();var ending=Codec.Utf8.GetBytes(options.LineEnding);
        fixed(byte* e=ending) {var o=Codec.Options(options,e,(nuint)ending.Length);nuint n;Status.Check(Native.fx_encoding_base64_encoded_len((nuint)length,&o,&n));return Status.Length(n);}
    }
    public static int DecodedLength(ReadOnlySpan<byte> text,Base64DecodeOptions? options=null) {
        var o=Codec.Options(options ?? new());fixed(byte* p=text) {nuint n;Status.Check(Native.fx_encoding_base64_decoded_len(p,(nuint)text.Length,&o,&n));return Status.Length(n);}
    }
    public static bool IsValid(ReadOnlySpan<byte> text,Base64DecodeOptions? options=null) {try {_=DecodedLength(text,options);return true;}catch(EncodingException){return false;}}
    public static int Encode(Span<byte> output,ReadOnlySpan<byte> input,Base64EncodeOptions? options=null) {
        options ??=new();var ending=Codec.Utf8.GetBytes(options.LineEnding);
        fixed(byte* e=ending,p=input,d=output) {var o=Codec.Options(options,e,(nuint)ending.Length);nuint n;Status.Check(Native.fx_encoding_base64_encode(d,(nuint)output.Length,p,(nuint)input.Length,&o,&n));return Status.Length(n);}
    }
    public static string Encode(ReadOnlySpan<byte> input,Base64EncodeOptions? options=null) {var output=new byte[EncodedLength(input.Length,options)];Encode(output,input,options);return Codec.Utf8.GetString(output);}
    public static int Decode(Span<byte> output,ReadOnlySpan<byte> text,Base64DecodeOptions? options=null) {
        var o=Codec.Options(options ?? new());fixed(byte* p=text,d=output) {nuint n;Status.Check(Native.fx_encoding_base64_decode(d,(nuint)output.Length,p,(nuint)text.Length,&o,&n));return Status.Length(n);}
    }
    public static byte[] Decode(ReadOnlySpan<byte> text,Base64DecodeOptions? options=null) {var output=new byte[DecodedLength(text,options)];Decode(output,text,options);return output;}
    public static byte[] Decode(string text,Base64DecodeOptions? options=null) => Decode(Codec.Utf8.GetBytes(text),options);
    public static void EncodeWriter(Stream output,ReadOnlySpan<byte> input,Base64EncodeOptions? options=null) => Codec.Stream(output,input,options ?? new(),null,null);
}
public static unsafe class Hex {
    public static int DigitValue(byte character) => Native.fx_encoding_hex_digit_value(character);
    public static byte DigitChar(uint value,bool upper=false) {ArgumentOutOfRangeException.ThrowIfGreaterThan(value,15u);return Native.fx_encoding_hex_digit_char(value,upper?1u:0u);}
    public static int EncodedLength(int length,HexEncodeOptions? options=null) {
        ArgumentOutOfRangeException.ThrowIfNegative(length);options ??=new();var sep=Codec.Utf8.GetBytes(options.Separator);
        fixed(byte* s=sep) {var o=new Native.fx_encoding_hex_encode_options {upper=options.Upper?1u:0u,separator=s,separator_length=(nuint)sep.Length};nuint n;Status.Check(Native.fx_encoding_hex_encoded_len((nuint)length,&o,&n));return Status.Length(n);}
    }
    public static int DecodedLength(ReadOnlySpan<byte> text,HexDecodeOptions? options=null) {
        options ??=new();var sep=Codec.Utf8.GetBytes(options.Separators);
        fixed(byte* s=sep,p=text) {var o=new Native.fx_encoding_hex_decode_options {ignore_whitespace=options.IgnoreWhitespace?1u:0u,separators=s,separators_length=(nuint)sep.Length};nuint n;Status.Check(Native.fx_encoding_hex_decoded_len(p,(nuint)text.Length,&o,&n));return Status.Length(n);}
    }
    public static bool IsValid(ReadOnlySpan<byte> text,HexDecodeOptions? options=null) {try {_=DecodedLength(text,options);return true;}catch(EncodingException){return false;}}
    public static int Encode(Span<byte> output,ReadOnlySpan<byte> input,HexEncodeOptions? options=null) {
        options ??=new();var sep=Codec.Utf8.GetBytes(options.Separator);
        fixed(byte* s=sep,p=input,d=output) {var o=new Native.fx_encoding_hex_encode_options {upper=options.Upper?1u:0u,separator=s,separator_length=(nuint)sep.Length};nuint n;Status.Check(Native.fx_encoding_hex_encode(d,(nuint)output.Length,p,(nuint)input.Length,&o,&n));return Status.Length(n);}
    }
    public static string Encode(ReadOnlySpan<byte> input,HexEncodeOptions? options=null) {var output=new byte[EncodedLength(input.Length,options)];Encode(output,input,options);return Codec.Utf8.GetString(output);}
    public static int Decode(Span<byte> output,ReadOnlySpan<byte> text,HexDecodeOptions? options=null) {
        options ??=new();var sep=Codec.Utf8.GetBytes(options.Separators);
        fixed(byte* s=sep,p=text,d=output) {var o=new Native.fx_encoding_hex_decode_options {ignore_whitespace=options.IgnoreWhitespace?1u:0u,separators=s,separators_length=(nuint)sep.Length};nuint n;Status.Check(Native.fx_encoding_hex_decode(d,(nuint)output.Length,p,(nuint)text.Length,&o,&n));return Status.Length(n);}
    }
    public static byte[] Decode(ReadOnlySpan<byte> text,HexDecodeOptions? options=null) {var output=new byte[DecodedLength(text,options)];Decode(output,text,options);return output;}
    public static byte[] Decode(string text,HexDecodeOptions? options=null) => Decode(Codec.Utf8.GetBytes(text),options);
    public static byte[] DecodeFixed(int length,ReadOnlySpan<byte> text,HexDecodeOptions? options=null) {if(DecodedLength(text,options)!=length)throw new EncodingException(6);return Decode(text,options);}
    public static void EncodeWriter(Stream output,ReadOnlySpan<byte> input,HexEncodeOptions? options=null) => Codec.Stream(output,input,null,options ?? new(),null);
    public static void DumpWriter(Stream output,ReadOnlySpan<byte> input,DumpOptions? options=null) => Codec.Stream(output,input,null,null,options ?? new());
    public static string Dump(ReadOnlySpan<byte> input,DumpOptions? options=null) {
        var o=Codec.Options(options ?? new());nuint n;Status.Check(Native.fx_encoding_hex_dump_len((nuint)input.Length,&o,&n));var output=new byte[Status.Length(n)];
        fixed(byte* p=input,d=output) {Status.Check(Native.fx_encoding_hex_dump(d,n,p,(nuint)input.Length,&o,&n));}return Codec.Utf8.GetString(output);
    }
}
