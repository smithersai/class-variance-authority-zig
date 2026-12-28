# class-variance-authority-zig

Define a component's CSS classes once and select them with typed props.
This library follows [class-variance-authority 0.7.1](https://www.npmjs.com/package/class-variance-authority/v/0.7.1).
It uses [clsx-zig](https://github.com/smithersai/clsx-zig) for nested classes,
conditions and spacing. The module runs without a JavaScript engine.

## Try a button

Use Git and Zig 0.17.1 on Linux x86-64 with a writable build cache.
The first build needs network access to GitHub for the pinned dependency.

```sh
git clone https://github.com/smithersai/class-variance-authority-zig.git
cd class-variance-authority-zig
zig build example
zig build test --summary all
```

The [button recipe](examples/demo.zig) prints `btn primary large shadow wide`
on standard error. The default tone is primary. Setting size to large also
selects the shadow. The caller's extra class comes last.

## Try your own recipe

Run `zig init` inside a fresh directory next to the clone. Add this entry
inside `.dependencies` in the new application's `build.zig.zon`.

```zig
.cva = .{ .path = "../class-variance-authority-zig" },
```

In `build.zig`, after creating `exe`, add the module to the application.

```zig
const dep = b.dependency("cva", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("cva", dep.module("cva"));
```

Replace `src/main.zig` with the following program.

```zig
const std = @import("std");
const cva = @import("cva");

pub fn main(init: std.process.Init) !void {
    const alert = cva.cva(.{ .text = "notice" }, .{
        .variants = &.{.{
            .name = "urgent",
            .options = &.{
                .{ .key = "true", .value = .{ .text = "bold" } },
                .{ .key = "false", .value = .{ .text = "dim" } },
            },
        }},
        .default_variants = &.{.{ .name = "urgent", .value = .{ .boolean = true } }},
    });
    for ([_]cva.Selection{ .missing, .{ .boolean = false }, .none }) |urgent| {
        const classes = try alert.resolve(init.gpa, .{
            .variants = &.{.{ .name = "urgent", .value = urgent }},
        });
        defer init.gpa.free(classes);
        std.debug.print("{s}\n", .{classes});
    }
}
```

Run `zig build run` from the new application. Expect three lines on
standard error.

```text
notice bold
notice dim
notice
```

If Zig cannot find `cva`, verify the sibling path and the import on
`exe.root_module`. If the fetch fails, confirm access to GitHub and
the dependency URL in the library manifest. Keep the package hash check.

## How recipes work

`cva.cva(base, config)` borrows the base and all configuration slices.
Keep them alive while using the recipe. Pass props for one call to
`resolve(allocator, props)`. Free the owned bytes with the same allocator.
A failed call returns `error.OutOfMemory` or `error.TooDeep`.

| Input | Result |
|---|---|
| `.missing` or omitted prop | Use the default if present |
| `.none` | Explicit null suppresses the variant, including its default |
| `.boolean = false`, `.integer = 0` | Select the literal option keys `"false"` and `"0"` |
| Empty string | Select the default branch but retain the empty string for compound comparisons |
| Unknown key | Add no class for that branch |

Recipes add the base, one selection per configured variant, matching
compounds, then caller `class` and `class_name`. Within each compound,
`class` precedes `class_name`. Each condition accepts any listed value.
All conditions must pass. For example, the boolean false and string
`"false"` select the same branch but differ in a compound condition.
Omit `variants` to bypass compounds entirely. Use `&.{}` for an empty
variant table with active compounds.

Provide unique names and keys in JavaScript enumeration order. Use
strings, booleans or integers in the JavaScript safe range when porting
props. Coercion of arbitrary objects, fractional selection keys, prototype
lookups, getters and dynamic functions are outside this API.
`cva.cx` joins class values without a recipe. Both paths preserve class
conflicts and duplicates. Nested class lists have a depth limit of 128.

## Verify an update

Run `zig build test -Doptimize=ReleaseSafe` in the library. For the
optional comparison, use Node 24.22.2 and npm 11.19.1 with public
registry access.

```sh
npm ci --prefix tests --ignore-scripts --no-audit --no-fund
zig build parity
```

The [comparison](tests/parity.mjs) checks every returned string with
the pinned JavaScript package. The batch must exit successfully.

There is no earlier supported release or stored data to migrate.
Record `git rev-parse HEAD` before updating. Build the new revision in
a separate clone and check both programs plus your own component class
strings. Point the consumer back at the previous clone and rebuild to
roll back. Remove the disposable application and clone after the trial.

[Changelog](CHANGELOG.md) · [MIT license](LICENSE)
