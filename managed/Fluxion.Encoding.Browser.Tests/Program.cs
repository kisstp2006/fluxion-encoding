// SPDX-License-Identifier: CC0-1.0
using Fluxion.Encoding;
using System.Numerics;
static class Program {
    static void Check(bool condition) {if(!condition)throw new Exception("WebAssembly assertion failed");}
    static void Main() {
        Check(Base64.Encode("flux"u8)=="Zmx1eA==");Check(Base64.Decode("Zmx1eA==").AsSpan().SequenceEqual("flux"u8));
        Check(Hex.Encode("flux"u8)=="666c7578");Check(Hex.Decode("66:6c:75:78",new(Separators:":")).AsSpan().SequenceEqual("flux"u8));
        Span<byte> buffer=stackalloc byte[64];Endian.Write(buffer,0xDEADBEEFu,ByteOrder.Big);Check(Endian.Read<uint>(buffer,ByteOrder.Big)==0xDEADBEEF);
        int count=Varint.Encode(buffer,Int128.MinValue);Check(Varint.Decode<Int128>(buffer[..count]).Value==Int128.MinValue);
        var writer=new BitWriter(buffer);var range=new QuantizedRange(-500,500,16);range.Put(ref writer,12.5f);writer.PutBool(true);var reader=new BitReader(writer.Written);Check(MathF.Abs(range.Take(ref reader)-12.5f)<range.Precision);Check(reader.TakeBool());
        var normal=new NormalCodec(12);Check(normal.Decode(normal.Encode(Vector3.UnitZ)).Z>.999f);var rotation=new RotationCodec(9);Check(rotation.Decode(rotation.Encode(Quaternion.Identity)).W>.999f);
        using(var output=new MemoryStream()) {Base64.EncodeWriter(output,"flux"u8);Check(output.ToArray().AsSpan().SequenceEqual("Zmx1eA=="u8));}
        using(var output=new MemoryStream()) {Hex.DumpWriter(output,"A"u8);Check(System.Text.Encoding.UTF8.GetString(output.ToArray())==Hex.Dump("A"u8));}
        bool invalid=false;try{Base64.Decode("Zg=");}catch(EncodingException e){invalid=e.Status==EncodingStatus.InvalidPadding;}Check(invalid);
        Console.WriteLine("C# browser-wasm encoding tests passed");
    }
}
