// SPDX-License-Identifier: MIT OR Apache-2.0

//! Encoding and decoding, timed, on bytes and values made here from a fixed
//! seed.
//!
//!   zig build bench                          timings, printed
//!   zig build bench -- --out encoding.json   and written as fluxion-bench-v1
//!   zig build bench -- --only base64         only the cases whose name has "base64"
//!   zig build bench -- --rounds 15           more rounds (default 9, --quick 5)
//!
//! Base64 and hex both ways, on short tokens (a batch of 1024 per operation)
//! and on a large blob (an embedded buffer in a glTF, a save file); varints;
//! binary records written and read in a fixed byte order; bit-packed fields;
//! and the quantisers a network snapshot sends normals and rotations with.

const std = @import("std");
const builtin = @import("builtin");
const enc = @import("fluxion_encoding");

const Allocator = std.mem.Allocator;
const Io = std.Io;

const lib_name = "encoding";

const batch = 1024;
const value_count = 4096;

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var bench = try Bench.fromArgs(init, lib_name);

    var prng = std.Random.DefaultPrng.init(0x5eed_e4c0);
    const random = prng.random();

    // ------------------------------------------------------------- base64, hex
    // Thirty-two byte tokens (a hash, a key, an id) and a 1 MiB blob.
    const token_len = 32;
    const tokens = try arena.alloc(u8, batch * token_len);
    random.bytes(tokens);
    const blob = try arena.alloc(u8, 1024 * 1024);
    random.bytes(blob);

    const Coding = struct { source: []const u8, piece: usize, out: []u8 };
    const base64_tokens_text = try arena.alloc(u8, batch * enc.base64.encodedLen(token_len, .{}));
    const base64_blob_text = try arena.alloc(u8, enc.base64.encodedLen(blob.len, .{}));
    _ = try enc.base64.encode(base64_blob_text, blob, .{});
    for (0..batch) |index| _ = try enc.base64.encode(base64_tokens_text[index * 44 ..][0..44], tokens[index * token_len ..][0..token_len], .{});
    const hex_tokens_text = try arena.alloc(u8, batch * token_len * 2);
    const hex_blob_text = try arena.alloc(u8, blob.len * 2);
    _ = try enc.hex.encode(hex_blob_text, blob, .{});
    for (0..batch) |index| _ = try enc.hex.encode(hex_tokens_text[index * 64 ..][0..64], tokens[index * token_len ..][0..token_len], .{});
    const scratch = try arena.alloc(u8, 4 * blob.len);

    // `bytes` is always the raw side, so GB/s compares across directions.
    try bench.run("base64-encode-32b-x1024", .{ .items = batch, .bytes = tokens.len }, Coding{ .source = tokens, .piece = token_len, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            var offset: usize = 0;
            while (offset < input.source.len) : (offset += input.piece) std.mem.doNotOptimizeAway((try enc.base64.encode(input.out[offset * 2 ..], input.source[offset..][0..input.piece], .{})).len);
        }
    }.operation);
    try bench.run("base64-decode-32b-x1024", .{ .items = batch, .bytes = tokens.len }, Coding{ .source = base64_tokens_text, .piece = 44, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            var offset: usize = 0;
            while (offset < input.source.len) : (offset += input.piece) std.mem.doNotOptimizeAway((try enc.base64.decode(input.out[offset..], input.source[offset..][0..input.piece], .{})).len);
        }
    }.operation);
    try bench.run("base64-encode-1m", .{ .bytes = blob.len }, Coding{ .source = blob, .piece = blob.len, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            std.mem.doNotOptimizeAway((try enc.base64.encode(input.out, input.source, .{})).len);
        }
    }.operation);
    try bench.run("base64-decode-1m", .{ .bytes = blob.len }, Coding{ .source = base64_blob_text, .piece = base64_blob_text.len, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            std.mem.doNotOptimizeAway((try enc.base64.decode(input.out, input.source, .{})).len);
        }
    }.operation);
    // PEM-style: 64-character lines in, whitespace skipped on the way back.
    const pem_text = try enc.base64.encodeAlloc(arena, blob, .{ .line_length = 64 });
    try bench.run("base64-decode-lines-ignore-whitespace-1m", .{ .bytes = blob.len }, Coding{ .source = pem_text, .piece = pem_text.len, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            std.mem.doNotOptimizeAway((try enc.base64.decode(input.out, input.source, .{ .ignore_whitespace = true })).len);
        }
    }.operation);
    try bench.run("hex-encode-32b-x1024", .{ .items = batch, .bytes = tokens.len }, Coding{ .source = tokens, .piece = token_len, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            var offset: usize = 0;
            while (offset < input.source.len) : (offset += input.piece) std.mem.doNotOptimizeAway((try enc.hex.encode(input.out[offset * 2 ..], input.source[offset..][0..input.piece], .{})).len);
        }
    }.operation);
    try bench.run("hex-decode-32b-x1024", .{ .items = batch, .bytes = tokens.len }, Coding{ .source = hex_tokens_text, .piece = 64, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            var offset: usize = 0;
            while (offset < input.source.len) : (offset += input.piece) std.mem.doNotOptimizeAway((try enc.hex.decode(input.out[offset..], input.source[offset..][0..input.piece], .{})).len);
        }
    }.operation);
    try bench.run("hex-encode-1m", .{ .bytes = blob.len }, Coding{ .source = blob, .piece = blob.len, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            std.mem.doNotOptimizeAway((try enc.hex.encode(input.out, input.source, .{})).len);
        }
    }.operation);
    try bench.run("hex-decode-1m", .{ .bytes = blob.len }, Coding{ .source = hex_blob_text, .piece = hex_blob_text.len, .out = scratch }, struct {
        fn operation(input: Coding) !void {
            std.mem.doNotOptimizeAway((try enc.hex.decode(input.out, input.source, .{})).len);
        }
    }.operation);

    // ------------------------------------------------------------- varints
    // Sizes as they come: mostly small counts and ids, some large.
    const integers = try arena.alloc(i64, value_count);
    for (integers) |*integer| {
        const magnitude_bits = random.intRangeAtMost(u6, 0, if (random.uintLessThan(u32, 8) == 0) 62 else 14);
        const magnitude: i64 = @intCast(random.int(u64) >> (63 - magnitude_bits) >> 1);
        integer.* = if (random.boolean()) magnitude else -magnitude;
    }
    const varint_bytes = try arena.alloc(u8, value_count * enc.varint.maxLen(u64));
    var varint_len: usize = 0;
    for (integers) |integer| varint_len += try enc.varint.encode(u64, varint_bytes[varint_len..], enc.varint.zigzag(i64, integer));
    const Varints = struct { values: []const i64, bytes: []u8, encoded: []const u8 };
    const varints: Varints = .{ .values = integers, .bytes = scratch, .encoded = varint_bytes[0..varint_len] };
    try bench.run("varint-zigzag-encode-x4096", .{ .items = value_count, .bytes = varint_len }, varints, struct {
        fn operation(input: Varints) !void {
            var offset: usize = 0;
            for (input.values) |value| offset += try enc.varint.encode(u64, input.bytes[offset..], enc.varint.zigzag(i64, value));
            std.mem.doNotOptimizeAway(offset);
        }
    }.operation);
    try bench.run("varint-zigzag-decode-x4096", .{ .items = value_count, .bytes = varint_len }, varints, struct {
        fn operation(input: Varints) !void {
            var offset: usize = 0;
            var sum: i64 = 0;
            while (offset < input.encoded.len) {
                const decoded = try enc.varint.decode(u64, input.encoded[offset..]);
                sum +%= enc.varint.unzigzag(i64, decoded.value);
                offset += decoded.len;
            }
            std.mem.doNotOptimizeAway(sum);
        }
    }.operation);

    // ------------------------------------------------------------- records
    // A saved entity: id, kind, position, health, name length, a varint count.
    const entities = try arena.alloc(Entity, value_count);
    for (entities, 0..) |*entity, index| entity.* = .{
        .id = random.int(u64),
        .kind = random.int(u16),
        .position = .{ random.float(f32) * 1000, random.float(f32) * 100, random.float(f32) * 1000 },
        .health = random.float(f32),
        .children = @intCast(index % 37),
    };
    const record_bytes = try arena.alloc(u8, value_count * 64);
    var record_writer = enc.write(record_bytes, .little);
    for (entities) |entity| try writeEntity(&record_writer, entity);
    const records_len = record_writer.written().len;
    const Records = struct { entities: []const Entity, out: []u8, encoded: []const u8 };
    const records: Records = .{ .entities = entities, .out = scratch, .encoded = record_bytes[0..records_len] };
    try bench.run("record-write-little-x4096", .{ .items = value_count, .bytes = records_len }, records, struct {
        fn operation(input: Records) !void {
            var writer = enc.write(input.out, .little);
            for (input.entities) |entity| try writeEntity(&writer, entity);
            std.mem.doNotOptimizeAway(writer.written().len);
        }
    }.operation);
    try bench.run("record-read-little-x4096", .{ .items = value_count, .bytes = records_len }, records, struct {
        fn operation(input: Records) !void {
            var reader = enc.read(input.encoded, .little);
            var sum: f32 = 0;
            while (!reader.isAtEnd()) sum += (try readEntity(&reader)).health;
            std.mem.doNotOptimizeAway(sum);
        }
    }.operation);
    try bench.run("record-write-big-x4096", .{ .items = value_count, .bytes = records_len }, records, struct {
        fn operation(input: Records) !void {
            var writer = enc.write(input.out, .big);
            for (input.entities) |entity| try writeEntity(&writer, entity);
            std.mem.doNotOptimizeAway(writer.written().len);
        }
    }.operation);

    // ------------------------------------------------------------- bits
    // Nine-bit fields, as packed into a network message.
    const small_values = try arena.alloc(u16, value_count);
    for (small_values) |*value| value.* = random.uintLessThan(u16, 512);
    const packed_len = enc.bits.byteLen(value_count * 9);
    const packed_bytes = try arena.alloc(u8, packed_len);
    var packer = enc.writeBits(packed_bytes);
    for (small_values) |value| try packer.put(u16, value, 9);
    const Packing = struct { values: []const u16, out: []u8, encoded: []const u8 };
    const packing: Packing = .{ .values = small_values, .out = scratch, .encoded = packed_bytes };
    try bench.run("bits-put-9bit-x4096", .{ .items = value_count, .bytes = packed_len }, packing, struct {
        fn operation(input: Packing) !void {
            var writer = enc.writeBits(input.out);
            for (input.values) |value| try writer.put(u16, value, 9);
            std.mem.doNotOptimizeAway(writer.bitsWritten());
        }
    }.operation);
    try bench.run("bits-take-9bit-x4096", .{ .items = value_count, .bytes = packed_len }, packing, struct {
        fn operation(input: Packing) !void {
            var reader = enc.readBits(input.encoded);
            var sum: u64 = 0;
            for (0..input.values.len) |_| sum += try reader.take(u16, 9);
            std.mem.doNotOptimizeAway(sum);
        }
    }.operation);

    // ------------------------------------------------------------- quantise
    const normals = try arena.alloc([3]f32, value_count);
    for (normals) |*normal| normal.* = unitVector(random);
    const rotations = try arena.alloc([4]f32, value_count);
    for (rotations) |*rotation| {
        const axis = unitVector(random);
        const half_angle = random.float(f32) * std.math.pi;
        rotation.* = .{ axis[0] * @sin(half_angle), axis[1] * @sin(half_angle), axis[2] * @sin(half_angle), @cos(half_angle) };
    }
    const normal_codec = enc.quantize.normal(12);
    const rotation_codec = enc.quantize.rotation(9);
    const encoded_normals = try arena.alloc(enc.quantize.Normal, value_count);
    for (encoded_normals, normals) |*encoded, normal| encoded.* = normal_codec.encode(normal);
    const encoded_rotations = try arena.alloc(enc.quantize.Rotation, value_count);
    for (encoded_rotations, rotations) |*encoded, rotation| encoded.* = rotation_codec.encode(rotation);

    try bench.run("quantize-normal-octahedral-12bit-encode-x4096", .{ .items = value_count }, normals, struct {
        fn operation(values: []const [3]f32) void {
            const codec = enc.quantize.normal(12);
            for (values) |value| std.mem.doNotOptimizeAway(codec.encode(value));
        }
    }.operation);
    try bench.run("quantize-normal-octahedral-12bit-decode-x4096", .{ .items = value_count }, encoded_normals, struct {
        fn operation(values: []const enc.quantize.Normal) void {
            const codec = enc.quantize.normal(12);
            for (values) |value| std.mem.doNotOptimizeAway(codec.decode(value));
        }
    }.operation);
    try bench.run("quantize-rotation-smallest-three-9bit-encode-x4096", .{ .items = value_count }, rotations, struct {
        fn operation(values: []const [4]f32) void {
            const codec = enc.quantize.rotation(9);
            for (values) |value| std.mem.doNotOptimizeAway(codec.encode(value));
        }
    }.operation);
    try bench.run("quantize-rotation-smallest-three-9bit-decode-x4096", .{ .items = value_count }, encoded_rotations, struct {
        fn operation(values: []const enc.quantize.Rotation) void {
            const codec = enc.quantize.rotation(9);
            for (values) |value| std.mem.doNotOptimizeAway(codec.decode(value));
        }
    }.operation);

    try bench.finish();
}

