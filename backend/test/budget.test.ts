import assert from 'node:assert/strict';
import test from 'node:test';

import { HttpError } from '../src/middlewares/http-error.js';
import type {
  BranchSummary,
  IngredientProductMatch,
  ProductChoice,
  ShoppingListItem,
} from '../src/models/shopping-list.js';
import { buildCompactRecipeInstruction } from '../src/services/ai/recipe-analysis.js';
import { parseAssistantRequest } from '../src/services/assistant-prompt.js';
import { budgetFromPrompt, fitRoutesToBudget } from '../src/services/budget.js';
import { buildIngredientAvailability } from '../src/services/ingredient-availability.js';

test('reconoce el presupuesto escrito o dictado', () => {
  const cases: Array<[string, number | null]> = [
    ['Cena vegetariana para 4 con 80 Bs', 80],
    ['cena para 4 Bs 80', 80],
    ['Bs. 80,50 para una sopa', 80.5],
    ['lasaña con 120bs', 120],
    ['tengo 80 bolivianos', 80],
    ['almuerzo, presupuesto de 60', 60],
    ['presupuesto máximo de 60 para 5 personas', 60],
    ['fiesta con 1.200 Bs', 1200],
    ['fiesta con 1.200,50 Bs', 1200.5],
    ['Lasaña para 4 personas', null],
    ['500 g de carne', null],
    ['sopa con 0 Bs', null],
  ];
  for (const [prompt, expected] of cases) {
    assert.equal(budgetFromPrompt(prompt), expected, prompt);
  }
});

test('valida el presupuesto del botón y no lo agrega si no viene', () => {
  assert.equal(parseAssistantRequest({ prompt: 'sopa', budget: 80.555 }).budget, 80.56);
  assert.deepEqual(parseAssistantRequest({ prompt: 'sopa' }), { prompt: 'sopa', branchId: null });
  for (const budget of [0, -1, '80', null, 1_000_000, Number.NaN]) {
    assert.throws(() => parseAssistantRequest({ prompt: 'sopa', budget }), HttpError);
  }
});

test('sin perfil ni presupuesto la instrucción de la IA no cambia', () => {
  const base = buildCompactRecipeInstruction(['Arroz']);
  assert.equal(buildCompactRecipeInstruction(['Arroz'], { foodPreferences: [], budget: null }), base);
  const full = buildCompactRecipeInstruction(['Arroz'], {
    foodPreferences: ['Sin maní'], budget: 80, prices: [{ name: 'Arroz', price: 7.2 }],
  });
  assert.match(full, /\["Sin maní"\]/);
  assert.match(full, /80 Bs/);
  assert.match(full, /Arroz=7\.2/);
});

const branches: BranchSummary[] = [{ branch_id: 1, name: 'Natural', model_3d_url: null }];
const item = (id: number, name: string): ShoppingListItem => ({
  item_id: id, ingredient_id: id, name, raw_name: name,
  normalized_name: name.toLowerCase(), quantity: null, unit: null, availability: null,
});
const product = (id: number, ingredientId: number, price: number): IngredientProductMatch => ({
  ingredient_id: ingredientId, branch_id: 1, product_id: id, sku: `S${id}`, name: `P${id}`,
  stock_quantity: 3, section_name: `Pasillo ${id}`, shelf: null, price, unit_of_measure: 'unidad',
});

/** Arroz 30 (o 10), fideo 20 (o 15) y sal 5: 55 Bs con lo que sale primero. */
function route(budget: number | null, choices: ProductChoice[] = []) {
  const { items, routes } = buildIngredientAvailability({
    items: [item(1, 'Arroz'), item(2, 'Fideo'), item(3, 'Sal')],
    branchId: 1, branches, substitutions: [], choices,
    products: [
      product(10, 1, 30), product(11, 1, 10), product(20, 2, 20), product(21, 2, 15),
      product(30, 3, 5),
    ],
  });
  return fitRoutesToBudget(routes, items, budget, choices)[0].stops;
}
const ids = (stops: Array<{ product_id: number }>) => stops.map((stop) => stop.product_id);

test('cambia solo lo necesario para entrar en el presupuesto', () => {
  assert.deepEqual(ids(route(null)), [10, 20, 30]);
  assert.deepEqual(ids(route(55)), [10, 20, 30]);
  const cheaper = route(40);
  assert.deepEqual(ids(cheaper), [11, 20, 30]);
  // El recorrido lleva al estante del producto nuevo.
  assert.equal(cheaper[0].section_name, 'Pasillo 11');
  // Aunque no alcance, no quita ingredientes.
  assert.deepEqual(ids(route(5)), [11, 21, 30]);
});

test('no cambia lo que el usuario eligió a mano', () => {
  assert.deepEqual(
    ids(route(40, [{ item_id: 1, branch_id: 1, product_id: 10 }])),
    [10, 21, 30],
  );
});
