// node --test tools/audio-pipeline/audio.test.mjs
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { checkPack, declares, fileStem, licenseErrors, loadChain, parseSlotId, renderCredits } from './lib.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const PACKS = resolve(here, '../../packs');
const CLI = join(here, 'audio.mjs');

function tempPack(audio, parent = null) {
  const root = mkdtempSync(join(tmpdir(), 'audio-'));
  const write = (dir, manifest, nodes, a) => {
    mkdirSync(join(dir, 'audio'), { recursive: true });
    writeFileSync(join(dir, 'manifest.json'), JSON.stringify(manifest));
    writeFileSync(join(dir, 'nodes.json'), JSON.stringify(nodes));
    if (a) writeFileSync(join(dir, 'audio', 'audio_slots.json'), JSON.stringify(a));
  };
  const nodes = { nodes: [{ id: 'n1', background: 'inn.scene_bg' }], encounters: [{ id: 'e1' }], chapters: [{ id: 'c1' }] };
  if (parent) write(join(root, 'parent'), { id: 'parent', content: ['nodes.json'] }, nodes, parent);
  const manifest = { id: 'child', content: ['nodes.json'], ...(parent ? { start: { carry: { from_pack: 'parent' } } } : {}) };
  write(join(root, 'child'), manifest, nodes, audio);
  return join(root, 'child');
}

const slot = (id, extra = {}) => {
  const p = parseSlotId(id);
  return { id, subject: p.subject, type: p.type, status: 'needed', label: '测试', ...extra };
};

test('shipped packs pass the audio check', () => {
  for (const p of ['ch01_elven_border_tavern', 'ch02_ashen_ford', 'ch03_saltmist_harbor', 'ch04_sunken_bell', 'ch05_falcon_city']) {
    const { errors } = checkPack(loadChain(join(PACKS, p)));
    assert.deepEqual(errors, [], p);
  }
});

test('chained packs see inherited slots', () => {
  const chain = loadChain(join(PACKS, 'ch03_saltmist_harbor'));
  assert.deepEqual(chain.map((c) => c.id), ['ch03_saltmist_harbor', 'ch02_ashen_ford', 'ch01_elven_border_tavern']);
  assert.ok(declares(chain, 'click.ui_sfx'));
  assert.ok(!declares(chain.slice(0, 1), 'click.ui_sfx'));
});

test('license rules only allow redistributable audio', () => {
  assert.deepEqual(licenseErrors(slot('a.scene_bgm')), []);
  assert.match(licenseErrors(slot('a.scene_bgm', { file: 'bgm/a__scene_bgm__v1.ogg' }))[0], /no license/);
  assert.match(licenseErrors(slot('a.scene_bgm', { file: 'x.ogg', license: { spdx: 'unknown', author: 'x', source_url: 'https://a' } }))[0], /not in/);
  assert.match(licenseErrors(slot('a.scene_bgm', { file: 'x.ogg', license: { spdx: 'CC-BY-4.0', author: 'x' } }))[0], /source_url/);
  assert.deepEqual(licenseErrors(slot('a.scene_bgm', { file: 'x.ogg', license: { spdx: 'original', author: '我们' } })), []);
});

test('hooks must point at declared slots of the right type and real ids', () => {
  const dir = tempPack({
    schema: 'ero-game.audio_slots/1',
    slots: [slot('inn.scene_bgm')],
    hooks: [
      { on: 'combat', slot: 'inn.scene_bgm' },
      { on: 'map', chapter: 'nope', slot: 'inn.scene_bgm' },
      { on: 'ui', event: 'click', slot: 'click.ui_sfx' },
      { on: 'node', nodes: ['missing'], slot: 'inn.scene_bgm' },
    ],
  });
  writeFileSync(join(dir, 'audio', 'CREDITS.md'), renderCredits(loadChain(dir)[0]));
  const { errors } = checkPack(loadChain(dir));
  assert.ok(errors.some((e) => /combat hooks take combat_bgm/.test(e)));
  assert.ok(errors.some((e) => /chapter nope missing/.test(e)));
  assert.ok(errors.some((e) => /click.ui_sfx: slot not declared/.test(e)));
  assert.ok(errors.some((e) => /node missing missing/.test(e)));
});

test('pick copies the file, records the license and refreshes credits', () => {
  const dir = tempPack({ schema: 'ero-game.audio_slots/1', slots: [slot('inn.scene_bgm.night')], hooks: [] });
  const src = join(dirname(dir), 'track.ogg');
  writeFileSync(src, 'OggS fake');
  const bad = spawnSync('node', [CLI, 'pick', dir, 'inn.scene_bgm.night', src, '--license', 'CC-BY-4.0', '--author', 'Someone'], { encoding: 'utf8' });
  assert.notEqual(bad.status, 0, 'CC-BY without source is refused');
  execFileSync('node', [CLI, 'pick', dir, 'inn.scene_bgm.night', src, '--license', 'CC0-1.0', '--author', 'Someone',
    '--source', 'https://example.org/track', '--title', 'Track', '--status', 'selected']);
  const a = JSON.parse(readFileSync(join(dir, 'audio', 'audio_slots.json'), 'utf8'));
  const s = a.slots[0];
  assert.equal(s.file, 'bgm/inn__scene_bgm__night__v1.ogg');
  assert.equal(s.status, 'selected');
  assert.equal(s.license.spdx, 'CC0-1.0');
  assert.ok(existsSync(join(dir, 'audio', s.file)));
  assert.match(readFileSync(join(dir, 'audio', 'CREDITS.md'), 'utf8'), /Someone/);
  assert.deepEqual(checkPack(loadChain(dir)).errors, []);
  assert.equal(fileStem(s, 2), 'bgm/inn__scene_bgm__night__v2');
});

test('stale credits fail the check', () => {
  const dir = tempPack({ schema: 'ero-game.audio_slots/1', slots: [slot('inn.scene_bgm')], hooks: [] });
  writeFileSync(join(dir, 'audio', 'CREDITS.md'), '# old\n');
  assert.ok(checkPack(loadChain(dir)).errors.some((e) => /stale/.test(e)));
});
