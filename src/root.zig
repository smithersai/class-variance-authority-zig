//! Class variance recipes for Zig, following class-variance-authority 0.7.1.
//! Recipes borrow all inputs. List variants in JavaScript enumeration order
//! and give each variant and each of its options a unique name.

const std = @import("std");
const clsx = @import("clsx");
const Allocator = std.mem.Allocator;

pub const ClassValue = clsx.Value;
pub const Flag = clsx.Flag;
/// Join arbitrary classes without applying a recipe. Caller owns the result.
pub const cx = clsx.join;

/// Variant keys are strings, but compound conditions compare typed values.
/// Use JavaScript safe integers when exchanging numeric props with JS.
pub const Selection = union(enum) {
    /// Omitted or undefined. A default can supply a value.
    missing,
    /// Explicit null. Suppress the branch, even if a default exists.
    none,
    string: []const u8,
    boolean: bool,
    integer: i64,

    fn eql(a: Selection, b: Selection) bool {
        if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
        return switch (a) {
            .missing, .none => true,
            .string => |s| std.mem.eql(u8, s, b.string),
            .boolean => |v| v == b.boolean,
            .integer => |n| n == b.integer,
        };
    }

    fn key(self: Selection, buf: *[20]u8) []const u8 {
        return switch (self) {
            .missing => "undefined",
            .none => "null",
            .string => |s| s,
            .boolean => |v| if (v) "true" else "false",
            .integer => |n| std.fmt.bufPrint(buf, "{d}", .{n}) catch unreachable,
        };
    }
};

pub const Prop = struct {
    name: []const u8,
    value: Selection,
};

pub const Option = struct {
    key: []const u8,
    value: ClassValue,
};

pub const Variant = struct {
    name: []const u8,
    options: []const Option,

    fn select(self: Variant, props: []const Prop, defaults: []const Prop) ClassValue {
        const prop = lookup(props, self.name);
        if (prop == .none) return .skip;
        // CVA converts false and zero to strings before testing truthiness.
        // An empty string falls back here but stays empty in a compound.
        const value = if (prop == .missing or (prop == .string and prop.string.len == 0))
            lookup(defaults, self.name)
        else
            prop;
        var buf: [20]u8 = undefined;
        const key = value.key(&buf);
        for (self.options) |option| {
            if (std.mem.eql(u8, key, option.key)) return option.value;
        }
        return .skip;
    }
};

pub const Condition = struct {
    name: []const u8,
    /// Use one element for a scalar condition. An empty list never matches.
    any_of: []const Selection,
};

pub const Compound = struct {
    /// Every condition must match. An empty set applies unconditionally.
    when: []const Condition = &.{},
    class: ClassValue = .skip,
    class_name: ClassValue = .skip,

    fn matches(self: Compound, props: []const Prop, defaults: []const Prop) bool {
        for (self.when) |condition| {
            const prop = lookup(props, condition.name);
            const actual = if (prop == .missing) lookup(defaults, condition.name) else prop;
            for (condition.any_of) |expected| {
                if (actual.eql(expected)) break;
            } else return false;
        }
        return true;
    }
};

pub const Config = struct {
    /// Absent variants disable compound processing. Use &.{} for an empty map.
    variants: ?[]const Variant = null,
    default_variants: []const Prop = &.{},
    compound_variants: []const Compound = &.{},
};

pub const Props = struct {
    /// The last occurrence of each prop wins.
    variants: []const Prop = &.{},
    class: ClassValue = .skip,
    class_name: ClassValue = .skip,
};

fn lookup(props: []const Prop, name: []const u8) Selection {
    var i = props.len;
    while (i != 0) {
        i -= 1;
        if (std.mem.eql(u8, name, props[i].name)) return props[i].value;
    }
    return .missing;
}

/// Build a reusable recipe without allocating. Keep the base and config alive.
pub fn cva(base: ClassValue, config: Config) Recipe {
    return .{ .base = base, .config = config };
}

pub const Recipe = struct {
    base: ClassValue,
    config: Config,

    /// Join base, selected branches, matching compounds and caller classes
    /// in that order. No sorting or deduplication. Caller frees the result.
    pub fn resolve(self: Recipe, allocator: Allocator, props: Props) error{ OutOfMemory, TooDeep }![]u8 {
        const variants = self.config.variants orelse
            return cx(allocator, &.{ self.base, props.class, props.class_name });

        var classes: std.ArrayList(ClassValue) = .empty;
        defer classes.deinit(allocator);
        try classes.ensureTotalCapacity(allocator, variants.len + 3);
        classes.appendAssumeCapacity(self.base);
        for (variants) |variant| {
            classes.appendAssumeCapacity(variant.select(props.variants, self.config.default_variants));
        }
        for (self.config.compound_variants) |compound| {
            if (compound.matches(props.variants, self.config.default_variants)) {
                try classes.appendSlice(allocator, &.{ compound.class, compound.class_name });
            }
        }
        try classes.appendSlice(allocator, &.{ props.class, props.class_name });
        return cx(allocator, classes.items);
    }
};

test {
    _ = @import("tests.zig");
}
