// Le calendrier de « Prévoir », au bureau : node --test bureau/calendrier.test.mjs
// Les mêmes cas que sur le téléphone (test/prevoir_test.dart).
import test from 'node:test';
import assert from 'node:assert/strict';
import { monthsAhead, daysAhead, lastAhead } from './src/lib/calendrier.js';

const ymd = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

test("d'aujourd'hui à la fin du mois d'après, sans les semaines passées", () => {
  const [dec, jan] = monthsAhead(new Date(2026, 11, 29, 20, 14));
  assert.deepEqual([dec.weeks.length, jan.weeks.length, jan.first.getFullYear()], [1, 5, 2027]);
  assert.deepEqual(dec.weeks[0].map((d) => d?.getDate()), [28, 29, 30, 31, undefined, undefined, undefined]);
  assert.deepEqual(jan.weeks[0].map((d) => d?.getDate()), [undefined, undefined, undefined, undefined, 1, 2, 3]);
});

test('tous les jours y sont une fois, et une seule', () => {
  for (let i = 0; i < 400; i++) {
    const now = new Date(2026, 0, 1 + i, 23, 30);
    const days = monthsAhead(now).flatMap((m) => m.weeks.flat()).filter(Boolean).map(ymd).filter((d) => d >= ymd(now));
    assert.equal(new Set(days).size, days.length);
    assert.equal(days[0], ymd(now));
    assert.equal(days.at(-1), ymd(lastAhead(now)));
    assert.equal(days.length, daysAhead(now) + 1, ymd(now));
  }
});
