import { test } from 'node:test';
import assert from 'node:assert/strict';
import { qaLines } from './intimate.mjs';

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

test('passes concrete prose', () => {
  assert.deepEqual(qaLines([
    { text: '盐包被撞得往里陷了一寸，粗盐粒从麻袋缝里簌簌往下漏。' },
    { speaker: '葳恩', text: '补网的那个走了，往税馆那边去的。' },
  ]), []);
});