const Entity = struct { id: u64, kind: u16, position: [3]f32, health: f32, children: u32 };

fn writeEntity(writer: *enc.Writer, entity: Entity) !void {
    try writer.put(u64, entity.id);
    try writer.put(u16, entity.kind);
    for (entity.position) |coordinate| try writer.put(f32, coordinate);
    try writer.put(f32, entity.health);
    try writer.putVarint(u32, entity.children);
}

fn readEntity(reader: *enc.Reader) !Entity {
    return .{
        .id = try reader.take(u64),
        .kind = try reader.take(u16),
        .position = .{ try reader.take(f32), try reader.take(f32), try reader.take(f32) },
        .health = try reader.take(f32),
        .children = try reader.takeVarint(u32),
    };
}

fn unitVector(random: std.Random) [3]f32 {
    while (true) {
        const candidate = [3]f32{ random.float(f32) * 2 - 1, random.float(f32) * 2 - 1, random.float(f32) * 2 - 1 };
        const length_squared = candidate[0] * candidate[0] + candidate[1] * candidate[1] + candidate[2] * candidate[2];
        if (length_squared > 0.01 and length_squared <= 1) {
            const length = @sqrt(length_squared);
            return .{ candidate[0] / length, candidate[1] / length, candidate[2] / length };
        }
    }
}

