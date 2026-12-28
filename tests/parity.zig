//! The Node harness sends only typed inputs, with one or more calls per recipe.
const std = @import("std");
const cva = @import("cva");

const RecipeCase = struct {
    base: cva.ClassValue,
    config: cva.Config,
    calls: []const cva.Props,
};

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var input_buffer: [8192]u8 = undefined;
    var input = std.Io.File.stdin().readerStreaming(init.io, &input_buffer);
    const data = try input.interface.allocRemaining(arena, .limited(16 * 1024 * 1024));
    const cases = try std.json.parseFromSliceLeaky([]const RecipeCase, arena, data, .{});

    var output_buffer: [8192]u8 = undefined;
    var output = std.Io.File.stdout().writerStreaming(init.io, &output_buffer);
    const writer = &output.interface;
    for (cases) |case| {
        const recipe = cva.cva(case.base, case.config);
        for (case.calls) |props| {
            const classes = try recipe.resolve(init.gpa, props);
            defer init.gpa.free(classes);
            try std.json.Stringify.value(classes, .{}, writer);
            try writer.writeByte('\n');
        }
    }
    try writer.flush();
}
