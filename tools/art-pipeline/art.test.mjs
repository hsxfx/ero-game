// node --test tools/art-pipeline
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  applyLabels, applyPick, checkPack, fileStem, godotDecodesJpeg, imageSize, jpegSampling, loadPack, nextVersion, parseSlotId, parseTemplates, renderPrompt, slotDir, slotsById,
} from './lib.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const DOCS = resolve(here, '../../docs/art-slots.md');
const CLI = join(here, 'art.mjs');

function png(w, h) {
  const b = Buffer.alloc(33);
  b.writeUInt32BE(0x89504e47, 0);
  b.writeUInt32BE(0x0d0a1a0a, 4);
  b.writeUInt32BE(13, 8);
  b.write('IHDR', 12);
  b.writeUInt32BE(w, 16);
  b.writeUInt32BE(h, 20);
  return b;
}

function jpeg(w, h) {
  const sof = Buffer.from([0xff, 0xc0, 0x00, 0x11, 0x08, h >> 8, h & 255, w >> 8, w & 255, 0x03]);
  return Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x04, 0x00, 0x00]), sof, Buffer.alloc(16)]);
}

function tempPack(requests, slots = []) {
  const dir = mkdtempSync(join(tmpdir(), 'artpack-'));
  mkdirSync(join(dir, 'studio'));
  mkdirSync(join(dir, 'art/char/lyria'), { recursive: true });
  writeFileSync(join(dir, 'studio/art-requests.json'), JSON.stringify({ schema: 'ero-game.art_slots/1', slots: requests }));
  writeFileSync(join(dir, 'art/art_slots.json'), JSON.stringify({ schema: 'ero-game.art_slots/1', pack_id: 'p', slots }));
  return dir;
}

test('slot ids, naming and directories follow docs/art-slots.md §2', () => {
  assert.deepEqual(parseSlotId('lyria.portrait.smile'), { subject: 'lyria', type: 'portrait', variant: 'smile' });
  assert.deepEqual(parseSlotId('tavern_interior.scene_bg'), { subject: 'tavern_interior', type: 'scene_bg', variant: null });
  assert.throws(() => parseSlotId('lyria.hat'));
  assert.equal(fileStem('tavern_backyard.scene_bg.night'), 'tavern_backyard__scene_bg__night');
  assert.equal(slotDir('lyria.portrait.sad'), 'char/lyria');
  assert.equal(slotDir('nyx_pact_sealed.cg'), 'cg');
  assert.equal(nextVersion(['lyria__portrait__v1.jpg', 'lyria__portrait__v3.jpg', 'lyria__portrait__smile__v9.jpg'], 'lyria__portrait'), 4);
});

test('image sizes from PNG and JPEG headers', () => {
  assert.deepEqual(imageSize(png(256, 128)), [256, 128]);
  assert.deepEqual(imageSize(jpeg(1920, 1080)), [1920, 1080]);
});

test('templates come from docs/art-slots.md', () => {
  const { templates, blocks } = parseTemplates(readFileSync(DOCS, 'utf8'));
  for (const t of ['character_full', 'character_bust', 'character_portrait', 'expression_variant', 'scene_bg', 'scene_bg_time_variant', 'cg']) assert.ok(templates[t], t);
  for (const b of ['STYLE_CHAR', 'ADULT', 'STYLE_BG']) assert.ok(blocks[b], b);
  assert.match(blocks.ADULT, /adult/i);
});