// -------------------------------------------------------------------------
// The timing harness: the same in every Fluxion library's bench.
// -------------------------------------------------------------------------

/// How much one operation does, for the throughput figures.
const Work = struct {
    /// Bytes read or written per operation; gives GB/s when non-zero.
    bytes: u64 = 0,
    /// Things done per operation (keys hashed, vectors transformed); gives
    /// ns per item and items a second when more than one.
    items: u64 = 1,
    /// Further figures of the case's own, written into `extra` as they are.
    extra: []const Extra = &.{},
};

const Extra = struct { key: []const u8, value: f64 };

const Result = struct {
    case: []const u8,
    ns_median: f64,
    ns_p95: f64,
    iters: u64,
    work: Work,
};

const Bench = struct {
    lib: []const u8,
    gpa: Allocator,
    arena: Allocator,
    io: Io,
    rounds: usize,
    only: ?[]const u8,
    out_path: ?[]const u8,
    stdout: Io.File.Writer,
    stdout_buffer: [4096]u8,
    results: std.ArrayList(Result),

    const max_rounds = 64;
    const round_target_ns: u64 = 30 * std.time.ns_per_ms;

    fn fromArgs(init: std.process.Init, lib: []const u8) !*Bench {
        const arena = init.arena.allocator();
        const args = try init.minimal.args.toSlice(arena);
        const bench = try arena.create(Bench);
        bench.* = .{
            .lib = lib,
            .gpa = init.gpa,
            .arena = arena,
            .io = init.io,
            .rounds = 9,
            .only = null,
            .out_path = null,
            .stdout = undefined,
            .stdout_buffer = undefined,
            .results = .empty,
        };
        bench.stdout = .init(.stdout(), init.io, &bench.stdout_buffer);
        var index: usize = 1;
        while (index < args.len) : (index += 1) {
            const argument = args[index];
            const value = if (index + 1 < args.len) args[index + 1] else "";
            if (std.mem.eql(u8, argument, "--out")) {
                bench.out_path = value;
                index += 1;
            } else if (std.mem.eql(u8, argument, "--only")) {
                bench.only = value;
                index += 1;
            } else if (std.mem.eql(u8, argument, "--rounds")) {
                bench.rounds = std.math.clamp(try std.fmt.parseInt(usize, value, 10), 1, max_rounds);
                index += 1;
            } else if (std.mem.eql(u8, argument, "--quick")) {
                bench.rounds = 5;
            } else {
                std.debug.print("unknown argument: {s}\n", .{argument});
                return error.BadArgument;
            }
        }
        try bench.writer().print("{s:<44}{s:>12}{s:>12}{s:>9}{s:>12}\n", .{ "case", "median", "p95", "spread", "throughput" });
        return bench;
    }

    fn writer(bench: *Bench) *Io.Writer {
        return &bench.stdout.interface;
    }

    fn nanosSince(bench: *Bench, start: Io.Timestamp) u64 {
        const elapsed = start.durationTo(Io.Timestamp.now(bench.io, .awake));
        return @intCast(@max(elapsed.nanoseconds, 0));
    }

    /// Times `operation(context)`: each round repeats it until the round
    /// takes at least 30 ms, and the result is the time of one operation.
    fn run(bench: *Bench, name: []const u8, work: Work, context: anytype, comptime operation: anytype) !void {
        if (bench.only) |filter| if (std.mem.indexOf(u8, name, filter) == null) return;

        // Warm up, then double the repetitions until a batch is long enough
        // to time, and scale that up to a round.
        var repetitions: u64 = 1;
        while (true) {
            const start = Io.Timestamp.now(bench.io, .awake);
            for (0..repetitions) |_| try call(operation, context);
            const elapsed = bench.nanosSince(start);
            if (elapsed >= round_target_ns / 16) {
                repetitions = @max(1, (repetitions * round_target_ns + elapsed - 1) / elapsed);
                break;
            }
            repetitions *= 2;
        }

        var samples: [max_rounds]f64 = undefined;
        for (samples[0..bench.rounds]) |*sample| {
            const start = Io.Timestamp.now(bench.io, .awake);
            for (0..repetitions) |_| try call(operation, context);
            sample.* = @as(f64, @floatFromInt(bench.nanosSince(start))) / @as(f64, @floatFromInt(repetitions));
        }
        const sorted = samples[0..bench.rounds];
        std.mem.sort(f64, sorted, {}, std.sort.asc(f64));
        const p95_index = @min(sorted.len - 1, (sorted.len * 95 + 99) / 100 - 1);
        // A floor of a picosecond keeps the rates finite.
        const result: Result = .{
            .case = name,
            .ns_median = @max(sorted[sorted.len / 2], 1e-3),
            .ns_p95 = @max(sorted[p95_index], 1e-3),
            .iters = repetitions * bench.rounds,
            .work = work,
        };
        try bench.results.append(bench.arena, result);
        try bench.print(result);
    }

    /// Adds figures measured after the fact (how fragmented a heap ended up)
    /// to the case just run; nothing when `--only` skipped it.
    fn annotateLast(bench: *Bench, name: []const u8, extra: []const Extra) !void {
        if (bench.results.items.len == 0) return;
        const last = &bench.results.items[bench.results.items.len - 1];
        if (!std.mem.eql(u8, last.case, name)) return;
        const joined = try bench.arena.alloc(Extra, last.work.extra.len + extra.len);
        @memcpy(joined[0..last.work.extra.len], last.work.extra);
        @memcpy(joined[last.work.extra.len..], extra);
        last.work.extra = joined;
        for (extra) |figure| try bench.writer().print("{s:<44}{s} = {d:.4}\n", .{ "", figure.key, figure.value });
        try bench.writer().flush();
    }

    fn call(comptime operation: anytype, context: anytype) !void {
        const ReturnType = @typeInfo(@TypeOf(operation)).@"fn".return_type.?;
        if (@typeInfo(ReturnType) == .error_union) {
            try operation(context);
        } else {
            operation(context);
        }
    }

    fn print(bench: *Bench, result: Result) !void {
        const out = bench.writer();
        try out.print("{s:<44}{d:>9.3} us{d:>9.3} us{d:>8.1}%", .{
            result.case, result.ns_median / 1e3, result.ns_p95 / 1e3, spreadPercent(result),
        });
        if (result.work.bytes > 0) {
            try out.print("{d:>8.2} GB/s", .{gigabytesPerSecond(result)});
        } else if (result.work.items > 1) {
            try out.print("{d:>8.2} ns/item", .{result.ns_median / @as(f64, @floatFromInt(result.work.items))});
        } else {
            try out.print("{d:>8.2} Mop/s", .{1e3 / result.ns_median});
        }
        try out.writeAll("\n");
        try out.flush();
    }

    fn spreadPercent(result: Result) f64 {
        return if (result.ns_median > 0) 100 * (result.ns_p95 - result.ns_median) / result.ns_median else 0;
    }

    fn gigabytesPerSecond(result: Result) f64 {
        return @as(f64, @floatFromInt(result.work.bytes)) / result.ns_median;
    }

    fn finish(bench: *Bench) !void {
        defer bench.writer().flush() catch {};
        const path = bench.out_path orelse return;
        var json: Io.Writer.Allocating = .init(bench.gpa);
        defer json.deinit();
        const w = &json.writer;
        try w.print("{{\"schema\": \"fluxion-bench-v1\", \"lib\": \"{s}\", \"machine\": {{\"cpu\": \"{s}\", \"arch\": \"{s}\", \"os\": \"{s}\"}}, \"optimize\": \"{s}\", \"rounds\": {d},\n \"results\": [\n", .{
            bench.lib, builtin.cpu.model.name, @tagName(builtin.cpu.arch), @tagName(builtin.os.tag), @tagName(builtin.mode), bench.rounds,
        });
        for (bench.results.items, 0..) |result, index| {
            const items: f64 = @floatFromInt(result.work.items);
            try w.print("  {{\"lib\": \"{s}\", \"case\": \"{s}\", \"better\": \"lower\", \"ns_median\": {d}, \"ns_p95\": {d}, \"bytes\": {d}, \"iters\": {d}, \"extra\": {{\"spread_pct\": {d:.2}, \"ns_per_op\": {d:.3}, \"ops_per_s\": {d:.1}", .{
                bench.lib,                                         result.case,
                @as(u64, @intFromFloat(@round(result.ns_median))), @as(u64, @intFromFloat(@round(result.ns_p95))),
                result.work.bytes,                                 result.iters,
                spreadPercent(result),                             result.ns_median,
                1e9 / result.ns_median,
            });
            if (result.work.bytes > 0) try w.print(", \"gb_per_s\": {d:.3}", .{gigabytesPerSecond(result)});
            if (result.work.items > 1) try w.print(", \"items\": {d}, \"ns_per_item\": {d:.3}, \"items_per_s\": {d:.1}", .{
                result.work.items, result.ns_median / items, 1e9 * items / result.ns_median,
            });
            for (result.work.extra) |extra| try w.print(", \"{s}\": {d:.4}", .{ extra.key, extra.value });
            try w.print("}}}}{s}\n", .{if (index + 1 < bench.results.items.len) "," else ""});
        }
        try w.writeAll(" ]}\n");
        try Io.Dir.cwd().writeFile(bench.io, .{ .sub_path = path, .data = json.written() });
        try bench.writer().print("wrote {s}\n", .{path});
    }
};
