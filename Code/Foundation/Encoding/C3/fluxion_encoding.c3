// SPDX-License-Identifier: MIT OR Apache-2.0
<*
 Fluxion Encoding for C3: Base64, hex, varints, bit fields, byte order and
 quantizers, through the C core (../fluxion_encoding.h). Link the
 static library (`zig build native` -> zig-out/lib/fluxion_encoding_static.lib
 or libfluxion_encoding_static.a) or the shared one.

 ```c3
 import fluxion::foundation::encoding;

 char[64] text;
 String b64 = encoding::base64_encode(&text, "foobar")!;   // "Zm9vYmFy"
 char[64] bytes;
 char[] back = encoding::base64_decode(&bytes, b64)!;

 char[10] wire;
 usz n = encoding::varint_encode_u64(&wire, 300)!;        // AC 02
 ```

 Output goes into the caller's buffer and comes back as the slice of it
 written; the `_len` functions say how big it must be. A null options
 pointer selects the defaults. Every fallible function returns an Optional
 whose excuse names what the C core said: `encoding::NO_SPACE`,
 `encoding::INVALID_PADDING` and the rest.
*>
module fluxion::foundation::encoding;

// ------------------------------------------------------------------- C ABI

const uint ABI_VERSION = 1;

constset Order : uint
{
	LITTLE = 0,
	BIG,
}

constset Padding : uint
{
	OPTIONAL = 0,
	REQUIRE,
	FORBID,
}

<* Must take every byte; non-zero fails the call with IO. *>
alias WriteFn = fn CInt(void* context, char* bytes, usz length);

struct Base64EncodeOptions
{
	uint url_safe;
	Padding padding;
	<* Wrap after this many characters; 0 never. *>
	usz line_length;
	char* line_ending;
	usz line_ending_length;
}

struct Base64DecodeOptions
{
	uint url_safe;
	Padding padding;
	uint ignore_whitespace;
	uint canonical;
}

struct HexEncodeOptions
{
	uint upper;
	char* separator;
	usz separator_length;
}

struct HexDecodeOptions
{
	uint ignore_whitespace;
	char* separators;
	usz separators_length;
}

struct DumpOptions
{
	usz columns;
	usz base_offset;
	uint show_offset;
	uint show_ascii;
	uint upper;
}

