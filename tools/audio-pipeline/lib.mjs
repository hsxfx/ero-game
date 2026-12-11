// Audio slot pipeline helpers. Contract: docs/audio-slots.md, schema packs/schema/audio-slots.schema.json.
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';

export const SCHEMA = 'ero-game.audio_slots/1';
export const TYPES = ['scene_bgm', 'combat_bgm', 'ui_sfx', 'intimate_ambience'];
export const LICENSES = ['CC0-1.0', 'CC-BY-4.0', 'CC-BY-3.0', 'OGA-BY-3.0', 'original'];
export const ATTRIBUTION_LICENSES = ['CC-BY-4.0', 'CC-BY-3.0', 'OGA-BY-3.0'];
export const EXTS = ['ogg', 'mp3'];
export const HOOK_TYPES = {
  title: ['scene_bgm'], map: ['scene_bgm'], node: ['scene_bgm', 'combat_bgm'], background: ['scene_bgm'],
  combat: ['combat_bgm'], intimate: ['intimate_ambience'], ui: ['ui_sfx'],
};
export const TYPE_DIRS = { scene_bgm: 'bgm', combat_bgm: 'bgm', intimate_ambience: 'ambience', ui_sfx: 'sfx' };
export const TYPE_LABELS = { scene_bgm: '场景音乐', combat_bgm: '战斗音乐', ui_sfx: '界面音效', intimate_ambience: '亲密氛围' };
export const LICENSE_LABELS = {
  'CC0-1.0': 'CC0 1.0（公有领域）', 'CC-BY-4.0': 'CC BY 4.0', 'CC-BY-3.0': 'CC BY 3.0', 'OGA-BY-3.0': 'OGA-BY 3.0', original: '本项目原创',
};

const readJson = (p) => JSON.parse(readFileSync(p, 'utf8'));

export function parseSlotId(id) {
  const parts = String(id).split('.');
  if (parts.length < 2) return null;
  return { subject: parts[0], type: parts[1], variant: parts.slice(2).join('.') };
}

/** Pack plus its `start.carry.from_pack` chain, nearest first. Each entry: {dir, id, audio, collections}. */
export function loadChain(packDir, depth = 0) {
  const manifest = readJson(join(packDir, 'manifest.json'));
  const audioPath = join(packDir, 'audio', 'audio_slots.json');
  const collections = { nodes: [], encounters: [], chapters: [] };
  for (const f of manifest.content ?? []) {
    const p = join(packDir, f);
    if (!existsSync(p)) continue;
    const doc = readJson(p);
    for (const k of Object.keys(collections)) if (Array.isArray(doc[k])) collections[k].push(...doc[k]);
  }
  const self = {
    dir: packDir, id: manifest.id, manifest, collections, audioPath,
    audio: existsSync(audioPath) ? readJson(audioPath) : null,
  };
  const from = manifest.start?.carry?.from_pack;
  const parentDir = from ? join(dirname(packDir), from) : null;
  const rest = parentDir && depth < 8 && existsSync(join(parentDir, 'manifest.json')) ? loadChain(parentDir, depth + 1) : [];
  return [self, ...rest];
}

export function slotsById(audio) {
  return new Map((audio?.slots ?? []).map((s) => [s.id, s]));
}

/** Same id fallback as the runtime: exact, bare, any slot of that subject and type. */
export function declares(chain, id) {
  const p = parseSlotId(id);
  return chain.some((c) => (c.audio?.slots ?? []).some((s) => s.id === id || (p && s.subject === p.subject && s.type === p.type)));
}

export function fileStem(slot, version) {
  const p = parseSlotId(slot.id);
  return `${TYPE_DIRS[p.type]}/${[p.subject, p.type, p.variant].filter(Boolean).join('__')}__v${version}`;
}

