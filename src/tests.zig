const std = @import("std");
const testing = std.testing;
const cva = @import("root.zig");

fn text(value: []const u8) cva.ClassValue {
    return .{ .text = value };
}

fn prop(name: []const u8, value: cva.Selection) cva.Prop {
    return .{ .name = name, .value = value };
}

fn option(key: []const u8, value: []const u8) cva.Option {
    return .{ .key = key, .value = text(value) };
}

fn expect(recipe: cva.Recipe, props: cva.Props, expected: []const u8) !void {
    const result = try recipe.resolve(testing.allocator, props);
    defer testing.allocator.free(result);
    try testing.expectEqualStrings(expected, result);
}

test "alert selects one variant, skips unknown keys and preserves caller order" {
    const alert = cva.cva(text("sui-alert"), .{
        .variants = &.{.{
            .name = "variant",
            .options = &.{
                option("default", ""),
                option("success", "sui-alert-success"),
                option("warning", "sui-alert-warning"),
                option("destructive", "sui-alert-destructive"),
            },
        }},
        .default_variants = &.{prop("variant", .{ .string = "default" })},
    });
    try expect(alert, .{}, "sui-alert");
    try expect(alert, .{ .variants = &.{prop("variant", .none)} }, "sui-alert");
    try expect(alert, .{ .variants = &.{prop("variant", .{ .string = "unknown" })} }, "sui-alert");
    try expect(alert, .{
        .variants = &.{prop("variant", .{ .string = "warning" })},
        .class = text("extra"),
        .class_name = text("last"),
    }, "sui-alert sui-alert-warning extra last");
}

test "badge variant order follows the recipe and null disables a size default" {
    const badge = cva.cva(text("inline-flex"), .{
        .variants = &.{
            .{ .name = "variant", .options = &.{option("outline", "text-foreground")} },
            .{ .name = "size", .options = &.{
                option("sm", "px-2 py-0.5 text-xs"),
                option("md", "px-2.5 py-0.5 text-xs"),
                option("lg", "px-3 py-1 text-sm"),
            } },
        },
        .default_variants = &.{prop("size", .{ .string = "md" })},
    });
    const outline = prop("variant", .{ .string = "outline" });
    try expect(badge, .{
        .variants = &.{ prop("size", .missing), outline },
    }, "inline-flex text-foreground px-2.5 py-0.5 text-xs");
    try expect(badge, .{
        .variants = &.{ prop("size", .none), outline },
    }, "inline-flex text-foreground");
    try expect(badge, .{
        .variants = &.{ prop("size", .{ .string = "lg" }), outline },
        .class_name = text("px-1"),
    }, "inline-flex text-foreground px-3 py-1 text-sm px-1");
}

fn condition(name: []const u8, any_of: []const cva.Selection) cva.Condition {
    return .{ .name = name, .any_of = any_of };
}

test "false and zero select branches, compounds compare typed values" {
    const action = cva.cva(text("p-2"), .{
        .variants = &.{
            .{ .name = "active", .options = &.{ option("true", "ring-2"), option("false", "ring-0") } },
            .{ .name = "level", .options = &.{ option("0", "level-zero"), option("1", "level-one") } },
        },
        .default_variants = &.{
            prop("active", .{ .boolean = true }),
            prop("level", .{ .integer = 1 }),
        },
        .compound_variants = &.{.{
            .when = &.{
                condition("active", &.{.{ .boolean = false }}),
                condition("level", &.{ .{ .integer = 0 }, .{ .integer = 1 } }),
            },
            .class = text("compound"),
            .class_name = text("both"),
        }},
    });
    const off = prop("active", .{ .boolean = false });
    const zero = prop("level", .{ .integer = 0 });
    try expect(action, .{}, "p-2 ring-2 level-one");
    try expect(action, .{ .variants = &.{prop("active", .none)} }, "p-2 level-one");
    try expect(action, .{ .variants = &.{off} }, "p-2 ring-0 level-one compound both");
    try expect(action, .{
        .variants = &.{ off, zero },
        .class = text("p-3"),
        .class_name = .{ .list = &.{
            text("p-4"),
            .{ .flags = &.{.{ .name = "chosen" }} },
        } },
    }, "p-2 ring-0 level-zero compound both p-3 p-4 chosen");
    try expect(action, .{
        .variants = &.{ prop("active", .{ .string = "false" }), zero },
    }, "p-2 ring-0 level-zero");
    try expect(action, .{
        .variants = &.{ off, prop("level", .{ .string = "0" }) },
    }, "p-2 ring-0 level-zero");
    try expect(action, .{
        .variants = &.{ off, prop("level", .{ .integer = 2 }) },
    }, "p-2 ring-0");
}

