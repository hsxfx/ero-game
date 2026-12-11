// Art pipeline core: art requests → prompts → candidates → picks → art/art_slots.json.
// Pure Node (no dependencies) so tools/ and studio/ can both import it.
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

export const SCHEMA = 'ero-game.art_slots/1';
export const TYPES = ['portrait', 'bust', 'full', 'scene_bg', 'cg', 'ui', 'token', 'icon'];
export const CHARACTER_TYPES = ['portrait', 'bust', 'full', 'token'];
export const CG_RATINGS = ['sfw', 'suggestive', 'explicit'];
const BARE_VARIANT = { portrait: 'neutral' };

export const canonicalJson = (value) => `${JSON.stringify(value, null, 2)}\n`;
export const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');

/** `lyria.portrait.smile` → { subject, type, variant|null }. */
export function parseSlotId(id) {
  const parts = String(id).split('.');
  const typeAt = parts.findIndex((p) => TYPES.includes(p));
  if (typeAt < 1 || typeAt < parts.length - 2) throw new Error(`bad slot id ${id}: want <subject>.<type>[.<variant>]`);
  return { subject: parts.slice(0, typeAt).join('.'), type: parts[typeAt], variant: parts[typeAt + 1] ?? null };
}

/** File name per docs/art-slots.md §2: <subject>__<slot>[__<variant>]__v<N>.<ext>. */
export function fileStem(id) {
  const { subject, type, variant } = parseSlotId(id);
  return [subject, type, ...(variant ? [variant] : [])].join('__');
}

export function slotDir(id) {
  const { subject, type } = parseSlotId(id);
  if (CHARACTER_TYPES.includes(type)) return `char/${subject}`;
  return { scene_bg: 'bg', cg: 'cg', ui: 'ui', icon: 'icon' }[type];
}

/** Next unused v<N> for a slot stem among existing files of a directory. */
export function nextVersion(names, stem) {
  let max = 0;
  const re = new RegExp(`^${stem.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}__v(\\d+)\\.[a-z]+$`);
  for (const n of names) {
    const m = re.exec(n);
    if (m) max = Math.max(max, Number(m[1]));
  }
  return max + 1;
}

/** [width, height] of a PNG or JPEG buffer. */
export function imageSize(buf) {
  if (buf.length > 24 && buf.readUInt32BE(0) === 0x89504e47) return [buf.readUInt32BE(16), buf.readUInt32BE(20)];
  if (buf[0] === 0xff && buf[1] === 0xd8) {
    let i = 2;
    while (i + 9 < buf.length) {
      if (buf[i] !== 0xff) { i++; continue; }
      const marker = buf[i + 1];
      const len = buf.readUInt16BE(i + 2);
      if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
        return [buf.readUInt16BE(i + 7), buf.readUInt16BE(i + 5)];
      }
      i += 2 + len;
    }
  }
  throw new Error('unsupported image (want PNG or JPEG)');
}

/**
 * JPEG sampling factors per component as `HV` hex pairs (`'22'` = 2x2), or null for non-JPEG.
 * Godot's decoder needs chroma at `11` with luma `11`/`12`/`21`/`22`; ffmpeg's yuvj444p output
 * (all `12`) loads elsewhere but fails in Godot with error 16.
 */
export function jpegSampling(buf) {
  if (buf[0] !== 0xff || buf[1] !== 0xd8) return null;
  for (let i = 2; i + 9 < buf.length; ) {
    if (buf[i] !== 0xff) { i++; continue; }
    const marker = buf[i + 1];
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
      return Array.from({ length: buf[i + 9] }, (_, k) => buf[i + 11 + 3 * k].toString(16).padStart(2, '0'));
    }
    i += 2 + buf.readUInt16BE(i + 2);
  }
  return null;
}

export function godotDecodesJpeg(sampling) {
  if (!sampling || sampling.length === 1) return true;
  return ['11', '12', '21', '22'].includes(sampling[0]) && sampling.slice(1).every((f) => f === '11');
}

/**
 * Templates from docs/art-slots.md §4: the STYLE_CHAR / ADULT / STYLE_BG blockquotes and every
 * "### `name`" heading followed by a fenced block. The doc stays the single source of truth.
 */
