// SPDX-License-Identifier: CC0-1.0
#ifndef FLUXION_ENCODING_H
#define FLUXION_ENCODING_H
#include <stddef.h>
#include <stdint.h>
#if defined(_WIN32) && defined(FX_ENCODING_SHARED)
# ifdef FX_ENCODING_BUILD
#  define FXE_API __declspec(dllexport)
# else
#  define FXE_API __declspec(dllimport)
# endif
#else
# define FXE_API
#endif
#ifdef __cplusplus
extern "C" {
#endif
#define FX_ENCODING_ABI_VERSION 1u
typedef enum fxe_status {
    FXE_OK=0, FXE_NO_SPACE=1, FXE_INVALID_CHARACTER=2, FXE_INVALID_PADDING=3,
    FXE_TRUNCATED=4, FXE_NON_CANONICAL=5, FXE_ODD_LENGTH=6,
    FXE_UNEXPECTED_END=7, FXE_OVERFLOW=8, FXE_INVALID_ARGUMENT=9, FXE_IO=10
} fxe_status;
typedef enum fxe_order { FXE_LITTLE=0, FXE_BIG=1 } fxe_order;
typedef enum fxe_padding { FXE_PADDING_OPTIONAL=0, FXE_PADDING_REQUIRE=1, FXE_PADDING_FORBID=2 } fxe_padding;
/* Callback must consume the entire chunk or return nonzero. No ownership transfer. */
typedef int (*fxe_write_fn)(void *context, const uint8_t *bytes, size_t length);
typedef struct fxe_base64_encode_options {
    uint32_t url_safe, padding;
    size_t line_length;
    const uint8_t *line_ending;
    size_t line_ending_length;
} fxe_base64_encode_options;
typedef struct fxe_base64_decode_options { uint32_t url_safe, padding, ignore_whitespace, canonical; } fxe_base64_decode_options;
typedef struct fxe_hex_encode_options { uint32_t upper; const uint8_t *separator; size_t separator_length; } fxe_hex_encode_options;
typedef struct fxe_hex_decode_options { uint32_t ignore_whitespace; const uint8_t *separators; size_t separators_length; } fxe_hex_decode_options;
typedef struct fxe_dump_options { size_t columns, base_offset; uint32_t show_offset, show_ascii, upper; } fxe_dump_options;
FXE_API uint32_t fxe_abi_version(void);
/* Null options select the original Zig defaults. No routine appends a NUL byte. */
FXE_API int fxe_base64_encoded_len(size_t length, const fxe_base64_encode_options *options, size_t *result);
FXE_API int fxe_base64_decoded_len(const uint8_t *text, size_t length, const fxe_base64_decode_options *options, size_t *result);
FXE_API int fxe_base64_encode(uint8_t *out, size_t capacity, const uint8_t *bytes, size_t length, const fxe_base64_encode_options *options, size_t *written);
FXE_API int fxe_base64_decode(uint8_t *out, size_t capacity, const uint8_t *text, size_t length, const fxe_base64_decode_options *options, size_t *written);
FXE_API int fxe_base64_encode_writer(fxe_write_fn write, void *context, const uint8_t *bytes, size_t length, const fxe_base64_encode_options *options);
FXE_API int fxe_hex_encoded_len(size_t length, const fxe_hex_encode_options *options, size_t *result);
FXE_API int fxe_hex_decoded_len(const uint8_t *text, size_t length, const fxe_hex_decode_options *options, size_t *result);
FXE_API int fxe_hex_encode(uint8_t *out, size_t capacity, const uint8_t *bytes, size_t length, const fxe_hex_encode_options *options, size_t *written);
FXE_API int fxe_hex_decode(uint8_t *out, size_t capacity, const uint8_t *text, size_t length, const fxe_hex_decode_options *options, size_t *written);
FXE_API int fxe_hex_encode_writer(fxe_write_fn write, void *context, const uint8_t *bytes, size_t length, const fxe_hex_encode_options *options);
FXE_API int fxe_hex_digit_value(uint8_t character);
FXE_API uint8_t fxe_hex_digit_char(uint32_t value, uint32_t upper);
FXE_API int fxe_hex_dump(uint8_t *out, size_t capacity, const uint8_t *bytes, size_t length, const fxe_dump_options *options, size_t *written);
FXE_API int fxe_hex_dump_len(size_t length, const fxe_dump_options *options, size_t *result);
FXE_API int fxe_hex_dump_writer(fxe_write_fn write, void *context, const uint8_t *bytes, size_t length, const fxe_dump_options *options);
/* Arbitrary-width wire values. The raw value is a packed little-endian byte array. */
FXE_API int fxe_endian_read(uint8_t *raw, size_t width, const uint8_t *bytes, size_t length, size_t offset, uint32_t order);
FXE_API int fxe_endian_write(uint8_t *out, size_t capacity, size_t offset, const uint8_t *raw, size_t width, uint32_t order);
FXE_API int fxe_endian_swap(uint8_t *bytes, size_t width);
FXE_API int fxe_varint_encode(uint8_t *out, size_t capacity, const uint8_t *raw, uint32_t bits, uint32_t is_signed, size_t *written);
FXE_API int fxe_varint_decode(uint8_t *raw, uint32_t bits, uint32_t is_signed, const uint8_t *bytes, size_t length, size_t *consumed);
FXE_API int fxe_varint_encoded_len(const uint8_t *raw, uint32_t bits, uint32_t is_signed, size_t *result);
FXE_API int fxe_varint_len(const uint8_t *bytes, size_t length, size_t *result);
FXE_API int fxe_integer_fold(uint8_t *out, const uint8_t *raw, uint32_t bits, uint32_t inverse);
FXE_API uint64_t fxe_zigzag(uint64_t raw, uint32_t bits);
FXE_API uint64_t fxe_unzigzag(uint64_t value, uint32_t bits);
/* MSB-first fields; cursor advances only on success. Initial bytes need not be zero. */
FXE_API int fxe_bits_write(uint8_t *out, size_t capacity, size_t *cursor, uint64_t value, uint32_t count);
FXE_API int fxe_bits_read(const uint8_t *bytes, size_t length, size_t *cursor, uint32_t count, uint64_t *value);
FXE_API int fxe_bits_zeroes(uint8_t *out, size_t capacity, size_t *cursor, size_t count);
FXE_API uint32_t fxe_bits_needed(uint64_t maximum);
/* Quantizers use IEEE f32 arithmetic; bits=1..32 (normal/rotation=2..32). */
FXE_API int fxe_range_encode(float minimum, float maximum, uint32_t bits, float value, uint32_t *result);
FXE_API int fxe_range_decode(float minimum, float maximum, uint32_t bits, uint32_t value, float *result);
FXE_API int fxe_range_step(float minimum, float maximum, uint32_t bits, float *result);
FXE_API int fxe_angle_encode(uint32_t bits, float radians, uint32_t *result);
FXE_API int fxe_angle_decode(uint32_t bits, uint32_t value, float *result);
FXE_API int fxe_normal_encode(uint32_t bits, const float vector[3], uint32_t result[2]);
FXE_API int fxe_normal_decode(uint32_t bits, const uint32_t value[2], float result[3]);
/* Rotation code is {largest,x,y,z}, with the remaining components in original order. */
FXE_API int fxe_rotation_encode(uint32_t bits, const float quaternion[4], uint32_t result[4]);
FXE_API int fxe_rotation_decode(uint32_t bits, const uint32_t value[4], float result[4]);
#ifdef __cplusplus
}
#endif
#endif
