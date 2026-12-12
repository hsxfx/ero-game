import { test } from 'node:test';
import assert from 'node:assert/strict';
import { clearHits, qaLines } from './intimate.mjs';

test('flags AI-speak, itinerary narration and generic outcomes', () => {
  const problems = qaLines([
    { text: '那一刻，仿佛有一股电流穿过全身，难以言喻。' },
    { text: '你来到她房间，然后坐下，然后吻她。' },
    { text: '检定成功，你们度过了美好的夜晚。' },
  ]);
  assert.ok(problems.some((p) => p.includes('电流')));
  assert.ok(problems.some((p) => p.includes('难以言喻')));
  assert.ok(problems.some((p) => p.includes('行程式')));
  assert.ok(problems.some((p) => p.includes('流水账')));
  assert.ok(problems.some((p) => p.includes('空泛结果')));
});

test('flags three narration lines in a row that start with 你', () => {
  const problems = qaLines([{ text: '你推门。' }, { text: '你坐下。' }, { text: '你吻她。' }]);
  assert.ok(problems.some((p) => p.includes('连续三句')));
});

test('flags fade-outs that leave the reader guessing', () => {
  const problems = qaLines([
    { text: '她解开银链——然后是薄纱、铃铛，和一阵你后来怎么也想不起顺序的响动。' },
    { text: '后来的事就只是两个成年人在丝绸里胡闹。' },
    { text: '拇指数到腰窝换成掌根，再后来，换成了她自己。' },
  ]);
  assert.ok(problems.some((p) => p.includes('想不起顺序')));
  assert.ok(problems.some((p) => p.includes('别的声音')));
  assert.ok(problems.some((p) => p.includes('后来的事')));
  assert.ok(problems.some((p) => p.includes('代称')));
  assert.ok(problems.some((p) => p.includes('哑谜')));
});

test('flags gutter slang', () => {
  assert.ok(qaLines([{ text: '她的小穴湿透了。' }]).some((p) => p.includes('粗口')));
});

test('flags stiff literary phrasing', () => {
  assert.ok(qaLines([{ text: '风把衣角吹得猎猎作响，她笑而不语。' }]).some((p) => p.includes('文言腔')));
});

test('counts plainly named bodies and acts', () => {
  assert.equal(new Set(clearHits([{ text: '她的心跳贴着你的胸口，灯影晃了晃。' }])).size, 0);
  assert.ok(new Set(clearHits([{ text: '她跨坐上来，扶着你一点点坐了下去，乳尖蹭过你的胸膛。' }])).size >= 2);
});

test('passes concrete prose', () => {
  assert.deepEqual(qaLines([
    { text: '盐包被撞得往里陷了一寸，粗盐粒从麻袋缝里簌簌往下漏。' },
    { speaker: '葳恩', text: '补网的那个走了，往税馆那边去的。' },
  ]), []);
});
