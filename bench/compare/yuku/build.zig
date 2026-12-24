const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{
        .default_target = .{ .cpu_model = .baseline },
    });
    const optimize: std.lang.Optimize = .fast;
    const yuku = b.dependency("yuku", .{ .target = target, .optimize = optimize });
    const exe = b.addExecutable(.{
        .name = "yuku-compare",
        .root_module = b.createModule(.{
            .root_source_file = b.path("main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{.{ .name = "parser", .module = yuku.module("parser") }},
        }),
    });
    b.installArtifact(exe);
}
