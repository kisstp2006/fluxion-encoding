// SPDX-License-Identifier: MIT OR Apache-2.0
// The C3 module against the encodings the Zig and C tests pin, and rows of
// Data/UnitTests/Encoding/legacy_quantize.bin. Run with
// `zig build test-c3 -Dc3c=<path to c3c>`.
module fluxion::foundation::encoding::tests;
import fluxion::foundation::encoding;
import std::core::test;

fn void abi() @test
{
	assert(encoding::abi_version() == encoding::ABI_VERSION);
}

fn void base64() @test
{
	char[64] text;
	char[64] back;
	String[*] plain = { "foo", "foob", "fooba", "foobar" };
	String[*] encoded = { "Zm9v", "Zm9vYg==", "Zm9vYmE=", "Zm9vYmFy" };
	foreach (i, p : plain)
	{
		test::@check(encoding::base64_encode(&text, p)!! == encoded[i], "encode %s", p);
		assert(encoding::base64_encoded_len(p.len)!! == encoded[i].len);
		test::@check(encoding::base64_decode(&back, encoded[i])!! == p, "decode %s", p);
		assert(encoding::base64_decoded_len(encoded[i])!! == p.len);
	}
	encoding::Base64DecodeOptions forbid = { .padding = FORBID };
	test::@check(encoding::base64_decode(&back, "Zm9v", &forbid)!! == "foo", "no padding needed");
	test::@error(encoding::base64_decode(&back, "Zg="), encoding::INVALID_PADDING);
	test::@error(encoding::base64_decode(&back, "Zh=="), encoding::NON_CANONICAL);
	test::@error(encoding::base64_decode(&back, "Z"), encoding::TRUNCATED);
	test::@error(encoding::base64_decode(&back, "!!"), encoding::INVALID_CHARACTER);
	test::@error(encoding::base64_encode(text[:3], "foo"), encoding::NO_SPACE);
	test::@error(encoding::base64_encoded_len(usz::max), encoding::OVERFLOW);
}

fn CInt failing_write(void* context, char* bytes, usz length) => ++*(int*)context >= 3 ? 1 : 0;

fn void hex() @test
{
	char[64] text;
	char[64] back;
	char[*] bytes = x"deadbeef";
	test::@check(encoding::hex_encode(&text, &bytes)!! == "deadbeef", "lower");
	encoding::HexEncodeOptions upper = { .upper = 1 };
	test::@check(encoding::hex_encode(&text, &bytes, &upper)!! == "DEADBEEF", "upper");
	encoding::HexEncodeOptions spaced = { .separator = ":", .separator_length = 1 };
	test::@check(encoding::hex_encode(&text, &bytes, &spaced)!! == "de:ad:be:ef", "separator");
	encoding::HexDecodeOptions colons = { .separators = ":", .separators_length = 1 };
	test::@check(encoding::hex_decode(&back, "de:ad:be:ef", &colons)!! == bytes[..], "separators");
	assert(encoding::hex_decoded_len("deadbeef")!! == 4);
	test::@error(encoding::hex_decode(&back, "abc"), encoding::ODD_LENGTH);
	test::@error(encoding::hex_decode(&back, "gg"), encoding::INVALID_CHARACTER);
	assert(encoding::hex_digit_value('B') == 11 && encoding::hex_digit_value('g') == -1);
	assert(encoding::hex_digit_char(11) == 'b' && encoding::hex_digit_char(11, true) == 'B');

	char[*] dumped = x"007f80ff";
	encoding::DumpOptions narrow = { .columns = 4, .base_offset = 0x1000, .show_offset = 1, .show_ascii = 1, .upper = 1 };
	test::@check(encoding::hex_dump(&text, &dumped, &narrow)!! == "00001000  00 7F 80 FF  |....|\n", "dump");
	encoding::DumpOptions bare = { .columns = 4 };
	test::@check(encoding::hex_dump(&text, &dumped, &bare)!! == "00 7f 80 ff\n", "bare dump");
	assert(encoding::hex_dump_len(4, &bare)!! == 12);

	int calls;
	test::@error(encoding::base64_encode_to(&failing_write, &calls, "0123456789"), encoding::IO);
	assert(calls == 3);
}