extern fn uint fx_encoding_abi_version();
extern fn CInt fx_encoding_base64_encoded_len(usz length, Base64EncodeOptions* options, usz* result);
extern fn CInt fx_encoding_base64_decoded_len(char* text, usz length, Base64DecodeOptions* options, usz* result);
extern fn CInt fx_encoding_base64_encode(char* out, usz capacity, char* bytes, usz length, Base64EncodeOptions* options, usz* written);
extern fn CInt fx_encoding_base64_decode(char* out, usz capacity, char* text, usz length, Base64DecodeOptions* options, usz* written);
extern fn CInt fx_encoding_base64_encode_writer(WriteFn write, void* context, char* bytes, usz length, Base64EncodeOptions* options);
extern fn CInt fx_encoding_hex_encoded_len(usz length, HexEncodeOptions* options, usz* result);
extern fn CInt fx_encoding_hex_decoded_len(char* text, usz length, HexDecodeOptions* options, usz* result);
extern fn CInt fx_encoding_hex_encode(char* out, usz capacity, char* bytes, usz length, HexEncodeOptions* options, usz* written);
extern fn CInt fx_encoding_hex_decode(char* out, usz capacity, char* text, usz length, HexDecodeOptions* options, usz* written);
extern fn CInt fx_encoding_hex_encode_writer(WriteFn write, void* context, char* bytes, usz length, HexEncodeOptions* options);
extern fn CInt fx_encoding_hex_digit_value(char character);
extern fn char fx_encoding_hex_digit_char(uint value, uint upper);
extern fn CInt fx_encoding_hex_dump(char* out, usz capacity, char* bytes, usz length, DumpOptions* options, usz* written);
extern fn CInt fx_encoding_hex_dump_len(usz length, DumpOptions* options, usz* result);
extern fn CInt fx_encoding_hex_dump_writer(WriteFn write, void* context, char* bytes, usz length, DumpOptions* options);
extern fn CInt fx_encoding_varint_encode(char* out, usz capacity, char* raw, uint bits, uint is_signed, usz* written);
extern fn CInt fx_encoding_varint_decode(char* raw, uint bits, uint is_signed, char* bytes, usz length, usz* consumed);
extern fn CInt fx_encoding_varint_encoded_len(char* raw, uint bits, uint is_signed, usz* result);
extern fn CInt fx_encoding_varint_len(char* bytes, usz length, usz* result);
extern fn CInt fx_encoding_integer_fold(char* out, char* raw, uint bits, uint inverse);
extern fn CInt fx_encoding_bits_zeroes(char* out, usz capacity, usz* cursor, usz count);
extern fn CInt fx_encoding_endian_swap(char* bytes, usz width);
extern fn CInt fx_encoding_endian_read(char* raw, usz width, char* bytes, usz length, usz offset, Order order);
extern fn CInt fx_encoding_endian_write(char* out, usz capacity, usz offset, char* raw, usz width, Order order);
extern fn ulong fx_encoding_zigzag(ulong raw, uint bits);
extern fn ulong fx_encoding_unzigzag(ulong value, uint bits);
extern fn usz fx_encoding_varint_encoded_len_u64(ulong value);
extern fn CInt fx_encoding_varint_encode_u64(char* out, usz capacity, ulong value, usz* written);
extern fn CInt fx_encoding_varint_decode_u64(ulong* value, uint bits, char* bytes, usz length, usz* consumed);
extern fn CInt fx_encoding_bits_write(char* out, usz capacity, usz* cursor, ulong value, uint count);
extern fn CInt fx_encoding_bits_read(char* bytes, usz length, usz* cursor, uint count, ulong* value);
extern fn uint fx_encoding_bits_needed(ulong maximum);
extern fn CInt fx_encoding_range_encode(float minimum, float maximum, uint bits, float value, uint* result);
extern fn CInt fx_encoding_range_decode(float minimum, float maximum, uint bits, uint value, float* result);
extern fn CInt fx_encoding_range_step(float minimum, float maximum, uint bits, float* result);
extern fn CInt fx_encoding_angle_encode(uint bits, float radians, uint* result);
extern fn CInt fx_encoding_angle_decode(uint bits, uint value, float* result);
extern fn CInt fx_encoding_normal_encode(uint bits, float* vector, uint* result);
extern fn CInt fx_encoding_normal_decode(uint bits, uint* value, float* result);
extern fn CInt fx_encoding_rotation_encode(uint bits, float* quaternion, uint* result);
extern fn CInt fx_encoding_rotation_decode(uint bits, uint* value, float* result);

// ------------------------------------------------------------------ status

excuse
{
	NO_SPACE,
	INVALID_CHARACTER,
	INVALID_PADDING,
	TRUNCATED,
	NON_CANONICAL,
	ODD_LENGTH,
	UNEXPECTED_END,
	OVERFLOW,
	INVALID_ARGUMENT,
	IO,
}

<* The excuse for a non-zero fx_encoding_status. *>
fn fault status_fault(CInt status)
{
	switch (status)
	{
		case 1: return NO_SPACE;
		case 2: return INVALID_CHARACTER;
		case 3: return INVALID_PADDING;
		case 4: return TRUNCATED;
		case 5: return NON_CANONICAL;
		case 6: return ODD_LENGTH;
		case 7: return UNEXPECTED_END;
		case 8: return OVERFLOW;
		case 10: return IO;
		default: return INVALID_ARGUMENT;
	}
}

macro void? check(CInt status) @local
{
	if (status != 0) return status_fault(status)~;
}

fn uint abi_version() => fx_encoding_abi_version();

// ----------------------------------------------------------------- Base64

fn usz? base64_encoded_len(usz length, Base64EncodeOptions* options = null)
{
	usz n;
	check(fx_encoding_base64_encoded_len(length, options, &n))!;
	return n;
}

fn usz? base64_decoded_len(String text, Base64DecodeOptions* options = null)
{
	usz n;
	check(fx_encoding_base64_decoded_len(text.ptr, text.len, options, &n))!;
	return n;
}

fn String? base64_encode(char[] out, char[] bytes, Base64EncodeOptions* options = null)
{
	usz n;
	check(fx_encoding_base64_encode(out.ptr, out.len, bytes.ptr, bytes.len, options, &n))!;
	return (String)out[:n];
}

fn char[]? base64_decode(char[] out, String text, Base64DecodeOptions* options = null)
{
	usz n;
	check(fx_encoding_base64_decode(out.ptr, out.len, text.ptr, text.len, options, &n))!;
	return out[:n];
}

