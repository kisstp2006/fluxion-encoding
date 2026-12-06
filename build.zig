// SPDX-License-Identifier: CC0-1.0

const std = @import("std");
const Platform = @import("tools/platform.zig").Platform;

pub fn build(b: *std.Build) void {
    const target = Platform.target(b);
    const platform = Platform.init(b, target);
    const optimize = b.standardOptimizeOption(.{});

    // The importable module. Consumers do:
    //   const enc = @import("fluxion_encoding");
    const mod = b.addModule("fluxion_encoding", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = target.result.os.tag != .freestanding,
    });

    mod.addIncludePath(b.path("include"));
    mod.addImport("c_api", cApi(b, target, optimize));
    // What the C takes from the C library where there is none: wasm32-freestanding.
    if (target.result.os.tag == .freestanding) mod.addIncludePath(b.path("native/freestanding"));
    mod.addCSourceFile(.{ .file = b.path("native/fluxion_encoding.c"), .flags = coreFlags(optimize, false) });
    if (target.result.os.tag != .freestanding) mod.linkSystemLibrary("m", .{});

    // zig build test
    const tests = b.addTest(.{
        .name = "fluxion-encoding-tests",
        .root_module = mod,
    });
    platform.apply(b, tests, false);
    const run_tests = b.addRunArtifact(tests);
    const zig_bins = b.step("test-zig-bin", "Compile Zig API tests without running");
    zig_bins.dependOn(&b.addInstallArtifact(tests, .{ .dest_dir = .{ .override = .{ .custom = "test" } } }).step);
    const test_step = b.step("test", "Run the library test suite");
    test_step.dependOn(&run_tests.step);

    // zig build example
    const example_mod = b.createModule(.{
        .root_source_file = b.path("examples/demo.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "fluxion_encoding", .module = mod }},
    });
    const example = b.addExecutable(.{
        .name = "fluxion-encoding-demo",
        .root_module = example_mod,
    });
    platform.apply(b, example, false);
    if (!target.result.cpu.arch.isWasm()) b.installArtifact(example);

    const run_example = b.addRunArtifact(example);
    run_example.step.dependOn(b.getInstallStep());
    const example_step = b.step("example", "Build and run the demo program");
    example_step.dependOn(&run_example.step);

    const compatibility = b.createModule(.{ .root_source_file = b.path("tests/zig_compat.zig"), .target = target, .optimize = optimize, .imports = &.{.{ .name = "fluxion_encoding", .module = mod }} });
    const compat_tests = b.addTest(.{ .name = "encoding-compat-tests", .root_module = compatibility });
    platform.apply(b, compat_tests, false);
    zig_bins.dependOn(&b.addInstallArtifact(compat_tests, .{ .dest_dir = .{ .override = .{ .custom = "test" } } }).step);
    test_step.dependOn(&b.addRunArtifact(compat_tests).step);
    addNative(b, target, optimize, test_step, platform);

    // zig build bench [-- --out encoding.json]: base64, hex, varints, records,
    // bits and quantisers timed on data made from a fixed seed. Always
    // optimised, the C core included: a debug build's timings say nothing.
    const bench_optimize: std.lang.Optimize = if (optimize == .debug) .fast else optimize;
    const bench_lib = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = bench_optimize,
        .link_libc = target.result.os.tag != .freestanding,
    });
    bench_lib.addIncludePath(b.path("include"));
    bench_lib.addImport("c_api", cApi(b, target, bench_optimize));
    bench_lib.addCSourceFile(.{ .file = b.path("native/fluxion_encoding.c"), .flags = &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-ffp-contract=off" } });
    if (target.result.os.tag != .freestanding) bench_lib.linkSystemLibrary("m", .{});
    const bench = b.addExecutable(.{ .name = "fluxion-encoding-bench", .root_module = b.createModule(.{
        .root_source_file = b.path("bench/bench.zig"),
        .target = target,
        .optimize = bench_optimize,
        .imports = &.{.{ .name = "fluxion_encoding", .module = bench_lib }},
    }) });
    platform.apply(b, bench, false);
    const run_bench = b.addRunArtifact(bench);
    run_bench.addPassthruArgs();
    b.step("bench", "Time encoding and decoding").dependOn(&run_bench.step);

    // The library as a browser build has it - wasm32-freestanding, no C
    // library under it - built, linked and never run: see tests/wasm_check.zig.
    const wasm = b.resolveTargetQuery(.{ .cpu_arch = .wasm32, .os_tag = .freestanding });
    const wasm_mod = b.createModule(.{ .root_source_file = b.path("src/root.zig"), .target = wasm, .optimize = .small });
    wasm_mod.addIncludePath(b.path("include"));
    wasm_mod.addIncludePath(b.path("native/freestanding"));
    wasm_mod.addImport("c_api", cApi(b, wasm, .small));
    wasm_mod.addCSourceFile(.{ .file = b.path("native/fluxion_encoding.c"), .flags = coreFlags(optimize, false) });
    const wasm_check = b.addExecutable(.{ .name = "fluxion-encoding-wasm-check", .root_module = b.createModule(.{
        .root_source_file = b.path("tests/wasm_check.zig"),
        .target = wasm,
        .optimize = .small,
        .imports = &.{.{ .name = "fluxion_encoding", .module = wasm_mod }},
    }) });
    wasm_check.entry = .disabled;
    wasm_check.rdynamic = true;
    _ = wasm_check.getEmittedBin();
    test_step.dependOn(&wasm_check.step);
}
/// The C core's compiler flags. A debug build still gets the core optimised:
/// the engine runs debug builds in the editor, and the codecs at -O0 are an
/// order of magnitude slower. Zig puts these flags after its own -O0, so -O2
/// wins; debug info and the sanitizer stay as the mode has them.
fn coreFlags(optimize: std.lang.Optimize, shared: bool) []const []const u8 {
    const debug = optimize == .debug;
    if (shared) return if (debug)
        &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-ffp-contract=off", "-DFX_ENCODING_SHARED", "-DFX_ENCODING_BUILD", "-O2" }
    else
        &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-ffp-contract=off", "-DFX_ENCODING_SHARED", "-DFX_ENCODING_BUILD" };
    return if (debug) &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-ffp-contract=off", "-O2" } else &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-ffp-contract=off" };
}

