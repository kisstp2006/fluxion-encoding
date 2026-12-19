// SPDX-License-Identifier: MIT OR Apache-2.0

//! Variable-length integers: seven bits of payload per byte, with the top bit
//! saying whether another byte follows.
//!
//! The same LEB128 that DWARF, WebAssembly and Protocol Buffers use. Small
//! numbers cost one byte, which is what most numbers in a save file or a
//! packet turn out to be: an entity count, a component id, a frame delta.
//!
//! Signed types go through zigzag first, so `-1` costs one byte rather than
//! ten; `zigzag` and `unzigzag` are public if you need the mapping alone.
//!
//! Everything works on plain slices and reports how many bytes it touched, so a
//! varint can sit in the middle of a record. `endian.Reader` and `endian.Writer`
//! have `takeVarint` and `putVarint` built on this.

const std = @import("std");
const bridge = @import("c.zig");
const c = bridge.api;
const testing = std.testing;

pub const WriteError = error{
    /// The destination has no room left for the value.
    NoSpaceLeft,
};

pub const ReadError = error{
    /// The input ran out while a byte still promised another one.
    UnexpectedEnd,
    /// The encoded value carries more bits than `T` can hold.
    Overflow,
};

/// A value together with the number of bytes it came from.
pub fn Decoded(comptime T: type) type {
    return struct {
        value: T,
        len: usize,
    };
}

fn rawBytes(comptime T: type, value: T) [(@typeInfo(T).int.bits + 7) / 8]u8 {
    const U = Unsigned(T);
    var raw: U = @bitCast(value);
    var out: [(@typeInfo(T).int.bits + 7) / 8]u8 = undefined;
    for (&out) |*b| {
        b.* = @truncate(raw);
        if (@bitSizeOf(T) > 8) raw >>= 8 else raw = 0;
    }
    return out;
}

fn fromBytes(comptime T: type, raw: anytype) T {
    var value: T = 0;
    for (raw, 0..) |b, i| {
        if (@bitSizeOf(T) < 8) value = @truncate(b) else value |= @as(T, b) << @intCast(i * 8);
    }
    return value;
}

/// The value a varint of `T` spells, as a word: zigzagged if `T` is signed.
/// For types of at most 64 bits.
fn word(comptime T: type, value: T) u64 {
    const raw: Unsigned(T) = @bitCast(value);
    return if (@typeInfo(T).int.signedness == .signed) bridge.word.fx_encoding_zigzag(raw, @bitSizeOf(T)) else raw;
}

fn Unsigned(comptime T: type) type {
    return @Int(.unsigned, @typeInfo(T).int.bits);
}

/// The most bytes a `T` can ever take: seven payload bits each.
pub fn maxLen(comptime T: type) usize {
    return (@typeInfo(T).int.bits + 6) / 7;
}

/// Fold a signed value onto an unsigned one so that small magnitudes stay
/// small: `0, -1, 1, -2, 2` become `0, 1, 2, 3, 4`.
pub fn zigzag(comptime T: type, value: T) Unsigned(T) {
    if (!@inComptime() and @bitSizeOf(T) <= 64) {
        return @truncate(bridge.word.fx_encoding_zigzag(@as(Unsigned(T), @bitCast(value)), @bitSizeOf(T)));
    }
    if (!@inComptime()) {
        const raw = rawBytes(T, value);
        var folded: [raw.len]u8 = undefined;
        if (c.fx_encoding_integer_fold(&folded, &raw, @bitSizeOf(T), 0) != 0) unreachable;
        return fromBytes(Unsigned(T), folded);
    }
    const U = Unsigned(T);
    const bits = @typeInfo(T).int.bits;
    const raw: U = @bitCast(value);
    // An arithmetic shift by the sign bit gives all-ones for negatives.
    return (raw << 1) ^ @as(U, @bitCast(value >> (bits - 1)));
}

/// The inverse of `zigzag`.
pub fn unzigzag(comptime T: type, value: Unsigned(T)) T {
    if (!@inComptime() and @bitSizeOf(T) <= 64) {
        return @bitCast(@as(Unsigned(T), @truncate(bridge.word.fx_encoding_unzigzag(value, @bitSizeOf(T)))));
    }
    if (!@inComptime()) {
        const raw = rawBytes(Unsigned(T), value);
        var folded: [raw.len]u8 = undefined;
        if (c.fx_encoding_integer_fold(&folded, &raw, @bitSizeOf(T), 1) != 0) unreachable;
        return @bitCast(fromBytes(Unsigned(T), folded));
    }
    const U = Unsigned(T);
    // `-(value & 1)` is all-ones when the low bit says "negative".
    const sign: U = @bitCast(-@as(T, @bitCast(value & 1)));
    return @bitCast((value >> 1) ^ sign);
}

