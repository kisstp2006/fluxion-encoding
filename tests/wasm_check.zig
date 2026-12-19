// SPDX-License-Identifier: MIT OR Apache-2.0
//! What `zig build test` builds for wasm32-freestanding and never runs: the
//! library as a browser build has it, with no C library under it, so that a
//! call into the C that has nothing to link against there fails the suite.
const encoding = @import("fluxion_encoding");

var out: [256]u8 = undefined;

export fn check(bytes: [*]const u8, len: usize, value: f32) u64 {
    const data = bytes[0..@min(len, 64)];
    const as_base64 = encoding.base64.encode(&out, data, .{}) catch return 0;
    const as_hex = encoding.hex.encode(out[as_base64.len..], data, .{}) catch return 1;
    const range = encoding.quantize.Range.init(-1, 1, 12);
    const angle = encoding.quantize.Angle.init(10);
    const codec = encoding.quantize.normal(16);
    const n = codec.encode(.{ value, 1 - value, 0.5 });
    const back = codec.decode(n);
    return as_base64.len + as_hex.len + range.encode(value) + angle.encode(value) + @as(u64, @intFromFloat(@abs(back[0]) * 1000)) +
        @as(u64, @intFromFloat(@abs(range.decode(7)) * 1000));
}
