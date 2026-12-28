import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { cva } from 'class-variance-authority';

const executable = process.argv[2];
assert.ok(executable, 'usage: node tests/parity.mjs /path/to/parity');

// Encode the public Zig types. In particular, JSON would normally drop
// undefined properties or replace undefined array entries with null.
function selection(value) {
  if (value === undefined) return { missing: {} };
  if (value === null) return { none: {} };
  if (typeof value === 'string') return { string: value };
  if (typeof value === 'boolean') return { boolean: value };
  assert.ok(Number.isSafeInteger(value));
  return { integer: value };
}

function classValue(value) {
  if (value == null || typeof value === 'boolean') return { skip: {} };
  if (typeof value === 'string') return { text: value };
  if (typeof value === 'number') return { number: value };
  if (Array.isArray(value)) return { list: value.map(classValue) };
  return { flags: Object.entries(value).map(([name, flag]) => ({ name, enabled: !!flag })) };
}

function props(values = {}) {
  return Object.entries(values).map(([name, value]) => ({ name, value: selection(value) }));
}

function overrides(cls, className) {
  return { class: classValue(cls), class_name: classValue(className) };
}

function config({ variants, defaultVariants, compoundVariants = [] } = {}) {
  return {
    variants: variants == null ? null : Object.entries(variants).map(([name, options]) => ({
      name,
      options: Object.entries(options).map(([key, value]) => ({ key, value: classValue(value) })),
    })),
    default_variants: props(defaultVariants),
    compound_variants: compoundVariants.map(({ class: cls, className, ...conditions }) => ({
      ...overrides(cls, className),
      when: Object.entries(conditions).map(([name, value]) => ({
        name,
        any_of: (Array.isArray(value) ? value : [value]).map(selection),
      })),
    })),
  };
}

const requests = [];
const expected = [];

function check(label, base, options, calls) {
  const reference = cva(base, options);
  requests.push({
    base: classValue(base),
    config: config(options),
    calls: calls.map(({ class: cls, className, ...values } = {}) => ({
      ...overrides(cls, className),
      variants: props(values),
    })),
  });
  for (const [index, call] of calls.entries()) {
    expected.push({ label, index, base, options, call, result: reference(call) });
  }
}

// Two consumer shapes, through CVA only. Keep padding conflicts intact.
// https://github.com/smithersai/smithers/blob/74a4dd4aedc8e8bbd543f5e45e96ccb0aef3052a/packages/smithers/ui/src/alert.tsx#L7-L30
check('alert', 'sui-alert', {
  variants: {
    variant: { default: '', success: 'sui-alert-success', warning: 'sui-alert-warning', destructive: 'sui-alert-destructive' },
  },
  defaultVariants: { variant: 'default' },
}, [undefined, null, 'default', 'success', 'warning', 'destructive'].map(variant => ({ variant })));

// Reduced sizes and outline style from
// https://github.com/evmts/chop/blob/0e050f1fd650cd77cfa7b5478c7d072623e34941/ui/solid/components/ui/badge.tsx#L46-L52
check('badge', 'inline-flex', {
  variants: {
    variant: { outline: 'text-foreground' },
    size: { sm: 'px-2 py-0.5 text-xs', md: 'px-2.5 py-0.5 text-xs', lg: 'px-3 py-1 text-sm' },
  },
  defaultVariants: { size: 'md' },
}, [undefined, null, 'sm', 'md', 'lg'].map(size => ({ size, variant: 'outline', class: 'px-1' })));

check('no config', [' a ', null, [false, 0, 1.25, 'x', 'x']], undefined, [
  undefined, {}, { class: ['p-4', { active: 1, hidden: 0 }], className: 'p-2' },
]);
const compounds = [{ class: 'always' }, { mode: true, className: 'on' }];
for (const variants of [undefined, null, {}]) {
  check('variants ' + JSON.stringify(variants), null, {
    variants, defaultVariants: { mode: true }, compoundVariants: compounds,
  }, [undefined, { mode: false }, { mode: true, class: 'after', className: 'last' }]);
}
check('action', 'p-2', {
  variants: {
    active: { true: 'ring-2', false: 'ring-0' },
    level: { 0: 'level-zero', 1: 'level-one' },
  },
  defaultVariants: { active: true, level: 1 },
  compoundVariants: [
    { active: false, level: [0, 1], class: 'compound', className: 'both' },
    { active: [false, null], level: 0, className: 'also' },
    { active: [], class: 'never' },
  ],
}, [
  {}, { active: null }, { active: false }, { active: false, level: '0' },
  { active: false, level: 0, class: 'p-3', className: ['p-4', { chosen: true }] },
  { active: null, level: 0 }, { active: true, level: 0 }, { active: undefined, level: undefined },
]);

