// SPDX-License-Identifier: MIT OR Apache-2.0
using System.Numerics;
namespace Fluxion.Encoding;
public readonly unsafe struct QuantizedRange {
    public float Min {get;} public float Max {get;} public uint BitCount {get;}
    public QuantizedRange(float min,float max,uint bits) {float step;Status.Check(Native.fx_encoding_range_step(min,max,bits,&step));Min=min;Max=max;BitCount=bits;}
    public uint Top=>BitCount==32?uint.MaxValue:(1u<<(int)BitCount)-1;
    public float Step {get {float r;Status.Check(Native.fx_encoding_range_step(Min,Max,BitCount,&r));return r;}}
    public float Precision=>Step/2;
    public uint Encode(float value) {uint r;Status.Check(Native.fx_encoding_range_encode(Min,Max,BitCount,value,&r));return r;}
    public float Decode(uint value) {float r;Status.Check(Native.fx_encoding_range_decode(Min,Max,BitCount,value,&r));return r;}
    public void Put(ref BitWriter writer,float value)=>writer.Put(Encode(value),BitCount);
    public float Take(ref BitReader reader)=>Decode((uint)reader.Take(BitCount));
}
public readonly unsafe struct AngleCodec {
    public uint BitCount {get;}
    public AngleCodec(uint bits) {float r;Status.Check(Native.fx_encoding_angle_decode(bits,0,&r));BitCount=bits;}
    public ulong Levels=>1ul<<(int)BitCount;
    public float Step=>MathF.Tau/Levels;
    public float Precision=>Step/2;
    public uint Encode(float radians) {uint r;Status.Check(Native.fx_encoding_angle_encode(BitCount,radians,&r));return r;}
    public float Decode(uint value) {float r;Status.Check(Native.fx_encoding_angle_decode(BitCount,value,&r));return r;}
    public void Put(ref BitWriter writer,float value)=>writer.Put(Encode(value),BitCount);
    public float Take(ref BitReader reader)=>Decode((uint)reader.Take(BitCount));
}
public readonly record struct PackedNormal(uint X,uint Y);
public readonly record struct PackedRotation(uint Largest,uint X,uint Y,uint Z);
public readonly unsafe struct NormalCodec {
    public uint BitCount {get;}
    public NormalCodec(uint bits) {if(bits<2||bits>32)throw new ArgumentOutOfRangeException(nameof(bits));BitCount=bits;}
    public PackedNormal Encode(Vector3 vector) {float* v=stackalloc float[3]{vector.X,vector.Y,vector.Z};uint* r=stackalloc uint[2];Status.Check(Native.fx_encoding_normal_encode(BitCount,v,r));return new(r[0],r[1]);}
    public Vector3 Decode(PackedNormal value) {uint* v=stackalloc uint[2]{value.X,value.Y};float* r=stackalloc float[3];Status.Check(Native.fx_encoding_normal_decode(BitCount,v,r));return new(r[0],r[1],r[2]);}
    public void Put(ref BitWriter writer,Vector3 vector) {var r=Encode(vector);writer.Put(r.X,BitCount);writer.Put(r.Y,BitCount);}
    public Vector3 Take(ref BitReader reader)=>Decode(new((uint)reader.Take(BitCount),(uint)reader.Take(BitCount)));
}
public readonly unsafe struct RotationCodec {
    public uint BitCount {get;}
    public RotationCodec(uint bits) {if(bits<2||bits>32)throw new ArgumentOutOfRangeException(nameof(bits));BitCount=bits;}
    public uint TotalBits=>2+3*BitCount;
    public PackedRotation Encode(Quaternion quaternion) {float* v=stackalloc float[4]{quaternion.X,quaternion.Y,quaternion.Z,quaternion.W};uint* r=stackalloc uint[4];Status.Check(Native.fx_encoding_rotation_encode(BitCount,v,r));return new(r[0],r[1],r[2],r[3]);}
    public Quaternion Decode(PackedRotation value) {uint* v=stackalloc uint[4]{value.Largest,value.X,value.Y,value.Z};float* r=stackalloc float[4];Status.Check(Native.fx_encoding_rotation_decode(BitCount,v,r));return new(r[0],r[1],r[2],r[3]);}
    public void Put(ref BitWriter writer,Quaternion quaternion) {var r=Encode(quaternion);writer.Put(r.Largest,2);writer.Put(r.X,BitCount);writer.Put(r.Y,BitCount);writer.Put(r.Z,BitCount);}
    public Quaternion Take(ref BitReader reader)=>Decode(new((uint)reader.Take(2),(uint)reader.Take(BitCount),(uint)reader.Take(BitCount),(uint)reader.Take(BitCount)));
}
public static class Quantize {
    public static QuantizedRange Unit(uint bits)=>new(0,1,bits);
    public static QuantizedRange SignedUnit(uint bits)=>new(-1,1,bits);
}
