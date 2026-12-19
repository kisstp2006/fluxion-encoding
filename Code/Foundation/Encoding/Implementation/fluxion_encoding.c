// SPDX-License-Identifier: MIT OR Apache-2.0
/* Also emits every header-inline function as an exported symbol. */
#define FX_ENCODING_EXPORT_INLINE
#include "fluxion_encoding.h"
#include <string.h>
#include <math.h>
#include <limits.h>

uint32_t fx_encoding_abi_version(void) { return FX_ENCODING_ABI_VERSION; }
static int valid(const void *p,size_t n) { return p || !n; }
static int add(size_t a,size_t b,size_t *r) { if(b>SIZE_MAX-a)return FX_ENCODING_OVERFLOW;*r=a+b;return 0; }
static int mul(size_t a,size_t b,size_t *r) { if(a && b>SIZE_MAX/a)return FX_ENCODING_OVERFLOW;*r=a*b;return 0; }
static int whitespace(uint8_t c) { return c==' ' || (c>=9 && c<=13); }
typedef struct sink { uint8_t *out; size_t capacity,length; fx_encoding_write_fn write; void *context; int measure; } sink;
static int emit(sink *s,const uint8_t *p,size_t n) {
    size_t next;int rc=add(s->length,n,&next);if(rc)return rc;
    if(s->write) { if(n && s->write(s->context,p,n))return FX_ENCODING_IO; }
    else if(!s->measure) { if(n>s->capacity-s->length)return FX_ENCODING_NO_SPACE;if(n)memcpy(s->out+s->length,p,n); }
    s->length=next;return 0;
}
static int byte(sink *s,uint8_t c) { return emit(s,&c,1); }
#define TRY(expr) do { int status_=(expr);if(status_)return status_; } while(0)
static const uint8_t crlf[]={13,10};
static const fx_encoding_base64_encode_options b64_default={0,1,0,crlf,2};
static const fx_encoding_base64_decode_options b64_decode_default={0,0,0,1};
static const fx_encoding_hex_encode_options hex_default={0,NULL,0};
static const fx_encoding_hex_decode_options hex_decode_default={0,NULL,0};
static const fx_encoding_dump_options dump_default={16,0,1,1,0};
static const char *digits(uint32_t upper) { return upper?"0123456789ABCDEF":"0123456789abcdef"; }
static int b64_emit(sink *s,uint8_t c,size_t *column,const fx_encoding_base64_encode_options *o) {
    if(o->line_length && *column==o->line_length) { TRY(emit(s,o->line_ending,o->line_ending_length));*column=0; }
    TRY(byte(s,c));++*column;return 0;
}
int fx_encoding_base64_encoded_len(size_t n,const fx_encoding_base64_encode_options *o,size_t *r) {
    if(!r)return FX_ENCODING_INVALID_ARGUMENT;if(!o)o=&b64_default;
    if(!valid(o->line_ending,o->line_ending_length))return FX_ENCODING_INVALID_ARGUMENT;
    size_t total,extra;TRY(mul(n/3,4,&total));
    if(n%3) { TRY(add(total,o->padding?4:n%3+1,&total)); }
    if(o->line_length && total) { TRY(mul((total-1)/o->line_length,o->line_ending_length,&extra));TRY(add(total,extra,&total)); }
    *r=total;return 0;
}
/* Character by character: what a writer or a too-small buffer sees. */
static int b64_encode_slow(sink *s,const uint8_t *p,size_t n,const fx_encoding_base64_encode_options *o,const char *alphabet) {
    size_t col=0,i=0;
    while(i<n) {
        size_t remain=n-i;uint32_t x=(uint32_t)p[i]<<16;
        if(remain>1)x|=(uint32_t)p[i+1]<<8;if(remain>2)x|=p[i+2];
        TRY(b64_emit(s,(uint8_t)alphabet[x>>18],&col,o));TRY(b64_emit(s,(uint8_t)alphabet[(x>>12)&63],&col,o));
        if(remain>1) { TRY(b64_emit(s,(uint8_t)alphabet[(x>>6)&63],&col,o)); } else if(o->padding) { TRY(b64_emit(s,'=',&col,o)); }
        if(remain>2) { TRY(b64_emit(s,(uint8_t)alphabet[x&63],&col,o)); } else if(o->padding) { TRY(b64_emit(s,'=',&col,o)); }
        i+=remain<3?remain:3;
    }
    return 0;
}
static const char b64_standard[]="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
static const char b64_url[]="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
/* Generated lookup tables for the whole-group loops (Tools/generate_tables.py). */
#include "encoding_tables.inc"
/* Whole groups, three bytes to four characters, straight into d: two
 * characters per table entry, twelve bits at a time. */
