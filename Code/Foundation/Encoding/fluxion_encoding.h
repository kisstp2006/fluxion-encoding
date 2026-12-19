// SPDX-License-Identifier: MIT OR Apache-2.0
#ifndef FLUXION_ENCODING_H
#define FLUXION_ENCODING_H
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include "fluxion_basics.h"

#if !defined(FX_ENCODING_SHARED)
# define FX_ENCODING_API
#elif defined(FX_ENCODING_BUILD)
# define FX_ENCODING_API FX_EXPORT
#else
# define FX_ENCODING_API FX_IMPORT
#endif
#ifdef __cplusplus
extern "C" {
#endif
#define FX_ENCODING_ABI_VERSION 1u
typedef enum fx_encoding_status {
    FX_ENCODING_OK=0, FX_ENCODING_NO_SPACE=1, FX_ENCODING_INVALID_CHARACTER=2, FX_ENCODING_INVALID_PADDING=3,
    FX_ENCODING_TRUNCATED=4, FX_ENCODING_NON_CANONICAL=5, FX_ENCODING_ODD_LENGTH=6,
    FX_ENCODING_UNEXPECTED_END=7, FX_ENCODING_OVERFLOW=8, FX_ENCODING_INVALID_ARGUMENT=9, FX_ENCODING_IO=10
} fx_encoding_status;
typedef enum fx_encoding_order { FX_ENCODING_LITTLE=0, FX_ENCODING_BIG=1 } fx_encoding_order;
typedef enum fx_encoding_padding { FX_ENCODING_PADDING_OPTIONAL=0, FX_ENCODING_PADDING_REQUIRE=1, FX_ENCODING_PADDING_FORBID=2 } fx_encoding_padding;
/* Callback must consume the entire chunk or return nonzero. No ownership transfer. */
typedef int (*fx_encoding_write_fn)(void *context, const uint8_t *bytes, size_t length);
typedef struct fx_encoding_base64_encode_options {
    uint32_t url_safe, padding;
    size_t line_length;
    const uint8_t *line_ending;
    size_t line_ending_length;
} fx_encoding_base64_encode_options;
typedef struct fx_encoding_base64_decode_options { uint32_t url_safe, padding, ignore_whitespace, canonical; } fx_encoding_base64_decode_options;
typedef struct fx_encoding_hex_encode_options { uint32_t upper; const uint8_t *separator; size_t separator_length; } fx_encoding_hex_encode_options;
typedef struct fx_encoding_hex_decode_options { uint32_t ignore_whitespace; const uint8_t *separators; size_t separators_length; } fx_encoding_hex_decode_options;
typedef struct fx_encoding_dump_options { size_t columns, base_offset; uint32_t show_offset, show_ascii, upper; } fx_encoding_dump_options;
FX_ENCODING_API uint32_t fx_encoding_abi_version(void);
/* Null options select the original Zig defaults. No routine appends a NUL byte. */
FX_ENCODING_API int fx_encoding_base64_encoded_len(size_t length, const fx_encoding_base64_encode_options *options, size_t *result);
FX_ENCODING_API int fx_encoding_base64_decoded_len(const uint8_t *text, size_t length, const fx_encoding_base64_decode_options *options, size_t *result);
FX_ENCODING_API int fx_encoding_base64_encode(uint8_t *out, size_t capacity, const uint8_t *bytes, size_t length, const fx_encoding_base64_encode_options *options, size_t *written);
FX_ENCODING_API int fx_encoding_base64_decode(uint8_t *out, size_t capacity, const uint8_t *text, size_t length, const fx_encoding_base64_decode_options *options, size_t *written);
FX_ENCODING_API int fx_encoding_base64_encode_writer(fx_encoding_write_fn write, void *context, const uint8_t *bytes, size_t length, const fx_encoding_base64_encode_options *options);
FX_ENCODING_API int fx_encoding_hex_encoded_len(size_t length, const fx_encoding_hex_encode_options *options, size_t *result);
FX_ENCODING_API int fx_encoding_hex_decoded_len(const uint8_t *text, size_t length, const fx_encoding_hex_decode_options *options, size_t *result);
FX_ENCODING_API int fx_encoding_hex_encode(uint8_t *out, size_t capacity, const uint8_t *bytes, size_t length, const fx_encoding_hex_encode_options *options, size_t *written);
FX_ENCODING_API int fx_encoding_hex_decode(uint8_t *out, size_t capacity, const uint8_t *text, size_t length, const fx_encoding_hex_decode_options *options, size_t *written);
FX_ENCODING_API int fx_encoding_hex_encode_writer(fx_encoding_write_fn write, void *context, const uint8_t *bytes, size_t length, const fx_encoding_hex_encode_options *options);
FX_ENCODING_API int fx_encoding_hex_digit_value(uint8_t character);
FX_ENCODING_API uint8_t fx_encoding_hex_digit_char(uint32_t value, uint32_t upper);
FX_ENCODING_API int fx_encoding_hex_dump(uint8_t *out, size_t capacity, const uint8_t *bytes, size_t length, const fx_encoding_dump_options *options, size_t *written);
FX_ENCODING_API int fx_encoding_hex_dump_len(size_t length, const fx_encoding_dump_options *options, size_t *result);
FX_ENCODING_API int fx_encoding_hex_dump_writer(fx_encoding_write_fn write, void *context, const uint8_t *bytes, size_t length, const fx_encoding_dump_options *options);
/* Arbitrary-width wire values. The raw value is a packed little-endian byte array. */
FX_ENCODING_API int fx_encoding_varint_encode(uint8_t *out, size_t capacity, const uint8_t *raw, uint32_t bits, uint32_t is_signed, size_t *written);
FX_ENCODING_API int fx_encoding_varint_decode(uint8_t *raw, uint32_t bits, uint32_t is_signed, const uint8_t *bytes, size_t length, size_t *consumed);
FX_ENCODING_API int fx_encoding_varint_encoded_len(const uint8_t *raw, uint32_t bits, uint32_t is_signed, size_t *result);
FX_ENCODING_API int fx_encoding_varint_len(const uint8_t *bytes, size_t length, size_t *result);
FX_ENCODING_API int fx_encoding_integer_fold(uint8_t *out, const uint8_t *raw, uint32_t bits, uint32_t inverse);
/* MSB-first fields; cursor advances only on success. Initial bytes need not be zero. */
FX_ENCODING_API int fx_encoding_bits_zeroes(uint8_t *out, size_t capacity, size_t *cursor, size_t count);
/* The small word-sized routines are defined in this header so that a caller
 * can inline them; Implementation/fluxion_encoding.c compiles every one of them once
 * more as an exported symbol, for callers that cannot inline a header (a DLL
 * loaded by .NET, the web build). */
#define FX_ENCODING_INLINE static FX_ALWAYS_INLINE
#if defined(FX_ENCODING_EXPORT_INLINE)
# define FX_ENCODING_DEF FX_ENCODING_API
#else
# define FX_ENCODING_DEF FX_ENCODING_INLINE
#endif
FX_ENCODING_INLINE int fx_encoding_valid(const void *p, size_t n) { return p || !n; }
FX_ENCODING_INLINE uint64_t fx_encoding_mask64(uint32_t bits) { return bits == 64 ? UINT64_MAX : ((UINT64_C(1) << bits) - 1); }
FX_ENCODING_INLINE int fx_encoding_bit_room(size_t n, size_t cursor, size_t count) { return n <= SIZE_MAX / 8 && cursor <= n * 8 && count <= n * 8 - cursor; }

FX_ENCODING_DEF int fx_encoding_endian_swap(uint8_t *bytes, size_t width) {
    if (!fx_encoding_valid(bytes, width)) return FX_ENCODING_INVALID_ARGUMENT;
    for (size_t i = 0; i < width / 2; ++i) { uint8_t c = bytes[i]; bytes[i] = bytes[width - 1 - i]; bytes[width - 1 - i] = c; }
    return FX_ENCODING_OK;
}
FX_ENCODING_DEF int fx_encoding_endian_read(uint8_t *raw, size_t width, const uint8_t *bytes, size_t length, size_t offset, uint32_t order) {
    if (!fx_encoding_valid(raw, width) || !fx_encoding_valid(bytes, length) || order > 1) return FX_ENCODING_INVALID_ARGUMENT;
    if (offset > length || width > length - offset) return FX_ENCODING_UNEXPECTED_END;
    if (width) memmove(raw, bytes + offset, width);
    if (order == FX_ENCODING_BIG) for (size_t i = 0; i < width / 2; ++i) { uint8_t c = raw[i]; raw[i] = raw[width - 1 - i]; raw[width - 1 - i] = c; }
    return FX_ENCODING_OK;
}
FX_ENCODING_DEF int fx_encoding_endian_write(uint8_t *out, size_t capacity, size_t offset, const uint8_t *raw, size_t width, uint32_t order) {
    if (!fx_encoding_valid(out, capacity) || !fx_encoding_valid(raw, width) || order > 1) return FX_ENCODING_INVALID_ARGUMENT;
    if (offset > capacity || width > capacity - offset) return FX_ENCODING_NO_SPACE;
    if (width) memmove(out + offset, raw, width);
    if (order == FX_ENCODING_BIG && width) {
        uint8_t *p = out + offset;
        for (size_t i = 0; i < width / 2; ++i) { uint8_t c = p[i]; p[i] = p[width - 1 - i]; p[width - 1 - i] = c; }
    }
    return FX_ENCODING_OK;
}
/* Zigzag of the low bits of a value of 1..64 bits; zero for any other width. */
FX_ENCODING_DEF uint64_t fx_encoding_zigzag(uint64_t raw, uint32_t bits) {
    if (!bits || bits > 64) return 0;
    return ((raw << 1) ^ (UINT64_C(0) - ((raw >> (bits - 1)) & 1))) & fx_encoding_mask64(bits);
}
FX_ENCODING_DEF uint64_t fx_encoding_unzigzag(uint64_t value, uint32_t bits) {
    if (!bits || bits > 64) return 0;
    return ((value >> 1) ^ (UINT64_C(0) - (value & 1))) & fx_encoding_mask64(bits);
}
/* Varints of values that fit 64 bits, unsigned (zigzag a signed one first):
 * the same bytes, lengths and errors as fx_encoding_varint_encode/_decode give for a
 * type of 1..64 bits. Decoding rejects set bits at or above `bits`. */
FX_ENCODING_DEF size_t fx_encoding_varint_encoded_len_u64(uint64_t value) {
    size_t n = 1;
    for (; value >= 128; value >>= 7) ++n;
    return n;
}
FX_ENCODING_DEF int fx_encoding_varint_encode_u64(uint8_t *out, size_t capacity, uint64_t value, size_t *written) {
    if (!written || !fx_encoding_valid(out, capacity)) return FX_ENCODING_INVALID_ARGUMENT;
    for (size_t n = 0;; value >>= 7) {
        if (n == capacity) { *written = n; return FX_ENCODING_NO_SPACE; }
        if (value < 128) { out[n++] = (uint8_t)value; *written = n; return FX_ENCODING_OK; }
        out[n++] = (uint8_t)(value | 128);
    }
}
FX_ENCODING_DEF int fx_encoding_varint_decode_u64(uint64_t *value, uint32_t bits, const uint8_t *bytes, size_t length, size_t *consumed) {
    if (!value || !consumed || !bits || bits > 64 || !fx_encoding_valid(bytes, length)) return FX_ENCODING_INVALID_ARGUMENT;
    uint64_t v = 0;
    uint32_t shift = 0;
    *consumed = 0;
    for (size_t i = 0; i < length; ++i) {
        const uint32_t septet = bytes[i] & 127u;
        if (septet) {
            if (shift >= bits || (bits - shift < 7 && (septet >> (bits - shift)))) return FX_ENCODING_OVERFLOW;
            v |= (uint64_t)septet << shift;
        }
        if (shift < bits) shift += 7;
        if (!(bytes[i] & 128u)) { *value = v; *consumed = i + 1; return FX_ENCODING_OK; }
    }
    return FX_ENCODING_UNEXPECTED_END;
}
FX_ENCODING_DEF int fx_encoding_bits_write(uint8_t *out, size_t capacity, size_t *cursor, uint64_t value, uint32_t count) {
    if (!cursor || !fx_encoding_valid(out, capacity) || count < 1 || count > 64) return FX_ENCODING_INVALID_ARGUMENT;
    if (!fx_encoding_bit_room(capacity, *cursor, count)) return FX_ENCODING_NO_SPACE;
    size_t at = *cursor;
    for (uint32_t left = count; left;) {
        const uint32_t used = (uint32_t)(at % 8), take = 8 - used < left ? 8 - used : left;
        const uint32_t chunk = (uint32_t)(value >> (left - take)) & ((1u << take) - 1u);
        /* A byte the cursor enters at its first bit starts from zero. */
        out[at / 8] = (uint8_t)((used ? out[at / 8] : 0u) | (chunk << (8 - used - take)));
        left -= take; at += take;
    }
    *cursor = at;
    return FX_ENCODING_OK;
}
FX_ENCODING_DEF int fx_encoding_bits_read(const uint8_t *bytes, size_t length, size_t *cursor, uint32_t count, uint64_t *value) {
    if (!cursor || !value || !fx_encoding_valid(bytes, length) || count < 1 || count > 64) return FX_ENCODING_INVALID_ARGUMENT;
    if (!fx_encoding_bit_room(length, *cursor, count)) return FX_ENCODING_UNEXPECTED_END;
    uint64_t raw = 0;
    size_t at = *cursor;
    for (uint32_t left = count; left;) {
        const uint32_t used = (uint32_t)(at % 8), take = 8 - used < left ? 8 - used : left;
        raw = (raw << take) | (((uint32_t)bytes[at / 8] >> (8 - used - take)) & ((1u << take) - 1u));
        left -= take; at += take;
    }
    *cursor = at;
    *value = raw;
    return FX_ENCODING_OK;
}
FX_ENCODING_DEF uint32_t fx_encoding_bits_needed(uint64_t maximum) {
    uint32_t n = 1;
    while (maximum >>= 1) ++n;
    return n;
}
/* Quantizers use IEEE f32 arithmetic; bits=1..32 (normal/rotation=2..32). */
FX_ENCODING_API int fx_encoding_range_encode(float minimum, float maximum, uint32_t bits, float value, uint32_t *result);
FX_ENCODING_API int fx_encoding_range_decode(float minimum, float maximum, uint32_t bits, uint32_t value, float *result);
FX_ENCODING_API int fx_encoding_range_step(float minimum, float maximum, uint32_t bits, float *result);
FX_ENCODING_API int fx_encoding_angle_encode(uint32_t bits, float radians, uint32_t *result);
FX_ENCODING_API int fx_encoding_angle_decode(uint32_t bits, uint32_t value, float *result);
FX_ENCODING_API int fx_encoding_normal_encode(uint32_t bits, const float vector[3], uint32_t result[2]);
FX_ENCODING_API int fx_encoding_normal_decode(uint32_t bits, const uint32_t value[2], float result[3]);
/* Rotation code is {largest,x,y,z}, with the remaining components in original order. */
FX_ENCODING_API int fx_encoding_rotation_encode(uint32_t bits, const float quaternion[4], uint32_t result[4]);
FX_ENCODING_API int fx_encoding_rotation_decode(uint32_t bits, const uint32_t value[4], float result[4]);
#ifdef __cplusplus
}
#endif
#endif