<* The text, in pieces, to `write`. *>
fn void? base64_encode_to(WriteFn write, void* context, char[] bytes, Base64EncodeOptions* options = null)
	=> check(fx_encoding_base64_encode_writer(write, context, bytes.ptr, bytes.len, options));

// -------------------------------------------------------------------- hex

fn usz? hex_encoded_len(usz length, HexEncodeOptions* options = null)
{
	usz n;
	check(fx_encoding_hex_encoded_len(length, options, &n))!;
	return n;
}

fn usz? hex_decoded_len(String text, HexDecodeOptions* options = null)
{
	usz n;
	check(fx_encoding_hex_decoded_len(text.ptr, text.len, options, &n))!;
	return n;
}

fn String? hex_encode(char[] out, char[] bytes, HexEncodeOptions* options = null)
{
	usz n;
	check(fx_encoding_hex_encode(out.ptr, out.len, bytes.ptr, bytes.len, options, &n))!;
	return (String)out[:n];
}

fn char[]? hex_decode(char[] out, String text, HexDecodeOptions* options = null)
{
	usz n;
	check(fx_encoding_hex_decode(out.ptr, out.len, text.ptr, text.len, options, &n))!;
	return out[:n];
}

fn void? hex_encode_to(WriteFn write, void* context, char[] bytes, HexEncodeOptions* options = null)
	=> check(fx_encoding_hex_encode_writer(write, context, bytes.ptr, bytes.len, options));

<* 0..15, or -1 for a character that is not a hex digit. *>
fn int hex_digit_value(char c) => fx_encoding_hex_digit_value(c);
<* The digit for 0..15; 0 for anything else. *>
fn char hex_digit_char(uint value, bool upper = false) => fx_encoding_hex_digit_char(value, upper ? 1 : 0);

<* Offset, bytes and ASCII, a line per `columns` bytes. *>
fn usz? hex_dump_len(usz length, DumpOptions* options = null)
{
	usz n;
	check(fx_encoding_hex_dump_len(length, options, &n))!;
	return n;
}

fn String? hex_dump(char[] out, char[] bytes, DumpOptions* options = null)
{
	usz n;
	check(fx_encoding_hex_dump(out.ptr, out.len, bytes.ptr, bytes.len, options, &n))!;
	return (String)out[:n];
}

fn void? hex_dump_to(WriteFn write, void* context, char[] bytes, DumpOptions* options = null)
	=> check(fx_encoding_hex_dump_writer(write, context, bytes.ptr, bytes.len, options));

// ---------------------------------------------------------------- varints

fn usz varint_encoded_len_u64(ulong value) => fx_encoding_varint_encoded_len_u64(value);

<* The bytes written. *>
fn usz? varint_encode_u64(char[] out, ulong value)
{
	usz n;
	check(fx_encoding_varint_encode_u64(out.ptr, out.len, value, &n))!;
	return n;
}

<* A value of `bits` (1..64); the bytes it took into `consumed`. *>
fn ulong? varint_decode_u64(char[] bytes, uint bits = 64, usz* consumed = null)
{
	ulong value;
	usz used;
	check(fx_encoding_varint_decode_u64(&value, bits, bytes.ptr, bytes.len, &used))!;
	if (consumed) *consumed = used;
	return value;
}

<*
 A value of any width given as its little-endian bytes: the bytes written.
 @require raw.len * 8 >= bits
*>
fn usz? varint_encode(char[] out, char[] raw, uint bits, bool is_signed = false)
{
	usz n;
	check(fx_encoding_varint_encode(out.ptr, out.len, raw.ptr, bits, is_signed ? 1 : 0, &n))!;
	return n;
}

<* @require raw.len * 8 >= bits *>
fn usz? varint_encoded_len(char[] raw, uint bits, bool is_signed = false)
{
	usz n;
	check(fx_encoding_varint_encoded_len(raw.ptr, bits, is_signed ? 1 : 0, &n))!;
	return n;
}

<*
 Into `raw`, little-endian: the bytes the varint took.
 @require raw.len * 8 >= bits
*>
fn usz? varint_decode(char[] raw, char[] bytes, uint bits, bool is_signed = false)
{
	usz n;
	check(fx_encoding_varint_decode(raw.ptr, bits, is_signed ? 1 : 0, bytes.ptr, bytes.len, &n))!;
	return n;
}

