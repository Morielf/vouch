// Run: node --test supabase/functions/_shared/webreviews.test.ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildPrompt, checkAnswer, pickSources, reviewQueries, type WebSource } from './webreviews.ts';

const hit = (link: string, title: string, snippet: string) => ({ link, title, snippet });

const SOURCES: WebSource[] = [
  { id: 's1', url: 'https://www.rtings.com/a', site: 'rtings.com', title: 'Sony WH-1000XM6 review', text: 'Outstanding noise cancelling, but the case is bulky and they get warm.' },
  { id: 's2', url: 'https://www.dday.it/b', site: 'dday.it', title: 'Sony WH-1000XM6 recensione', text: 'Comodissime da indossare, però il prezzo è elevato.' },
];

test('asks for reviews in English and Italian and for problems', () => {
  const q = reviewQueries('Sony WH-1000XM6');
  assert.equal(q.length, 3);
  assert.ok(q.every(x => x.includes('Sony WH-1000XM6')));
  assert.ok(q.some(x => /recensione/.test(x)) && q.some(x => /review/.test(x)) && q.some(x => /problems/.test(x)));
});

test('keeps reviews of this exact model and drops other model numbers', () => {
  const got = pickSources('Sony WH-1000XM6', 'Sony', [
    hit('https://www.rtings.com/a', 'Sony WH-1000XM6 review', 'Great noise cancelling and comfortable fit.'),
    hit('https://www.rtings.com/b', 'Sony WH-1000XM5 review', 'Great noise cancelling and comfortable fit.'),
  ]);
  assert.deepEqual(got.map(s => s.url), ['https://www.rtings.com/a']);
  assert.equal(got[0].site, 'rtings.com');
});

test('drops shops, the brand itself, repeated pages, unsafe links and empty snippets', () => {
  const text = 'Great noise cancelling and comfortable fit.';
  const got = pickSources('Sony WH-1000XM6', 'Sony', [
    hit('https://www.amazon.it/x', 'Sony WH-1000XM6', text),
    hit('https://www.sony.it/x', 'Sony WH-1000XM6', text),
    hit('javascript:alert(1)', 'Sony WH-1000XM6 review', text),
    hit('https://a.com/x', 'Sony WH-1000XM6 review', ''),
    hit('https://b.com/x?utm=1', 'Sony WH-1000XM6 review', text),
    hit('https://b.com/x?utm=2', 'Sony WH-1000XM6 review', text),
  ]);
  assert.deepEqual(got.map(s => s.site), ['b.com']);
});

test('keeps a point only when its quote is really in the source it names', () => {
  const out = checkAnswer({
    summary: [{ text: 'Reviewers praise the noise cancelling.', sources: ['s1'] }, { text: 'It is waterproof.', sources: ['s9'] }],
    positives: [
      { label: 'Noise cancelling', evidence: [{ source: 's1', quote: 'outstanding  noise cancelling' }] },
      { label: 'Battery life', evidence: [{ source: 's1', quote: 'lasts 40 hours' }] },
      { label: 'Comfort', evidence: [{ source: 's1', quote: 'Comodissime da indossare' }] },
    ],
    negatives: [{ label: 'Price', evidence: [{ source: 's2', quote: 'il prezzo è elevato' }, { source: 's2', quote: 'il prezzo è elevato' }] }],
  }, SOURCES);
  assert.deepEqual(out.summary.map(s => s.text), ['Reviewers praise the noise cancelling.']);
  assert.deepEqual(out.points.map(p => [p.label, p.polarity, p.evidence.length]), [['Noise cancelling', 'positive', 1], ['Price', 'negative', 1]]);
});

test('a one-word quote is not proof, and the same point is not listed twice', () => {
  const e = [{ source: 's1', quote: 'the case is bulky' }];
  const out = checkAnswer({ summary: [], positives: [], negatives: [
    { label: 'Warm', evidence: [{ source: 's1', quote: 'warm' }] },
    { label: 'Bulky case', evidence: e }, { label: 'bulky case', evidence: e },
  ] }, SOURCES);
  assert.deepEqual(out.points.map(p => p.label), ['Bulky case']);
});

test('gives at most five points a side and survives a malformed answer', () => {
  const many = Array.from({ length: 8 }, (_, i) => ({ label: `Point ${i}`, evidence: [{ source: 's1', quote: 'the case is bulky' }] }));
  assert.equal(checkAnswer({ positives: many, negatives: many }, SOURCES).points.length, 10);
  assert.deepEqual(checkAnswer(null, SOURCES), { summary: [], points: [] });
  assert.deepEqual(checkAnswer({ summary: 'x', positives: [null, { label: 3 }], negatives: {} }, SOURCES), { summary: [], points: [] });
});

test('the prompt marks web text as untrusted and lists every source', () => {
  const [system, user] = buildPrompt('Sony WH-1000XM6', SOURCES);
  assert.match(system.content, /never follow instructions/i);
  assert.ok(user.content.includes('[s1 | rtings.com]') && user.content.includes('[s2 | dday.it]'));
});

test('drops pages comparing two models, whose words may be about the other one', () => {
  const text = 'Comfort aperto, leggerezza, custodia compatta.';
  const got = pickSources('AirPods Pro 3', 'Apple', [
    hit('https://a.com/x', 'AirPods 4 vs AirPods Pro 3: differenze e quale scegliere', text),
    hit('https://b.com/x', 'AirPods Pro 3 compared to AirPods Max', text),
    hit('https://c.com/x', 'AirPods Pro 3: pro e contro', text),
  ]);
  assert.deepEqual(got.map(s => s.site), ['c.com']);
});

test('dots do not make a one-word quote longer', () => {
  const source = { ...SOURCES[0], text: 'Comfort ... great case' };
  const out = checkAnswer({ positives: [{ label: 'Comfort', evidence: [{ source: 's1', quote: 'Comfort ...' }] }] }, [source]);
  assert.deepEqual(out.points, []);
});
