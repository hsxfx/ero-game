// Studio shops / reward effects survive lint and export into the runtime pack format.
// Run: node --test tools/pack-export/economy.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cpSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';

const root = resolve(import.meta.dirname, '../..');
const SRC = join(root, 'packs/ch01_elven_border_tavern');

function fixture() {
  const dir = mkdtempSync(join(tmpdir(), 'economy-'));
  const pack = join(dir, 'ch01_elven_border_tavern');
  cpSync(join(SRC, 'studio'), join(pack, 'studio'), { recursive: true });
  mkdirSync(join(pack, 'art'));
  cpSync(join(SRC, 'art/art_slots.json'), join(pack, 'art/art_slots.json'));
  const studio = join(pack, 'studio');
  const edit = (rel, fn) => {
    const p = join(studio, rel);
    const data = JSON.parse(readFileSync(p, 'utf8'));
    fn(data);
    writeFileSync(p, JSON.stringify(data, null, 2));
  };
  edit('items.json', (d) => {
    d.items.push({ id: 'ward_salve', name: '守灯药膏', description: '涂在伤口上，凉得像灯芯石。', value: 40 });
    d.items.push({ id: 'oath_blade', name: '誓刃', description: '只卖给守灯人信得过的人。', value: 200, requires: [{ stat: 'renown', gte: 20 }], lockedText: '需要声望 ≥ 20' });
    d.items.push({ id: 'sealed_letter', name: '封缄的信', value: 0, sellable: false });
    d.shops = [...(d.shops ?? []), { id: 'maelis_stall', name: '梅莉丝的药铺', keeper: 'maelis', faction: 'town', prefers: 'good', sellRate: 0.4,
      stock: [{ item: 'ward_salve', count: 3 }, { item: 'oath_blade', count: 1, price: 180, hidden: true }] }];
  });
  edit('scenes/s07-aftermath.json', (s) => {
    const hero = s.nodes.find((n) => n.id === 'hero_return');
    hero.onEnter.push({ op: 'reward', tier: 'major', label: '母灯重燃', gold: 150, xp: 450, items: { ward_salve: 2 } });
    s.nodes.push({ id: 'maelis_shop', shop: 'maelis_stall', lines: [{ speaker: '梅莉丝', text: '药都在架子上，自己挑。' }], next: 'hero_night_hub' });
  });
  return { dir, pack, studio };
}

const run = (script, studio) => spawnSync('node', [join(root, script), studio], { cwd: root, encoding: 'utf8' });