<* How long the varint at the start of `bytes` is. *>
fn usz? varint_len(char[] bytes)
{
	usz n;
	check(fx_encoding_varint_len(bytes.ptr, bytes.len, &n))!;
	return n;
}

<*
 Zigzag of a little-endian value of any width, or its inverse.
 @require raw.len * 8 >= bits && out.len * 8 >= bits
*>
fn void? integer_fold(char[] out, char[] raw, uint bits, bool inverse = false)
	=> check(fx_encoding_integer_fold(out.ptr, raw.ptr, bits, inverse ? 1 : 0));

<* Of the low `bits` (1..64); 0 for any other width. *>
fn ulong zigzag(ulong raw, uint bits = 64) => fx_encoding_zigzag(raw, bits);
fn ulong unzigzag(ulong value, uint bits = 64) => fx_encoding_unzigzag(value, bits);

// ------------------------------------------------------------- bit fields

<* Fields most significant bit first; `*cursor`, in bits, moves only on success. *>
fn void? bits_write(char[] out, usz* cursor, ulong value, uint count) => check(fx_encoding_bits_write(out.ptr, out.len, cursor, value, count));
fn void? bits_zeroes(char[] out, usz* cursor, usz count) => check(fx_encoding_bits_zeroes(out.ptr, out.len, cursor, count));

fn ulong? bits_read(char[] bytes, usz* cursor, uint count)
{
	ulong value;
	check(fx_encoding_bits_read(bytes.ptr, bytes.len, cursor, count, &value))!;
	return value;
}

<* The bits a field needs for values up to `maximum`. *>
fn uint bits_needed(ulong maximum) => fx_encoding_bits_needed(maximum);

// ------------------------------------------------------------- byte order

fn void endian_swap(char[] bytes) => (void)fx_encoding_endian_swap(bytes.ptr, bytes.len);
<* `raw.len` bytes at `offset` of `bytes`, into host order. *>
fn void? endian_read(char[] raw, char[] bytes, usz offset, Order order)
	=> check(fx_encoding_endian_read(raw.ptr, raw.len, bytes.ptr, bytes.len, offset, order));
<* `raw` at `offset` of `out`, in `order`. *>
fn void? endian_write(char[] out, usz offset, char[] raw, Order order)
	=> check(fx_encoding_endian_write(out.ptr, out.len, offset, raw.ptr, raw.len, order));

// ------------------------------------------------------------ quantizers

<* `value` clamped to [minimum, maximum], in `bits` (1..32). *>
fn uint? range_encode(float minimum, float maximum, uint bits, float value)
{
	uint r;
	check(fx_encoding_range_encode(minimum, maximum, bits, value, &r))!;
	return r;
}

fn float? range_decode(float minimum, float maximum, uint bits, uint value)
{
	float r;
	check(fx_encoding_range_decode(minimum, maximum, bits, value, &r))!;
	return r;
}

<* The distance between neighbouring codes. *>
fn float? range_step(float minimum, float maximum, uint bits)
{
	float r;
	check(fx_encoding_range_step(minimum, maximum, bits, &r))!;
	return r;
}

fn uint? angle_encode(uint bits, float radians)
{
	uint r;
	check(fx_encoding_angle_encode(bits, radians, &r))!;
	return r;
}

fn float? angle_decode(uint bits, uint value)
{
	float r;
	check(fx_encoding_angle_decode(bits, value, &r))!;
	return r;
}

<* A unit vector as two codes of `bits` (2..32). *>
fn uint[2]? normal_encode(uint bits, float[3] vector)
{
	uint[2] r;
	check(fx_encoding_normal_encode(bits, &vector[0], &r[0]))!;
	return r;
}

fn float[3]? normal_decode(uint bits, uint[2] value)
{
	float[3] r;
	check(fx_encoding_normal_decode(bits, &value[0], &r[0]))!;
	return r;
}

<* A quaternion as {largest, x, y, z}: the largest component's index, the others in `bits` (2..32). *>
fn uint[4]? rotation_encode(uint bits, float[4] quaternion)
{
	uint[4] r;
	check(fx_encoding_rotation_encode(bits, &quaternion[0], &r[0]))!;
	return r;
}

fn float[4]? rotation_decode(uint bits, uint[4] value)
{
	float[4] r;
	check(fx_encoding_rotation_decode(bits, &value[0], &r[0]))!;
	return r;
}
