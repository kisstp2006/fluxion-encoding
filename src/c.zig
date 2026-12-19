// SPDX-License-Identifier: MIT OR Apache-2.0
pub const api = @import("c_api");
/// The word-sized routines the header defines inline (endian, zigzag, 64-bit
/// varints, bit fields). An optimised build calls the translated copy, which
/// inlines; a debug build would run that copy unoptimised, so it calls the C
/// library's exported copy instead, which is built optimised whatever the mode.
pub const word = if (@import("builtin").mode == .debug) struct {
    pub extern fn fx_encoding_endian_swap(bytes: [*c]u8, width: usize) c_int;
    pub extern fn fx_encoding_endian_read(raw: [*c]u8, width: usize, bytes: [*c]const u8, length: usize, offset: usize, order: u32) c_int;
    pub extern fn fx_encoding_endian_write(out: [*c]u8, capacity: usize, offset: usize, raw: [*c]const u8, width: usize, order: u32) c_int;
    pub extern fn fx_encoding_zigzag(raw: u64, bits: u32) u64;
    pub extern fn fx_encoding_unzigzag(value: u64, bits: u32) u64;
    pub extern fn fx_encoding_varint_encoded_len_u64(value: u64) usize;
    pub extern fn fx_encoding_varint_encode_u64(out: [*c]u8, capacity: usize, value: u64, written: [*c]usize) c_int;
    pub extern fn fx_encoding_varint_decode_u64(value: [*c]u64, bits: u32, bytes: [*c]const u8, length: usize, consumed: [*c]usize) c_int;
    pub extern fn fx_encoding_bits_write(out: [*c]u8, capacity: usize, cursor: [*c]usize, value: u64, count: u32) c_int;
    pub extern fn fx_encoding_bits_read(bytes: [*c]const u8, length: usize, cursor: [*c]usize, count: u32, value: [*c]u64) c_int;
    pub extern fn fx_encoding_bits_needed(maximum: u64) u32;
} else api;
pub fn base64Encode(o: anytype) api.fx_encoding_base64_encode_options {
    return .{ .url_safe = @intFromBool(o.alphabet == .url_safe), .padding = @intFromBool(o.padding), .line_length = o.line_length, .line_ending = o.line_ending.ptr, .line_ending_length = o.line_ending.len };
}
pub fn base64Decode(o: anytype) api.fx_encoding_base64_decode_options {
    return .{ .url_safe = @intFromBool(o.alphabet == .url_safe), .padding = switch (o.padding) {
        .optional => 0,
        .require => 1,
        .forbid => 2,
    }, .ignore_whitespace = @intFromBool(o.ignore_whitespace), .canonical = @intFromBool(o.canonical) };
}
pub fn hexEncode(o: anytype) api.fx_encoding_hex_encode_options {
    return .{ .upper = @intFromBool(o.case == .upper), .separator = o.separator.ptr, .separator_length = o.separator.len };
}
pub fn hexDecode(o: anytype) api.fx_encoding_hex_decode_options {
    return .{ .ignore_whitespace = @intFromBool(o.ignore_whitespace), .separators = o.separators.ptr, .separators_length = o.separators.len };
}
pub fn dumpOptions(o: anytype) api.fx_encoding_dump_options {
    return .{ .columns = o.columns, .base_offset = o.base_offset, .show_offset = @intFromBool(o.show_offset), .show_ascii = @intFromBool(o.show_ascii), .upper = @intFromBool(o.case == .upper) };
}
pub fn stream(out: anytype, bytes: []const u8, options: anytype, comptime function: anytype) @typeInfo(@TypeOf(out.writeAll(""))).error_union.error_set!void {
    const Error = @typeInfo(@TypeOf(out.writeAll(""))).error_union.error_set;
    const Context = struct {
        output: @TypeOf(out),
        failure: ?Error = null,
        fn write(raw: ?*anyopaque, p: [*c]const u8, n: usize) callconv(.c) c_int {
            const self: *@This() = @ptrCast(@alignCast(raw.?));
            self.output.writeAll(p[0..n]) catch |err| {
                self.failure = err;
                return 1;
            };
            return 0;
        }
    };
    var ctx: Context = .{ .output = out };
    const rc = function(Context.write, &ctx, bytes.ptr, bytes.len, &options);
    if (ctx.failure) |err| return err;
    if (rc != 0) @panic("invalid encoding options or output size overflow");
}
/// Encode into a `sink.Buffer` with one call of the C encoder; it fills what
/// fits, as writing a character at a time would, and says if that was not all.
pub fn encodeStatus(comptime function: anytype, out: anytype, bytes: []const u8, options: anytype) error{NoSpaceLeft}!void {
    var n: usize = 0;
    const status = function(out.out[out.len..].ptr, out.out.len - out.len, bytes.ptr, bytes.len, options, &n);
    out.len += n;
    switch (status) {
        0 => {},
        1 => return error.NoSpaceLeft,
        else => @panic("invalid encoding options or output size overflow"),
    }
}
pub const DecodeError = error{ InvalidCharacter, InvalidPadding, Truncated, NonCanonical, OddLength, NoSpaceLeft };
pub fn decodeStatus(status: c_int) DecodeError!void {
    return switch (status) {
        0 => {},
        1 => error.NoSpaceLeft,
        2 => error.InvalidCharacter,
        3 => error.InvalidPadding,
        4 => error.Truncated,
        5 => error.NonCanonical,
        6 => error.OddLength,
        else => unreachable,
    };
}