test('lint accepts shops and major rewards', () => {
  const { dir, studio } = fixture();
  try {
    const r = run('tools/pack-lint/lint.mjs', studio);
    assert.equal(r.status, 0, r.stderr + r.stdout);
    assert.doesNotMatch(r.stderr + r.stdout, /no reward with tier "major"/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('lint rejects unknown shops and stock items', () => {
  const { dir, studio } = fixture();
  try {
    const p = join(studio, 'items.json');
    const d = JSON.parse(readFileSync(p, 'utf8'));
    const stall = d.shops.find((x) => x.id === 'maelis_stall');
    stall.stock.push({ item: 'ghost_item' });
    stall.keeper = 'nobody';
    writeFileSync(p, JSON.stringify(d));
    const s = join(studio, 'scenes/s07-aftermath.json');
    const sc = JSON.parse(readFileSync(s, 'utf8'));
    sc.nodes.find((n) => n.id === 'maelis_shop').shop = 'no_shop';
    writeFileSync(s, JSON.stringify(sc));
    const r = run('tools/pack-lint/lint.mjs', studio);
    assert.notEqual(r.status, 0);
    for (const want of ['stock item ghost_item unknown', 'keeper nobody', 'unknown shop no_shop']) assert.match(r.stderr + r.stdout, new RegExp(want));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('export writes runtime shops, shop nodes, gated items and rewards', () => {
  const { dir, pack, studio } = fixture();
  try {
    const r = run('tools/pack-export/export.mjs', studio);
    assert.equal(r.status, 0, r.stderr + r.stdout);
    const items = JSON.parse(readFileSync(join(pack, 'items.json'), 'utf8'));
    const shop = items.shops.find((s) => s.id === 'maelis_stall');
    assert.equal(shop.faction, 'thornveil', 'town role maps to the town faction id');
    assert.equal(shop.sell_rate, 0.4);
    assert.deepEqual(shop.stock[1], { item: 'oath_blade', count: 1, price: 180, hidden_if_locked: true });
    const blade = items.items.find((i) => i.id === 'oath_blade');
    assert.deepEqual(blade.requires, [{ kind: 'reputation', faction: 'thornveil', op: '>=', value: 20 }]);
    assert.equal(blade.locked_text, '需要声望 ≥ 20');
    assert.equal(items.items.find((i) => i.id === 'sealed_letter').sellable, false);
    const nodes = JSON.parse(readFileSync(join(pack, 'nodes.json'), 'utf8')).nodes;
    const shopNode = nodes.find((n) => n.id === 's07_aftermath__maelis_shop');
    assert.equal(shopNode.type, 'shop');
    assert.equal(shopNode.shop, 'maelis_stall');
    assert.equal(shopNode.next, 's07_aftermath__hero_night_hub');
    const hero = nodes.find((n) => n.id === 's07_aftermath__hero_return');
    assert.deepEqual(hero.effects.at(-1), { kind: 'reward', tier: 'major', label: '母灯重燃', gold: 150, xp: 450, items: { ward_salve: 2 } });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('gear: Studio gear items, shop tiers and loot tables export to the runtime format', () => {
  const { dir, pack, studio } = fixture();
  try {
    const edit = (rel, fn) => {
      const p = join(studio, rel);
      const data = JSON.parse(readFileSync(p, 'utf8'));
      fn(data);
      writeFileSync(p, JSON.stringify(data, null, 2));
    };
    edit('items.json', (d) => {
      d.items.push({ id: 'lamp_blade', name: '灯芯短剑', description: '守灯人的佩剑。', value: 90, slot: 'weapon', tier: 2, aligned: 'good',
        mods: [{ key: 'attack', value: 1 }], equipRequires: [{ track: 'good' }] });
      d.shops.find((x) => x.id === 'maelis_stall').tier = 3;
    });
    edit('scenes/s07-aftermath.json', (s) => {
      s.nodes.find((n) => n.id === 'hero_return').onEnter.at(-1).loot = { tier: 3, rolls: 2, items: [{ item: 'gear_tonic_minor', chance: 100 }] };
    });
    let r = run('tools/pack-lint/lint.mjs', studio);
    assert.equal(r.status, 0, r.stderr + r.stdout);
    r = run('tools/pack-export/export.mjs', studio);
    assert.equal(r.status, 0, r.stderr + r.stdout);
    const items = JSON.parse(readFileSync(join(pack, 'items.json'), 'utf8'));
    assert.equal(items.shops.find((s) => s.id === 'maelis_stall').tier, 3);
    assert.equal(items.shops.find((s) => s.id === 'ch01_gear').tier, 1);
    const blade = items.items.find((i) => i.id === 'lamp_blade');
    assert.equal(blade.slot, 'weapon');
    assert.deepEqual(blade.mods, [{ key: 'attack', value: 1 }]);
    assert.equal(blade.equip_requires[0].kind, 'track');
    const nodes = JSON.parse(readFileSync(join(pack, 'nodes.json'), 'utf8')).nodes;
    const hero = nodes.find((n) => n.id === 's07_aftermath__hero_return');
    assert.deepEqual(hero.effects.at(-1).loot, { tier: 3, rolls: 2, items: [{ item: 'gear_tonic_minor', chance: 100 }] });
    const encounters = JSON.parse(readFileSync(join(pack, 'encounters.json'), 'utf8')).encounters;
    assert.ok(encounters.every((e) => e.loot?.tier === 1), 'chapter 1 fights roll tier-1 loot');

    edit('scenes/s07-aftermath.json', (s) => {
      s.nodes.find((n) => n.id === 'hero_return').onEnter.at(-1).loot = { items: [{ item: 'ghost_gear' }] };
    });
    r = run('tools/pack-lint/lint.mjs', studio);
    assert.notEqual(r.status, 0);
    assert.match(r.stderr + r.stdout, /loot item ghost_gear unknown/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