check('class values and property order', ['⚑', { z: [], 11: {}, 2: 0, '': 1, a: '0' }], {
  variants: {
    z: { x: [[], ['x\n', 'x\u0000y', 1e-7, 1e21], { a: true, '': true, b: true }] },
    11: { y: 'eleven' }, 2: { z: 'two' }, a: { 'é': 'final' },
  },
  defaultVariants: { z: 'x', 11: 'y', 2: 'z', a: 'é' },
  compoundVariants: [
    { z: 'x', class: ['p-1', false, ['p-2', 2]], className: { highlighted: true } },
    { a: 'é', class: ['  ', 'last\t'] },
  ],
}, [undefined, { a: 'e\u0301', class: ' p-3 ', className: 'p-1' }]);

// Cross omitted entries, explicit undefined, null, falsy values and strings
// that alias the same option key but differ in a strict compound comparison.
const scalars = [
  undefined, null, '', true, false, 0, 1, -1, 'false', 'true', '0', '1',
  'undefined', 'null', 'other', Number.MIN_SAFE_INTEGER, Number.MAX_SAFE_INTEGER,
];
const modes = [{}, ...scalars.map(mode => ({ mode }))];
const modeOptions = Object.fromEntries(
  scalars.filter(mode => mode !== 'other').map(mode => [String(mode), 'key=' + mode]),
);
for (const [index, defaults] of modes.entries()) {
  check('defaults ' + index, '', {
    variants: { mode: modeOptions },
    defaultVariants: defaults,
    compoundVariants: scalars.map((mode, i) => ({ mode, class: 'match-' + i })),
  }, modes);
}

// Reproducible multivariate recipes with overlapping predicates and classes.
// The last key participates only in compounds. No option table is needed.
let seed = 0x435641;
function pick(values) {
  seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
  return values[Math.floor((seed / 0x100000000) * values.length)];
}

const keys = ['active', 'size', 'tone', 'outside'];
const choices = [undefined, null, false, true, 0, 1, '', 'sm', 'lg', 'auto'];
const classes = [null, false, 'p-1', 'p-2', ' é ', 42, ['px-1', { a: 1, b: 0 }], { c: [], d: '' }];
function fields(makeValue) {
  return Object.fromEntries(keys.filter(() => pick([true, true, false])).map(key => [key, makeValue()]));
}
function randomProps() {
  return { ...fields(() => pick(choices)), class: pick(classes), className: pick(classes) };
}
function condition() {
  return pick([pick(choices), [pick(choices), pick(choices)], [undefined, null, false, 0]]);
}

for (let i = 0; i < 128; i++) {
  const variants = Object.fromEntries(keys.slice(0, 3).map(key => [
    key, Object.fromEntries(choices.map(value => [String(value), pick(classes)])),
  ]));
  const compoundVariants = Array.from({ length: 4 }, () => ({
    ...fields(condition), class: pick(classes), className: pick(classes),
  }));
  check('generated ' + i, pick(classes), {
    variants, defaultVariants: fields(() => pick(choices)), compoundVariants,
  }, [{}, ...Array.from({ length: 7 }, randomProps)]);
}

const child = spawnSync(executable, [], {
  input: JSON.stringify(requests),
  encoding: 'utf8',
  maxBuffer: 16 * 1024 * 1024,
});
if (child.error) throw child.error;
assert.equal(child.status, 0, child.stderr || 'runner terminated by ' + child.signal);
const lines = child.stdout.split('\n');
assert.equal(lines.pop(), '', 'missing final newline');
assert.equal(lines.length, expected.length, 'wrong response count');
for (const [i, { label, index, base, options, call, result }] of expected.entries()) {
  const actual = JSON.parse(lines[i]);
  if (actual !== result) {
    console.dir({ label, index, base, options, call, actual, result }, { depth: null });
    assert.equal(actual, result, 'CVA mismatch for ' + label + ' call ' + index);
  }
}
console.log('CVA 0.7.1 matched ' + expected.length + ' calls across ' + requests.length + ' recipes');
