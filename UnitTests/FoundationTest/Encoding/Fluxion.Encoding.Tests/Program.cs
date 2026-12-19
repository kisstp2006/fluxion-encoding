// SPDX-License-Identifier: MIT OR Apache-2.0
using Fluxion.Encoding;
using System.Numerics;
using EReader=Fluxion.Encoding.BinaryReader;
using EWriter=Fluxion.Encoding.BinaryWriter;
static class Program {
    static void Check(bool condition) {if(!condition)throw new Exception("Assertion failed");}
    static void Error(EncodingStatus status,Action action) {try {action();}catch(EncodingException e) {Check(e.Status==status);return;}throw new Exception("Expected error");}
    static void Main() {
        byte[] source=Enumerable.Range(0,1024).Select(i=>(byte)(i*37+i/3)).ToArray();
        for(int len=0;len<=1024;len+=7)for(int flags=0;flags<8;flags++) {
            var data=source.AsSpan(0,len);var options=new Base64EncodeOptions((flags&1)!=0,(flags&2)!=0,(flags&4)!=0?7u:0u,"\r\n");string text=Base64.Encode(data,options);
            Check(text.Length==Base64.EncodedLength(len,options));Check(Base64.Decode(text,new(options.UrlSafe,IgnoreWhitespace:true)).AsSpan().SequenceEqual(data));
            var hex=new HexEncodeOptions((flags&1)!=0,(flags&2)!=0?":":"");string h=Hex.Encode(data,hex);Check(Hex.Decode(h,new(Separators:":")).AsSpan().SequenceEqual(data));
        }
        Error(EncodingStatus.InvalidPadding,()=>Base64.Decode("Zg="));Error(EncodingStatus.NonCanonical,()=>Base64.Decode("Zh=="));Error(EncodingStatus.OddLength,()=>Hex.Decode("abc"));Error(EncodingStatus.InvalidCharacter,()=>Hex.Decode("gg"));
        Check(Hex.Dump("A"u8)=="00000000  41                                                |A|\n");Check(Hex.DecodeFixed(2,"abcd"u8).SequenceEqual(new byte[]{0xab,0xcd}));
        using(var stream=new MemoryStream()) {var options=new Base64EncodeOptions(true,false,7,"\n");Base64.EncodeWriter(stream,source,options);Check(System.Text.Encoding.UTF8.GetString(stream.ToArray())==Base64.Encode(source,options));}
        using(var stream=new MemoryStream()) {Hex.DumpWriter(stream,source,new(7,0x1234));Check(System.Text.Encoding.UTF8.GetString(stream.ToArray())==Hex.Dump(source,new(7,0x1234)));}
        try {Base64.EncodeWriter(new FailingStream(),source);throw new Exception("Expected IO failure");}catch(IOException){}
        Span<byte> packet=stackalloc byte[128];var writer=new EWriter(packet,ByteOrder.Big);writer.PutBytes("FLUX"u8);writer.Put((ushort)1);writer.Put(0xDEADBEEFu);writer.PutVarint(-3);writer.PadToAlignment(4);var reader=new EReader(writer.Written,ByteOrder.Big);reader.ExpectBytes("FLUX"u8);Check(reader.Take<ushort>()==1);int mark=reader.Save();Check(reader.Peek<uint>()==0xDEADBEEF);Check(reader.Take<uint>()==0xDEADBEEF);Check(reader.TakeVarint<int>()==-3);reader.Restore(mark);Check(reader.TakeIn<uint>(ByteOrder.Little)==0xEFBEADDE);reader.SkipToAlignment(4);Check(reader.IsAtEnd);
        Endian.Write(packet,UInt128.MaxValue,ByteOrder.Big,1);Check(Endian.Read<UInt128>(packet,ByteOrder.Big,1)==UInt128.MaxValue);Check(Endian.Swap(0x12345678u)==0x78563412);
        var big=new BigEndian<uint>(0x12345678);Check(big.Value==0x12345678);Check(System.Runtime.InteropServices.MemoryMarshal.AsBytes(System.Runtime.InteropServices.MemoryMarshal.CreateReadOnlySpan(in big,1)).SequenceEqual(new byte[]{0x12,0x34,0x56,0x78}));var little=new LittleEndian<ushort>(0xabcd);Check(little.Value==0xabcd);Check(System.Runtime.InteropServices.MemoryMarshal.AsBytes(System.Runtime.InteropServices.MemoryMarshal.CreateReadOnlySpan(in little,1)).SequenceEqual(new byte[]{0xcd,0xab}));
        foreach(long value in new long[]{long.MinValue,-1,0,300,long.MaxValue}) {int n=Varint.Encode(packet,value);var r=Varint.Decode<long>(packet[..n]);Check(r.Value==value&&r.Length==n&&Varint.EncodedLength(value)==n);Check(Varint.Unzigzag(Varint.Zigzag(value))==value);}
        foreach(Int128 value in new Int128[]{Int128.MinValue,-1,0,Int128.MaxValue}) {int n=Varint.Encode(packet,value);Check(Varint.Decode<Int128>(packet[..n]).Value==value);}
        var bw=new BitWriter(packet);bw.Put(5,3);bw.PutValue(-0.0f);bw.PutBool(true);bw.AlignToByte();bw.PutBytes("ok"u8);var br=new BitReader(bw.Written);Check(br.Take(3)==5);Check(BitConverter.SingleToUInt32Bits(br.TakeValue<float>())==0x80000000u);Check(br.TakeBool());br.AlignToByte();Check(br.TakeBytes(2).SequenceEqual("ok"u8));Check(br.IsAtEnd);
        var range=new QuantizedRange(-500,500,16);var angle=new AngleCodec(12);var normal=new NormalCodec(10);var rotation=new RotationCodec(9);bw.Reset();range.Put(ref bw,12.5f);angle.Put(ref bw,1.75f);normal.Put(ref bw,Vector3.UnitZ);rotation.Put(ref bw,new(0,0.7071f,0,0.7071f));var qr=new BitReader(bw.Written);Check(MathF.Abs(range.Take(ref qr)-12.5f)<range.Precision);Check(MathF.Abs(angle.Take(ref qr)-1.75f)<angle.Precision);Check(normal.Take(ref qr).Z>.99f);Check(rotation.Take(ref qr).Y>.7f);
        using(var file=File.OpenRead(Path.Combine(AppContext.BaseDirectory,"legacy_quantize.bin")))using(var fixture=new System.IO.BinaryReader(file)) {
            Check(fixture.ReadUInt32()==0x51455846);
            for(int i=0;i<1024;i++) {uint bits=fixture.ReadUInt32();float x=fixture.ReadSingle();float[] v=Enumerable.Range(0,4).Select(_=>fixture.ReadSingle()).ToArray();Check(new QuantizedRange(-2,2,bits).Encode(x)==fixture.ReadUInt32());Check(new AngleCodec(bits).Encode(x)==fixture.ReadUInt32());var n=new NormalCodec(bits).Encode(new(v[0],v[1],v[2]));Check(n.X==fixture.ReadUInt32()&&n.Y==fixture.ReadUInt32());var q=new RotationCodec(bits).Encode(new(v[0],v[1],v[2],v[3]));Check(q.Largest==fixture.ReadUInt32()&&q.X==fixture.ReadUInt32()&&q.Y==fixture.ReadUInt32()&&q.Z==fixture.ReadUInt32());}
            Check(file.Position==file.Length);
        }
        for(uint bits=1;bits<=32;bits++) {var r=Quantize.Unit(bits);Check(r.Encode(1)==r.Top&&r.Decode(r.Top)==1);}
        Error(EncodingStatus.InvalidArgument,()=>Quantize.Unit(32).Encode(float.NaN));
        // A failed read/write does not advance the cursor.
        var shortReader=new EReader(ReadOnlySpan<byte>.Empty,ByteOrder.Big);try {shortReader.Take<uint>();throw new Exception();}catch(EncodingException e) {Check(e.Status==EncodingStatus.UnexpectedEnd&&shortReader.Save()==0);}
        var shortWriter=new BitWriter(Span<byte>.Empty);try {shortWriter.PutBool(true);throw new Exception();}catch(EncodingException e) {Check(e.Status==EncodingStatus.NoSpace&&shortWriter.BitsWritten==0);}
        Console.WriteLine("C# encoding integration tests passed (including 1024 original Zig vectors)");
    }
    sealed class FailingStream:Stream {
        public override bool CanRead=>false;public override bool CanSeek=>false;public override bool CanWrite=>true;public override long Length=>0;public override long Position {get=>0;set=>throw new NotSupportedException();}
        public override void Write(byte[] b,int o,int n)=>throw new IOException("expected");public override void Write(ReadOnlySpan<byte> b)=>throw new IOException("expected");public override void Flush(){}public override int Read(byte[] b,int o,int n)=>throw new NotSupportedException();public override long Seek(long o,SeekOrigin s)=>throw new NotSupportedException();public override void SetLength(long n)=>throw new NotSupportedException();
    }
}