export function parseTemplates(markdown) {
  const blocks = {};
  const blockRe = /`([A-Z_]+)`:\s*\n\n((?:>.*\n?)+)/g;
  for (const m of markdown.matchAll(blockRe)) {
    blocks[m[1]] = m[2].split('\n').map((l) => l.replace(/^>\s?/, '')).join(' ').replace(/\s+/g, ' ').trim();
  }
  const templates = {};
  const tplRe = /^### `([a-z_]+)`\s*\n[\s\S]*?```\n([\s\S]*?)```/gm;
  for (const m of markdown.matchAll(tplRe)) templates[m[1]] = m[2].replace(/\s+/g, ' ').trim();
  return { blocks, templates };
}

/** Fills {field} and {a|b} placeholders; unknown fields stay in place and are reported. */
export function fill(text, fields, missing) {
  return text.replace(/\{([a-z_|]+)\}/gi, (whole, key) => {
    if (key.includes('|')) {
      const pick = fields.setting && key.split('|').includes(fields.setting) ? fields.setting : null;
      if (pick) return pick;
      missing.add('setting');
      return whole;
    }
    const v = fields[key];
    if (v === undefined || v === null || v === '') {
      missing.add(key);
      return whole;
    }
    return String(v);
  });
}

const AUTO_TEMPLATES = ['character_full', 'character_bust', 'character_portrait', 'expression_variant', 'scene_bg', 'scene_bg_time_variant'];

/** Variants of an already-selected base reuse it as reference (expression/time variant); a custom template wins. */
export function templateFor(slot, selectedIds) {
  if (slot.prompt_template && !AUTO_TEMPLATES.includes(slot.prompt_template)) return slot.prompt_template;
  const { subject, type, variant } = parseSlotId(slot.id);
  if (type === 'token') return 'token_from_portrait';
  const hasBase = variant && variant !== (BARE_VARIANT[type] ?? 'default') && selectedIds.has(`${subject}.${type}`);
  if (CHARACTER_TYPES.includes(type)) return hasBase ? 'expression_variant' : `character_${type}`;
  if (type === 'scene_bg') return hasBase ? 'scene_bg_time_variant' : 'scene_bg';
  return slot.prompt_template ?? type;
}

/** Reference images per docs/art-slots.md consistency rules, as art/-relative files. */
export function referencesFor(slot, template, byId) {
  const { subject, type } = parseSlotId(slot.id);
  const file = (id) => (byId.get(id)?.status === 'selected' ? byId.get(id).file : null);
  const refs = [];
  if (template === 'expression_variant') refs.push(file(`${subject}.${type}`));
  else if (type === 'portrait' || type === 'bust') refs.push(file(`${subject}.full`));
  else if (template === 'scene_bg_time_variant') refs.push(file(`${subject}.scene_bg`));
  else if (type === 'cg') {
    for (const who of slot.cast ?? []) refs.push(file(`${who}.full`), file(`${who}.portrait`));
    if (slot.location) refs.push(file(`${slot.location}.scene_bg`));
  }
  return refs.filter(Boolean);
}

/**
 * Renders the prompt for one slot.
 * fieldsDoc = art/prompt_fields.json: { defaults, subjects: {<id>: {...}}, expressions: {<variant>: text}, times: {<variant>: {time_of_day, lighting}} }.
 */
