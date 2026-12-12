#!/usr/bin/env node
// Usage: node tools/prose-qa/intimate.mjs packs/<id>/studio [--strict-all]
// Intimate prose QA (docs/intimate-modules.md §6). Scans the lines of every nsfw node, plus the
// alternate nodes of intimate modules, for AI-speak, itinerary narration, generic outcomes and
// repetition. Clarity misses (CLEAR: fewer than two named body/act words per beat) are always
// errors. Other problems in intimate-module nodes are errors; in older beats they are warnings
// unless --strict-all is given (CI uses --strict-all).
import { readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

export const AI_SPEAK = [
  [/仿佛有?一股电流|电流般|过电一般/, '「电流」套话'],
  [/心跳漏了?一拍|心脏漏跳/, '「心跳漏一拍」套话'],
  [/空气中弥漫着|空气(仿佛|似乎)?凝固/, '「空气弥漫/凝固」套话'],
  [/难以言喻|无法言喻|无法用言语|言语无法形容/, '「难以言喻」是在回避描写'],
  [/灵魂(深处|交融|契合|共鸣)|彼此的灵魂/, '「灵魂」抽象化'],
  [/交织在一起|融为一体|合二为一/, '「交织/融为一体」套话'],
  [/时间(仿佛|似乎)?(静止|停止|凝固)|这一刻.{0,6}(永恒|静止)/, '「时间静止」套话'],
  [/身体深处(涌起|升起)|一股暖流|心中(涌起|泛起)一[阵股]/, '「涌起一股」套话'],
  [/情不自禁地|不由自主地|不由得/, '「情不自禁」替代了具体动作'],
  [/嘴角(勾起|扬起|上扬)一抹|一抹(弧度|笑意|红晕)/, '「一抹」网文腔'],
  [/眼中闪烁着|眸中|眸子里/, '「眼中闪烁」网文腔'],
  [/致命的(诱惑|吸引)|欲望的火焰|炙热的目光|无尽的(渴望|欲望)/, '堆砌的大词'],
  [/前所未有的(感觉|快感|体验)|极致的(快感|欢愉)|一波又一波|浪潮般/, '空泛的强度词'],
  [/温柔而坚定|既.{1,6}又.{1,6}的(感觉|情绪)/, '「温柔而坚定」式对仗套话'],
];
const ITINERARY = [
  [/然后[^。！？]*然后/, '一句里两个「然后」：流水账'],
  [/你来到/, '「你来到……」行程式叙述'],
  [/首先[^。！？]*接着[^。！？]*最后/, '「首先…接着…最后」流水账'],
];
const GENERIC = [[/检定(成功|失败)|一切都很美好|度过了(美好|难忘)的|共度良宵|美好的(夜晚|时光)/, '空泛结果：写清楚发生了什么']];
// Fade-outs that make the reader guess what happened.
export const VEILED = [
  [/(后来|之后|接下来|剩下)的事/, '「后来的事」跳过了正文'],
  [/(想不起|记不清)(来)?(顺序|后来|是怎么)/, '「想不起顺序」跳过了正文'],
  [/别的(声音|响动)|一阵.{0,16}响动/, '「别的声音」让读者去猜'],
  [/(再|已)?不(再)?是从前|不言而喻|无需多言|不必多说|一切尽在/, '含糊收束'],
  [/尽了兴|胡闹|折腾了?(一夜|半夜|一晚)|该做的事|成年人的事|大人的事|那种事|这件事/, '用代称略过了亲密本身'],
  [/换成了(她|他)自己/, '「换成了她自己」是哑谜'],
  [/一夜(过去|无话)|夜还很长|夜色.{0,2}长/, '用时间跳过了正文'],
];
// Gutter slang and web-novel porn diction: keep the language elegant, not crude.
export const CRUDE = /鸡巴|肉棒|小穴|骚穴|淫水|浪叫|操(你|她|我)|干(死|翻)|贱(货|人)|母狗|骚货|爽死/;
// Stiff literary phrasing the reader has to decode.
export const OPAQUE = /猎猎作响|张牙舞爪|笑而不语|欲拒还迎|若即若离|耳根红透|旖旎|销魂/;
// What a reader must be able to see: bodies and acts named plainly.
export const CLEAR = /乳(房|尖|头|晕)?|胸脯|双乳|阴(唇|蒂|阜|茎)|腿间|腿根|大腿内侧|下身|私处|臀|湿(了|透|得|滑)|勃起|硬(了|挺|得)|进入(她|你)|挺进|顶进|插进|含住|含进|吞进|把你吃进去|坐了?下(去|来)|骑(在|上)|抽送|顶到最深|高潮|泄(了|身)|射(在|进|了)|交合|做爱|口交|舔(她|你|过|着)|赤裸|一丝不挂|脱(光|掉|下)/g;
const SOFTENERS = /轻轻|缓缓|慢慢|微微|淡淡|静静/g;

export function clearHits(lines) {
  return lines.map((l) => l.text ?? '').join('').match(CLEAR) ?? [];
}

export function qaLines(lines) {
  const problems = [];
  let youRun = 0;
  for (const [i, line] of lines.entries()) {
    const t = line.text ?? '';
    const crude = t.match(CRUDE);
    if (crude) problems.push(`line ${i + 1}: 粗口/网文黄文词，换成文学语言（「${crude[0]}」）`);
    for (const [re, why] of [...AI_SPEAK, ...ITINERARY, ...GENERIC, ...VEILED]) {
      const m = t.match(re);
      if (m) problems.push(`line ${i + 1}: ${why}（「${m[0]}」）`);
    }
    const opaque = t.match(OPAQUE);
    if (opaque) problems.push(`line ${i + 1}: 文言腔/难懂套话，改成短句直说（「${opaque[0]}」）`);
    youRun = !line.speaker && t.startsWith('你') ? youRun + 1 : 0;
    if (youRun === 3) problems.push(`line ${i + 1}: 连续三句以「你」开头，像流水账`);
  }
  const soft = lines.map((l) => l.text ?? '').join('').match(SOFTENERS) ?? [];
  if (soft.length > 3) problems.push(`「轻轻/缓缓/慢慢」之类软化词出现 ${soft.length} 次`);
  return problems;
}

function main() {
  const args = process.argv.slice(2);
  const packDir = resolve(args.find((a) => !a.startsWith('--')) ?? 'packs/ch01_elven_border_tavern/studio');
  const strictAll = args.includes('--strict-all');
  const readJson = (rel) => JSON.parse(readFileSync(join(packDir, rel), 'utf8'));
  const manifest = readJson('manifest.json');
  const beats = readJson(manifest.files.beats);
  const scenes = manifest.files.scenes.map(readJson);
  const moduleBeats = new Set((beats.nsfw_beats ?? []).filter((b) => b.module).map((b) => b.id));
  const nodeAt = (sceneId, target) => {
    const [s, n] = target.includes(':') ? target.split(':') : [sceneId, target];
    return { key: `${s}:${n}`, node: scenes.find((x) => x.id === s)?.nodes.find((x) => x.id === n) };
  };

  const targets = new Map();
  for (const scene of scenes) {
    for (const node of scene.nodes) {
      if (node.nsfw) targets.set(`${scene.id}:${node.id}`, { node, strict: moduleBeats.has(node.nsfw.beat) });
    }
  }
  for (const b of beats.nsfw_beats ?? []) {
    if (!b.module) continue;
    for (const ref of b.options?.alternate ?? []) {
      const [k, cid] = ref.split('#');
      const [sceneId] = k.split(':');
      const ch = nodeAt(sceneId, k).node?.choices?.find((c) => c.id === cid);
      const hit = ch?.goto && nodeAt(sceneId, ch.goto);
      if (hit?.node) targets.set(hit.key, { node: hit.node, strict: true });
    }
  }

  // Module aftermath (packs/ch02_ashen_ford/module-notes.md): reaction lines gated on an aftertalk flag and the journal lines a module
  // writes are held to the same bar as module prose.
  const aftertalk = new Set((beats.nsfw_beats ?? []).map((b) => b.module?.aftertalk).filter(Boolean));
  for (const scene of scenes) {
    for (const node of scene.nodes) {
      const reactions = (node.lines ?? []).filter((l) => (l.requires ?? []).some((c) => aftertalk.has(c.flag)));
      if (reactions.length) targets.set(`${scene.id}:${node.id}#reactions`, { node: { lines: reactions }, strict: true });
      const journal = [...(node.onEnter ?? []), ...(node.choices ?? []).flatMap((c) => c.effects ?? [])].filter((e) => e.op === 'journal').map((e) => ({ text: e.text, speaker: 'journal' }));
      if (journal.length && node.nsfw && moduleBeats.has(node.nsfw.beat)) targets.set(`${scene.id}:${node.id}#journal`, { node: { lines: journal }, strict: true });
    }
  }

  const errors = [];
  const warnings = [];
  const seen = new Map();
  for (const [key, { node, strict }] of targets) {
    const sink = strict || strictAll ? errors : warnings;
    for (const p of qaLines(node.lines ?? [])) sink.push(`${key} ${p}`);
    for (const line of node.lines ?? []) {
      const t = line.text ?? '';
      if (t.length < 8) continue;
      const first = seen.get(t);
      if (first && first !== key) sink.push(`${key}: 与 ${first} 重复同一句「${t.slice(0, 20)}…」`);
      else seen.set(t, key);
    }
  }
  // Every beat must, somewhere, say plainly what the two people do with their bodies.
  for (const b of beats.nsfw_beats ?? []) {
    const nodes = scenes.flatMap((s) => s.nodes.filter((n) => n.nsfw?.beat === b.id));
    const best = Math.max(0, ...nodes.map((n) => new Set(clearHits(n.lines ?? [])).size));
    if (best < 2) errors.push(`${b.id}: 没有一个节点把身体和动作写清楚（明确的身体/动作词 ${best} 个 < 2）；读者不该靠猜`);
  }
  for (const w of warnings) console.warn(`warn: ${w}`);
  for (const e of errors) console.error(`error: ${e}`);
  const strictCount = [...targets.values()].filter((t) => t.strict).length;
  console.log(`intimate prose QA ${manifest.id}: ${targets.size} nodes (${strictCount} module nodes), ${errors.length} error(s), ${warnings.length} warning(s)`);
  if (errors.length) process.exit(1);
}

if (import.meta.url === `file://${process.argv[1]}`) main();
