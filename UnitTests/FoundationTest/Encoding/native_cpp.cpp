// SPDX-License-Identifier: CC0-1.0
#include "fluxion_encoding.hpp"
#include <iostream>
#include <sstream>
#include <cmath>
#include <cstdlib>
using namespace fluxion::encoding;
#define CHECK(x) do { if(!(x)){std::cerr<<__LINE__<<": "<<#x<<'\n';std::abort();} }while(0)
template<class F>void error(int status,F f){try{f();std::abort();}catch(const Error &e){CHECK(e.status==status);}}
int main(){
    const auto source=bytes("fluxion encoding");auto text=base64::encode(source);CHECK(text=="Zmx1eGlvbiBlbmNvZGluZw==");auto back=base64::decode(bytes(text));CHECK(Bytes(back).size()==source.size());CHECK(std::equal(back.begin(),back.end(),source.begin()));
    Base64EncodeOptions b64{true,false,5,"\n"};auto wrapped=base64::encode(source,b64);std::ostringstream stream;base64::encode_writer(stream,source,b64);CHECK(stream.str()==wrapped);CHECK(base64::decode(bytes(wrapped),{true,FXE_PADDING_OPTIONAL,true,true})==back);
    error(FXE_INVALID_PADDING,[]{(void)base64::decode(bytes("Zg="));});error(FXE_NON_CANONICAL,[]{(void)base64::decode(bytes("Zh=="));});
    auto hexed=hex::encode(source,{true,":"});CHECK(hex::decode(bytes(hexed),{false,":"})==back);CHECK(hex::decode_fixed<2>(bytes("abcd"))[1]==0xcd);CHECK(hex::dump(bytes("A"))=="00000000  41                                                |A|\n");
    std::array<uint8_t,64> packet{};Writer writer(packet,Order::big);writer.put_bytes(bytes("FLUX"));writer.put<uint16_t>(1);writer.put<uint32_t>(0xDEADBEEF);writer.put_varint<int32_t>(-3);writer.pad_to_alignment(4);Reader reader(writer.written(),Order::big);reader.expect_bytes(bytes("FLUX"));CHECK(reader.take<uint16_t>()==1);auto mark=reader.save();CHECK(reader.peek<uint32_t>()==0xDEADBEEF);CHECK(reader.take<uint32_t>()==0xDEADBEEF);CHECK(reader.take_varint<int32_t>()==-3);reader.restore(mark);CHECK(reader.take_in<uint32_t>(Order::little)==0xEFBEADDE);reader.skip_to_alignment(4);CHECK(reader.is_at_end());
    endian::Big<uint32_t> field(0x12345678);CHECK(field.data[0]==0x12&&field.get()==0x12345678);CHECK(endian::swap<uint32_t>(0x12345678)==0x78563412);
    for(int64_t value:{INT64_MIN,int64_t(-1),int64_t(0),int64_t(300),INT64_MAX}){size_t n=varint::encode(packet,value);auto r=varint::decode<int64_t>(Bytes(packet).first(n));CHECK(r.value==value&&r.length==n&&varint::encoded_len(value)==n);CHECK(varint::unzigzag(varint::zigzag(value))==value);}
#ifdef __SIZEOF_INT128__
    { __int128_t value=-(__int128_t(1)<<120);size_t n=varint::encode(packet,value);CHECK(varint::decode<__int128_t>(Bytes(packet).first(n)).value==value);endian::write(packet,value,Order::big);CHECK(endian::read<__int128_t>(packet,Order::big)==value); }
#endif
    bits::Writer bw(packet);bw.put(5,3);bw.put_value(-0.0f);bw.put_bool(true);bw.align_to_byte();bw.put_bytes(bytes("ok"));bits::Reader br(bw.written());CHECK(br.take(3)==5);CHECK(std::signbit(br.take_value<float>()));CHECK(br.take_bool());br.align_to_byte();CHECK(br.take_bytes(2)[0]=='o');CHECK(br.is_at_end());
    quantize::Range range(-500,500,16);quantize::Angle angle(12);quantize::NormalCodec normal(10);quantize::RotationCodec rotation(9);bw.reset();range.put(bw,12.5f);angle.put(bw,1.75f);normal.put(bw,{0,0,1});rotation.put(bw,{0,0.7071f,0,0.7071f});bits::Reader qr(bw.written());CHECK(std::fabs(range.take(qr)-12.5f)<range.precision());CHECK(std::fabs(angle.take(qr)-1.75f)<angle.precision());CHECK(normal.take(qr)[2]>.99f);CHECK(rotation.take(qr)[1]>.7f);
    error(FXE_UNEXPECTED_END,[&]{Reader r({},Order::little);(void)r.take<uint64_t>();});error(FXE_INVALID_ARGUMENT,[]{quantize::Angle a(0);});error(FXE_NO_SPACE,[]{bits::Writer w({});w.put_bool(true);});
    std::ostringstream failing;failing.setstate(std::ios::badbit);error(FXE_IO,[&]{hex::encode_writer(failing,source);});
    std::cout<<"C++ encoding tests passed\n";
}
