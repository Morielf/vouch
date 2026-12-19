import { test } from 'node:test';
import assert from 'node:assert/strict';
import { canonicalQuery, cleanName, groupOffers, isCloseMatch } from './grouping.ts';

const offer = (title: string, extracted_price: number) => ({ title, extracted_price, product_id: title, source: 'Shop' });
const names = (query: string, offers: any[]) => groupOffers(query, offers).map(f => f.name);

test('searches for the foldable iPhone use the name shops sell it under', () => {
  for (const q of ['iphone fold', 'iPhone Fold', 'iphone foldable', 'iphone pieghevole']) {
    assert.equal(canonicalQuery(q), 'iphone duo');
  }
  assert.equal(canonicalQuery('galaxy z fold 7'), 'galaxy z fold 7');
  assert.equal(canonicalQuery('iphone 18'), 'iphone 18');
});

test('keeps iPhone Duo listings for the canonical query', () => {
  assert.deepEqual(names('iphone duo', [offer('Apple iPhone Duo 256GB Nero', 2369), offer('Custodia iPhone Duo', 20)]), ['Apple iPhone Duo']);
});

test('an English product-type search matches Italian shop titles', () => {
  const found = names('headphones', [
    offer('Sony WH-1000XM6 Cuffie Wireless Nero', 380), offer('Cuffie Sennheiser Momentum 4 Wireless', 220),
    offer('Marshall Major V Cuffie Bluetooth', 130), offer('JBL Tune 520BT Cuffie on-ear', 40),
  ]);
  assert.equal(found.length, 4);
});

test('a product-type search leaves out parts and stands', () => {
  assert.deepEqual(names('headphones', [offer('Base per Cuffie Sony Dock 2', 30), offer('Cuffie Sony WH-CH520', 45)]), ['Sony WH-CH520']);
});

test('a product-type search keeps cheap and expensive models', () => {
  const found = names('cuffie', [offer('Cuffie Bose QC45', 400), offer('Cuffie JBL Tune 520BT', 40)]);
  assert.equal(found.length, 2);
});

test('a model search still drops far cheaper parts', () => {
  assert.deepEqual(names('dyson v15', [offer('Dyson V15', 600), offer('Dyson V15 Rullo 2', 30)]), ['Dyson V15']);
});

test('a broad search shows more than 8 models', () => {
  const offers = Array.from({ length: 30 }, (_, i) => offer(`Cuffie Brand${i} Model${i}`, 100));
  assert.equal(names('cuffie', offers).length, 20);
});

test('a brand search ranks new Pro models with the plain ones and keeps the Duo separate', () => {
  const found = names('iphone', [offer('Apple iPhone', 500), offer('Apple iPhone Duo 256GB', 2369), offer('Apple iPhone 18 Pro 256GB', 1339)]);
  assert.ok(found.includes('Apple iPhone Duo'));
  assert.ok(found.includes('Apple iPhone 18 Pro'));
});

test('a plain numbered search still ranks the plain model first', () => {
  assert.equal(names('iphone 17', [offer('Apple iPhone 17 Pro', 1200), offer('Apple iPhone 17', 900)])[0], 'Apple iPhone 17');
});

test('description words are not a product name', () => {
  assert.equal(cleanName('Cuffie con riduzione del rumore Sony WH-1000XM6'), 'Sony WH-1000XM6');
  assert.equal(cleanName('Sony WH-1000XM6 riduzione del rumore'), 'Sony WH-1000XM6');
  assert.equal(cleanName('Cuffie wireless con riduzione del rumore'), null);
  assert.equal(cleanName('cuffie da studio professionali'), null);
});

test('misspelled words still match the product', () => {
  for (const [typed, name] of [['airpds pro', 'Apple AirPods Pro 3'], ['ifone duo', 'Apple iPhone Duo'], ['sony wh1000xm6', 'Sony WH-1000XM6'],
    ['hedphones', 'JBL Tune Headphones'], ['samsng galxy s26', 'Samsung Galaxy S26']]) {
    assert.ok(isCloseMatch(typed, name), `${typed} should match ${name}`);
  }
});

test('close matching never swaps model numbers or unrelated products', () => {
  for (const [typed, name] of [['iphone 17', 'Apple iPhone 18'], ['sony wh1000xm6', 'Sony WH-1000XM5'], ['dyson v15', 'Dyson V12'],
    ['airpds pro', 'Galaxy Buds Pro'], ['bose', 'Hose'], ['', 'Apple iPhone 18']]) {
    assert.ok(!isCloseMatch(typed, name), `${typed} should not match ${name}`);
  }
});

test('a misspelled search uses the close shop titles only when nothing matches exactly', () => {
  assert.deepEqual(names('airpds pro', [offer('Apple AirPods Pro 3', 229), offer('Custodia AirPods Pro', 12)]), ['Apple AirPods Pro 3']);
  assert.deepEqual(names('sony wh1000xm6', [offer('Cuffie Sony WH-1000XM6', 380), offer('Sony WH-1000XM5', 300)]), ['Sony WH-1000XM6']);
  assert.deepEqual(names('bosch', [offer('Bosch Serie 4', 100), offer('Bosh Trapano X1', 100)]), ['Bosch Serie 4']);
});
