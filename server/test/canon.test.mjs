import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { canonical, checksum, godotNumber, parseGodotJson } from "../src/canon.mjs";

const fx = JSON.parse(readFileSync(new URL("./fixtures/godot.json", import.meta.url), "utf8"));

test("fixtures cover the bundled and chapter packs", () => {
  assert.ok(fx.envelopes.length >= 1);
  assert.ok(fx.envelopes.some((e) => e.pack === "placeholder-chapter"));
});

for (const e of fx.envelopes) {
  test(`checksum of a Godot ${e.pack} save matches SaveManager`, () => {
    const env = parseGodotJson(e.text);
    assert.equal(checksum(env.data), env.checksum);
  });
}

test("number formatting matches Godot for edge cases and random floats", () => {
  const values = parseGodotJson(fx.numbers.wire);
  const expected = fx.numbers.canonical.slice(1, -1).split(",");
  assert.equal(values.length, expected.length);
  const bad = values.map((v, i) => [v, godotNumber(v), expected[i]]).filter(([, got, want]) => got !== want);
  assert.deepEqual(bad.slice(0, 5), []);
  assert.equal(canonical(values), fx.numbers.canonical);
});

test("keys sort by code point, strings keep non-ASCII and slash", () => {
  assert.equal(canonical({ b: 1, a: "中文\"\\/\n\t", Z: [true, null, 2.5] }), '{"Z":[true,null,2.5],"a":"中文\\"\\\\/\\n\\t","b":1}');
});

test("tampered data changes the checksum", () => {
  const env = parseGodotJson(fx.envelopes[0].text);
  env.data.gold = (env.data.gold ?? 0) + 1;
  assert.notEqual(checksum(env.data), env.checksum);
});
