// SPDX-License-Identifier: MIT OR Apache-2.0
#include "fluxion_test.h"
#include "fluxion_encoding.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
static int failing_write(void *ctx,const uint8_t *p,size_t n) { (void)p;(void)n;return ++*(int *)ctx>=3; }
static void codecs(void) {
    uint8_t input[1024],text[10000],back[1024];for(size_t i=0;i<sizeof input;++i)input[i]=(uint8_t)(i*37+i/3);
    for(size_t n=0;n<=sizeof input;++n)for(uint32_t flags=0;flags<8;++flags) {
        fx_encoding_base64_encode_options o={flags&1,(flags>>1)&1,flags&4?7:0,(const uint8_t *)"\r\n",2};
        fx_encoding_base64_decode_options d={o.url_safe,FX_ENCODING_PADDING_OPTIONAL,1,1};size_t len,w,r;
        FX_REQUIRE(!fx_encoding_base64_encoded_len(n,&o,&len));FX_REQUIRE(!fx_encoding_base64_encode(text,sizeof text,input,n,&o,&w));FX_REQUIRE(w==len);
        FX_REQUIRE(!fx_encoding_base64_decoded_len(text,w,&d,&r)&&r==n);FX_REQUIRE(!fx_encoding_base64_decode(back,sizeof back,text,w,&d,&r));FX_REQUIRE(r==n&&!memcmp(input,back,n));
        fx_encoding_hex_encode_options h={flags&1,(const uint8_t *)":-",flags&2?2:0};fx_encoding_hex_decode_options hd={0,(const uint8_t *)":-",2};
        FX_REQUIRE(!fx_encoding_hex_encoded_len(n,&h,&len));FX_REQUIRE(!fx_encoding_hex_encode(text,sizeof text,input,n,&h,&w)&&w==len);FX_REQUIRE(!fx_encoding_hex_decode(back,sizeof back,text,w,&hd,&r)&&r==n&&!memcmp(input,back,n));
    }
    size_t n;FX_REQUIRE(fx_encoding_base64_decode(back,sizeof back,(const uint8_t *)"Zg=",3,NULL,&n)==FX_ENCODING_INVALID_PADDING);
    FX_REQUIRE(fx_encoding_base64_decode(back,sizeof back,(const uint8_t *)"Zh==",4,NULL,&n)==FX_ENCODING_NON_CANONICAL);
    FX_REQUIRE(fx_encoding_base64_decode(back,sizeof back,(const uint8_t *)"Z",1,NULL,&n)==FX_ENCODING_TRUNCATED);
    FX_REQUIRE(fx_encoding_base64_decode(back,sizeof back,(const uint8_t *)"!!",2,NULL,&n)==FX_ENCODING_INVALID_CHARACTER);
    FX_REQUIRE(fx_encoding_base64_encode(text,3,(const uint8_t *)"foo",3,NULL,&n)==FX_ENCODING_NO_SPACE);
    FX_REQUIRE(fx_encoding_hex_decode(back,sizeof back,(const uint8_t *)"abc",3,NULL,&n)==FX_ENCODING_ODD_LENGTH);
    FX_REQUIRE(fx_encoding_hex_decode(back,sizeof back,(const uint8_t *)"gg",2,NULL,&n)==FX_ENCODING_INVALID_CHARACTER);
    FX_REQUIRE(fx_encoding_hex_encoded_len(SIZE_MAX,NULL,&n)==FX_ENCODING_OVERFLOW);FX_REQUIRE(fx_encoding_base64_encoded_len(SIZE_MAX,NULL,&n)==FX_ENCODING_OVERFLOW);
    FX_REQUIRE(!fx_encoding_base64_encode(NULL,0,NULL,0,NULL,&n)&&n==0);
    FX_REQUIRE(fx_encoding_base64_encode(NULL,1,NULL,0,NULL,&n)==FX_ENCODING_INVALID_ARGUMENT);
    int count=0;FX_REQUIRE(fx_encoding_base64_encode_writer(failing_write,&count,input,10,NULL)==FX_ENCODING_IO);FX_REQUIRE(count==3);
    for(size_t cols=1;cols<33;++cols)for(uint32_t mask=0;mask<8;++mask)for(size_t size=0;size<40;++size) {
        fx_encoding_dump_options o={cols,0x1234,mask&1,(mask>>1)&1,(mask>>2)&1};size_t len,w;
        FX_REQUIRE(!fx_encoding_hex_dump_len(size,&o,&len));FX_REQUIRE(!fx_encoding_hex_dump(text,sizeof text,input,size,&o,&w));FX_REQUIRE(w==len);
    }
}
static void integers(void) {
    uint8_t raw[33],wire[100],back[33];size_t n,r;
    for(uint32_t bits=1;bits<=257;++bits)for(uint32_t sign=0;sign<2;++sign) {
        size_t width=(bits+7)/8;for(size_t i=0;i<width;++i)raw[i]=(uint8_t)(i*19+bits);if(bits%8)raw[width-1]&=(uint8_t)((1u<<(bits%8))-1);
        FX_REQUIRE(!fx_encoding_varint_encode(wire,sizeof wire,raw,bits,sign,&n));FX_REQUIRE(!fx_encoding_varint_encoded_len(raw,bits,sign,&r)&&n==r);
        FX_REQUIRE(!fx_encoding_varint_decode(back,bits,sign,wire,n,&r)&&r==n&&!memcmp(raw,back,width));
    }
    uint8_t zero=0,overflow[]={0x80,0x02};FX_REQUIRE(fx_encoding_varint_decode(&zero,8,0,overflow,2,&n)==FX_ENCODING_OVERFLOW);
    uint8_t *redundant=calloc(100001,1);FX_REQUIRE(redundant);memset(redundant,128,100000);FX_REQUIRE(!fx_encoding_varint_decode(&zero,8,0,redundant,100001,&n)&&n==100001&&zero==0);free(redundant);
    FX_REQUIRE(fx_encoding_zigzag(UINT64_MAX,64)==1);FX_REQUIRE(fx_encoding_unzigzag(1,64)==UINT64_MAX);
    for(size_t width=1;width<=32;++width)for(uint32_t order=0;order<2;++order) {
        for(size_t i=0;i<width;++i)raw[i]=(uint8_t)(i+1);FX_REQUIRE(!fx_encoding_endian_write(wire,sizeof wire,1,raw,width,order));FX_REQUIRE(!fx_encoding_endian_read(back,width,wire,sizeof wire,1,order));FX_REQUIRE(!memcmp(raw,back,width));
        FX_REQUIRE(fx_encoding_endian_read(back,width,wire,width,1,order)==FX_ENCODING_UNEXPECTED_END);FX_REQUIRE(fx_encoding_endian_write(wire,width,1,raw,width,order)==FX_ENCODING_NO_SPACE);
    }
    for(uint32_t offset=0;offset<8;++offset)for(uint32_t bits=1;bits<=64;++bits) {
        memset(wire,255,sizeof wire);size_t cursor=0;FX_REQUIRE(!fx_encoding_bits_zeroes(wire,sizeof wire,&cursor,offset));uint64_t expected=UINT64_C(0xFE9876543210DCBA);
        FX_REQUIRE(!fx_encoding_bits_write(wire,sizeof wire,&cursor,expected,bits));size_t read=offset;uint64_t value=0;FX_REQUIRE(!fx_encoding_bits_read(wire,sizeof wire,&read,bits,&value));FX_REQUIRE(value==(expected&(bits==64?UINT64_MAX:(UINT64_C(1)<<bits)-1)));FX_REQUIRE(cursor==read);
        size_t end=sizeof wire*8;FX_REQUIRE(fx_encoding_bits_read(wire,sizeof wire,&end,1,&value)==FX_ENCODING_UNEXPECTED_END&&end==sizeof wire*8);
    }
}
static uint32_t u32(const uint8_t *p) { return (uint32_t)p[0]|(uint32_t)p[1]<<8|(uint32_t)p[2]<<16|(uint32_t)p[3]<<24; }
static float f32(const uint8_t *p) { uint32_t raw=u32(p);float f;memcpy(&f,&raw,4);return f; }
static void quantizers(void) {
    FILE *file=fopen("Data/UnitTests/Encoding/legacy_quantize.bin","rb");FX_REQUIRE(file);uint8_t header[4];FX_REQUIRE(fread(header,1,4,file)==4&&!memcmp(header,"FXEQ",4));
    for(size_t i=0;i<1024;++i) {
        uint8_t row[56];FX_REQUIRE(fread(row,1,sizeof row,file)==sizeof row);uint32_t bits=u32(row),r,n[2],q[4];float v[4];for(size_t k=0;k<4;++k)v[k]=f32(row+8+4*k);
        FX_REQUIRE(!fx_encoding_range_encode(-2,2,bits,f32(row+4),&r));FX_REQUIRE(r==u32(row+24));FX_REQUIRE(!fx_encoding_angle_encode(bits,f32(row+4),&r));FX_REQUIRE(r==u32(row+28));
        FX_REQUIRE(!fx_encoding_normal_encode(bits,v,n));FX_REQUIRE(n[0]==u32(row+32)&&n[1]==u32(row+36));FX_REQUIRE(!fx_encoding_rotation_encode(bits,v,q));
        for(size_t k=0;k<4;++k)FX_REQUIRE(q[k]==u32(row+40+4*k));
    }FX_REQUIRE(fgetc(file)==EOF);fclose(file);
    for(uint32_t bits=1;bits<=32;++bits) {
        uint32_t r,max=bits==32?UINT32_MAX:(1u<<bits)-1;float f;
        FX_REQUIRE(!fx_encoding_range_encode(0,1,bits,1,&r)&&r==max);FX_REQUIRE(!fx_encoding_range_decode(0,1,bits,r,&f)&&f==1);
        FX_REQUIRE(!fx_encoding_angle_encode(bits,0,&r)&&r==0);FX_REQUIRE(!fx_encoding_angle_decode(bits,max,&f)&&isfinite(f));
    }
    uint32_t r;FX_REQUIRE(fx_encoding_range_encode(0,1,32,NAN,&r)==FX_ENCODING_INVALID_ARGUMENT);FX_REQUIRE(fx_encoding_angle_encode(8,INFINITY,&r)==FX_ENCODING_INVALID_ARGUMENT);
    float bad[4]={0,0,0,0},out[4];uint32_t q[4];FX_REQUIRE(!fx_encoding_rotation_encode(32,bad,q));FX_REQUIRE(!fx_encoding_rotation_decode(32,q,out));FX_REQUIRE(out[3]>.999f);
}
int main(void) { FX_REQUIRE(fx_encoding_abi_version()==1);codecs();integers();quantizers();return fx_test_result("C encoding tests"); }
