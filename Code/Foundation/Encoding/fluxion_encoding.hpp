// SPDX-License-Identifier: MIT OR Apache-2.0
#ifndef FLUXION_ENCODING_HPP
#define FLUXION_ENCODING_HPP
#include "fluxion_encoding.h"
#include <algorithm>
#include <array>
#include <bit>
#include <cstdint>
#include <cstring>
#include <exception>
#include <limits>
#include <optional>
#include <ostream>
#include <span>
#include <stdexcept>
#include <string>
#include <string_view>
#include <type_traits>
#include <vector>
namespace fluxion::encoding {
using Bytes=std::span<const uint8_t>;
using Buffer=std::span<uint8_t>;
enum class Order:uint32_t { little=FX_ENCODING_LITTLE,big=FX_ENCODING_BIG };
class Error:public std::runtime_error {
public:
    int status;
    explicit Error(int s):std::runtime_error(message(s)),status(s){}
    static const char *message(int s) {
        switch(s) { case FX_ENCODING_NO_SPACE:return "no space left";case FX_ENCODING_INVALID_CHARACTER:return "invalid character";case FX_ENCODING_INVALID_PADDING:return "invalid padding";case FX_ENCODING_TRUNCATED:return "truncated input";case FX_ENCODING_NON_CANONICAL:return "noncanonical input";case FX_ENCODING_ODD_LENGTH:return "odd hex length";case FX_ENCODING_UNEXPECTED_END:return "unexpected end";case FX_ENCODING_OVERFLOW:return "overflow";case FX_ENCODING_IO:return "writer failed";default:return "invalid argument"; }
    }
};
inline void check(int status) { if(status)throw Error(status); }
inline Bytes bytes(std::string_view s) { return {reinterpret_cast<const uint8_t *>(s.data()),s.size()}; }
struct Base64EncodeOptions {
    bool url_safe=false,padding=true;size_t line_length=0;std::string_view line_ending="\r\n";
    fx_encoding_base64_encode_options native() const { return {url_safe,padding,line_length,reinterpret_cast<const uint8_t *>(line_ending.data()),line_ending.size()}; }
};
struct Base64DecodeOptions {
    bool url_safe=false;fx_encoding_padding padding=FX_ENCODING_PADDING_OPTIONAL;bool ignore_whitespace=false,canonical=true;
    fx_encoding_base64_decode_options native()const { return {url_safe,static_cast<uint32_t>(padding),ignore_whitespace,canonical}; }
};
struct HexEncodeOptions {
    bool upper=false;std::string_view separator="";
    fx_encoding_hex_encode_options native()const { return {upper,reinterpret_cast<const uint8_t *>(separator.data()),separator.size()}; }
};
struct HexDecodeOptions {
    bool ignore_whitespace=false;std::string_view separators="";
    fx_encoding_hex_decode_options native()const { return {ignore_whitespace,reinterpret_cast<const uint8_t *>(separators.data()),separators.size()}; }
};
struct DumpOptions {
    size_t columns=16,base_offset=0;bool show_offset=true,show_ascii=true,upper=false;
    fx_encoding_dump_options native()const { return {columns,base_offset,show_offset,show_ascii,upper}; }
};
namespace detail {
struct StreamSink {
    std::ostream &stream;std::exception_ptr failure;
    static int write(void *context,const uint8_t *p,size_t n) noexcept {
        auto &self=*static_cast<StreamSink *>(context);
        try { self.stream.write(reinterpret_cast<const char *>(p),static_cast<std::streamsize>(n));return self.stream?0:1; }
        catch(...) { self.failure=std::current_exception();return 1; }
    }
};
template<class Options,class Function>void stream(std::ostream &out,Bytes input,Options options,Function f) {
    StreamSink sink{out,{}};auto o=options.native();int rc=f(StreamSink::write,&sink,input.data(),input.size(),&o);
    if(sink.failure)std::rethrow_exception(sink.failure);check(rc);
}
template<class T>constexpr bool integer_type=std::is_integral_v<T>
#ifdef __SIZEOF_INT128__
    || std::is_same_v<T,__int128_t> || std::is_same_v<T,__uint128_t>
#endif
    ;
template<class T>constexpr bool signed_type=std::is_signed_v<T>
#ifdef __SIZEOF_INT128__
    || std::is_same_v<T,__int128_t>
#endif
    ;
template<class T>constexpr bool wire_type=integer_type<T> || std::is_floating_point_v<T>;
template<class T>auto raw(T value) {
    static_assert(wire_type<T> && (integer_type<T> || sizeof(T)==4 || sizeof(T)==8),"unsupported wire type");
    std::array<uint8_t,sizeof(T)> out{};
    if constexpr(std::is_same_v<T,bool>)out[0]=value?1:0;
    else { std::memcpy(out.data(),&value,sizeof(T));if constexpr(std::endian::native==std::endian::big)check(fx_encoding_endian_swap(out.data(),out.size())); }
    return out;
}
template<class T>T value(std::array<uint8_t,sizeof(T)> raw) {
    static_assert(wire_type<T>);
    if constexpr(std::is_same_v<T,bool>)return raw[0]!=0;
    else { if constexpr(std::endian::native==std::endian::big)check(fx_encoding_endian_swap(raw.data(),raw.size()));T out;std::memcpy(&out,raw.data(),sizeof(T));return out; }
}
}
namespace base64 {
inline size_t encoded_len(size_t n,Base64EncodeOptions options={}) { auto o=options.native();size_t r;check(fx_encoding_base64_encoded_len(n,&o,&r));return r; }
inline size_t decoded_len(Bytes text,Base64DecodeOptions options={}) { auto o=options.native();size_t r;check(fx_encoding_base64_decoded_len(text.data(),text.size(),&o,&r));return r; }
inline size_t encode(Buffer out,Bytes input,Base64EncodeOptions options={}) { auto o=options.native();size_t n;check(fx_encoding_base64_encode(out.data(),out.size(),input.data(),input.size(),&o,&n));return n; }
inline size_t decode(Buffer out,Bytes input,Base64DecodeOptions options={}) { auto o=options.native();size_t n;check(fx_encoding_base64_decode(out.data(),out.size(),input.data(),input.size(),&o,&n));return n; }
inline std::string encode(Bytes input,Base64EncodeOptions o={}) { std::string out(encoded_len(input.size(),o),'\0');encode({reinterpret_cast<uint8_t *>(out.data()),out.size()},input,o);return out; }
inline std::vector<uint8_t> decode(Bytes input,Base64DecodeOptions o={}) { std::vector<uint8_t> out(decoded_len(input,o));decode(out,input,o);return out; }
inline bool is_valid(Bytes input,Base64DecodeOptions o={}) { try { (void)decoded_len(input,o);return true; }catch(const Error &) { return false; } }
inline void encode_writer(std::ostream &out,Bytes input,Base64EncodeOptions o={}) { detail::stream(out,input,o,fx_encoding_base64_encode_writer); }
}
namespace hex {
inline size_t encoded_len(size_t n,HexEncodeOptions options={}) { auto o=options.native();size_t r;check(fx_encoding_hex_encoded_len(n,&o,&r));return r; }
inline size_t decoded_len(Bytes text,HexDecodeOptions options={}) { auto o=options.native();size_t r;check(fx_encoding_hex_decoded_len(text.data(),text.size(),&o,&r));return r; }
inline size_t encode(Buffer out,Bytes input,HexEncodeOptions options={}) { auto o=options.native();size_t n;check(fx_encoding_hex_encode(out.data(),out.size(),input.data(),input.size(),&o,&n));return n; }
inline size_t decode(Buffer out,Bytes input,HexDecodeOptions options={}) { auto o=options.native();size_t n;check(fx_encoding_hex_decode(out.data(),out.size(),input.data(),input.size(),&o,&n));return n; }
inline std::string encode(Bytes input,HexEncodeOptions o={}) { std::string out(encoded_len(input.size(),o),'\0');encode({reinterpret_cast<uint8_t *>(out.data()),out.size()},input,o);return out; }
inline std::vector<uint8_t> decode(Bytes input,HexDecodeOptions o={}) { std::vector<uint8_t> out(decoded_len(input,o));decode(out,input,o);return out; }
template<size_t N>std::array<uint8_t,N> decode_fixed(Bytes input,HexDecodeOptions o={}) { if(decoded_len(input,o)!=N)throw Error(FX_ENCODING_ODD_LENGTH);std::array<uint8_t,N> r;decode(r,input,o);return r; }
inline bool is_valid(Bytes input,HexDecodeOptions o={}) { try { (void)decoded_len(input,o);return true; }catch(const Error &) { return false; } }
inline void encode_writer(std::ostream &out,Bytes input,HexEncodeOptions o={}) { detail::stream(out,input,o,fx_encoding_hex_encode_writer); }
inline void dump_writer(std::ostream &out,Bytes input,DumpOptions o={}) { detail::stream(out,input,o,fx_encoding_hex_dump_writer); }
inline std::string dump(Bytes input,DumpOptions options={}) { auto o=options.native();size_t n;check(fx_encoding_hex_dump_len(input.size(),&o,&n));std::string r(n,'\0');check(fx_encoding_hex_dump(reinterpret_cast<uint8_t *>(r.data()),r.size(),input.data(),input.size(),&o,&n));return r; }
}
namespace endian {
template<class T>T read(Bytes input,Order order,size_t offset=0) { std::array<uint8_t,sizeof(T)> r;check(fx_encoding_endian_read(r.data(),r.size(),input.data(),input.size(),offset,static_cast<uint32_t>(order)));return detail::value<T>(r); }
template<class T>void write(Buffer out,T value,Order order,size_t offset=0) { auto r=detail::raw(value);check(fx_encoding_endian_write(out.data(),out.size(),offset,r.data(),r.size(),static_cast<uint32_t>(order))); }
template<class T>T swap(T value) { auto r=detail::raw(value);check(fx_encoding_endian_swap(r.data(),r.size()));return detail::value<T>(r); }
template<class T>void swap_slice(std::span<T> values){for(auto &value:values)value=swap(value);}
template<class T,Order O>struct Field { std::array<uint8_t,sizeof(T)> data{};Field()=default;explicit Field(T v){set(v);}T get()const{return read<T>(data,O);}void set(T v){write(data,v,O);} };
template<class T>using Big=Field<T,Order::big>;
template<class T>using Little=Field<T,Order::little>;
}
namespace varint {
template<class T>struct Decoded { T value;size_t length; };
template<class T>constexpr size_t max_len=(sizeof(T)*8+6)/7;
template<class T>size_t encoded_len(T value) { static_assert(detail::integer_type<T> && !std::is_same_v<T,bool>);auto r=detail::raw(value);size_t n;check(fx_encoding_varint_encoded_len(r.data(),sizeof(T)*8,detail::signed_type<T>,&n));return n; }
template<class T>size_t encode(Buffer out,T value) { static_assert(detail::integer_type<T> && !std::is_same_v<T,bool>);auto r=detail::raw(value);size_t n;check(fx_encoding_varint_encode(out.data(),out.size(),r.data(),sizeof(T)*8,detail::signed_type<T>,&n));return n; }
template<class T>Decoded<T> decode(Bytes input) { static_assert(detail::integer_type<T> && !std::is_same_v<T,bool>);std::array<uint8_t,sizeof(T)> r;size_t n;check(fx_encoding_varint_decode(r.data(),sizeof(T)*8,detail::signed_type<T>,input.data(),input.size(),&n));return {detail::value<T>(r),n}; }
inline size_t len(Bytes input) { size_t n;check(fx_encoding_varint_len(input.data(),input.size(),&n));return n; }
inline uint64_t zigzag(int64_t value) { return fx_encoding_zigzag(std::bit_cast<uint64_t>(value),64); }
inline int64_t unzigzag(uint64_t value) { return std::bit_cast<int64_t>(fx_encoding_unzigzag(value,64)); }
}
class Reader {
    Bytes input_;size_t index_=0;
public:
    Order order;
    Reader(Bytes input,Order o):input_(input),order(o){}
    size_t save()const{return index_;}void restore(size_t mark){if(mark>input_.size())throw Error(FX_ENCODING_UNEXPECTED_END);index_=mark;}void reset(){index_=0;}void seek(size_t index){restore(index);}
    Bytes rest()const{return input_.subspan(index_);}size_t remaining()const{return input_.size()-index_;}bool is_at_end()const{return !remaining();}
    void skip(size_t n){if(n>remaining())throw Error(FX_ENCODING_UNEXPECTED_END);index_+=n;}
    void skip_to_alignment(size_t n){if(!n)throw Error(FX_ENCODING_INVALID_ARGUMENT);if(index_%n)skip(n-index_%n);}
    template<class T>T take_in(Order o){auto v=endian::read<T>(input_,o,index_);index_+=sizeof(T);return v;}
    template<class T>T take(){return take_in<T>(order);}template<class T>T peek()const{return endian::read<T>(input_,order,index_);}
    Bytes take_bytes(size_t n){if(n>remaining())throw Error(FX_ENCODING_UNEXPECTED_END);auto r=rest().first(n);index_+=n;return r;}
    template<size_t N>std::span<const uint8_t,N> take_array(){auto r=take_bytes(N);return std::span<const uint8_t,N>(r.data(),N);}
    template<class T>T take_varint(){auto r=varint::decode<T>(rest());index_+=r.length;return r.value;}
    template<class T>void take_into(std::span<T> out){if(out.size()>remaining()/sizeof(T))throw Error(FX_ENCODING_UNEXPECTED_END);for(auto &v:out)v=take<T>();}
    template<class T>void expect(T wanted){if(take<T>()!=wanted)throw Error(FX_ENCODING_INVALID_ARGUMENT);}
    void expect_bytes(Bytes wanted){auto found=take_bytes(wanted.size());if(!std::equal(found.begin(),found.end(),wanted.begin()))throw Error(FX_ENCODING_INVALID_ARGUMENT);}
};
class Writer {
    Buffer output_;size_t index_=0;
public:
    Order order;
    Writer(Buffer out,Order o):output_(out),order(o){}
    Bytes written()const{return output_.first(index_);}size_t remaining()const{return output_.size()-index_;}bool is_full()const{return !remaining();}void reset(){index_=0;}
    template<class T>void put_in(T value,Order o){endian::write(output_,value,o,index_);index_+=sizeof(T);}
    template<class T>void put(T value){put_in(value,order);}
    template<class T>void put_varint(T value){index_+=varint::encode(output_.subspan(index_),value);}
    void put_bytes(Bytes input){if(input.size()>remaining())throw Error(FX_ENCODING_NO_SPACE);if(input.size())std::memmove(output_.data()+index_,input.data(),input.size());index_+=input.size();}
    template<class T>void put_slice(std::span<const T> values){if(values.size()>remaining()/sizeof(T))throw Error(FX_ENCODING_NO_SPACE);for(auto v:values)put(v);}
    void put_repeated(uint8_t v,size_t n){if(n>remaining())throw Error(FX_ENCODING_NO_SPACE);if(n)std::memset(output_.data()+index_,v,n);index_+=n;}
    void pad_to_alignment(size_t n,uint8_t fill=0){if(!n)throw Error(FX_ENCODING_INVALID_ARGUMENT);if(index_%n)put_repeated(fill,n-index_%n);}
};
namespace bits {
inline size_t byte_len(size_t n){return n/8+(n%8!=0);}inline uint32_t needed(uint64_t v){return fx_encoding_bits_needed(v);}
class Writer {
    Buffer out_;size_t bit_=0;
public:
    explicit Writer(Buffer out):out_(out){if(out.size()>SIZE_MAX/8)throw Error(FX_ENCODING_OVERFLOW);}
    Bytes written()const{return out_.first(byte_len(bit_));}size_t bits_written()const{return bit_;}size_t remaining()const{return out_.size()*8-bit_;}bool is_full()const{return !remaining();}void reset(){bit_=0;}
    void put(uint64_t raw,uint32_t count){check(fx_encoding_bits_write(out_.data(),out_.size(),&bit_,raw,count));}
    template<class T>void put_value(T v,uint32_t count=std::is_same_v<T,bool>?1:sizeof(T)*8){static_assert(sizeof(T)<=8);if(count>(std::is_same_v<T,bool>?1:sizeof(T)*8))throw Error(FX_ENCODING_INVALID_ARGUMENT);auto r=detail::raw(v);uint64_t raw=0;for(size_t i=0;i<r.size();++i)raw|=uint64_t(r[i])<<(i*8);put(raw,count);}
    void put_bool(bool v){put(v,1);}void put_zeroes(size_t n){check(fx_encoding_bits_zeroes(out_.data(),out_.size(),&bit_,n));}void align_to_byte(){if(bit_%8)put_zeroes(8-bit_%8);}
    void put_bytes(Bytes b){if(bit_%8)throw Error(FX_ENCODING_INVALID_ARGUMENT);if(b.size()>remaining()/8)throw Error(FX_ENCODING_NO_SPACE);if(b.size())std::memmove(out_.data()+bit_/8,b.data(),b.size());bit_+=b.size()*8;}
};
class Reader {
    Bytes in_;size_t bit_=0;
public:
    explicit Reader(Bytes input):in_(input){if(input.size()>SIZE_MAX/8)throw Error(FX_ENCODING_OVERFLOW);}
    size_t bits_read()const{return bit_;}size_t remaining()const{return in_.size()*8-bit_;}bool is_at_end()const{return remaining()<8;}size_t save()const{return bit_;}void restore(size_t p){if(p>in_.size()*8)throw Error(FX_ENCODING_UNEXPECTED_END);bit_=p;}void reset(){bit_=0;}
    uint64_t take(uint32_t count){uint64_t v;check(fx_encoding_bits_read(in_.data(),in_.size(),&bit_,count,&v));return v;}
    template<class T>T take_value(uint32_t count=std::is_same_v<T,bool>?1:sizeof(T)*8){static_assert(sizeof(T)<=8);if(count>(std::is_same_v<T,bool>?1:sizeof(T)*8))throw Error(FX_ENCODING_INVALID_ARGUMENT);uint64_t raw=take(count);std::array<uint8_t,sizeof(T)> r{};for(size_t i=0;i<r.size();++i)r[i]=static_cast<uint8_t>(raw>>(i*8));return detail::value<T>(r);}
    template<class T>T peek_value(uint32_t count=std::is_same_v<T,bool>?1:sizeof(T)*8)const{auto copy=*this;return copy.take_value<T>(count);}
    bool take_bool(){return take(1)!=0;}uint64_t peek(uint32_t count)const{auto copy=*this;return copy.take(count);}void skip(size_t n){if(n>remaining())throw Error(FX_ENCODING_UNEXPECTED_END);bit_+=n;}void align_to_byte(){if(bit_%8)skip(8-bit_%8);}
    Bytes take_bytes(size_t n){if(bit_%8)throw Error(FX_ENCODING_INVALID_ARGUMENT);if(n>remaining()/8)throw Error(FX_ENCODING_UNEXPECTED_END);auto r=in_.subspan(bit_/8,n);bit_+=n*8;return r;}
};
}
namespace quantize {
struct Range {
    float minimum,maximum;uint32_t bit_count;
    Range(float a,float b,uint32_t bits):minimum(a),maximum(b),bit_count(bits){(void)step();}
    uint32_t top()const{return bit_count==32?UINT32_MAX:(1u<<bit_count)-1;}float step()const{float r;check(fx_encoding_range_step(minimum,maximum,bit_count,&r));return r;}float precision()const{return step()/2;}
    uint32_t encode(float v)const{uint32_t r;check(fx_encoding_range_encode(minimum,maximum,bit_count,v,&r));return r;}float decode(uint32_t v)const{float r;check(fx_encoding_range_decode(minimum,maximum,bit_count,v,&r));return r;}
    void put(bits::Writer &w,float v)const{w.put(encode(v),bit_count);}float take(bits::Reader &r)const{return decode(static_cast<uint32_t>(r.take(bit_count)));}
};
inline Range unit(uint32_t bits){return {0,1,bits};}inline Range signed_unit(uint32_t bits){return {-1,1,bits};}
struct Angle {
    uint32_t bit_count;
    explicit Angle(uint32_t bits):bit_count(bits){float r;check(fx_encoding_angle_decode(bits,0,&r));}
    uint64_t levels()const{return UINT64_C(1)<<bit_count;}float step()const{return 0x1.921fb6p+2f/static_cast<float>(levels());}float precision()const{return step()/2;}
    uint32_t encode(float v)const{uint32_t r;check(fx_encoding_angle_encode(bit_count,v,&r));return r;}float decode(uint32_t v)const{float r;check(fx_encoding_angle_decode(bit_count,v,&r));return r;}
    void put(bits::Writer &w,float v)const{w.put(encode(v),bit_count);}float take(bits::Reader &r)const{return decode(static_cast<uint32_t>(r.take(bit_count)));}
};
struct NormalCodec {
    uint32_t bit_count;
    explicit NormalCodec(uint32_t bits):bit_count(bits){if(bits<2||bits>32)throw Error(FX_ENCODING_INVALID_ARGUMENT);}
    std::array<uint32_t,2> encode(const std::array<float,3> &v)const{std::array<uint32_t,2> r;check(fx_encoding_normal_encode(bit_count,v.data(),r.data()));return r;}
    std::array<float,3> decode(const std::array<uint32_t,2> &v)const{std::array<float,3> r;check(fx_encoding_normal_decode(bit_count,v.data(),r.data()));return r;}
    void put(bits::Writer &w,const std::array<float,3> &v)const{for(auto x:encode(v))w.put(x,bit_count);}
    std::array<float,3> take(bits::Reader &r)const{std::array<uint32_t,2> v;for(auto &x:v)x=static_cast<uint32_t>(r.take(bit_count));return decode(v);}
};
struct RotationCodec {
    uint32_t bit_count;
    explicit RotationCodec(uint32_t bits):bit_count(bits){if(bits<2||bits>32)throw Error(FX_ENCODING_INVALID_ARGUMENT);}
    uint32_t total_bits()const{return 2+3*bit_count;}
    std::array<uint32_t,4> encode(const std::array<float,4> &v)const{std::array<uint32_t,4> r;check(fx_encoding_rotation_encode(bit_count,v.data(),r.data()));return r;}
    std::array<float,4> decode(const std::array<uint32_t,4> &v)const{std::array<float,4> r;check(fx_encoding_rotation_decode(bit_count,v.data(),r.data()));return r;}
    void put(bits::Writer &w,const std::array<float,4> &v)const{auto r=encode(v);w.put(r[0],2);for(size_t i=1;i<4;++i)w.put(r[i],bit_count);}
    std::array<float,4> take(bits::Reader &r)const{std::array<uint32_t,4> v;v[0]=static_cast<uint32_t>(r.take(2));for(size_t i=1;i<4;++i)v[i]=static_cast<uint32_t>(r.take(bit_count));return decode(v);}
};
}
}
#endif
