// SPDX-License-Identifier: MIT OR Apache-2.0
#include "fluxion_test.h"
#include "fluxion_encoding.hpp"
#include <sstream>
#include <cmath>
#include <cstdlib>
using namespace fluxion::encoding;
template<class F>void error(int status,F f){try{f();std::abort();}catch(const Error &e){FX_REQUIRE(e.status==status);}}
int main(){
    const auto source=bytes("fluxion encoding");auto text=base64::encode(source);FX_REQUIRE(text=="Zmx1eGlvbiBlbmNvZGluZw==");auto back=base64::decode(bytes(text));FX_REQUIRE(Bytes(back).size()==source.size());FX_REQUIRE(std::equal(back.begin(),back.end(),source.begin()));
    Base64EncodeOptions b64{true,false,5,"\n"};auto wrapped=base64::encode(source,b64);std::ostringstream stream;base64::encode_writer(stream,source,b64);FX_REQUIRE(stream.str()==wrapped);FX_REQUIRE(base64::decode(bytes(wrapped),{true,FX_ENCODING_PADDING_OPTIONAL,true,true})==back);
    error(FX_ENCODING_INVALID_PADDING,[]{(void)base64::decode(bytes("Zg="));});error(FX_ENCODING_NON_CANONICAL,[]{(void)base64::decode(bytes("Zh=="));});
    auto hexed=hex::encode(source,{true,":"});FX_REQUIRE(hex::decode(bytes(hexed),{false,":"})==back);FX_REQUIRE(hex::decode_fixed<2>(bytes("abcd"))[1]==0xcd);FX_REQUIRE(hex::dump(bytes("A"))=="00000000  41                                                |A|\n");
    std::array<uint8_t,64> packet{};Writer writer(packet,Order::big);writer.put_bytes(bytes("FLUX"));writer.put<uint16_t>(1);writer.put<uint32_t>(0xDEADBEEF);writer.put_varint<int32_t>(-3);writer.pad_to_alignment(4);Reader reader(writer.written(),Order::big);reader.expect_bytes(bytes("FLUX"));FX_REQUIRE(reader.take<uint16_t>()==1);auto mark=reader.save();FX_REQUIRE(reader.peek<uint32_t>()==0xDEADBEEF);FX_REQUIRE(reader.take<uint32_t>()==0xDEADBEEF);FX_REQUIRE(reader.take_varint<int32_t>()==-3);reader.restore(mark);FX_REQUIRE(reader.take_in<uint32_t>(Order::little)==0xEFBEADDE);reader.skip_to_alignment(4);FX_REQUIRE(reader.is_at_end());
    endian::Big<uint32_t> field(0x12345678);FX_REQUIRE(field.data[0]==0x12&&field.get()==0x12345678);FX_REQUIRE(endian::swap<uint32_t>(0x12345678)==0x78563412);
    for(int64_t value:{INT64_MIN,int64_t(-1),int64_t(0),int64_t(300),INT64_MAX}){size_t n=varint::encode(packet,value);auto r=varint::decode<int64_t>(Bytes(packet).first(n));FX_REQUIRE(r.value==value&&r.length==n&&varint::encoded_len(value)==n);FX_REQUIRE(varint::unzigzag(varint::zigzag(value))==value);}
#ifdef __SIZEOF_INT128__
    { __int128_t value=-(__int128_t(1)<<120);size_t n=varint::encode(packet,value);FX_REQUIRE(varint::decode<__int128_t>(Bytes(packet).first(n)).value==value);endian::write(packet,value,Order::big);FX_REQUIRE(endian::read<__int128_t>(packet,Order::big)==value); }
#endif
    bits::Writer bw(packet);bw.put(5,3);bw.put_value(-0.0f);bw.put_bool(true);bw.align_to_byte();bw.put_bytes(bytes("ok"));bits::Reader br(bw.written());FX_REQUIRE(br.take(3)==5);FX_REQUIRE(std::signbit(br.take_value<float>()));FX_REQUIRE(br.take_bool());br.align_to_byte();FX_REQUIRE(br.take_bytes(2)[0]=='o');FX_REQUIRE(br.is_at_end());
    quantize::Range range(-500,500,16);quantize::Angle angle(12);quantize::NormalCodec normal(10);quantize::RotationCodec rotation(9);bw.reset();range.put(bw,12.5f);angle.put(bw,1.75f);normal.put(bw,{0,0,1});rotation.put(bw,{0,0.7071f,0,0.7071f});bits::Reader qr(bw.written());FX_REQUIRE(std::fabs(range.take(qr)-12.5f)<range.precision());FX_REQUIRE(std::fabs(angle.take(qr)-1.75f)<angle.precision());FX_REQUIRE(normal.take(qr)[2]>.99f);FX_REQUIRE(rotation.take(qr)[1]>.7f);
    error(FX_ENCODING_UNEXPECTED_END,[&]{Reader r({},Order::little);(void)r.take<uint64_t>();});error(FX_ENCODING_INVALID_ARGUMENT,[]{quantize::Angle a(0);});error(FX_ENCODING_NO_SPACE,[]{bits::Writer w({});w.put_bool(true);});
    std::ostringstream failing;failing.setstate(std::ios::badbit);error(FX_ENCODING_IO,[&]{hex::encode_writer(failing,source);});
    return fx_test_result("C++ encoding tests");
}
