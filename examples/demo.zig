const std = @import("std");
const cva = @import("cva");

const button = cva.cva(.{ .text = "btn" }, .{
    .variants = &.{
        .{ .name = "tone", .options = &.{
            .{ .key = "primary", .value = .{ .text = "primary" } },
            .{ .key = "muted", .value = .{ .text = "subtle" } },
        } },
        .{ .name = "size", .options = &.{
            .{ .key = "lg", .value = .{ .text = "large" } },
            .{ .key = "sm", .value = .{ .text = "small" } },
        } },
    },
    .default_variants = &.{.{ .name = "tone", .value = .{ .string = "primary" } }},
    .compound_variants = &.{.{
        .when = &.{
            .{ .name = "tone", .any_of = &.{.{ .string = "primary" }} },
            .{ .name = "size", .any_of = &.{.{ .string = "lg" }} },
        },
        .class = .{ .text = "shadow" },
    }},
});

pub fn main(init: std.process.Init) !void {
    const classes = try button.resolve(init.gpa, .{
        .variants = &.{.{ .name = "size", .value = .{ .string = "lg" } }},
        .class_name = .{ .text = "wide" },
    });
    defer init.gpa.free(classes);
    std.debug.print("{s}\n", .{classes});
}