/// Exactly how many bytes `encode` writes for `value`.
pub fn encodedLen(comptime T: type, value: T) usize {
    if (!@inComptime() and @bitSizeOf(T) <= 64) return bridge.word.fx_encoding_varint_encoded_len_u64(word(T, value));
    if (!@inComptime()) {
        const raw = rawBytes(T, value);
        var n: usize = 0;
        if (c.fx_encoding_varint_encoded_len(&raw, @bitSizeOf(T), @intFromBool(@typeInfo(T).int.signedness == .signed), &n) != 0) unreachable;
        return n;
    }
    var rest = if (@typeInfo(T).int.signedness == .signed)
        zigzag(T, value)
    else
        value;
    var n: usize = 1;
    while (rest >= 0x80) : (n += 1) rest >>= 7;
    return n;
}

/// Encode `value` into the front of `out`, returning how many bytes it took.
pub fn encode(comptime T: type, out: []u8, value: T) WriteError!usize {
    if (!@inComptime() and @bitSizeOf(T) <= 64) {
        var n: usize = 0;
        switch (bridge.word.fx_encoding_varint_encode_u64(out.ptr, out.len, word(T, value), &n)) {
            0 => return n,
            1 => return error.NoSpaceLeft,
            else => unreachable,
        }
    }
    if (!@inComptime()) {
        const raw = rawBytes(T, value);
        var n: usize = 0;
        switch (c.fx_encoding_varint_encode(out.ptr, out.len, &raw, @bitSizeOf(T), @intFromBool(@typeInfo(T).int.signedness == .signed), &n)) {
            0 => return n,
            1 => return error.NoSpaceLeft,
            else => unreachable,
        }
    }
    var rest = if (@typeInfo(T).int.signedness == .signed)
        zigzag(T, value)
    else
        value;

    var n: usize = 0;
    while (true) {
        if (n == out.len) return error.NoSpaceLeft;
        const septet: u8 = @truncate(rest & 0x7F);
        rest >>= 7;
        if (rest == 0) {
            out[n] = septet;
            return n + 1;
        }
        out[n] = septet | 0x80;
        n += 1;
    }
}

/// Decode the value at the front of `bytes`, along with its length.
///
/// A redundant encoding - one padded out with `0x80` bytes that add nothing -
/// decodes to the value it spells, the way Protocol Buffers reads it. Only
/// bits that would not fit in `T` are an error.
pub fn decode(comptime T: type, bytes: []const u8) ReadError!Decoded(T) {
    if (!@inComptime() and @bitSizeOf(T) <= 64) {
        var raw: u64 = 0;
        var n: usize = 0;
        switch (bridge.word.fx_encoding_varint_decode_u64(&raw, @bitSizeOf(T), bytes.ptr, bytes.len, &n)) {
            0 => {},
            7 => return error.UnexpectedEnd,
            8 => return error.Overflow,
            else => unreachable,
        }
        if (@typeInfo(T).int.signedness == .signed) raw = bridge.word.fx_encoding_unzigzag(raw, @bitSizeOf(T));
        return .{ .value = @bitCast(@as(Unsigned(T), @truncate(raw))), .len = n };
    }
    if (!@inComptime()) {
        var raw: [(@bitSizeOf(T) + 7) / 8]u8 = undefined;
        var n: usize = 0;
        switch (c.fx_encoding_varint_decode(&raw, @bitSizeOf(T), @intFromBool(@typeInfo(T).int.signedness == .signed), bytes.ptr, bytes.len, &n)) {
            0 => {},
            7 => return error.UnexpectedEnd,
            8 => return error.Overflow,
            else => unreachable,
        }
        var value: Unsigned(T) = 0;
        for (raw, 0..) |b, i| {
            if (@bitSizeOf(T) < 8) {
                value = @truncate(b);
            } else value |= @as(Unsigned(T), b) << @intCast(i * 8);
        }
        return .{ .value = @bitCast(value), .len = n };
    }
    const U = Unsigned(T);
    const bits = @typeInfo(T).int.bits;

    var raw: U = 0;
    var shift: u16 = 0;
    for (bytes, 0..) |byte, i| {
        const septet: U = @truncate(byte & 0x7F);
        if (shift >= bits) {
            // Past the end of the type: anything but zero has overflowed.
            if (septet != 0) return error.Overflow;
        } else {
            // The last septet may be cut short by the width of the type.
            if (bits - shift < 7 and septet >> @intCast(bits - shift) != 0) {
                return error.Overflow;
            }
            raw |= septet << @intCast(shift);
        }
        shift += 7;

        if (byte & 0x80 == 0) return .{
            .value = if (@typeInfo(T).int.signedness == .signed)
                unzigzag(T, raw)
            else
                raw,
            .len = i + 1,
        };
    }
    return error.UnexpectedEnd;
}

