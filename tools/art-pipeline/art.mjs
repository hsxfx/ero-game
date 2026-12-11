#!/usr/bin/env node
// Art pipeline CLI. See docs/art-slots.md §5.
//   node tools/art-pipeline/art.mjs status    <pack>
//   node tools/art-pipeline/art.mjs prompt    <pack> <slot-id>|--all [--json]
//   node tools/art-pipeline/art.mjs candidate <pack> <slot-id> <image> [--note text]
//   node tools/art-pipeline/art.mjs pick      <pack> <slot-id> <image> [--adult-verified] [--consent] [--resize WxH] [--version N] [--note text] [--dry-run]
//   node tools/art-pipeline/art.mjs token     <pack> <subject> --ring party|enemy
//   node tools/art-pipeline/art.mjs labels    <pack>
//   node tools/art-pipeline/art.mjs sync      <pack>
//   node tools/art-pipeline/art.mjs fallback  <pack>
//   node tools/art-pipeline/art.mjs check     <pack>
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  applyLabels, applyPick, canonicalJson, checkPack, dropSelectedRequests, fileStem, findSlot, imageSize, listDir, loadPack, nextVersion,
  openSlots, recordCandidate, renderPrompt, sha256, slotDir, slotsById,
} from './lib.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const DOCS = resolve(here, '../../docs/art-slots.md');
const UPSCALE = 'lanczos,unsharp=3:3:0.3';
// realesrgan-ncnn-vulkan binary (models dir next to it). Upscales go through it, then Lanczos to the exact size.
const ESRGAN = process.env.ART_ESRGAN && existsSync(process.env.ART_ESRGAN) ? process.env.ART_ESRGAN : null;
// 256 px token; the portrait disc (radius `inner`) sits under the ring's inner edge (radius 109).
// zoom/top: square crop of the portrait (fraction of width, offset from the top) that keeps the face.
const TOKEN = { size: 256, inner: 111, zoom: 0.72, top: 0.04 };

const argv = process.argv.slice(2);
const flags = {};
const pos = [];
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (!a.startsWith('--')) pos.push(a);
  else if (['--note', '--resize', '--version', '--docs', '--ring'].includes(a)) flags[a.slice(2)] = argv[++i];
  else flags[a.slice(2)] = true;
}
const [cmd, packArg, idArg, imageArg] = pos;
const die = (msg) => {
  console.error(`error: ${msg}`);
  process.exit(1);
};
if (!cmd || !packArg) die('usage: art.mjs <status|prompt|candidate|pick|check> <pack> ...');

const packDir = resolve(packArg);
const state = loadPack(packDir, flags.docs ? resolve(flags.docs) : DOCS);
const save = () => {
  if (flags['dry-run']) return;
  writeFileSync(state.paths.manifest, canonicalJson(state.manifest));
  if (existsSync(dirname(state.paths.requests))) writeFileSync(state.paths.requests, canonicalJson(state.requests));
  writeFileSync(state.paths.candidates, canonicalJson(state.candidates));
};
const prompt = (id) => renderPrompt(findSlot(state, id), state.templates, state.fieldsDoc, slotsById(state));

