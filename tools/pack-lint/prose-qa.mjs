#!/usr/bin/env node
// Prose QA for zh-CN pack text: Studio's locked style screens (itinerary narration, generic check
// results, stance-less choices) plus a ban list of AI-cavity phrasing and summary-only intimate lines.
// Intimate nodes (studio `nsfw`) must have zero hard hits; elsewhere hard hits are reported.
//   node tools/pack-lint/prose-qa.mjs packs/<id>/studio [--strict]
import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';

const dir = resolve(process.argv[2] ?? '.');
const STRICT = process.argv.includes('--strict');
const manifest = JSON.parse(readFileSync(join(dir, 'manifest.json'), 'utf8'));
const scenes = manifest.files.scenes.map((f) => JSON.parse(readFileSync(join(dir, f), 'utf8')));

// Stock phrasing that reads as machine filler. Hard: never in intimate text.
const HARD = [
  /时间仿佛|仿佛时间|仿佛整个世界|全世界只剩/, /空气中弥漫|弥漫着.{0,6}(气息|味道|暧昧)/, /一股.{0,8}(涌上|涌入|袭来|涌遍)/, /涌上心头|心头一[暖颤热]|心中一[暖颤热]/,
  /无法言喻|难以言喻|难以名状|无以言表/, /交织(在一起|着)/, /嘴角(勾起|扬起|上扬|挂着)一抹/, /(眼|眸)中闪过一丝|闪过一丝/, /一丝(不易察觉|难以察觉)/,
  /灵魂(深处|都在|仿佛)/, /融为一体|合二为一/, /如同潮水般|潮水般(涌|袭)/, /如梦似幻|如痴如醉/, /电流般|触电般|过电一般/, /欲罢不能|销魂|旖旎|翻云覆雨|云雨|春宵|良宵/,
  /一抹(微笑|笑意|红晕|羞涩)|娇羞|嘤咛|呢喃着/, /彼此的(心跳|呼吸|灵魂)/, /无声地诉说|仿佛在诉说|诉说着/, /见证了|标志着|象征着/, /默契地|心照不宣/,
  /度过了.{0,6}(一夜|夜晚|时光)|美好的(夜晚|时光|一夜)|激情的?(一夜|夜晚)|缠绵(了|的一夜|悱恻)/, /发生了.{0,6}(事情|一切)/,
];
// Soft: fine once, filler when stacked. Reported when a node uses two or more.
const SOFT = [/仿佛/, /宛如/, /不禁/, /情不自禁|不由自主/, /缓缓地|轻柔地|温柔地/, /深深地/, /这一刻|那一刻|此刻/, /滚烫|炙热/, /喘息/, /羁绊|命运/];
const GENERIC_OUTCOME = /^[^，。]{0,10}(检定)?(成功|失败)(了)?[。！]?$|检定(成功|失败)/;
const GENERIC_CHOICE = /^(继续|继续前进|离开|好的?|是|否|确定|下一步)[。.!！]?$/;
const RUN_ON = /你来到[^。！？]*?(然后|接着|随后)/;

const hits = [];
const push = (where, rule, text, intimate) => hits.push({ where, rule, text: text.slice(0, 48), intimate });
for (const s of scenes) {
  for (const n of s.nodes) {
    const intimate = !!n.nsfw;
    const where = `${s.id}:${n.id}`;
    const texts = [...(n.lines ?? []).map((l) => ['line', l.text]), ...(n.choices ?? []).map((c) => ['choice', c.text])];
    let soft = [];
    for (const [role, t] of texts) {
      const body = t.replace(/^\[[^\]]*\]\s*/, '');
      for (const re of HARD) { const m = re.exec(body); if (m) push(where, `cavity:${m[0]}`, body, intimate); }
      for (const re of SOFT) { const m = re.exec(body); if (m) soft.push(m[0]); }
      if (RUN_ON.test(body) || (body.match(/然后|接着|随后/g)?.length ?? 0) >= 2) push(where, 'run_on', body, intimate);
      if (role === 'choice' && (GENERIC_CHOICE.test(body) || body.replace(/[\s\p{P}]/gu, '').length < 4)) push(where, 'stanceless_choice', body, intimate);
      if (role === 'line' && GENERIC_OUTCOME.test(body)) push(where, 'generic_outcome', body, intimate);
    }
    if (soft.length >= 2) push(where, `soft×${soft.length}:${[...new Set(soft)].join('/')}`, texts.map((x) => x[1]).join(''), intimate);
  }
}
const bad = hits.filter((h) => h.intimate && !h.rule.startsWith('soft'));
for (const h of hits) console.log(`${h.intimate ? 'INTIMATE ' : ''}${h.where} ${h.rule}: "${h.text}"`);
console.log(`prose-qa ${manifest.id}: ${hits.length} hit(s), ${bad.length} hard hit(s) in intimate nodes`);
if (STRICT && bad.length) process.exit(1);
