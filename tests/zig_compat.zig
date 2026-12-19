// SPDX-License-Identifier: MIT OR Apache-2.0
const std = @import("std");
const e = @import("fluxion_encoding");
const t = std.testing;

test "compile time codecs and binary data keep their Zig API" {
    const encoded = comptime blk: {
        var out: [8]u8 = undefined;
        _ = e.base64.encode(&out, "flux", .{}) catch unreachable;
        break :blk out;
    };
    try t.expectEqualStrings("Zmx1eA==", &encoded);
    const decoded = comptime e.hex.decodeFixed(4, "de:ad:be:ef", .{ .separators = ":" }) catch unreachable;
    try t.expectEqual([4]u8{ 0xde, 0xad, 0xbe, 0xef }, decoded);
    const packet = comptime blk: {
        var out: [32]u8 = @splat(0);
        var w = e.write(&out, .big);
        w.put(u128, 0xFEDCBA98765432100123456789ABCDEF) catch unreachable;
        w.putVarint(i64, -300) catch unreachable;
        break :blk out;
    };
    var r = e.read(&packet, .big);
    try t.expectEqual(@as(u128, 0xFEDCBA98765432100123456789ABCDEF), try r.take(u128));
    try t.expectEqual(@as(i64, -300), try r.takeVarint(i64));
    const bits = comptime blk: {
        var out: [9]u8 = undefined;
        var w = e.writeBits(&out);
        w.put(u8, 5, 3) catch unreachable;
        w.put(u64, 0xFEDCBA9876543210, 64) catch unreachable;
        break :blk out;
    };
    var br = e.readBits(&bits);
    try t.expectEqual(@as(u8, 5), try br.take(u8, 3));
    try t.expectEqual(@as(u64, 0xFEDCBA9876543210), try br.take(u64, 64));
}
test "wide and narrow integers share the C implementation" {
    inline for (.{ u1, u7, i7, u128, i128, u257, i257 }) |T| {
        var out: [40]u8 = undefined;
        inline for (.{ std.math.minInt(T), std.math.maxInt(T) }) |v| {
            if (@typeInfo(T).int.signedness == .signed) try t.expectEqual(v, e.varint.unzigzag(T, e.varint.zigzag(T, v)));
            const n = try e.varint.encode(T, &out, v);
            try t.expectEqual(v, (try e.varint.decode(T, out[0..n])).value);
        }
    }
    var out: [1]u8 = undefined;
    try t.expectError(error.Overflow, e.varint.decode(u1, &.{2}));
    try t.expectEqual(@as(usize, 1), try e.varint.encode(i7, &out, -1));
}
test "quantization matches the original frozen wire format" {
    const data = @embedFile("legacy_quantize.bin");
    var r = e.read(data, .little);
    try r.expectBytes("FXEQ");
    for (0..1024) |_| {
        const bits: u16 = @intCast(try r.take(u32));
        const scalar = try r.take(f32);
        var v: [4]f32 = undefined;
        for (&v) |*x| x.* = try r.take(f32);
        try t.expectEqual(try r.take(u32), e.quantize.Range.init(-2, 2, bits).encode(scalar));
        try t.expectEqual(try r.take(u32), e.quantize.angle(bits).encode(scalar));
        const n = e.quantize.normal(bits).encode(v[0..3].*);
        try t.expectEqual(try r.take(u32), n.x);
        try t.expectEqual(try r.take(u32), n.y);
        const q = e.quantize.rotation(bits).encode(v);
        try t.expectEqual(try r.take(u32), q.largest);
        for (q.values) |x| try t.expectEqual(try r.take(u32), x);
    }
    try t.expect(r.isAtEnd());
}
test "C and comptime quantization agree" {
    inline for (.{ 8, 16, 24 }) |bits| {
        const range = comptime e.quantize.Range.init(-2, 2, bits);
        const angle = comptime e.quantize.angle(bits);
        const normal = comptime e.quantize.normal(bits);
        const rotation = comptime e.quantize.rotation(bits);
        const v = [4]f32{ 0.183, 0.365, 0.548, 0.730 };
        try t.expectEqual(comptime range.encode(1.25), range.encode(1.25));
        try t.expectEqual(comptime angle.encode(-3.25), angle.encode(-3.25));
        try t.expectEqualDeep(comptime normal.encode(v[0..3].*), normal.encode(v[0..3].*));
        try t.expectEqualDeep(comptime rotation.encode(v), rotation.encode(v));
    }
    const range = e.quantize.unit(32);
    try t.expectEqual(std.math.maxInt(u32), range.encode(1));
    try t.expectEqual(std.math.maxInt(u32), comptime e.quantize.unit(32).encode(1));
}
test "incomplete base64 padding is rejected at run time and compile time" {
    var out: [4]u8 = undefined;
    try t.expectError(error.InvalidPadding, e.base64.decode(&out, "Zg=", .{}));
    const status = comptime blk: {
        var buf: [4]u8 = undefined;
        _ = e.base64.decode(&buf, "Zg=", .{}) catch |err| break :blk err;
        @compileError("must reject partial padding");
    };
    try t.expectEqual(error.InvalidPadding, status);
}