static size_t b64_groups(uint8_t *d,const uint8_t *p,size_t groups,const char (*pairs)[2]) {
    for(size_t g=0;g<groups;++g,p+=3,d+=4) {
        const uint32_t x=(uint32_t)p[0]<<16|(uint32_t)p[1]<<8|p[2];
        memcpy(d,pairs[x>>12],2);memcpy(d+2,pairs[x&4095],2);
    }
    return groups*4;
}
/* The last one or two bytes, padded as the options say. */
static size_t b64_tail(uint8_t *d,const uint8_t *p,size_t remain,const char *a,uint32_t padding) {
    uint32_t x=(uint32_t)p[0]<<16;if(remain>1)x|=(uint32_t)p[1]<<8;
    size_t k=0;d[k++]=(uint8_t)a[x>>18];d[k++]=(uint8_t)a[(x>>12)&63];
    if(remain>1)d[k++]=(uint8_t)a[(x>>6)&63];else if(padding)d[k++]='=';
    if(padding)d[k++]='=';
    return k;
}
/* A run of characters, with a line ending before any character that would
 * start past the line length - where b64_emit puts it. */
static int b64_lines(sink *s,const uint8_t *chars,size_t k,size_t *column,const fx_encoding_base64_encode_options *o) {
    while(k) {
        if(*column==o->line_length) { TRY(emit(s,o->line_ending,o->line_ending_length));*column=0; }
        size_t run=o->line_length-*column;if(run>k)run=k;
        TRY(emit(s,chars,run));chars+=run;k-=run;*column+=run;
    }
    return 0;
}
static int b64_encode(sink *s,const uint8_t *p,size_t n,const fx_encoding_base64_encode_options *o) {
    if(!o)o=&b64_default;if(!valid(p,n)||!valid(o->line_ending,o->line_ending_length))return FX_ENCODING_INVALID_ARGUMENT;
    const char *alphabet=o->url_safe?b64_url:b64_standard;
    const char (*pairs)[2]=o->url_safe?b64_pairs_url:b64_pairs_standard;
    size_t need;
    /* A writer sees every character on its own, and a buffer that runs out
     * keeps what fitted: both as the slow path has always done it. */
    if(s->write || s->measure || fx_encoding_base64_encoded_len(n,o,&need) || need>s->capacity-s->length) return b64_encode_slow(s,p,n,o,alphabet);
    if(!o->line_length) {
        uint8_t *d=s->out+s->length;size_t k=b64_groups(d,p,n/3,pairs);
        if(n%3)k+=b64_tail(d+k,p+n/3*3,n%3,alphabet,o->padding);
        s->length+=k;return 0;
    }
    uint8_t block[1024];size_t column=0;
    for(size_t i=0;i<n;) {
        size_t take=n-i<768?n-i:768,k=b64_groups(block,p+i,take/3,pairs);
        if(take%3)k+=b64_tail(block+k,p+i+take/3*3,take%3,alphabet,o->padding);
        i+=take;TRY(b64_lines(s,block,k,&column,o));
    }
    return 0;
}
static int b64_value(uint8_t c,uint32_t url) {
    if(c>='A'&&c<='Z')return c-'A';if(c>='a'&&c<='z')return c-'a'+26;if(c>='0'&&c<='9')return c-'0'+52;
    if(c==(url?'-':'+'))return 62;if(c==(url?'_':'/'))return 63;return -1;
}
static int b64_flush(sink *s,const uint8_t g[4],size_t count,uint32_t canonical) {
    if(canonical && ((count==2 && (g[1]&15)) || (count==3 && (g[2]&3))))return FX_ENCODING_NON_CANONICAL;
    uint32_t x=(uint32_t)g[0]<<18|(uint32_t)g[1]<<12|(count>2?(uint32_t)g[2]<<6:0)|(count>3?g[3]:0);
    TRY(byte(s,(uint8_t)(x>>16)));if(count>2) { TRY(byte(s,(uint8_t)(x>>8))); }if(count>3) { TRY(byte(s,(uint8_t)x)); }return 0;
}
static int b64_decode(sink *s,const uint8_t *p,size_t n,const fx_encoding_base64_decode_options *o) {
    if(!o)o=&b64_decode_default;if(!valid(p,n)||o->padding>2)return FX_ENCODING_INVALID_ARGUMENT;
    uint8_t g[4]={0};size_t count=0,pad=0;int closed=0;
    const uint32_t (*table)[256]=o->url_safe?b64_values_url:b64_values_standard;
    for(size_t i=0;i<n;++i) {
        if(!count && !pad && !closed) {
            /* Whole groups of four alphabet characters, as many as there are
             * (and, into a buffer, as fit whole); anything else - whitespace,
             * padding, a bad character, a short buffer - is left to the
             * character-at-a-time loop below, from where it starts. */
            size_t groups=(n-i)/4,done=0;
            if(!s->measure) { size_t fit=(s->capacity-s->length)/3;if(groups>fit)groups=fit; }
            uint8_t *d=s->measure?NULL:s->out+s->length;
            const uint8_t *q=p+i;
            if(d) for(;done<groups;++done,q+=4,d+=3) {
                /* Each value already in its place; bit 31 marks a non-alphabet character. */
                const uint32_t x=table[0][q[0]]|table[1][q[1]]|table[2][q[2]]|table[3][q[3]];
                if(x>>31)break;
                d[0]=(uint8_t)(x>>16);d[1]=(uint8_t)(x>>8);d[2]=(uint8_t)x;
            } else for(;done<groups;++done,q+=4) if((table[0][q[0]]|table[1][q[1]]|table[2][q[2]]|table[3][q[3]])>>31)break;
            s->length+=done*3;i+=done*4;if(i>=n)break;
        }
        uint8_t c=p[i];if(o->ignore_whitespace && whitespace(c))continue;if(closed)return FX_ENCODING_INVALID_PADDING;
        if(c=='=') {
            if(o->padding==FX_ENCODING_PADDING_FORBID || count+pad<2)return FX_ENCODING_INVALID_PADDING;
            if(++pad+count==4) { TRY(b64_flush(s,g,count,o->canonical));count=pad=0;closed=1; }continue;
        }
        if(pad)return FX_ENCODING_INVALID_PADDING;int v=b64_value(c,o->url_safe);if(v<0)return FX_ENCODING_INVALID_CHARACTER;
        g[count++]=(uint8_t)v;if(count==4) { TRY(b64_flush(s,g,4,o->canonical));count=0; }
    }
    if(pad)return FX_ENCODING_INVALID_PADDING;
    if(!count)return 0;if(count==1)return FX_ENCODING_TRUNCATED;if(o->padding==FX_ENCODING_PADDING_REQUIRE)return FX_ENCODING_INVALID_PADDING;
    return b64_flush(s,g,count,o->canonical);
}
#define HEX_ROW(x) x,x,x,x,x,x,x,x,x,x,x,x,x,x,x,x
static const int8_t hex_values[256]={
    HEX_ROW(-1),HEX_ROW(-1),HEX_ROW(-1),
    0,1,2,3,4,5,6,7,8,9,-1,-1,-1,-1,-1,-1,
    -1,10,11,12,13,14,15,-1,-1,-1,-1,-1,-1,-1,-1,-1,HEX_ROW(-1),
    -1,10,11,12,13,14,15,-1,-1,-1,-1,-1,-1,-1,-1,-1,HEX_ROW(-1),
    HEX_ROW(-1),HEX_ROW(-1),HEX_ROW(-1),HEX_ROW(-1),HEX_ROW(-1),HEX_ROW(-1),HEX_ROW(-1),HEX_ROW(-1) };
