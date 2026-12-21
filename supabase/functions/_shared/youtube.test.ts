import { test } from 'node:test';
import assert from 'node:assert/strict';
import { keepComment, pickSpread, videoMatches } from './youtube.ts';

test('a video for the right model counts, the previous model does not', () => {
  assert.equal(videoMatches('Sony WH-1000XM6', 'Sony', 'Sony XM6 Review: Worth the upgrade?'), true);
  assert.equal(videoMatches('Sony WH-1000XM6', 'Sony', 'Sony WH-1000XM6 after 3 months'), true);
  assert.equal(videoMatches('Sony WH-1000XM6', 'Sony', 'Sony WH-1000XM5 long term review'), false);
  assert.equal(videoMatches('iPhone 17', 'Apple', 'iPhone 17 review - two weeks later'), true);
  assert.equal(videoMatches('iPhone 17', 'Apple', 'iPhone 16 review'), false);
  assert.equal(videoMatches('iPhone 17', 'Apple', 'iPhone 170 fake?'), false);
});

test('names without model numbers need one of their own words', () => {
  assert.equal(videoMatches('Dior Sauvage Eau de Parfum', 'Dior', 'Is Dior Sauvage EDP still worth it?'), true);
  assert.equal(videoMatches('Dior Sauvage Eau de Parfum', 'Dior', 'Top 10 Dior fragrances'), false);
  assert.equal(videoMatches('Lattafa Khamrah', 'Lattafa', 'KHAMRAH by Lattafa | honest review'), true);
});

test('leaves out spam, timestamps, short lines and the maker\u2019s own comments', () => {
  const c = (text: string, author: string | null = 'viewer') => ({ id: '1', text, likes: 1, authorChannelId: author });
  assert.equal(keepComment(c('The noise cancelling is great but the hinge creaks after a month'), 'maker'), true);
  assert.equal(keepComment(c('Great video!'), 'maker'), false);
  assert.equal(keepComment(c('12:34 12:50 1:02:03 \ud83d\udd25\ud83d\udd25\ud83d\udd25'), 'maker'), false);
  assert.equal(keepComment(c('Get 20% off with my link https://example.com/deal right now friends'), 'maker'), false);
  assert.equal(keepComment(c('Thanks for watching everyone, the full specs are in the description', 'maker'), 'maker'), false);
});

test('no single video fills the list', () => {
  const v = (n: number, likes: number) => Array.from({ length: n }, (_, i) => ({ likes: likes - i }));
  const picked = pickSpread([v(30, 1000), v(30, 50), v(5, 10)], 8, 20);
  assert.equal(picked.length, 20);
  assert.equal(picked.filter(p => p.likes > 900).length, 8);
});