/// How many bytes the varint at the front of `bytes` occupies, without
/// decoding it. Cheaper than `decode` when you only mean to step over it.
pub fn len(bytes: []const u8) ReadError!usize {
    if (!@inComptime()) {
        var n: usize = 0;
        if (c.fx_encoding_varint_len(bytes.ptr, bytes.len, &n) != 0) return error.UnexpectedEnd;
        return n;
    }
    for (bytes, 0..) |byte, i| {
        if (byte & 0x80 == 0) return i + 1;
    }
    return error.UnexpectedEnd;
}

// -------------------------------------------------------------------------
// Tests
// -------------------------------------------------------------------------

test "maxLen" {
    try testing.expectEqual(@as(usize, 2), maxLen(u8));
    try testing.expectEqual(@as(usize, 3), maxLen(u16));
    try testing.expectEqual(@as(usize, 5), maxLen(u32));
    try testing.expectEqual(@as(usize, 10), maxLen(u64));
}

test "small numbers cost one byte" {
    var buf: [10]u8 = undefined;
    for (0..128) |n| {
        const value: u32 = @intCast(n);
        try testing.expectEqual(@as(usize, 1), try encode(u32, &buf, value));
        try testing.expectEqual(@as(usize, 1), encodedLen(u32, value));
        try testing.expectEqual(value, (try decode(u32, &buf)).value);
    }
    // 128 is the first that needs two.
    try testing.expectEqual(@as(usize, 2), try encode(u32, &buf, 128));
    try testing.expectEqualSlices(u8, &.{ 0x80, 0x01 }, buf[0..2]);
}

test "known encodings" {
    var buf: [10]u8 = undefined;
    const cases = [_]struct { value: u32, wire: []const u8 }{
        .{ .value = 0, .wire = &.{0x00} },
        .{ .value = 1, .wire = &.{0x01} },
        .{ .value = 127, .wire = &.{0x7F} },
        .{ .value = 128, .wire = &.{ 0x80, 0x01 } },
        .{ .value = 300, .wire = &.{ 0xAC, 0x02 } },
        .{ .value = 16383, .wire = &.{ 0xFF, 0x7F } },
        .{ .value = 16384, .wire = &.{ 0x80, 0x80, 0x01 } },
        .{ .value = std.math.maxInt(u32), .wire = &.{ 0xFF, 0xFF, 0xFF, 0xFF, 0x0F } },
    };
    for (cases) |case| {
        const n = try encode(u32, &buf, case.value);
        try testing.expectEqualSlices(u8, case.wire, buf[0..n]);
        try testing.expectEqual(case.value, (try decode(u32, case.wire)).value);
        try testing.expectEqual(case.wire.len, (try decode(u32, case.wire)).len);
        try testing.expectEqual(case.wire.len, try len(case.wire));
    }
}

test "zigzag keeps small negatives small" {
    try testing.expectEqual(@as(u32, 0), zigzag(i32, 0));
    try testing.expectEqual(@as(u32, 1), zigzag(i32, -1));
    try testing.expectEqual(@as(u32, 2), zigzag(i32, 1));
    try testing.expectEqual(@as(u32, 3), zigzag(i32, -2));
    try testing.expectEqual(@as(u32, 4), zigzag(i32, 2));

    const edges = [_]i32{ 0, -1, 1, -2, 2, 1000, -1000, std.math.maxInt(i32), std.math.minInt(i32) };
    for (edges) |value| {
        try testing.expectEqual(value, unzigzag(i32, zigzag(i32, value)));
    }

    // Which is the whole point: -1 is one byte, not ten.
    var buf: [10]u8 = undefined;
    try testing.expectEqual(@as(usize, 1), try encode(i32, &buf, -1));
    try testing.expectEqual(@as(usize, 1), try encode(i64, &buf, -1));
    try testing.expectEqual(@as(usize, 2), try encode(i32, &buf, -100));
}