test('prompts: expression variants reuse the selected base portrait and keep the adult block', () => {
  const tpl = parseTemplates(readFileSync(DOCS, 'utf8'));
  const byId = new Map([['lyria.portrait', { id: 'lyria.portrait', status: 'selected', file: 'char/lyria/lyria__portrait__v1.jpg' }]]);
  const fields = { subjects: { lyria: { gender: 'elven woman', age: 28, adult_cues: 'mature face' } }, expressions: { sad: 'sad, eyes lowered' } };
  const p = renderPrompt({ id: 'lyria.portrait.sad' }, tpl, fields, byId);
  assert.equal(p.template, 'expression_variant');
  assert.deepEqual(p.references, ['char/lyria/lyria__portrait__v1.jpg']);
  assert.match(p.prompt, /Expression: sad, eyes lowered/);
  assert.match(p.prompt, /grown adult elven woman around 28/);
  assert.deepEqual(p.missing, []);
  const stale = { id: 'lyria.bust', description: 'old brief from before a cast remap' };
  assert.doesNotMatch(renderPrompt(stale, tpl, { subjects: { lyria: { hair: 'braid' } } }, byId).prompt, /old brief/);
  assert.match(renderPrompt(stale, tpl, {}, byId).prompt, /Brief: old brief/);
  const bg = renderPrompt({ id: 'cellar.scene_bg', description: 'barrels' }, tpl, { times: { default: { time_of_day: 'night', lighting: 'lamps' } }, defaults: { setting: 'interior' } }, new Map());
  assert.equal(bg.template, 'scene_bg');
  assert.match(bg.prompt, /Wide interior shot.*barrels.*Time: night/);
  assert.deepEqual(bg.missing, []);
});

test('picks enforce the art bible gates and move requests into the manifest', () => {
  const dir = tempPack([{ id: 'lyria.portrait', subject: 'lyria', type: 'portrait', status: 'needed', prompt_template: 'character_portrait' }], [
    { id: 'kiss.cg', subject: 'kiss', type: 'cg', variant: 'default', status: 'needed', rating: 'suggestive', cast: ['lyria'] },
  ]);
  const state = loadPack(dir, DOCS);
  assert.throws(() => applyPick(state, { id: 'lyria.portrait', file: 'char/lyria/lyria__portrait__v1.jpg', size: [1024, 1024] }), /adult-verified/);
  const slot = applyPick(state, { id: 'lyria.portrait', file: 'char/lyria/lyria__portrait__v1.jpg', size: [1024, 1024], adultVerified: true });
  assert.equal(slot.variant, 'neutral');
  assert.equal(slot.adult_verified, true);
  assert.equal(state.requests.slots.length, 0);
  assert.throws(() => applyPick(state, { id: 'kiss.cg', file: 'cg/kiss__cg__v1.jpg', size: [1920, 1080], adultVerified: true }), /consent/);
  const cg = applyPick(state, { id: 'kiss.cg', file: 'cg/kiss__cg__v1.jpg', size: [1920, 1080], adultVerified: true, consent: true });
  assert.deepEqual([cg.rating, cg.consent, cg.cast], ['suggestive', true, ['lyria']]);
  assert.equal(slotsById(state).size, 2);
});

test('labels: chapter names win, labels.json fills gaps, variants get a suffix', () => {
  const dir = tempPack([], [
    { id: 'lyria.portrait.smile', subject: 'lyria', type: 'portrait', variant: 'smile', status: 'needed' },
    { id: 'camp.cg', subject: 'camp', type: 'cg', status: 'needed' },
    { id: 'mystery.icon', subject: 'mystery', type: 'icon', status: 'needed' },
  ]);
  mkdirSync(join(dir, 'studio/characters'));
  writeFileSync(join(dir, 'studio/characters/companion-lyria.json'), JSON.stringify({ id: 'lyria', name: '莉瑞娅' }));
  writeFileSync(join(dir, 'art/labels.json'), JSON.stringify({ subjects: { lyria: '别名', camp: '营火之夜' }, variants: { smile: '微笑' } }));
  const state = loadPack(dir, DOCS);
  assert.deepEqual(applyLabels(state), ['mystery.icon']);
  assert.deepEqual(state.manifest.slots.map((s) => s.label), ['莉瑞娅（微笑）', '营火之夜', undefined]);
  assert.match(checkPack(state).warnings.join('\n'), /mystery\.icon: no player-visible name/);
});