int fx_encoding_hex_digit_value(uint8_t c) { if(c>='0'&&c<='9')return c-'0';if(c>='a'&&c<='f')return c-'a'+10;if(c>='A'&&c<='F')return c-'A'+10;return -1; }
uint8_t fx_encoding_hex_digit_char(uint32_t v,uint32_t upper) { return v<16?(uint8_t)digits(upper)[v]:0; }
int fx_encoding_hex_encoded_len(size_t n,const fx_encoding_hex_encode_options *o,size_t *r) {
    if(!r)return FX_ENCODING_INVALID_ARGUMENT;if(!o)o=&hex_default;if(!valid(o->separator,o->separator_length))return FX_ENCODING_INVALID_ARGUMENT;
    size_t a,b;TRY(mul(n,2,&a));TRY(mul(n?n-1:0,o->separator_length,&b));return add(a,b,r);
}
static int hex_encode(sink *s,const uint8_t *p,size_t n,const fx_encoding_hex_encode_options *o) {
    if(!o)o=&hex_default;if(!valid(p,n)||!valid(o->separator,o->separator_length))return FX_ENCODING_INVALID_ARGUMENT;
    const char *d=digits(o->upper);size_t need;
    if(!s->write && !s->measure && !fx_encoding_hex_encoded_len(n,o,&need) && need<=s->capacity-s->length) {
        /* All of it fits: no check per character. */
        uint8_t *q=s->out+s->length;
        const char (*pairs)[2]=o->upper?hex_pairs_upper:hex_pairs_lower;
        if(!o->separator_length) for(size_t i=0;i<n;++i,q+=2)memcpy(q,pairs[p[i]],2);
        else for(size_t i=0;i<n;++i) {
            if(i) { memcpy(q,o->separator,o->separator_length);q+=o->separator_length; }
            memcpy(q,pairs[p[i]],2);q+=2;
        }
        s->length+=need;return 0;
    }
    for(size_t i=0;i<n;++i) { if(i) { TRY(emit(s,o->separator,o->separator_length)); }TRY(byte(s,(uint8_t)d[p[i]>>4]));TRY(byte(s,(uint8_t)d[p[i]&15])); }return 0;
}
static int contains(const uint8_t *p,size_t n,uint8_t c) { for(size_t i=0;i<n;++i)if(p[i]==c)return 1;return 0; }
static int hex_decode(sink *s,const uint8_t *p,size_t n,const fx_encoding_hex_decode_options *o) {
    if(!o)o=&hex_decode_default;if(!valid(p,n)||!valid(o->separators,o->separators_length))return FX_ENCODING_INVALID_ARGUMENT;
    int high=-1;
    /* A separator that is also a digit is skipped, not read: no fast path then. */
    int fast=1;for(size_t i=0;i<o->separators_length;++i)if(hex_values[o->separators[i]]>=0)fast=0;
    for(size_t i=0;i<n;++i) {
        if(fast && high<0) {
            /* Pairs of digits, as many as there are (and, into a buffer, as
             * fit); anything else is left to the loop below. */
            size_t pairs=(n-i)/2,done=0;
            if(!s->measure) { size_t fit=s->capacity-s->length;if(pairs>fit)pairs=fit; }
            uint8_t *d=s->measure?NULL:s->out+s->length;
            const uint8_t *q=p+i;
            if(d) for(;done<pairs;++done,q+=2) {
                const int32_t h=hex_values[q[0]],l=hex_values[q[1]];
                if((h|l)<0)break;
                d[done]=(uint8_t)(h<<4|l);
            } else for(;done<pairs;++done,q+=2) if((hex_values[q[0]]|hex_values[q[1]])<0)break;
            s->length+=done;i+=done*2;if(i>=n)break;
        }
        uint8_t c=p[i];if((o->ignore_whitespace && whitespace(c)) || (o->separators_length && contains(o->separators,o->separators_length,c)))continue;
        int v=fx_encoding_hex_digit_value(c);if(v<0)return FX_ENCODING_INVALID_CHARACTER;
        if(high<0)high=v;else { TRY(byte(s,(uint8_t)((high<<4)|v)));high=-1; }
    }
    return high<0?0:FX_ENCODING_ODD_LENGTH;
}
#define CODEC(name,type,impl) \
int fx_encoding_##name(uint8_t *out,size_t cap,const uint8_t *p,size_t n,const type *o,size_t *written) { \
    if(!written || !valid(out,cap))return FX_ENCODING_INVALID_ARGUMENT;sink s={out,cap,0,NULL,NULL,0};int rc=impl(&s,p,n,o);*written=s.length;return rc; }
