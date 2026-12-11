#!/usr/bin/env node
// Art pipeline CLI. See docs/art-slots.md §5.
//   node tools/art-pipeline/art.mjs status    <pack>
//   node tools/art-pipeline/art.mjs prompt    <pack> <slot-id>|--all [--json]
//   node tools/art-pipeline/art.mjs candidate <pack> <slot-id> <image> [--note text]
//   node tools/art-pipeline/art.mjs pick      <pack> <slot-id> <image> [--adult-verified] [--consent] [--resize WxH] [--version N] [--note text] [--dry-run]
//   node tools/art-pipeline/art.mjs sync      <pack>
//   node tools/art-pipeline/art.mjs check     <pack>
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  applyPick, canonicalJson, checkPack, dropSelectedRequests, fileStem, findSlot, imageSize, listDir, loadPack, nextVersion,
  openSlots, recordCandidate, renderPrompt, sha256, slotDir, slotsById,
} from './lib.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const DOCS = resolve(here, '../../docs/art-slots.md');
const UPSCALE = 'lanczos,unsharp=3:3:0.3';

const argv = process.argv.slice(2);
const flags = {};
const pos = [];
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (!a.startsWith('--')) pos.push(a);
  else if (['--note', '--resize', '--version', '--docs'].includes(a)) flags[a.slice(2)] = argv[++i];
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
  writeFileSync(state.paths.requests, canonicalJson(state.requests));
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
      execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', resolve(imageArg), '-vf', `scale=${w}:${h}:flags=${UPSCALE}`, '-q:v', '2', out]);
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
  case 'sync': {
    const dropped = dropSelectedRequests(state);
    save();
    console.log(dropped.length ? `dropped ${dropped.length} fulfilled request(s): ${dropped.join(', ')}` : 'requests already in sync');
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