fn void varints() @test
{
	char[10] wire;
	usz n = encoding::varint_encode_u64(&wire, 300)!!;
	test::@check(wire[:n] == x"ac02", "300");
	assert(encoding::varint_encoded_len_u64(300) == 2);
	usz used;
	assert(encoding::varint_decode_u64(x"ac026869", 32, &used)!! == 300 && used == 2);
	assert(encoding::varint_len(x"ac026869")!! == 2);
	test::@error(encoding::varint_decode_u64(x"8002", 8), encoding::OVERFLOW);
	test::@error(encoding::varint_decode_u64(x"80"), encoding::UNEXPECTED_END);

	// Any width, little-endian: a u128 of 300 is the same two bytes.
	char[16] raw = { [0] = 0x2c, [1] = 0x01 };
	n = encoding::varint_encode(&wire, &raw, 128)!!;
	test::@check(wire[:n] == x"ac02", "u128 300");
	assert(encoding::varint_encoded_len(&raw, 128)!! == 2);
	char[16] back;
	assert(encoding::varint_decode(&back, wire[:n], 128)!! == 2 && back == raw);

	assert(encoding::zigzag(ulong::max) == 1 && encoding::unzigzag(1) == ulong::max);
	assert(encoding::zigzag(0x7F, 8) == 0xFE);
	char[1] folded;
	char[1] minus_one = { 0xFF };
	encoding::integer_fold(&folded, &minus_one, 8)!!;
	assert(folded[0] == 1);
}

fn void bit_fields() @test
{
	char[16] buffer;
	usz cursor = 0;
	encoding::bits_zeroes(&buffer, &cursor, 3)!!;
	encoding::bits_write(&buffer, &cursor, 0xFE9876543210DCBA, 64)!!;
	encoding::bits_write(&buffer, &cursor, 5, 3)!!;
	usz read = 3;
	assert(encoding::bits_read(&buffer, &read, 64)!! == 0xFE9876543210DCBA);
	assert(encoding::bits_read(&buffer, &read, 3)!! == 5 && read == cursor);
	usz end = 128;
	test::@error(encoding::bits_read(&buffer, &end, 1), encoding::UNEXPECTED_END);
	assert(end == 128);
	assert(encoding::bits_needed(255) == 8 && encoding::bits_needed(256) == 9);
}

fn void byte_order() @test
{
	char[8] wire;
	encoding::endian_write(&wire, 1, x"010203", BIG)!!;
	test::@check(wire[1:3] == x"030201", "big-endian write");
	char[3] raw;
	encoding::endian_read(&raw, &wire, 1, BIG)!!;
	test::@check(raw[..] == x"010203", "big-endian read");
	test::@error(encoding::endian_read(&raw, wire[:3], 1, BIG), encoding::UNEXPECTED_END);
	test::@error(encoding::endian_write(wire[:3], 1, x"010203", LITTLE), encoding::NO_SPACE);
	encoding::endian_swap(&raw);
	test::@check(raw[..] == x"030201", "swap");
}

macro float f(uint bits) => bitcast(bits, float);

fn void quantizers() @test
{
	// Rows 5 and 777 of Data/UnitTests/Encoding/legacy_quantize.bin.
	float value = f(0x3ED692F1);
	float[4] v = { f(0xBFFB052E), f(0xBECD9D30), f(0xBFDDA808), f(0xBF12285B) };
	assert(encoding::range_encode(-2, 2, 7, value)!! == 77);
	assert(encoding::angle_encode(7, value)!! == 9);
	assert(encoding::normal_encode(7, { v[0], v[1], v[2] })!! == { 6, 30 });
	assert(encoding::rotation_encode(7, v)!! == { 0, 77, 121, 82 });

	value = f(0x40D6BB28);
	v = { f(0x3F8985E5), f(0xBF3E740C), f(0xBD20DA8A), f(0xBFBCBC24) };
	assert(encoding::range_encode(-2, 2, 20, value)!! == 1048575);
	assert(encoding::angle_encode(20, value)!! == 71287);
	assert(encoding::normal_encode(20, { v[0], v[1], v[2] })!! == { 838604, 303233 });
	assert(encoding::rotation_encode(20, v)!! == { 3, 120047, 804200, 539063 });

	for (uint bits = 1; bits <= 32; bits++)
	{
		uint max = bits == 32 ? uint::max : (1u << bits) - 1;
		assert(encoding::range_encode(0, 1, bits, 1)!! == max);
		assert(encoding::range_decode(0, 1, bits, max)!! == 1);
		assert(encoding::angle_encode(bits, 0)!! == 0);
	}
	test::@error(encoding::range_encode(0, 1, 32, float::nan), encoding::INVALID_ARGUMENT);
	float[4] q = encoding::rotation_decode(32, encoding::rotation_encode(32, { 0, 0, 0, 0 })!!)!!;
	assert(q[3] > 0.999f);
	float[3] n = encoding::normal_decode(10, encoding::normal_encode(10, { 0, 0, 1 })!!)!!;
	assert(n[2] > 0.99f);
}