export function renderPrompt(slot, { templates, blocks }, fieldsDoc = {}, byId = new Map()) {
  const selectedIds = new Set([...byId.values()].filter((s) => s.status === 'selected').map((s) => s.id));
  const template = templateFor(slot, selectedIds);
  const body = templates[template];
  const { subject, type, variant } = parseSlotId(slot.id);
  if (!body) return { id: slot.id, template, prompt: null, aspect: null, references: referencesFor(slot, template, byId), missing: [`template:${template}`] };
  const v = variant ?? BARE_VARIANT[type] ?? 'default';
  const fields = {
    ...(fieldsDoc.defaults ?? {}),
    ...(fieldsDoc.subjects?.[subject] ?? {}),
    ...(slot.prompt_fields ?? {}),
  };
  const exprKey = v === 'default' ? 'neutral' : v;
  if (CHARACTER_TYPES.includes(type)) fields.expression ??= fieldsDoc.expressions?.[exprKey] ?? (exprKey === 'neutral' ? 'calm neutral' : exprKey);
  if (type === 'scene_bg') {
    Object.assign(fields, { ...(fieldsDoc.times?.[v] ?? {}), ...fields });
    fields.location_description ??= slot.description;
    fields.time_of_day ??= fieldsDoc.times?.[v]?.time_of_day ?? (v === 'default' ? undefined : v);
  }
  if (type === 'cg') fields.rating_clause ??= { sfw: '', suggestive: 'Suggestive but non-explicit, fully clothed, mutual and consensual.' }[slot.rating ?? 'sfw'];
  const missing = new Set();
  const expanded = {
    ...fields,
    STYLE_CHAR: blocks.STYLE_CHAR,
    STYLE_BG: blocks.STYLE_BG,
    ADULT: blocks.ADULT && body.includes('{ADULT}') ? fill(blocks.ADULT, fields, missing) : undefined,
  };
  let prompt = fill(body, expanded, missing);
  // Look anchors on file are the drawn character; a request brief can predate a cast remap.
  const hasAnchors = CHARACTER_TYPES.includes(type) && fieldsDoc.subjects?.[subject]?.hair;
  if (slot.description && !hasAnchors && !body.includes('{location_description}')) prompt += ` Brief: ${slot.description}`;
  const aspect = { portrait: '1:1', bust: '3:4', full: '3:4', scene_bg: '16:9', cg: '16:9' }[type] ?? null;
  return { id: slot.id, template, prompt, aspect, references: referencesFor(slot, template, byId), missing: [...missing].sort() };
}

/** Loads a pack's art state. packDir is packs/<pack_id>. */
export function loadPack(packDir, docsPath) {
  const read = (p, fallback) => (existsSync(p) ? JSON.parse(readFileSync(p, 'utf8')) : fallback);
  const studioManifest = read(join(packDir, 'studio/manifest.json'), null);
  const requestsRel = studioManifest?.files?.artRequests ?? 'art-requests.json';
  const requestsPath = join(packDir, 'studio', requestsRel);
  const manifestPath = join(packDir, 'art/art_slots.json');
  const candidatesPath = join(packDir, 'art/candidates.json');
  const fieldsPath = join(packDir, 'art/prompt_fields.json');
  const manifest = read(manifestPath, { schema: SCHEMA, pack_id: packDir.split('/').filter(Boolean).pop(), slots: [] });
  const parent = studioManifest?.continues?.pack ? join(packDir, '..', studioManifest.continues.pack) : null;
  return {
    packDir,
    parentDir: parent && existsSync(join(parent, 'art/art_slots.json')) ? parent : null,
    paths: { requests: requestsPath, manifest: manifestPath, candidates: candidatesPath, fields: fieldsPath },
    requests: read(requestsPath, { schema: SCHEMA, slots: [] }),
    manifest,
    candidates: read(candidatesPath, { schema: 'ero-game.art_candidates/1', pack_id: manifest.pack_id, candidates: [] }),
    fieldsDoc: read(fieldsPath, {}),
    labelsDoc: read(join(packDir, 'art/labels.json'), {}),
    templates: parseTemplates(readFileSync(docsPath, 'utf8')),
  };
}

export const slotsById = (state) => new Map(state.manifest.slots.map((s) => [s.id, s]));

/** Open work: requested slots plus manifest slots still `needed`, merged by id (manifest wins). */
export function openSlots(state) {
  const byId = slotsById(state);
  const out = new Map();
  for (const r of state.requests.slots ?? []) if (byId.get(r.id)?.status !== 'selected') out.set(r.id, { ...r, source: 'request' });
  for (const s of state.manifest.slots) if (s.status !== 'selected' && !out.has(s.id)) out.set(s.id, { ...s, source: 'manifest' });
  return [...out.values()];
}

export function findSlot(state, id) {
  return slotsById(state).get(id) ?? (state.requests.slots ?? []).find((r) => r.id === id) ?? { id, ...parseSlotId(id) };
}

export function recordCandidate(state, { id, file, buf, prompt, note, at = new Date().toISOString() }) {
  const entry = {
    id,
    file,
    sha256: sha256(buf),
    size: imageSize(buf),
    template: prompt?.template,
    prompt: prompt?.prompt,
    references: prompt?.references,
    note,
    at,
    status: 'candidate',
  };
  const list = state.candidates.candidates;
  const same = list.findIndex((c) => c.id === id && c.sha256 === entry.sha256);
  if (same >= 0) list[same] = { ...list[same], ...Object.fromEntries(Object.entries(entry).filter(([, v]) => v !== undefined)) };
  else list.push(entry);
  return entry;
}