export function licenseErrors(slot) {
  const out = [];
  if (!slot.file) return out;
  const lic = slot.license;
  if (!lic || typeof lic !== 'object') return [`${slot.id}: has a file but no license`];
  if (!LICENSES.includes(lic.spdx)) out.push(`${slot.id}: license ${lic.spdx} not in ${LICENSES.join(', ')}`);
  if (!lic.author) out.push(`${slot.id}: license needs author`);
  if (lic.spdx !== 'original' && !/^https?:\/\//.test(lic.source_url ?? '')) out.push(`${slot.id}: license ${lic.spdx} needs source_url`);
  return out;
}

/** Structural + cross-reference + credits check. Returns {errors, warnings}. */
export function checkPack(chain) {
  const [own] = chain;
  const errors = [];
  const warnings = [];
  if (!own.audio) return { errors: [`${own.id}: no audio/audio_slots.json`], warnings };
  const a = own.audio;
  if (a.schema !== SCHEMA) errors.push(`schema must be ${SCHEMA}`);
  const seen = new Set();
  for (const s of a.slots ?? []) {
    const p = parseSlotId(s.id);
    if (seen.has(s.id)) errors.push(`${s.id}: duplicate slot`);
    seen.add(s.id);
    if (!TYPES.includes(s.type) || !p || p.type !== s.type) errors.push(`${s.id}: id/type mismatch (${s.type})`);
    if (p && p.subject !== s.subject) errors.push(`${s.id}: subject must be ${p.subject}`);
    if (!s.label) errors.push(`${s.id}: needs a zh-CN label`);
    if (s.status === 'selected' && !s.file) errors.push(`${s.id}: selected without file`);
    if (s.file) {
      if (!EXTS.includes(s.file.split('.').pop())) errors.push(`${s.id}: file must be .ogg or .mp3`);
      if (!existsSync(join(own.dir, 'audio', s.file))) errors.push(`${s.id}: file audio/${s.file} missing`);
    }
    errors.push(...licenseErrors(s));
  }
  const ids = Object.fromEntries(Object.entries(own.collections).map(([k, v]) => [k, new Set(v.map((x) => x.id))]));
  for (const h of a.hooks ?? []) {
    const where = `${h.on} hook -> ${h.slot}`;
    if (!HOOK_TYPES[h.on]) { errors.push(`${where}: unknown hook`); continue; }
    if (!declares(chain, h.slot)) errors.push(`${where}: slot not declared in this pack or the packs it continues`);
    else if (!HOOK_TYPES[h.on].includes(parseSlotId(h.slot)?.type)) errors.push(`${where}: ${h.on} hooks take ${HOOK_TYPES[h.on].join('/')}`);
    for (const n of h.nodes ?? []) if (!ids.nodes.has(n)) errors.push(`${where}: node ${n} missing`);
    if (h.encounter && !ids.encounters.has(h.encounter)) errors.push(`${where}: encounter ${h.encounter} missing`);
    if (h.chapter && !ids.chapters.has(h.chapter)) errors.push(`${where}: chapter ${h.chapter} missing`);
    if (h.prefix && ![...ids.nodes].some((n) => n.startsWith(h.prefix))) errors.push(`${where}: no node starts with ${h.prefix}`);
    if (h.background && !own.collections.nodes.some((n) => String(n.background ?? '').startsWith(h.background))) {
      warnings.push(`${where}: no node background starts with ${h.background}`);
    }
  }
  const creditsPath = join(own.dir, 'audio', 'CREDITS.md');
  if (!existsSync(creditsPath)) errors.push('audio/CREDITS.md missing (run: audio.mjs credits <pack> --write)');
  else if (readFileSync(creditsPath, 'utf8') !== renderCredits(own)) errors.push('audio/CREDITS.md is stale (run: audio.mjs credits <pack> --write)');
  return { errors, warnings };
}

/** Hooks that point at each slot id, across the whole chain (inherited slots count too). */
export function hookCounts(chain) {
  const m = new Map();
  for (const c of chain) for (const h of c.audio?.hooks ?? []) m.set(h.slot, (m.get(h.slot) ?? 0) + 1);
  return m;
}

const cell = (s) => String(s ?? '').replace(/\|/g, '\\|');

export function renderCredits(own) {
  const slots = own.audio?.slots ?? [];
  const files = slots.filter((s) => s.file);
  const placeholders = slots.filter((s) => !s.file);
  const lines = [
    '# 音频署名',
    '',
    `内容包：\`${own.id}\`。本文件由 \`node tools/audio-pipeline/audio.mjs credits <pack> --write\` 根据 \`audio_slots.json\` 生成，请勿手改。`,
    '只收录可再分发许可（CC0、CC BY 系列、OGA-BY 或本项目原创）的音频；不得使用来源不明或受版权保护的曲目。',
    '',
    '## 已收录音频',
    '',
  ];
  if (files.length === 0) lines.push('暂无。');
  else {
    lines.push('| 槽位 | 中文名 | 状态 | 文件 | 原曲名 | 作者 | 许可 | 来源 | 修改 |', '| --- | --- | --- | --- | --- | --- | --- | --- | --- |');
    for (const s of files) {
      const l = s.license ?? {};
      lines.push(`| \`${s.id}\` | ${cell(s.label)} | ${s.status} | \`${cell(s.file)}\` | ${cell(l.title)} | ${cell(l.author)} | ${cell(LICENSE_LABELS[l.spdx] ?? l.spdx)} | ${cell(l.source_url)} | ${cell(l.modified)} |`);
    }
  }
  lines.push('', '## 程序生成的占位音', '');
  if (placeholders.length === 0) lines.push('暂无。');
  else {
    lines.push('以下槽位尚无音频文件，运行时用 `runtime/scripts/audio/audio_synth.gd` 按 `placeholder` 配方即时合成占位音（本项目原创，随仓库 MIT 许可发布）。', '');
    lines.push('| 槽位 | 中文名 | 类型 | 占位配方 |', '| --- | --- | --- | --- |');
    for (const s of placeholders) {
      lines.push(`| \`${s.id}\` | ${cell(s.label)} | ${TYPE_LABELS[s.type] ?? s.type} | ${cell(placeholderLabel(s.placeholder))} |`);
    }
  }
  return lines.join('\n') + '\n';
}

export const canonicalJson = (o) => JSON.stringify(o, null, 1) + '\n';

/** Placeholder recipe as shown in CREDITS.md: preset, plus the ambient bed when there is one. */
export function placeholderLabel(ph) {
  if (!ph?.preset) return '默认';
  return ph.bed ? `${ph.preset} + ${ph.bed}` : ph.preset;
}
