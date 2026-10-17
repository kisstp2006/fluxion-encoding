// SPDX-License-Identifier: CC0-1.0
pub const api = @cImport({
    @cInclude("fluxion_encoding.h");
});
pub fn base64Encode(o: anytype) api.fxe_base64_encode_options {
    return .{ .url_safe = @intFromBool(o.alphabet == .url_safe), .padding = @intFromBool(o.padding), .line_length = o.line_length, .line_ending = o.line_ending.ptr, .line_ending_length = o.line_ending.len };
}
pub fn base64Decode(o: anytype) api.fxe_base64_decode_options {
    return .{ .url_safe = @intFromBool(o.alphabet == .url_safe), .padding = switch (o.padding) {
        .optional => 0,
        .require => 1,
        .forbid => 2,
    }, .ignore_whitespace = @intFromBool(o.ignore_whitespace), .canonical = @intFromBool(o.canonical) };
}
pub fn hexEncode(o: anytype) api.fxe_hex_encode_options {
    return .{ .upper = @intFromBool(o.case == .upper), .separator = o.separator.ptr, .separator_length = o.separator.len };
}
pub fn hexDecode(o: anytype) api.fxe_hex_decode_options {
    return .{ .ignore_whitespace = @intFromBool(o.ignore_whitespace), .separators = o.separators.ptr, .separators_length = o.separators.len };
}
pub fn dumpOptions(o: anytype) api.fxe_dump_options {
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