test "empty string uses the option fallback but retains its own compound condition" {
    const mode = cva.cva(.skip, .{
        .variants = &.{.{
            .name = "mode",
            .options = &.{ option("auto", "automatic"), option("", "blank") },
        }},
        .default_variants = &.{prop("mode", .{ .string = "auto" })},
        .compound_variants = &.{
            .{ .when = &.{condition("mode", &.{.{ .string = "" }})}, .class = text("empty") },
            .{ .when = &.{condition("mode", &.{.{ .string = "auto" }})}, .class = text("default") },
            .{ .when = &.{condition("mode", &.{.none})}, .class = text("null") },
        },
    });
    try expect(mode, .{}, "automatic default");
    try expect(mode, .{ .variants = &.{prop("mode", .{ .string = "" })} }, "automatic empty");
    try expect(mode, .{ .variants = &.{prop("mode", .none)} }, "null");
    try expect(mode, .{ .variants = &.{ prop("mode", .none), prop("mode", .missing) } }, "automatic default");
    try expect(mode, .{ .variants = &.{prop("mode", .{ .string = "invalid" })} }, "");
}

test "missing and null default keys differ from an explicit null prop" {
    const options: []const cva.Option = &.{ option("null", "n"), option("undefined", "u") };
    const recipe = cva.cva(.skip, .{
        .variants = &.{
            .{ .name = "x", .options = options },
            .{ .name = "y", .options = options },
        },
        .default_variants = &.{prop("y", .none)},
        .compound_variants = &.{
            .{ .when = &.{condition("x", &.{.missing})}, .class = text("absent") },
            .{ .when = &.{condition("y", &.{.none})}, .class = text("none") },
        },
    });
    try expect(recipe, .{}, "u n absent none");
    try expect(recipe, .{ .variants = &.{ prop("x", .none), prop("y", .none) } }, "none");
    try expect(recipe, .{
        .variants = &.{ prop("x", .{ .string = "undefined" }), prop("y", .{ .string = "null" }) },
    }, "u n");
}

test "without variants only base and caller classes are used" {
    const compounds: []const cva.Compound = &.{
        .{ .class = text("first"), .class_name = text("second") },
        .{ .when = &.{condition("size", &.{})}, .class = text("never") },
        .{ .when = &.{condition("other", &.{.{ .string = "x" }})}, .class = text("third") },
    };
    const props = cva.Props{
        .variants = &.{prop("other", .{ .string = "x" })},
        .class = text("extra"),
        .class_name = text("last"),
    };
    try expect(cva.cva(text("base"), .{ .compound_variants = compounds }), props, "base extra last");
    try expect(cva.cva(text("base"), .{
        .variants = &.{},
        .compound_variants = compounds,
    }), props, "base first second third extra last");
}

test "negative integers and nested class values keep clsx whitespace and repetitions" {
    const recipe = cva.cva(.{ .list = &.{ text(" a"), .skip, text("a") } }, .{
        .variants = &.{.{
            .name = "offset",
            .options = &.{.{
                .key = "-9007199254740991",
                .value = .{ .flags = &.{
                    .{ .name = "b" },
                    .{ .name = "c", .enabled = false },
                    .{ .name = "" },
                } },
            }},
        }},
        .compound_variants = &.{.{ .class = .{ .number = -7 } }},
    });
    try expect(recipe, .{
        .variants = &.{prop("offset", .{ .integer = -9007199254740991 })},
        .class_name = .{ .list = &.{ text("尾"), text("d ") } },
    }, " a a b  -7 尾 d ");
}

test "only selected branches reach the clsx depth check" {
    var nested: [1]cva.ClassValue = undefined;
    nested[0] = .{ .list = &nested };
    const recipe = cva.cva(text("x"), .{
        .variants = &.{.{
            .name = "deep",
            .options = &.{.{ .key = "true", .value = nested[0] }},
        }},
    });
    try expect(recipe, .{}, "x");
    try testing.expectError(error.TooDeep, recipe.resolve(testing.allocator, .{
        .variants = &.{prop("deep", .{ .boolean = true })},
    }));
}

fn resolveMany(allocator: std.mem.Allocator) !void {
    const compounds: [12]cva.Compound = @splat(.{ .class = text("y") });
    const recipe = cva.cva(text("x"), .{
        .variants = &.{},
        .compound_variants = &compounds,
    });
    const result = try recipe.resolve(allocator, .{ .class = text("z") });
    defer allocator.free(result);
    try testing.expectEqualStrings("x y y y y y y y y y y y y z", result);
}

test "class staging and output allocation failures release all storage" {
    try testing.checkAllAllocationFailures(testing.allocator, resolveMany, .{});
}