test "round trip across the whole range of a type" {
    var buf: [10]u8 = undefined;
    for (0..256) |n| {
        const value: u8 = @intCast(n);
        const written = try encode(u8, &buf, value);
        try testing.expectEqual(written, encodedLen(u8, value));
        const back = try decode(u8, buf[0..written]);
        try testing.expectEqual(value, back.value);
        try testing.expectEqual(written, back.len);

        const signed: i8 = @bitCast(value);
        const signed_written = try encode(i8, &buf, signed);
        try testing.expectEqual(signed, (try decode(i8, buf[0..signed_written])).value);
    }
}

test "wide values" {
    var buf: [10]u8 = undefined;
    const values = [_]u64{
        0,
        1,
        std.math.maxInt(u32),
        1 << 63,
        std.math.maxInt(u64),
    };
    for (values) |value| {
        const written = try encode(u64, &buf, value);
        try testing.expectEqual(written, encodedLen(u64, value));
        try testing.expectEqual(value, (try decode(u64, buf[0..written])).value);
    }
    try testing.expectEqual(@as(usize, 10), try encode(u64, &buf, std.math.maxInt(u64)));
}

test "a varint in the middle of a record" {
    // Decoding reports its length, so the next field starts where it says.
    const wire = [_]u8{ 0xAC, 0x02, 'h', 'i' };
    const count = try decode(u32, &wire);
    try testing.expectEqual(@as(u32, 300), count.value);
    try testing.expectEqualStrings("hi", wire[count.len..]);
}

test "truncated and oversized input" {
    // A trailing byte that still promises another one.
    try testing.expectError(error.UnexpectedEnd, decode(u32, &.{0x80}));
    try testing.expectError(error.UnexpectedEnd, decode(u32, &.{ 0xFF, 0xFF }));
    try testing.expectError(error.UnexpectedEnd, decode(u32, ""));
    try testing.expectError(error.UnexpectedEnd, len(&.{0x80}));

    // More bits than the type can hold.
    try testing.expectError(error.Overflow, decode(u8, &.{ 0x80, 0x80, 0x01 }));
    try testing.expectError(error.Overflow, decode(u32, &.{ 0xFF, 0xFF, 0xFF, 0xFF, 0x10 }));
    try testing.expectError(
        error.Overflow,
        decode(u64, &.{ 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x02 }),
    );

    var buf: [1]u8 = undefined;
    try testing.expectError(error.NoSpaceLeft, encode(u32, &buf, 128));
}

test "redundant encodings decode to what they spell" {
    // Padded out with bytes that add nothing; Protocol Buffers reads these.
    try testing.expectEqual(@as(u32, 0), (try decode(u32, &.{ 0x80, 0x00 })).value);
    try testing.expectEqual(@as(u32, 1), (try decode(u32, &.{ 0x81, 0x80, 0x00 })).value);
    try testing.expectEqual(@as(usize, 3), (try decode(u32, &.{ 0x81, 0x80, 0x00 })).len);
    // But the value itself still has to fit.
    try testing.expectEqual(
        @as(u64, std.math.maxInt(u64)),
        (try decode(u64, &.{ 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01 })).value,
    );
}

test "every width up to 64 bits matches plain LEB128" {
    var prng = std.Random.DefaultPrng.init(0x1eb_0128);
    const random = prng.random();
    inline for (.{ u1, u7, u8, i8, u13, i13, u32, i33, u63, i63, u64, i64 }) |T| {
        for (0..500) |_| {
            const value: T = @bitCast(@as(Unsigned(T), @truncate(random.int(u64) >> random.uintAtMost(u6, 63))));
            var rest: u64 = if (@typeInfo(T).int.signedness == .signed) referenceZigzag(T, value) else @as(Unsigned(T), @bitCast(value));
            var expected: [10]u8 = undefined;
            var n: usize = 0;
            while (true) : (n += 1) {
                expected[n] = @as(u8, @truncate(rest & 0x7F)) | if (rest >= 0x80) @as(u8, 0x80) else 0;
                rest >>= 7;
                if (expected[n] & 0x80 == 0) break;
            }
            n += 1;
            var out: [10]u8 = undefined;
            try testing.expectEqual(n, try encode(T, &out, value));
            try testing.expectEqual(n, encodedLen(T, value));
            try testing.expectEqualSlices(u8, expected[0..n], out[0..n]);
            try testing.expectEqual(value, (try decode(T, out[0..n])).value);
            if (n > 1) try testing.expectError(error.UnexpectedEnd, decode(T, out[0 .. n - 1]));
        }
    }
}

fn referenceZigzag(comptime T: type, value: T) Unsigned(T) {
    const raw: Unsigned(T) = @bitCast(value);
    return (raw << 1) ^ @as(Unsigned(T), @bitCast(value >> (@bitSizeOf(T) - 1)));
}
