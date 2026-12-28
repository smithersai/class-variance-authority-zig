const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const lib = b.addModule("cva", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const opts = .{ .target = target, .optimize = optimize };
    lib.addImport("clsx", b.dependency("clsx", opts).module("clsx"));
    const tests = b.addTest(.{ .root_module = lib });
    b.step("test", "Run unit tests").dependOn(&b.addRunArtifact(tests).step);

    const demo = b.addExecutable(.{
        .name = "cva-demo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/demo.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "cva", .module = lib }},
        }),
    });
    b.installArtifact(demo);
    b.step("example", "Select button variants").dependOn(&b.addRunArtifact(demo).step);

    const runner = b.addExecutable(.{
        .name = "cva-batch",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tests/parity.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "cva", .module = lib }},
        }),
    });
    const compare = b.addSystemCommand(&.{ "node", "tests/parity.mjs" });
    compare.addArtifactArg(runner);
    b.step("parity", "Compare against the pinned Node implementation").dependOn(&compare.step);
}
