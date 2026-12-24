const std = @import("std");
const parser = @import("parser");

fn parse(source: []const u8, options: parser.Options) !usize {
    var tree = try parser.parse(std.heap.c_allocator, source, options);
    defer tree.deinit();
    if (tree.hasErrors() or tree.root == .null) {
        for (tree.diagnostics.items) |diagnostic| {
            std.debug.print("{d}..{d}: {s}\n", .{
                diagnostic.span.start, diagnostic.span.end, diagnostic.message,
            });
        }
        return error.InvalidSource;
    }
    return tree.data(tree.root).program.body.len;
}

pub fn main(init: std.process.Init) !void {
    const gpa = std.heap.c_allocator;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const goal: parser.ast.SourceType = switch (args.len) {
        4 => .module,
        5 => if (std.mem.eql(u8, args[4], "script")) .script else return error.InvalidSourceGoal,
        else => {
            std.debug.print("usage: yuku-compare <file> <batch> <samples> [script]\n", .{});
            return error.InvalidArguments;
        },
    };
    const file = args[1];
    const batch = try std.fmt.parseInt(usize, args[2], 10);
    const samples = try std.fmt.parseInt(usize, args[3], 10);
    if (batch == 0 or samples == 0) return error.InvalidArguments;

    const bytes = try std.Io.Dir.cwd().readFileAlloc(init.io, file, gpa, .limited(64 * 1024 * 1024));
    defer gpa.free(bytes);
    const options: parser.Options = .{
        .source_type = goal,
        .lang = .fromPath(file),
        .comments = .none,
        .tokens = false,
    };
    const expected = try parse(bytes, options);
    var fingerprint: u64 = 0xcbf29ce484222325;
    for (bytes) |byte| fingerprint = (fingerprint ^ @as(u64, byte)) *% 0x100000001b3;

    const timings = try init.arena.allocator().alloc(f64, samples);
    const warmups = 20;
    for (0..warmups + samples) |index| {
        const start = std.Io.Clock.awake.now(init.io);
        var total: usize = 0;
        for (0..batch) |_| total += try parse(bytes, options);
        const elapsed = start.durationTo(std.Io.Clock.awake.now(init.io)).toNanoseconds();
        if (total != batch * expected) return error.UnstableParser;
        if (index >= warmups) {
            timings[index - warmups] = @as(f64, @floatFromInt(elapsed)) / (1000 * @as(f64, @floatFromInt(batch)));
        }
    }

    var buffer: [8192]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(init.io, &buffer);
    const writer = &stdout.interface;
    try writer.print("{{\"engine\":\"yuku\",\"bytes\":{d},\"input_fnv1a64\":\"{d}\",\"root_items\":{d},\"batch\":{d},\"samples_us\":[", .{
        bytes.len, fingerprint, expected, batch,
    });
    for (timings, 0..) |elapsed, index| {
        if (index != 0) try writer.writeByte(',');
        try writer.print("{d}", .{elapsed});
    }
    try writer.writeAll("]}\n");
    try writer.flush();
}