CODEC(base64_encode,fx_encoding_base64_encode_options,b64_encode)
CODEC(base64_decode,fx_encoding_base64_decode_options,b64_decode)
CODEC(hex_encode,fx_encoding_hex_encode_options,hex_encode)
CODEC(hex_decode,fx_encoding_hex_decode_options,hex_decode)
#define LENGTH(name,type,impl) \
int fx_encoding_##name(const uint8_t *p,size_t n,const type *o,size_t *r) { \
    if(!r)return FX_ENCODING_INVALID_ARGUMENT;sink s={NULL,0,0,NULL,NULL,1};int rc=impl(&s,p,n,o);*r=s.length;return rc; }
LENGTH(base64_decoded_len,fx_encoding_base64_decode_options,b64_decode)
LENGTH(hex_decoded_len,fx_encoding_hex_decode_options,hex_decode)
#define STREAM(name,type,impl) \
int fx_encoding_##name(fx_encoding_write_fn write,void *ctx,const uint8_t *p,size_t n,const type *o) { \
    if(!write)return FX_ENCODING_INVALID_ARGUMENT;sink s={NULL,0,0,write,ctx,0};return impl(&s,p,n,o); }
STREAM(base64_encode_writer,fx_encoding_base64_encode_options,b64_encode)
STREAM(hex_encode_writer,fx_encoding_hex_encode_options,hex_encode)
static int hex_dump(sink *s,const uint8_t *p,size_t n,const fx_encoding_dump_options *o) {
    if(!o)o=&dump_default;if(!valid(p,n)||!o->columns)return FX_ENCODING_INVALID_ARGUMENT;
    if(o->show_offset && n && (n-1)/o->columns*o->columns>SIZE_MAX-o->base_offset)return FX_ENCODING_OVERFLOW;
    const char *d=digits(o->upper);
    for(size_t start=0;start<n;) {
        size_t len=n-start<o->columns?n-start:o->columns;
        if(o->show_offset) {
            size_t value=o->base_offset+start;uint8_t tmp[2*sizeof(size_t)];size_t count=0;
            do { tmp[count++]=(uint8_t)digits(0)[value&15];value>>=4; }while(value);
            while(count<8)tmp[count++]='0';while(count) { TRY(byte(s,tmp[--count])); }TRY(emit(s,(const uint8_t *)"  ",2));
        }
        for(size_t i=0;i<o->columns;++i) {
            if(i) { TRY(byte(s,' ')); }if(i && i%8==0) { TRY(byte(s,' ')); }
            if(i<len) { TRY(byte(s,(uint8_t)d[p[start+i]>>4]));TRY(byte(s,(uint8_t)d[p[start+i]&15])); }else { TRY(emit(s,(const uint8_t *)"  ",2)); }
        }
        if(o->show_ascii) { TRY(emit(s,(const uint8_t *)"  |",3));for(size_t i=0;i<len;++i) { uint8_t c=p[start+i];TRY(byte(s,c>=32 && c<=126?c:'.')); }TRY(byte(s,'|')); }
        TRY(byte(s,'\n'));start+=len;
    }return 0;
}
CODEC(hex_dump,fx_encoding_dump_options,hex_dump)
STREAM(hex_dump_writer,fx_encoding_dump_options,hex_dump)
int fx_encoding_hex_dump_len(size_t n,const fx_encoding_dump_options *o,size_t *r) {
    if(!r)return FX_ENCODING_INVALID_ARGUMENT;if(!o)o=&dump_default;if(!o->columns)return FX_ENCODING_INVALID_ARGUMENT;
    if(!n) { *r=0;return 0; }if(o->show_offset && (n-1)/o->columns*o->columns>SIZE_MAX-o->base_offset)return FX_ENCODING_OVERFLOW;
    size_t line,lines=(n-1)/o->columns+1,total;
    TRY(mul(o->columns,3,&line));TRY(add(line,(o->columns-1)/8,&line)); /* spaces plus newline */
    TRY(mul(line,lines,&total));
    if(o->show_ascii) { size_t extra;TRY(mul(lines,4,&extra));TRY(add(total,extra,&total));TRY(add(total,n,&total)); }
    if(o->show_offset) {
        /* Offset width is at least eight hex digits and may grow on large buffers. */
        for(size_t start=0;start<n;) {
            size_t value=o->base_offset+start,width=1;while(value>>=4)++width;if(width<8)width=8;
            TRY(add(total,width+2,&total));size_t take=n-start<o->columns?n-start:o->columns;start+=take;
        }
    }
    *r=total;return 0;
}
static uint32_t bit_at(const uint8_t *p,uint64_t bit) { return (p[bit/8]>>(bit%8))&1; }
static uint32_t folded_bit(const uint8_t *p,uint32_t bits,uint32_t sign,uint32_t bit) {
    if(!sign)return bit_at(p,bit);uint32_t negative=bit_at(p,bits-1);return (bit?bit_at(p,bit-1):0)^negative;
}
int fx_encoding_varint_encoded_len(const uint8_t *raw,uint32_t bits,uint32_t sign,size_t *r) {
    if(!bits||!raw||!r)return FX_ENCODING_INVALID_ARGUMENT;
    uint32_t highest=bits;while(highest>1 && !folded_bit(raw,bits,sign,highest-1))--highest;*r=((size_t)highest+6)/7;return 0;
}
int fx_encoding_varint_encode(uint8_t *out,size_t cap,const uint8_t *raw,uint32_t bits,uint32_t sign,size_t *written) {
    if(!written||!valid(out,cap))return FX_ENCODING_INVALID_ARGUMENT;size_t n;TRY(fx_encoding_varint_encoded_len(raw,bits,sign,&n));*written=0;
    for(size_t i=0;i<n;++i) {
        if(i==cap)return FX_ENCODING_NO_SPACE;uint8_t c=0;
        for(uint32_t j=0;j<7;++j) { uint64_t b=(uint64_t)i*7+j;if(b<bits)c|=(uint8_t)(folded_bit(raw,bits,sign,(uint32_t)b)<<j); }
        out[i]=c|(i+1<n?128:0);*written=i+1;
    }return 0;
}
int fx_encoding_varint_decode(uint8_t *raw,uint32_t bits,uint32_t sign,const uint8_t *p,size_t n,size_t *consumed) {
    if(!raw||!bits||!consumed||!valid(p,n))return FX_ENCODING_INVALID_ARGUMENT;
    *consumed=0;size_t width=((size_t)bits+7)/8;memset(raw,0,width);uint64_t shift=0;
    for(size_t i=0;i<n;++i) {
        uint8_t c=p[i]&127;
        for(uint32_t j=0;j<7;++j)if((c>>j)&1) { if(shift+j>=bits)return FX_ENCODING_OVERFLOW;raw[(shift+j)/8]|=(uint8_t)(1u<<((shift+j)%8)); }
        if(shift<bits)shift+=7;
        if(!(p[i]&128)) {
            if(sign) { uint32_t negative=raw[0]&1;for(size_t k=0;k<width;++k) { uint8_t next=k+1<width?raw[k+1]:0;raw[k]=(uint8_t)(((raw[k]>>1)|(next<<7))^(negative?255:0)); }if(bits%8)raw[width-1]&=(uint8_t)((1u<<(bits%8))-1); }
            *consumed=i+1;return 0;
        }
    }return FX_ENCODING_UNEXPECTED_END;
}
int fx_encoding_varint_len(const uint8_t *p,size_t n,size_t *r) { if(!r||!valid(p,n))return FX_ENCODING_INVALID_ARGUMENT;for(size_t i=0;i<n;++i)if(!(p[i]&128)) { *r=i+1;return 0; }return FX_ENCODING_UNEXPECTED_END; }
int fx_encoding_integer_fold(uint8_t *out,const uint8_t *raw,uint32_t bits,uint32_t inverse) {
    if(!out||!raw||!bits)return FX_ENCODING_INVALID_ARGUMENT;size_t width=((size_t)bits+7)/8;
    if(inverse) {
        uint32_t negative=raw[0]&1;
        for(size_t i=0;i<width;++i) { uint8_t next=i+1<width?raw[i+1]:0;out[i]=(uint8_t)(((raw[i]>>1)|(next<<7))^(negative?255:0)); }
    } else {
        uint32_t negative=bit_at(raw,bits-1);
        for(size_t i=width;i>0;--i) { size_t k=i-1;out[k]=(uint8_t)(((raw[k]<<1)|(k?raw[k-1]>>7:0))^(negative?255:0)); }
    }
    if(bits%8)out[width-1]&=(uint8_t)((1u<<(bits%8))-1);return 0;
}
int fx_encoding_bits_zeroes(uint8_t *p,size_t n,size_t *cursor,size_t count) {
    if(!cursor||!valid(p,n))return FX_ENCODING_INVALID_ARGUMENT;if(!fx_encoding_bit_room(n,*cursor,count))return FX_ENCODING_NO_SPACE;
    while(count) { uint32_t take=count>64?64:(uint32_t)count;TRY(fx_encoding_bits_write(p,n,cursor,0,take));count-=take; }return 0;
}
static int range_valid(float a,float b,uint32_t bits) { return bits>=1&&bits<=32&&isfinite(a)&&isfinite(b)&&b>a&&isfinite(b-a); }
static uint32_t top(uint32_t bits) { return bits==32?UINT32_MAX:(1u<<bits)-1; }
int fx_encoding_range_step(float a,float b,uint32_t bits,float *r) { if(!r||!range_valid(a,b,bits))return FX_ENCODING_INVALID_ARGUMENT;*r=(b-a)/(float)top(bits);return 0; }
int fx_encoding_range_encode(float a,float b,uint32_t bits,float v,uint32_t *r) {
    if(!r||!range_valid(a,b,bits)||isnan(v))return FX_ENCODING_INVALID_ARGUMENT;
    if(v<=a) { *r=0;return 0; }if(v>=b) { *r=top(bits);return 0; }
    float t=(v-a)/(b-a);float q=roundf(t*(float)top(bits));*r=(double)q>=(double)top(bits)?top(bits):(uint32_t)q;return 0;
}
int fx_encoding_range_decode(float a,float b,uint32_t bits,uint32_t v,float *r) { if(!r||!range_valid(a,b,bits))return FX_ENCODING_INVALID_ARGUMENT;*r=a+(float)(v>top(bits)?top(bits):v)/(float)top(bits)*(b-a);return 0; }
static const float tau=0x1.921fb6p+2f;
int fx_encoding_angle_encode(uint32_t bits,float radians,uint32_t *r) {
    if(!r||bits<1||bits>32||!isfinite(radians))return FX_ENCODING_INVALID_ARGUMENT;
    float levels=(float)(UINT64_C(1)<<bits);float wrapped=fmodf(radians,tau);if(wrapped<0)wrapped+=tau;
    float q=roundf(wrapped/tau*levels);*r=q>=levels?0:(uint32_t)q;return 0;
}
int fx_encoding_angle_decode(uint32_t bits,uint32_t v,float *r) { if(!r||bits<1||bits>32)return FX_ENCODING_INVALID_ARGUMENT;*r=(float)(v&top(bits))/(float)(UINT64_C(1)<<bits)*tau;return 0; }
static float sign_of(float x) { return x>=0?1.0f:-1.0f; }
static void normalize(const float *v,float *r,size_t n,size_t fallback) {
    float sum=v[0]*v[0];for(size_t i=1;i<n;++i)sum+=v[i]*v[i];float len=sqrtf(sum);
    if(len==0 || !isfinite(len)) { for(size_t i=0;i<n;++i)r[i]=i==fallback?1.0f:0.0f; }
    else for(size_t i=0;i<n;++i)r[i]=v[i]/len;
}
int fx_encoding_normal_encode(uint32_t bits,const float v[3],uint32_t r[2]) {
    if(!v||!r||bits<2||bits>32)return FX_ENCODING_INVALID_ARGUMENT;float n[3];normalize(v,n,3,0);
    float l1=fabsf(n[0])+fabsf(n[1])+fabsf(n[2]),px=n[0]/l1,py=n[1]/l1;
    if(n[2]<=0) { float x=(1-fabsf(py))*sign_of(px),y=(1-fabsf(px))*sign_of(py);px=x;py=y; }
    TRY(fx_encoding_range_encode(-1,1,bits,px,&r[0]));return fx_encoding_range_encode(-1,1,bits,py,&r[1]);
}
int fx_encoding_normal_decode(uint32_t bits,const uint32_t v[2],float r[3]) {
    if(!v||!r||bits<2||bits>32)return FX_ENCODING_INVALID_ARGUMENT;float p[3];TRY(fx_encoding_range_decode(-1,1,bits,v[0],&p[0]));TRY(fx_encoding_range_decode(-1,1,bits,v[1],&p[1]));p[2]=1-fabsf(p[0])-fabsf(p[1]);
    if(p[2]<0) { float x=(1-fabsf(p[1]))*sign_of(p[0]),y=(1-fabsf(p[0]))*sign_of(p[1]);p[0]=x;p[1]=y; }normalize(p,r,3,0);return 0;
}
static const float rotation_bound=0x1.6a09e6p-1f;
int fx_encoding_rotation_encode(uint32_t bits,const float v[4],uint32_t r[4]) {
    if(!v||!r||bits<2||bits>32)return FX_ENCODING_INVALID_ARGUMENT;float q[4];normalize(v,q,4,3);size_t largest=0;
    for(size_t i=0;i<4;++i)if(fabsf(q[i])>fabsf(q[largest]))largest=i;
    if(q[largest]<0)for(size_t i=0;i<4;++i)q[i]=-q[i];r[0]=(uint32_t)largest;size_t slot=1;
    for(size_t i=0;i<4;++i)if(i!=largest) { TRY(fx_encoding_range_encode(-rotation_bound,rotation_bound,bits,q[i],&r[slot]));++slot; }return 0;
}
int fx_encoding_rotation_decode(uint32_t bits,const uint32_t v[4],float r[4]) {
    if(!v||!r||bits<2||bits>32||v[0]>3)return FX_ENCODING_INVALID_ARGUMENT;float q[4],sum=0;size_t slot=1;
    for(size_t i=0;i<4;++i)if(i!=v[0]) { TRY(fx_encoding_range_decode(-rotation_bound,rotation_bound,bits,v[slot++],&q[i]));sum+=q[i]*q[i]; }
    q[v[0]]=sqrtf(fmaxf(0,1-sum));normalize(q,r,4,3);return 0;
}