switch (cmd) {
  case 'status': {
    const open = openSlots(state);
    const counts = new Map();
    for (const c of state.candidates.candidates) counts.set(c.id, (counts.get(c.id) ?? 0) + 1);
    const selected = state.manifest.slots.filter((s) => s.status === 'selected').length;
    console.log(`${state.manifest.pack_id}: ${selected} selected, ${open.length} open`);
    for (const s of open) console.log(`  ${s.id.padEnd(40)} ${s.source.padEnd(8)} candidates=${counts.get(s.id) ?? 0}${s.description ? `  ${s.description}` : ''}`);
    break;
  }
  case 'prompt': {
    const ids = flags.all ? openSlots(state).map((s) => s.id) : [idArg ?? die('slot id or --all')];
    const out = ids.map(prompt);
    if (flags.json) console.log(JSON.stringify(out, null, 2));
    else for (const p of out) {
      console.log(`## ${p.id}  [${p.template}${p.aspect ? `, ${p.aspect}` : ''}]`);
      if (p.references.length) console.log(`refs: ${p.references.map((r) => `art/${r}`).join(', ')}`);
      if (p.missing.length) console.log(`missing fields: ${p.missing.join(', ')} (add them to art/prompt_fields.json)`);
      console.log(`${p.prompt}\n`);
    }
    break;
  }
  case 'candidate': {
    if (!idArg || !imageArg) die('candidate <pack> <slot-id> <image>');
    const buf = readFileSync(imageArg);
    const entry = recordCandidate(state, { id: idArg, file: resolve(imageArg), buf, prompt: prompt(idArg), note: flags.note });
    save();
    console.log(`candidate ${idArg} ${entry.size.join('x')} ${entry.sha256.slice(0, 12)}`);
    break;
  }
  case 'pick': {
    if (!idArg || !imageArg) die('pick <pack> <slot-id> <image>');
    const srcBuf = readFileSync(imageArg);
    const ext = extname(imageArg).toLowerCase() === '.png' ? 'png' : 'jpg';
    const dir = slotDir(idArg);
    const absDir = join(packDir, 'art', dir);
    const version = flags.version ? Number(flags.version) : nextVersion(listDir(absDir), fileStem(idArg));
    const rel = `${dir}/${fileStem(idArg)}__v${version}.${ext}`;
    const dest = join(packDir, 'art', rel);
    if (!state.candidates.candidates.some((c) => c.id === idArg && c.sha256 === sha256(srcBuf))) {
      recordCandidate(state, { id: idArg, file: resolve(imageArg), buf: srcBuf, prompt: prompt(idArg), note: flags.note });
    }
    let buf = srcBuf;
    let tmp;
    if (flags.resize) {
      const [w, h] = String(flags.resize).split('x').map(Number);
      tmp = mkdtempSync(join(tmpdir(), 'art-'));
      const out = join(tmp, `out.${ext}`);
      let src = resolve(imageArg);
      let filter = UPSCALE;
      const [sw, sh] = imageSize(srcBuf);
      if (ESRGAN && (w > sw || h > sh)) {
        const scale = Math.max(w / sw, h / sh) > 2 ? 4 : 2;
        src = join(tmp, 'sr.png');
        execFileSync(ESRGAN, ['-i', resolve(imageArg), '-o', src, '-n', scale === 4 ? 'realesrgan-x4plus-anime' : 'realesr-animevideov3', '-s', String(scale)], { stdio: 'ignore' });
        filter = 'lanczos';
      }
      // Godot's JPEG decoder rejects 4:4:4 chroma, which ffmpeg picks for RGB input.
      const pix = ext === 'jpg' ? ['-pix_fmt', 'yuvj420p'] : [];
      execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', src, '-vf', `scale=${w}:${h}:flags=${filter}`, ...pix, '-q:v', '2', out]);
      buf = readFileSync(out);
    }
    const slot = applyPick(state, {
      id: idArg, file: rel, size: imageSize(buf), adultVerified: !!flags['adult-verified'],
      consent: flags.consent ? true : undefined, note: flags.note, sourceSha: sha256(srcBuf),
    });
    if (!flags['dry-run']) {
      mkdirSync(absDir, { recursive: true });
      writeFileSync(dest, buf);
    }
    if (tmp) rmSync(tmp, { recursive: true, force: true });
    save();
    console.log(`${flags['dry-run'] ? 'would pick' : 'picked'} ${idArg} → art/${rel} ${slot.size.join('x')}`);
    break;
  }
  case 'token': {
    // token <pack> <subject> --ring party|enemy : round combat token from the subject's selected portrait.
    const subject = idArg ?? die('token <pack> <subject> --ring <name>');
    const ring = flags.ring ?? die('--ring party|enemy (the token_ring_<name>.ui slot)');
    const byId = slotsById(state);
    const portrait = byId.get(`${subject}.portrait`);
    let frame = byId.get(`token_ring_${ring}.ui`);
    let frameDir = packDir;
    for (let up = state.parentDir; frame?.status !== 'selected' && up; ) {
      const parentState = loadPack(up, flags.docs ? resolve(flags.docs) : DOCS);
      frameDir = up;
      frame = slotsById(parentState).get(`token_ring_${ring}.ui`);
      up = parentState.parentDir;
    }
    if (portrait?.status !== 'selected') die(`${subject}.portrait is not selected`);
    if (frame?.status !== 'selected') die(`token_ring_${ring}.ui is not selected`);
    const id = `${subject}.token`;
    const dir = slotDir(id);
    const absDir = join(packDir, 'art', dir);
    const version = flags.version ? Number(flags.version) : nextVersion(listDir(absDir), fileStem(id));
    const rel = `${dir}/${fileStem(id)}__v${version}.png`;
    const tmp = mkdtempSync(join(tmpdir(), 'token-'));
    const out = join(tmp, 'token.png');
    const { size: d, inner, zoom, top } = TOKEN;
    execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', join(packDir, 'art', portrait.file), '-i', join(frameDir, 'art', frame.file), '-filter_complex',
      `[0]crop=iw*${zoom}:iw*${zoom}:(iw-iw*${zoom})/2:ih*${top},scale=${inner * 2}:${inner * 2}:flags=lanczos,format=rgba,` +
      `geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='255*clip(${inner}-hypot(X-${inner},Y-${inner}),0,1)'[p];` +
      `color=c=black@0:s=${d}x${d}:d=1,format=rgba[bg];[bg][p]overlay=${d / 2 - inner}:${d / 2 - inner}[b];[b][1]overlay=0:0,format=rgba`,
      '-frames:v', '1', out]);
    const buf = readFileSync(out);
    rmSync(tmp, { recursive: true, force: true });
    const slot = applyPick(state, {
      id, file: rel, size: imageSize(buf), adultVerified: portrait.adult_verified === true,
      note: flags.note ?? `Built from ${portrait.file} with ${frame.file}.`,
    });
    slot.prompt_template = 'token_from_portrait';
    slot.ring = ring;
    if (!flags['dry-run']) {
      mkdirSync(absDir, { recursive: true });
      writeFileSync(join(packDir, 'art', rel), buf);
    }
    save();
    console.log(`${flags['dry-run'] ? 'would build' : 'built'} ${id} → art/${rel} (${ring} ring)`);
    break;
  }
  case 'labels': {
    const unnamed = applyLabels(state);
    save();
    console.log(`labelled ${state.manifest.slots.length - unnamed.length} slot(s)${unnamed.length ? `; unnamed: ${unnamed.join(', ')}` : ''}`);
    break;
  }
  case 'sync': {
    const dropped = dropSelectedRequests(state);
    save();
    console.log(dropped.length ? `dropped ${dropped.length} fulfilled request(s): ${dropped.join(', ')}` : 'requests already in sync');
    break;
  }
  case 'fallback': {
    // fallback <pack> : point every open <cg>.explicit slot at its selected suggestive <cg> art.
    const byId = slotsById(state);
    const done = [];
    for (const s of state.manifest.slots) {
      if (s.type !== 'cg' || s.variant !== 'explicit' || s.status === 'selected') continue;
      const base = byId.get(s.id.replace(/\.explicit$/, ''));
      if (base?.status !== 'selected') continue;
      Object.assign(s, { status: 'selected', file: base.file, size: base.size, rating: base.rating ?? 'suggestive', fallback_of: base.id, adult_verified: true, consent: base.consent ?? s.consent });
      s.notes = `Fallback: shows the ${base.rating ?? 'suggestive'} ${base.id} art until explicit art passes the art-bible checklist; replace the file and drop fallback_of then.`;
      done.push(s.id);
    }
    save();
    console.log(done.length ? `fallback for ${done.length} slot(s): ${done.join(', ')}` : 'no open explicit slots with a selected base');
    break;
  }
  case 'check': {
    const { errors, warnings } = checkPack(state);
    for (const w of warnings) console.log(`warn: ${w}`);
    for (const e of errors) console.log(`error: ${e}`);
    console.log(errors.length ? `${errors.length} error(s)` : 'ok');
    process.exit(errors.length ? 1 : 0);
  }
  default:
    die(`unknown command ${cmd}`);
}