/**
 * Applies a pick: builds the selected slot entry (keeps manifest-only fields such as cg cast/rating),
 * replaces or appends it in the manifest in place, drops the request, marks the candidate picked.
 * Throws when the art-bible gates fail (adult_verified on characters, consent on non-sfw CGs).
 */
export function applyPick(state, { id, file, size, adultVerified = false, consent, note, sourceSha }) {
  const { subject, type, variant } = parseSlotId(id);
  const byId = slotsById(state);
  const request = (state.requests.slots ?? []).find((r) => r.id === id);
  const prior = byId.get(id) ?? request ?? {};
  const selectedIds = new Set([...byId.values()].filter((s) => s.status === 'selected').map((s) => s.id));
  const slot = {
    id,
    subject,
    type,
    variant: variant ?? prior.variant ?? BARE_VARIANT[type] ?? 'default',
    status: 'selected',
    file,
    size,
    prompt_template: templateFor({ ...prior, id }, selectedIds),
  };
  for (const k of ['path', 'rating', 'cast', 'consent', 'nine_slice', 'content_inset', 'name_plate']) if (prior[k] !== undefined) slot[k] = prior[k];
  if (consent !== undefined) slot.consent = consent;
  if (CHARACTER_TYPES.includes(type) || (type === 'cg' && (slot.cast ?? []).length)) {
    if (!(adultVerified || prior.adult_verified === true)) throw new Error(`${id}: character art needs --adult-verified (art bible: adults only)`);
    slot.adult_verified = true;
  }
  if (type === 'cg') {
    const rating = slot.rating ?? 'sfw';
    if (!CG_RATINGS.includes(rating)) throw new Error(`${id}: bad rating ${rating}`);
    if (rating !== 'sfw' && slot.consent !== true) throw new Error(`${id}: ${rating} CG needs consent: true (art bible §6)`);
  }
  const notes = note ?? prior.notes;
  if (notes) slot.notes = notes;
  const label = slotLabel(id, subjectLabels(state), state.labelsDoc?.variants);
  if (label) slot.label = label;

  const at = state.manifest.slots.findIndex((s) => s.id === id);
  if (at >= 0) state.manifest.slots[at] = slot;
  else state.manifest.slots.push(slot);
  if (request) state.requests.slots = state.requests.slots.filter((r) => r.id !== id);
  for (const c of state.candidates.candidates) {
    if (c.id !== id) continue;
    if (sourceSha && c.sha256 === sourceSha) c.status = 'picked';
    else if (c.status === 'picked') c.status = 'superseded';
  }
  return slot;
}

/**
 * Player-visible names per subject: studio characters / monsters / items / locations (chapter data
 * wins, so writer renames flow through), then art/labels.json for the rest (CGs, UI, extra locations).
 */
export function subjectLabels(state) {
  const out = {};
  const studio = join(state.packDir, 'studio');
  const read = (p) => {
    try {
      return JSON.parse(readFileSync(p, 'utf8'));
    } catch {
      return null;
    }
  };
  for (const f of listDir(join(studio, 'characters'))) {
    const c = read(join(studio, 'characters', f));
    if (c?.id && c.name) out[c.id] = c.name;
  }
  for (const f of listDir(join(studio, 'monsters'))) for (const m of read(join(studio, 'monsters', f))?.monsters ?? []) if (m.id && m.name) out[m.id] ??= m.name;
  for (const it of read(join(studio, 'items.json'))?.items ?? []) if (it.id && it.name) out[it.id] ??= it.name;
  for (const l of read(join(studio, 'beats.json'))?.locations ?? []) {
    const subject = typeof l.art === 'string' ? l.art.split('.')[0] : null;
    if (subject && l.name) out[subject] ??= l.name;
  }
  for (const [k, v] of Object.entries(state.labelsDoc?.subjects ?? {})) out[k] ??= v;
  return out;
}

/** `莉瑞娅（微笑）` for variants with a known label; the bare subject name otherwise. */
export function slotLabel(id, subjects, variants = {}) {
  const { subject, variant } = parseSlotId(id);
  const base = subjects[subject];
  if (!base) return null;
  return variant && variants[variant] ? `${base}（${variants[variant]}）` : base;
}

