// node --test tools/pack-lint/module-consequences.test.mjs
// Module consequence rules (packs/ch02_ashen_ford/module-notes.md): break a copy of ch04 one way at a time
// and check lint names the problem.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cpSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';

const ROOT = resolve(import.meta.dirname, '../..');
const LINT = join(ROOT, 'tools/pack-lint/lint.mjs');

function lintWith(mutate) {
  const dir = mkdtempSync(join(tmpdir(), 'modlint-'));
  // Chained packs resolve their parents by relative path, so copy the whole packs tree.
  cpSync(join(ROOT, 'packs'), join(dir, 'packs'), { recursive: true });
  const studio = join(dir, 'packs/ch04_sunken_bell/studio');
  const edit = (rel, fn) => {
    const p = join(studio, rel);
    const data = JSON.parse(readFileSync(p, 'utf8'));
    fn(data);
    writeFileSync(p, JSON.stringify(data, null, 2));
  };
  mutate(edit);
  const r = spawnSync(process.execPath, [LINT, studio], { encoding: 'utf8', cwd: dir });
  return { code: r.status, out: r.stdout + r.stderr };
}
const nodeIn = (scene, id) => scene.nodes.find((n) => n.id === id);

test('the shipped pack passes', () => {
  const r = lintWith(() => {});
  assert.equal(r.code, 0, r.out);
});

test('a main-plot choice gated on a module-only flag is an error', () => {
  const r = lintWith((edit) =>
    edit('scenes/s02-isle.json', (s) => {
      const tide = nodeIn(s, 'hub').choices.find((c) => c.id === 'hub_tide');
      tide.requires.push({ flag: 'talk_aldina_straps', eq: 3 });
    }),
  );
  assert.notEqual(r.code, 0);
  assert.match(r.out, /hub_tide: gated on module-only flag talk_aldina_straps/);
});

test('standing may not gate a main choice either', () => {
  const r = lintWith((edit) =>
    edit('scenes/s02-isle.json', (s) => {
      nodeIn(s, 'hub').choices.find((c) => c.id === 'hub_tide').requires.push({ flag: 'standing_discretion', gte: 1 });
    }),
  );
  assert.match(r.out, /gated on module-only flag standing_discretion/);
});

test('modules may not hand out gold, xp or permanent buffs', () => {
  const r = lintWith((edit) =>
    edit('scenes/s02-isle.json', (s) => {
      const n = nodeIn(s, 'straps_slow');
      n.onEnter.push({ op: 'stat', target: 'gold', delta: 50 });
      n.onEnter.push({ op: 'modifier', id: 'forever', label: '永久', applies: 'ability:cha', value: 1, duration: { unit: 'permanent' } });
      n.onEnter.push({ op: 'relationship', npc: 'aldina', delta: 9 });
    }),
  );
  assert.match(r.out, /modules may not change gold/);
  assert.match(r.out, /modifier forever is permanent/);
  assert.match(r.out, /relationship aldina 9 is more than a module may move/);
});

test('each kind leaves its mark, and reactions must be wired', () => {
  const r = lintWith((edit) => {
    edit('scenes/s05-village.json', (s) => {
      const n = nodeIn(s, 'nets_peek');
      n.onEnter = n.onEnter.filter((e) => e.op !== 'standing');
    });
    edit('scenes/s02-isle.json', (s) => {
      for (const l of nodeIn(s, 'hub').lines) if (l.onShow?.some((e) => e.id === 'talk_aldina_straps' && e.value === 3)) delete l.onShow;
    });
  });
  assert.match(r.out, /nets_peek needs a 口风 \(standing discretion -1\)/);
  assert.match(r.out, /talk_aldina_straps = 2 reaction line must set talk_aldina_straps = 3/);
});
