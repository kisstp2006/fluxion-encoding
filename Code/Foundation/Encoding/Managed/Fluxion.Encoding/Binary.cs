// SPDX-License-Identifier: MIT OR Apache-2.0
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
namespace Fluxion.Encoding;
public enum ByteOrder : uint { Little, Big }
internal static unsafe class Wire<T> where T:unmanaged {
    internal static readonly int Size=Unsafe.SizeOf<T>();
    internal static readonly bool Signed=typeof(T)==typeof(sbyte)||typeof(T)==typeof(short)||typeof(T)==typeof(int)||typeof(T)==typeof(long)||typeof(T)==typeof(Int128)||typeof(T)==typeof(nint);
    internal static readonly bool Integer=Signed||typeof(T)==typeof(byte)||typeof(T)==typeof(ushort)||typeof(T)==typeof(uint)||typeof(T)==typeof(ulong)||typeof(T)==typeof(UInt128)||typeof(T)==typeof(nuint);
    internal static void Validate(bool integer=false) {
        if(integer ? !Integer : !(Integer||typeof(T)==typeof(bool)||typeof(T)==typeof(Half)||typeof(T)==typeof(float)||typeof(T)==typeof(double)))throw new NotSupportedException($"Unsupported wire type {typeof(T)}");
    }
    internal static void Raw(T value,Span<byte> bytes) {
        Validate();MemoryMarshal.Write(bytes,in value);
        if(typeof(T)==typeof(bool))bytes[0]=Unsafe.As<T,bool>(ref value)?(byte)1:(byte)0;
        else if(!BitConverter.IsLittleEndian)fixed(byte* p=bytes)Status.Check(Native.fx_encoding_endian_swap(p,(nuint)Size));
    }
    internal static T Value(Span<byte> bytes) {
        Validate();
        if(typeof(T)==typeof(bool)) {bool value=bytes[0]!=0;return Unsafe.As<bool,T>(ref value);}
        if(!BitConverter.IsLittleEndian)fixed(byte* p=bytes)Status.Check(Native.fx_encoding_endian_swap(p,(nuint)Size));
        return MemoryMarshal.Read<T>(bytes);
    }
}
public static unsafe class Endian {
    public static int SizeOf<T>() where T:unmanaged {Wire<T>.Validate();return Wire<T>.Size;}
    public static T Read<T>(ReadOnlySpan<byte> bytes,ByteOrder order,int offset=0) where T:unmanaged {
        Wire<T>.Validate();Wire<T>.Validate();ArgumentOutOfRangeException.ThrowIfNegative(offset);Span<byte> raw=stackalloc byte[Wire<T>.Size];
        fixed(byte* r=raw,p=bytes)Status.Check(Native.fx_encoding_endian_read(r,(nuint)raw.Length,p,(nuint)bytes.Length,(nuint)offset,(uint)order));return Wire<T>.Value(raw);
    }
    public static void Write<T>(Span<byte> bytes,T value,ByteOrder order,int offset=0) where T:unmanaged {
        Wire<T>.Validate();ArgumentOutOfRangeException.ThrowIfNegative(offset);Span<byte> raw=stackalloc byte[Wire<T>.Size];Wire<T>.Raw(value,raw);
        fixed(byte* r=raw,p=bytes)Status.Check(Native.fx_encoding_endian_write(p,(nuint)bytes.Length,(nuint)offset,r,(nuint)raw.Length,(uint)order));
    }
    public static void SwapSlice<T>(Span<T> values) where T:unmanaged {Wire<T>.Validate();foreach(ref T value in values)value=Swap(value);}
    public static T Swap<T>(T value) where T:unmanaged {Wire<T>.Validate();Span<byte> raw=stackalloc byte[Wire<T>.Size];Wire<T>.Raw(value,raw);fixed(byte* r=raw)Status.Check(Native.fx_encoding_endian_swap(r,(nuint)raw.Length));return Wire<T>.Value(raw);}
}
[StructLayout(LayoutKind.Sequential,Pack=1)]
public struct BigEndian<T> where T:unmanaged {
    private T storage;
    public BigEndian(T value) {storage=default;Value=value;}
    public T Value {readonly get=>Endian.Read<T>(MemoryMarshal.AsBytes(MemoryMarshal.CreateReadOnlySpan(in storage,1)),ByteOrder.Big);set=>Endian.Write(MemoryMarshal.AsBytes(MemoryMarshal.CreateSpan(ref storage,1)),value,ByteOrder.Big);}
}
[StructLayout(LayoutKind.Sequential,Pack=1)]
public struct LittleEndian<T> where T:unmanaged {
    private T storage;
    public LittleEndian(T value) {storage=default;Value=value;}
    public T Value {readonly get=>Endian.Read<T>(MemoryMarshal.AsBytes(MemoryMarshal.CreateReadOnlySpan(in storage,1)),ByteOrder.Little);set=>Endian.Write(MemoryMarshal.AsBytes(MemoryMarshal.CreateSpan(ref storage,1)),value,ByteOrder.Little);}
}
public readonly record struct Decoded<T>(T Value,int Length);
public static unsafe class Varint {
    public static int MaxLength<T>() where T:unmanaged {Wire<T>.Validate(true);return (Wire<T>.Size*8+6)/7;}
    public static int EncodedLength<T>(T value) where T:unmanaged {
        Wire<T>.Validate(true);Span<byte> raw=stackalloc byte[Wire<T>.Size];Wire<T>.Raw(value,raw);nuint n;fixed(byte* r=raw)Status.Check(Native.fx_encoding_varint_encoded_len(r,(uint)raw.Length*8,Wire<T>.Signed?1u:0u,&n));return Status.Length(n);
    }
    public static int Encode<T>(Span<byte> output,T value) where T:unmanaged {
        Wire<T>.Validate(true);Span<byte> raw=stackalloc byte[Wire<T>.Size];Wire<T>.Raw(value,raw);nuint n;fixed(byte* r=raw,p=output)Status.Check(Native.fx_encoding_varint_encode(p,(nuint)output.Length,r,(uint)raw.Length*8,Wire<T>.Signed?1u:0u,&n));return Status.Length(n);
    }
    public static Decoded<T> Decode<T>(ReadOnlySpan<byte> bytes) where T:unmanaged {
        Wire<T>.Validate(true);Span<byte> raw=stackalloc byte[Wire<T>.Size];nuint n;fixed(byte* r=raw,p=bytes)Status.Check(Native.fx_encoding_varint_decode(r,(uint)raw.Length*8,Wire<T>.Signed?1u:0u,p,(nuint)bytes.Length,&n));return new(Wire<T>.Value(raw),Status.Length(n));
    }
    public static int Length(ReadOnlySpan<byte> bytes) {nuint n;fixed(byte* p=bytes)Status.Check(Native.fx_encoding_varint_len(p,(nuint)bytes.Length,&n));return Status.Length(n);}
    public static ulong Zigzag(long value) => Native.fx_encoding_zigzag(unchecked((ulong)value),64);
    public static long Unzigzag(ulong value) => unchecked((long)Native.fx_encoding_unzigzag(value,64));
}
public ref struct BinaryReader {
    private readonly ReadOnlySpan<byte> bytes;private int index;
    public ByteOrder Order {get;set;}
    public BinaryReader(ReadOnlySpan<byte> input,ByteOrder order) {bytes=input;index=0;Order=order;}
    public readonly int Remaining => bytes.Length-index;
    public readonly ReadOnlySpan<byte> Rest => bytes[index..];
    public readonly bool IsAtEnd => Remaining==0;
    public readonly int Save()=>index;
    public void Restore(int mark) {if(mark<0||mark>bytes.Length)throw new EncodingException(7);index=mark;}
    public void Reset()=>index=0;
    public void Seek(int position)=>Restore(position);
    public void Skip(int n) {if(n<0||n>Remaining)throw new EncodingException(7);index+=n;}
    public void SkipToAlignment(int n) {ArgumentOutOfRangeException.ThrowIfNegativeOrZero(n);if(index%n!=0)Skip(n-index%n);}
    public T Take<T>() where T:unmanaged => TakeIn<T>(Order);
    public T TakeIn<T>(ByteOrder order) where T:unmanaged {var value=Endian.Read<T>(bytes,order,index);index+=Endian.SizeOf<T>();return value;}
    public readonly T Peek<T>() where T:unmanaged => Endian.Read<T>(bytes,Order,index);
    public ReadOnlySpan<byte> TakeBytes(int n) {if(n<0||n>Remaining)throw new EncodingException(7);var r=Rest[..n];index+=n;return r;}
    public T TakeVarint<T>() where T:unmanaged {var r=Varint.Decode<T>(Rest);index+=r.Length;return r.Value;}
    public void TakeInto<T>(Span<T> output) where T:unmanaged {if(output.Length>Remaining/Endian.SizeOf<T>())throw new EncodingException(7);foreach(ref T value in output)value=Take<T>();}
    public void Expect<T>(T wanted) where T:unmanaged,IEquatable<T> {if(!Take<T>().Equals(wanted))throw new InvalidDataException("Unexpected value");}
    public void ExpectBytes(ReadOnlySpan<byte> wanted) {if(!TakeBytes(wanted.Length).SequenceEqual(wanted))throw new InvalidDataException("Unexpected bytes");}
}
public ref struct BinaryWriter {
    private readonly Span<byte> bytes;private int index;
    public ByteOrder Order {get;set;}
    public BinaryWriter(Span<byte> output,ByteOrder order) {bytes=output;index=0;Order=order;}
    public readonly int Remaining=>bytes.Length-index;
    public readonly ReadOnlySpan<byte> Written=>bytes[..index];
    public readonly bool IsFull=>Remaining==0;
    public void Reset()=>index=0;
    public void Put<T>(T value) where T:unmanaged => PutIn(value,Order);
    public void PutIn<T>(T value,ByteOrder order) where T:unmanaged {Endian.Write(bytes,value,order,index);index+=Endian.SizeOf<T>();}
    public void PutVarint<T>(T value) where T:unmanaged {index+=Varint.Encode(bytes[index..],value);}
    public void PutBytes(ReadOnlySpan<byte> input) {if(input.Length>Remaining)throw new EncodingException(1);input.CopyTo(bytes[index..]);index+=input.Length;}
    public void PutSlice<T>(ReadOnlySpan<T> values) where T:unmanaged {if(values.Length>Remaining/Endian.SizeOf<T>())throw new EncodingException(1);foreach(var value in values)Put(value);}
    public void PutRepeated(byte value,int n) {if(n<0||n>Remaining)throw new EncodingException(1);bytes.Slice(index,n).Fill(value);index+=n;}
    public void PadToAlignment(int n,byte fill=0) {ArgumentOutOfRangeException.ThrowIfNegativeOrZero(n);if(index%n!=0)PutRepeated(fill,n-index%n);}
}
public static class Bits {
    public static int ByteLength(int n) {ArgumentOutOfRangeException.ThrowIfNegative(n);return n/8+(n%8==0?0:1);}
    public static uint Needed(ulong maximum)=>Native.fx_encoding_bits_needed(maximum);
}
public unsafe ref struct BitWriter {
    private readonly Span<byte> bytes;private nuint bit;
    public BitWriter(Span<byte> output) {if(output.Length>int.MaxValue/8)throw new ArgumentOutOfRangeException(nameof(output));bytes=output;bit=0;}
    public readonly int BitsWritten=>(int)bit;
    public readonly int Remaining=>bytes.Length*8-(int)bit;
    public readonly bool IsFull=>Remaining==0;
    public readonly ReadOnlySpan<byte> Written=>bytes[..Bits.ByteLength((int)bit)];
    public void Reset()=>bit=0;
    public void Put(ulong value,uint count) {nuint cursor=bit;fixed(byte* p=bytes)Status.Check(Native.fx_encoding_bits_write(p,(nuint)bytes.Length,&cursor,value,count));bit=cursor;}
    public void PutValue<T>(T value,uint count=0) where T:unmanaged {
        Wire<T>.Validate();if(Wire<T>.Size>8)throw new NotSupportedException("Bit fields are at most 64 bits");uint width=typeof(T)==typeof(bool)?1u:(uint)Wire<T>.Size*8;if(count==0)count=width;if(count>width)throw new ArgumentOutOfRangeException(nameof(count));
        Span<byte> raw=stackalloc byte[8];raw.Clear();Wire<T>.Raw(value,raw);ulong v=0;for(int i=0;i<8;i++)v|=(ulong)raw[i]<<(i*8);Put(v,count);
    }
    public void PutBool(bool value)=>Put(value?1ul:0ul,1);
    public void PutZeroes(int n) {ArgumentOutOfRangeException.ThrowIfNegative(n);nuint cursor=bit;fixed(byte* p=bytes)Status.Check(Native.fx_encoding_bits_zeroes(p,(nuint)bytes.Length,&cursor,(nuint)n));bit=cursor;}
    public void AlignToByte() {if(bit%8!=0)PutZeroes((int)(8-bit%8));}
    public void PutBytes(ReadOnlySpan<byte> input) {if(bit%8!=0)throw new InvalidOperationException("Not byte aligned");if(input.Length>Remaining/8)throw new EncodingException(1);input.CopyTo(bytes[(int)(bit/8)..]);bit+=(nuint)input.Length*8;}
}
public unsafe ref struct BitReader {
    private readonly ReadOnlySpan<byte> bytes;private nuint bit;
    public BitReader(ReadOnlySpan<byte> input) {if(input.Length>int.MaxValue/8)throw new ArgumentOutOfRangeException(nameof(input));bytes=input;bit=0;}
    public readonly int BitsRead=>(int)bit;
    public readonly int Remaining=>bytes.Length*8-(int)bit;
    public readonly bool IsAtEnd=>Remaining<8;
    public readonly int Save()=>(int)bit;
    public void Restore(int mark) {if(mark<0||mark>bytes.Length*8)throw new EncodingException(7);bit=(nuint)mark;}
    public void Reset()=>bit=0;
    public ulong Take(uint count) {nuint cursor=bit;ulong value;fixed(byte* p=bytes)Status.Check(Native.fx_encoding_bits_read(p,(nuint)bytes.Length,&cursor,count,&value));bit=cursor;return value;}
    public T TakeValue<T>(uint count=0) where T:unmanaged {
        Wire<T>.Validate();if(Wire<T>.Size>8)throw new NotSupportedException("Bit fields are at most 64 bits");uint width=typeof(T)==typeof(bool)?1u:(uint)Wire<T>.Size*8;if(count==0)count=width;if(count>width)throw new ArgumentOutOfRangeException(nameof(count));
        ulong v=Take(count);Span<byte> raw=stackalloc byte[Wire<T>.Size];for(int i=0;i<raw.Length;i++)raw[i]=(byte)(v>>(i*8));return Wire<T>.Value(raw);
    }
    public bool TakeBool()=>Take(1)!=0;
    public readonly T PeekValue<T>(uint count=0) where T:unmanaged {var copy=this;return copy.TakeValue<T>(count);}
    public readonly ulong Peek(uint count) {var copy=this;return copy.Take(count);}
    public void Skip(int n) {if(n<0||n>Remaining)throw new EncodingException(7);bit+=(nuint)n;}
    public void AlignToByte() {if(bit%8!=0)Skip((int)(8-bit%8));}
    public ReadOnlySpan<byte> TakeBytes(int n) {if(bit%8!=0)throw new InvalidOperationException("Not byte aligned");if(n<0||n>Remaining/8)throw new EncodingException(7);var r=bytes.Slice((int)(bit/8),n);bit+=(nuint)n*8;return r;}
}