test('CLI: candidate → pick → check round trip on a temp pack', () => {
  const dir = tempPack([{ id: 'lyria.portrait.sad', subject: 'lyria', type: 'portrait', status: 'needed' }], [
    { id: 'lyria.portrait', subject: 'lyria', type: 'portrait', variant: 'neutral', status: 'selected', file: 'char/lyria/lyria__portrait__v1.png', size: [64, 64], adult_verified: true },
  ]);
  writeFileSync(join(dir, 'art/char/lyria/lyria__portrait__v1.png'), png(64, 64));
  const cand = join(dir, 'cand.png');
  writeFileSync(cand, png(64, 64));
  const run = (...a) => execFileSync('node', [CLI, ...a], { encoding: 'utf8' });
  assert.match(run('prompt', dir, 'lyria.portrait.sad'), /expression_variant/);
  run('candidate', dir, 'lyria.portrait.sad', cand, '--note', 'round 1');
  assert.throws(() => execFileSync('node', [CLI, 'pick', dir, 'lyria.portrait.sad', cand], { stdio: 'pipe' }));
  assert.match(run('pick', dir, 'lyria.portrait.sad', cand, '--adult-verified'), /lyria__portrait__sad__v1\.png/);
  assert.ok(existsSync(join(dir, 'art/char/lyria/lyria__portrait__sad__v1.png')));
  const manifest = JSON.parse(readFileSync(join(dir, 'art/art_slots.json'), 'utf8'));
  assert.equal(manifest.slots.find((s) => s.id === 'lyria.portrait.sad').prompt_template, 'expression_variant');
  const log = JSON.parse(readFileSync(join(dir, 'art/candidates.json'), 'utf8'));
  assert.deepEqual(log.candidates.map((c) => c.status), ['picked']);
  assert.equal(JSON.parse(readFileSync(join(dir, 'studio/art-requests.json'), 'utf8')).slots.length, 0);
  assert.deepEqual(checkPack(loadPack(dir, DOCS)).errors, []);
  assert.match(run('check', dir), /ok/);
});

test('CLI: fallback selects open explicit CGs with their suggestive cut', () => {
  const dir = tempPack([], [
    { id: 'kiss.cg', subject: 'kiss', type: 'cg', variant: 'default', status: 'selected', file: 'cg/kiss__cg__v1.png', size: [64, 36], rating: 'suggestive', consent: true, cast: [], adult_verified: true },
    { id: 'kiss.cg.explicit', subject: 'kiss', type: 'cg', variant: 'explicit', status: 'needed', rating: 'explicit', consent: true, cast: [] },
  ]);
  mkdirSync(join(dir, 'art/cg'));
  writeFileSync(join(dir, 'art/cg/kiss__cg__v1.png'), png(64, 36));
  assert.match(execFileSync('node', [CLI, 'fallback', dir], { encoding: 'utf8' }), /kiss\.cg\.explicit/);
  const state = loadPack(dir, DOCS);
  const slot = slotsById(state).get('kiss.cg.explicit');
  assert.deepEqual([slot.status, slot.file, slot.rating, slot.fallback_of], ['selected', 'cg/kiss__cg__v1.png', 'suggestive', 'kiss.cg']);
  const { errors, warnings } = checkPack(state);
  assert.deepEqual(errors, []);
  assert.doesNotMatch(warnings.join('\n'), /does not follow/);
  slotsById(state).get('kiss.cg').file = 'cg/other.png';
  writeFileSync(join(dir, 'art/cg/other.png'), png(64, 36));
  assert.match(checkPack(state).errors.join('\n'), /fallback_of kiss\.cg does not share its file/);
});

test('JPEG sampling: Godot rejects non-11 chroma (ffmpeg yuvj444p from RGB input)', () => {
  const sof = (fs) => Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xc0, 0x00, 0x11, 0x08, 0, 8, 0, 8, fs.length]), Buffer.from(fs.flatMap((f, k) => [k + 1, f, 0])), Buffer.alloc(8)]);
  assert.deepEqual(jpegSampling(sof([0x22, 0x11, 0x11])), ['22', '11', '11']);
  assert.ok(godotDecodesJpeg(jpegSampling(sof([0x22, 0x11, 0x11]))));
  assert.ok(godotDecodesJpeg(jpegSampling(sof([0x11, 0x11, 0x11]))));
  assert.ok(!godotDecodesJpeg(jpegSampling(sof([0x12, 0x12, 0x12]))));
  assert.equal(jpegSampling(png(4, 4)), null);
});