/// The library's C API as Zig sees it: its header translated, which is what
/// `@cImport` of it was before Zig took that builtin away.
fn cApi(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.lang.Optimize) *std.Build.Module {
    const freestanding = target.result.os.tag == .freestanding;
    const translate = b.addTranslateC(.{
        .root_source_file = b.path("include/fluxion_encoding.h"),
        .target = target,
        .optimize = optimize,
        .link_libc = !freestanding,
    });
    translate.addIncludePath(b.path("include"));
    if (freestanding) translate.addIncludePath(b.path("native/freestanding"));
    return translate.createModule();
}
fn module(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.lang.Optimize, shared: bool) *std.Build.Module {
    const m = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .pic = true });
    m.addIncludePath(b.path("include"));
    m.addCSourceFile(.{ .file = b.path("native/fluxion_encoding.c"), .flags = coreFlags(optimize, shared) });
    if (shared or target.result.cpu.arch.isWasm()) m.linkSystemLibrary("m", .{});
    return m;
}
fn addNative(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.lang.Optimize, all: *std.Build.Step, platform: Platform) void {
    const wasm = target.result.cpu.arch.isWasm();
    const static = b.addLibrary(.{ .name = "fluxion_encoding_static", .linkage = .static, .root_module = module(b, target, optimize, false) });
    platform.apply(b, static, false);
    const binary = if (wasm) b.addExecutable(.{ .name = "fluxion_encoding", .root_module = module(b, target, optimize, false) }) else b.addLibrary(.{ .name = "fluxion_encoding", .linkage = .dynamic, .root_module = module(b, target, optimize, true) });
    if (wasm) {
        binary.entry = .disabled;
        binary.rdynamic = false;
        binary.export_memory = true;
        var symbols: std.ArrayList([]const u8) = .empty;
        var lines = std.mem.splitScalar(u8, @embedFile("include/fluxion_encoding.h"), '\n');
        while (lines.next()) |line| {
            if (std.mem.find(u8, line, " fxe_")) |start| {
                if (std.mem.findScalarPos(u8, line, start, '(')) |end| symbols.append(b.allocator, line[start + 1 .. end]) catch @panic("out of memory");
            }
        }
        symbols.appendSlice(b.allocator, &.{ "fxe_web_alloc", "fxe_web_free" }) catch @panic("out of memory");
        binary.root_module.export_symbol_names = symbols.toOwnedSlice(b.allocator) catch @panic("out of memory");
        binary.root_module.addCSourceFile(.{ .file = b.path("native/web.c"), .flags = &.{"-std=c11"} });
    }
    platform.apply(b, binary, false);
    binary.installHeader(b.path("include/fluxion_encoding.h"), "fluxion_encoding.h");
    binary.installHeader(b.path("include/fluxion_encoding.hpp"), "fluxion_encoding.hpp");
    const install = b.addInstallArtifact(binary, .{});
    const install_static = b.addInstallArtifact(static, .{});
    const native = b.step("native", "Build native libraries or a WebAssembly module and static archive");
    native.dependOn(&install.step);
    native.dependOn(&install_static.step);
    @import("tools/platform.zig").installRuntime(b, binary, native);
    b.getInstallStep().dependOn(&install.step);
    b.getInstallStep().dependOn(&install_static.step);
    if (wasm) {
        const js = b.addInstallFile(b.path("web/fluxion_encoding.mjs"), "web/fluxion_encoding.mjs");
        native.dependOn(&js.step);
        b.getInstallStep().dependOn(&js.step);
    }
    const tests = b.step("test-native", "Run C and C++ integration tests");
    all.dependOn(tests);
    const bins = b.step("test-native-bin", "Compile native tests without running");
    for ([_][]const u8{ "native_c.c", "native_cpp.cpp" }, 0..) |file, i| {
        if (wasm and i == 1) continue;
        const m = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .link_libcpp = i == 1 });
        m.addIncludePath(b.path("include"));
        m.addCSourceFile(.{ .file = b.path(b.fmt("tests/{s}", .{file})), .flags = if (i == 0) &.{ "-std=c11", "-Wall", "-Wextra", "-Werror" } else &.{ "-std=c++20", "-Wall", "-Wextra", "-Werror" } });
        m.linkLibrary(static);
        m.linkSystemLibrary("m", .{});
        const exe = b.addExecutable(.{ .name = if (i == 0) "encoding-c-tests" else "encoding-cpp-tests", .root_module = m });
        platform.apply(b, exe, i == 1);
        const run = b.addRunArtifact(exe);
        run.setCwd(b.path(""));
        tests.dependOn(&run.step);
        bins.dependOn(&b.addInstallArtifact(exe, .{ .dest_dir = .{ .override = .{ .custom = "test" } } }).step);
    }
    const dotnet = b.option([]const u8, "dotnet", "Path to .NET SDK") orelse "dotnet";
    const python = b.option([]const u8, "python", "Python executable for browser compiler discovery") orelse "python3";
    const emcc = b.option([]const u8, "emcc", "Emscripten compiler (defaults to PATH or the .NET wasm-tools workload)");
    const browser = b.addSystemCommand(&.{python});
    browser.addFileArg2(b.path("tools/build_browser.py"), .{});
    browser.addArgs(&.{ "--dotnet", dotnet });
    if (emcc) |path| browser.addArgs(&.{ "--emcc", path });
    browser.addArg("--source");
    browser.addFileArg2(b.path("native/fluxion_encoding.c"), .{});
    browser.addArg("--include");
    browser.addDirectoryArg2(b.path("include"), .{});
    browser.addArg("--output");
    browser.addFileInput(b.path("include/fluxion_encoding.h"));
    browser.addFileInput(b.path("native/encoding_tables.inc"));
    const browser_object = browser.addOutputFileArg2("fluxion_encoding.o", .{});
    b.step("browser-native", "Build the C object for .NET browser-wasm with Emscripten, driven by Zig").dependOn(&b.addInstallFile(browser_object, "browser-wasm/fluxion_encoding.o").step);
    const cpp = b.addSystemCommand(&.{python});
    cpp.addFileArg2(b.path("tools/build_browser.py"), .{});
    cpp.addArgs(&.{ "--dotnet", dotnet });
    if (emcc) |path| cpp.addArgs(&.{ "--emcc", path });
    cpp.addArg("--source");
    cpp.addFileArg2(b.path("native/fluxion_encoding.c"), .{});
    cpp.addArg("--include");
    cpp.addDirectoryArg2(b.path("include"), .{});
    cpp.addArg("--cpp-test");
    cpp.addFileArg2(b.path("tests/native_cpp.cpp"), .{});
    cpp.addArg("--output");
    cpp.addFileInput(b.path("include/fluxion_encoding.h"));
    cpp.addFileInput(b.path("include/fluxion_encoding.hpp"));
    cpp.addFileInput(b.path("native/encoding_tables.inc"));
    const cpp_js = cpp.addOutputFileArg2("encoding-cpp-web.mjs", .{});
    const node = b.option([]const u8, "node", "Node executable for WebAssembly tests") orelse "node";
    const cpp_run = b.addSystemCommand(&.{node});
    cpp_run.addFileArg2(b.path("tests/run_cpp_web.mjs"), .{});
    cpp_run.addFileArg2(cpp_js, .{});
    b.step("test-browser-cpp", "Run C++ WebAssembly tests in Node").dependOn(&cpp_run.step);
    const web_test = b.step("test-web", "Run the standalone browser-compatible WebAssembly API tests");
    if (wasm) {
        const run = b.addSystemCommand(&.{node});
        run.addFileArg2(b.path("tests/web.mjs"), .{});
        run.addFileArg2(binary.getEmittedBin(), .{});
        web_test.dependOn(&run.step);
    } else web_test.dependOn(&b.addFail("test-web requires -Dtarget=wasm32-wasi").step);

    const web_bins = b.step("test-browser-bin", "Build C++ tests for a browser or Node WebAssembly runtime");
    web_bins.dependOn(&b.addInstallFile(cpp_js, "test/encoding-cpp-web.mjs").step);
    web_bins.dependOn(&b.addInstallFile(cpp_js.dirname().path(b, "encoding-cpp-web.wasm"), "test/encoding-cpp-web.wasm").step);
    const managed = b.addSystemCommand(&.{ dotnet, "run", "--project" });
    managed.addFileArg2(b.path("managed/Fluxion.Encoding.Tests/Fluxion.Encoding.Tests.csproj"), .{});
    managed.addArgs(&.{ "--configuration", "Release" });
    managed.addDirectoryArg2(.{ .relative = .{ .base = if (target.result.os.tag == .windows) .install_bin else .install_lib } }, .{ .prefix = "--property:FluxionEncodingNativeDir=" });
    managed.step.dependOn(&install.step);
    b.step("test-managed", "Run C# integration tests (.NET 10)").dependOn(&managed.step);
}
