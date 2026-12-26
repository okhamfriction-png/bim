import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { aRanger, deposee, reste } from './src/lib/depot.js';

const depot = JSON.parse(readFileSync(new URL('../mcp/essais/depot.json', import.meta.url), 'utf8'));
test('la boîte de dépôt : rangée une fois, une note supprimée ne revient pas', () => {
  const coffre = [{ id: 'n3', updatedAt: 2, deleted: true, c: '' }];
  const l = aRanger(depot, coffre).map(deposee);
  assert.deepEqual(l.map((n) => [n.id, n.cat, n.title, n.body, n.updatedAt]), [
    ['n1', 'Société', 'Numéro', '123 456', 1700000001000], ['n2', 'Société', 'Adresse', "1 rue de l'Exemple", 1700000001000]]);
  assert.deepEqual(reste(depot, [...coffre, ...l]).notes, []);
  assert.deepEqual(aRanger(null, []), []);
  assert.deepEqual(aRanger({ v: 1 }, []), []);
});
