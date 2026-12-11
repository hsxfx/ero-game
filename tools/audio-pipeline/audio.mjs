#!/usr/bin/env node
// Audio pipeline CLI. See docs/audio-slots.md.
//   node tools/audio-pipeline/audio.mjs status  <pack>
//   node tools/audio-pipeline/audio.mjs check   <pack>
//   node tools/audio-pipeline/audio.mjs credits <pack> [--write]
//   node tools/audio-pipeline/audio.mjs pick    <pack> <slot-id> <file.ogg|mp3> --license <spdx> --author <name>
//        [--source <url>] [--title <text>] [--modified <text>] [--status candidate|selected] [--dry-run]
import { copyFileSync, existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname, extname, join, resolve } from 'node:path';
import {
  EXTS, LICENSES, TYPE_LABELS, canonicalJson, checkPack, fileStem, hookCounts, licenseErrors, loadChain, renderCredits,
} from './lib.mjs';

const argv = process.argv.slice(2);
const flags = {};
const pos = [];
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (!a.startsWith('--')) pos.push(a);
  else if (['--license', '--author', '--source', '--title', '--modified', '--status'].includes(a)) flags[a.slice(2)] = argv[++i];
  else flags[a.slice(2)] = true;
}
const [cmd, packArg, idArg, fileArg] = pos;
const die = (msg) => {
  console.error(`error: ${msg}`);
  process.exit(1);
};
if (!cmd || !packArg) die('usage: audio.mjs <status|check|credits|pick> <pack> ...');

const packDir = resolve(packArg);
const chain = loadChain(packDir);
const [own] = chain;

switch (cmd) {
  case 'status': {
    if (!own.audio) die(`${own.id} has no audio/audio_slots.json`);
    const hooks = hookCounts(chain);
    for (const s of own.audio.slots) {
      const src = s.file ? `${s.file} (${s.license?.spdx ?? '无许可'})` : `占位:${s.placeholder?.preset ?? '默认'}`;
      console.log(`${s.status.padEnd(9)} ${s.id.padEnd(42)} ${TYPE_LABELS[s.type]}  ${s.label}  ${src}  钩子:${hooks.get(s.id) ?? 0}`);
    }
    const inherited = chain.slice(1).filter((c) => c.audio).map((c) => c.id);
    if (inherited.length) console.log(`继承：${inherited.join(' -> ')}`);
    break;
  }
  case 'check': {
    const { errors, warnings } = checkPack(chain);
    for (const w of warnings) console.log(`warn  ${w}`);
    for (const e of errors) console.log(`FAIL  ${e}`);
    console.log(errors.length ? `${own.id}: ${errors.length} audio error(s)` : `${own.id}: audio ok (${own.audio.slots.length} slots, ${(own.audio.hooks ?? []).length} hooks)`);
    process.exit(errors.length ? 1 : 0);
  }
  case 'credits': {
    const md = renderCredits(own);
    if (flags.write) {
      writeFileSync(join(own.dir, 'audio', 'CREDITS.md'), md);
      console.log(`wrote ${join(own.dir, 'audio', 'CREDITS.md')}`);
    } else process.stdout.write(md);
    break;
  }
  case 'pick': {
    if (!idArg || !fileArg) die('pick needs <slot-id> <file>');
    const slot = own.audio?.slots.find((s) => s.id === idArg);
    if (!slot) die(`slot ${idArg} not declared in ${own.id}/audio/audio_slots.json (add it first)`);
    const ext = extname(fileArg).slice(1).toLowerCase();
    if (!EXTS.includes(ext)) die(`file must be ${EXTS.join(' or ')}`);
    if (!existsSync(fileArg)) die(`${fileArg} not found`);
    if (!LICENSES.includes(flags.license)) die(`--license must be one of ${LICENSES.join(', ')}`);
    const license = { spdx: flags.license, author: flags.author };
    for (const k of ['title', 'modified']) if (flags[k]) license[k] = flags[k];
    if (flags.source) license.source_url = flags.source;
    const status = flags.status ?? 'candidate';
    if (!['candidate', 'selected'].includes(status)) die('--status must be candidate or selected');
    let version = 1;
    while (existsSync(join(own.dir, 'audio', `${fileStem(slot, version)}.${ext}`))) version++;
    const rel = `${fileStem(slot, version)}.${ext}`;
    const next = { ...slot, status, file: rel, license };
    const errs = licenseErrors(next);
    if (errs.length) die(errs.join('; '));
    if (flags['dry-run']) {
      console.log(`would copy ${fileArg} -> audio/${rel} as ${status} (${license.spdx})`);
      break;
    }
    mkdirSync(dirname(join(own.dir, 'audio', rel)), { recursive: true });
    copyFileSync(fileArg, join(own.dir, 'audio', rel));
    Object.assign(slot, next);
    writeFileSync(own.audioPath, canonicalJson(own.audio));
    writeFileSync(join(own.dir, 'audio', 'CREDITS.md'), renderCredits(own));
    console.log(`${idArg}: audio/${rel} (${status}, ${license.spdx}); CREDITS.md updated`);
    break;
  }
  default:
    die(`unknown command ${cmd}`);
}