/** Writes `label` on every slot that can be named; returns ids that stay unnamed. */
export function applyLabels(state) {
  const subjects = subjectLabels(state);
  const unnamed = [];
  for (const s of state.manifest.slots) {
    const label = slotLabel(s.id, subjects, state.labelsDoc?.variants);
    if (label) s.label = label;
    else unnamed.push(s.id);
  }
  return unnamed;
}

/** Removes requests whose slot is already selected in the manifest; returns their ids. */
export function dropSelectedRequests(state) {
  const selected = new Set(state.manifest.slots.filter((s) => s.status === 'selected').map((s) => s.id));
  const dropped = (state.requests.slots ?? []).filter((r) => selected.has(r.id)).map((r) => r.id);
  state.requests.slots = (state.requests.slots ?? []).filter((r) => !selected.has(r.id));
  return dropped;
}

/** Consistency checks over art/: files exist, naming, sizes, art-bible gates, stale requests. */
export function checkPack(state) {
  const errors = [];
  const warnings = [];
  const artDir = join(state.packDir, 'art');
  const seen = new Set();
  for (const s of state.manifest.slots) {
    if (seen.has(s.id)) errors.push(`${s.id}: duplicate slot id`);
    seen.add(s.id);
    let parsed;
    try {
      parsed = parseSlotId(s.id);
    } catch (e) {
      errors.push(e.message);
      continue;
    }
    if (parsed.subject !== s.subject || parsed.type !== s.type) errors.push(`${s.id}: subject/type do not match the id`);
    if (s.status !== 'selected') continue;
    const p = join(artDir, s.file ?? '');
    if (!s.file || !existsSync(p)) {
      errors.push(`${s.id}: file ${s.file} missing`);
      continue;
    }
    const base = s.file.split('/').pop();
    if (s.fallback_of && !state.manifest.slots.some((o) => o.id === s.fallback_of && o.file === s.file)) errors.push(`${s.id}: fallback_of ${s.fallback_of} does not share its file`);
    if (!s.fallback_of && !new RegExp(`^${fileStem(s.id).replace(/[.]/g, '\\.')}__v\\d+\\.(jpg|png)$`).test(base)) warnings.push(`${s.id}: file name ${base} does not follow ${fileStem(s.id)}__v<N>`);
    if (!s.file.startsWith(`${slotDir(s.id)}/`)) warnings.push(`${s.id}: file not under ${slotDir(s.id)}/`);
    try {
      const fileBuf = readFileSync(p);
      const size = imageSize(fileBuf);
      const sampling = jpegSampling(fileBuf);
      if (!godotDecodesJpeg(sampling)) errors.push(`${s.id}: JPEG sampling ${sampling.join('/')} does not load in Godot; re-encode with ffmpeg -pix_fmt yuvj420p`);
      if (s.size && (s.size[0] !== size[0] || s.size[1] !== size[1])) errors.push(`${s.id}: size ${s.size} but file is ${size}`);
    } catch (e) {
      errors.push(`${s.id}: ${e.message}`);
    }
    if (CHARACTER_TYPES.includes(s.type) && s.adult_verified !== true) errors.push(`${s.id}: selected character art without adult_verified`);
    if (s.type === 'cg' && (s.rating ?? 'sfw') !== 'sfw' && s.consent !== true) errors.push(`${s.id}: ${s.rating} CG without consent: true`);
  }
  const selected = new Set(state.manifest.slots.filter((s) => s.status === 'selected').map((s) => s.id));
  for (const r of state.requests.slots ?? []) if (selected.has(r.id)) warnings.push(`${r.id}: requested but already selected (run pick or drop the request)`);
  const subjects = subjectLabels(state);
  for (const s of state.manifest.slots) {
    const want = slotLabel(s.id, subjects, state.labelsDoc?.variants);
    if (!want) warnings.push(`${s.id}: no player-visible name (add the subject to art/labels.json)`);
    else if (s.label !== want) warnings.push(`${s.id}: label ${s.label ?? '(none)'} should be ${want} (run art.mjs labels)`);
  }
  return { errors, warnings };
}

export function listDir(dir) {
  return existsSync(dir) ? readdirSync(dir) : [];
}
