import assert from 'node:assert/strict';
import test from 'node:test';

import { HttpError } from '../src/middlewares/http-error.js';
import type { IngredientProductMatch, ShoppingListItem } from '../src/models/shopping-list.js';
import {
  applyFoodPreferences,
  blockingPreference,
  foodPreferenceOptions,
  parseFoodPreferences,
  rememberableIntents,
} from '../src/services/food-preferences.js';

const blocked = (preference: string, product: string, ingredient = '') =>
  blockingPreference([preference], product, ingredient) !== null;

test('cada opción de la lista descarta lo que corresponde y respeta sus excepciones', () => {
  const cases: Array<[string, string, string, boolean]> = [
    ['Vegetariano', 'Res', 'Carne de res', true],
    ['Vegetariano', 'Trucha', 'Pescado', true],
    ['Vegetariano', 'Carne de soya', '', false],
    ['Vegetariano', 'Queso fresco', 'Queso', false],
    ['Vegano', 'Queso fresco', 'Queso', true],
    ['Vegano', 'Leche deslactosada', 'Leche', true],
    ['Vegano', 'Leche de almendras', 'Leche', false],
    ['Sin lactosa', 'Leche entera', 'Leche', true],
    ['Sin lactosa', 'Leche deslactosada', 'Leche', false],
    ['Sin lactosa', 'Chocolate con leche', 'Chocolate', true],
    ['Sin lactosa', 'Lechuga', 'Lechuga', false],
    ['Sin gluten', 'Tallarines', 'Fideo', true],
    ['Sin gluten', 'Lasagna', 'Masa para lasaña', true],
    ['Sin gluten', 'Pasta de tomate', 'Pasta de tomate', false],
    ['Sin gluten', 'Panceta', '', false],
    ['Sin maní', 'Mani salado', 'Maní', true],
    ['Sin maní', 'Galletas sin maní', 'Galleta', false],
    ['Sin frutos secos', 'Nueces', '', true],
    ['Sin mariscos', 'Camarones', 'Camarón', true],
    ['Sin huevo', 'Huevos', 'Huevo', true],
    ['Sin cerdo', 'Jamon', 'Jamón', true],
    ['Bajo en sal', 'Sal', 'Sal', false],
  ];
  for (const [preference, product, ingredient, expected] of cases) {
    assert.ok(foodPreferenceOptions.includes(preference), preference);
    assert.equal(blocked(preference, product, ingredient), expected, `${preference}: ${product}`);
  }
});

test('entiende lo que el usuario escribe cuando no está en la lista', () => {
  assert.ok(blocked('Sin cilantro', 'Cilantro'));
  assert.ok(blocked('Alergia al camarón', 'Camarones'));
  assert.ok(blocked('Soy alérgica a la piña', 'Piñas en almíbar'));
  assert.ok(blocked('No me gusta la cebolla ni el ajo', 'Cebolla'));
  assert.ok(blocked('No me gusta la cebolla ni el ajo', 'Ajo'));
  assert.ok(blocked('sin sal', 'Sal'));
  assert.ok(!blocked('sin sal', 'Salsa'));
  // Equivale a «Sin gluten», con sus palabras y excepciones.
  assert.ok(blocked('Intolerante al gluten', 'Tallarines', 'Fideo'));
  assert.ok(blocked('sin lactosa ni gluten', 'Queso'));
  assert.ok(!blocked('Intolerante a la lactosa', 'Leche deslactosada', 'Leche'));
  // No dice qué evitar: solo orienta a la IA, no descarta productos.
  assert.ok(!blocked('Me gusta el picante', 'Aji amarillo'));
  assert.ok(!blocked('Keto', 'Arroz popular', 'Arroz'));
});

test('valida la lista, une repetidas y usa el nombre de la opción', () => {
  assert.deepEqual(
    parseFoodPreferences({ preferences: ['sin mani', 'Sin maní', '  Sin   kiwi ', 'SIN KIWI'] }),
    ['Sin maní', 'Sin kiwi'],
  );
  assert.deepEqual(parseFoodPreferences({ preferences: [] }), []);
  for (const body of [
    null, [], {}, { preferences: 'x' }, { preferences: [1] }, { preferences: ['  '] },
    { preferences: ['🥜'] }, { preferences: ['a'.repeat(61)] }, { preferences: [], otro: 1 },
    { preferences: Array.from({ length: 21 }, (_, index) => `sin cosa${index}`) },
  ]) {
    assert.throws(() => parseFoodPreferences(body), (error: unknown) =>
      error instanceof HttpError && error.statusCode === 400, JSON.stringify(body));
  }
});

const item = (id: number, name: string, ingredientId: number | null): ShoppingListItem => ({
  item_id: id, ingredient_id: ingredientId, name, raw_name: name,
  normalized_name: name.toLowerCase(), quantity: null, unit: null, availability: null,
});
const product = (id: number, ingredientId: number, name: string): IngredientProductMatch => ({
  ingredient_id: ingredientId, branch_id: 1, product_id: id, sku: `S${id}`, name,
  stock_quantity: 3, section_name: 'A', shelf: null, price: 10, unit_of_measure: 'unidad',
});

test('quita los productos que no van y dice qué ingrediente quedó sin opciones', () => {
  const items = [item(1, 'Leche', 10), item(2, 'Queso', 11), item(3, 'Nata', null), item(4, 'Arroz', 12)];
  const products = [
    product(1, 10, 'Leche entera'), product(2, 10, 'Leche deslactosada'),
    product(3, 11, 'Queso'), product(4, 20, 'Yogur'),
  ];
  const substitutions = [{
    ingredient_id: 11, substitute_ingredient_id: 20, substitute_name: 'Yogur', priority: 1,
  }];
  const result = applyFoodPreferences(['Sin lactosa'], items, substitutions, products);
  assert.deepEqual(result.products.map((entry) => entry.product_id), [2]);
  // Arroz falta por stock, no por el perfil.
  assert.deepEqual([...result.blockedItems], [[2, 'Sin lactosa'], [3, 'Sin lactosa']]);

  const untouched = applyFoodPreferences([], items, substitutions, products);
  assert.equal(untouched.products, products);
  assert.equal(untouched.blockedItems.size, 0);
});

test('no recuerda para siempre el presupuesto ni lo que ya está en el perfil', () => {
  assert.deepEqual(
    rememberableIntents(
      ['sin mani', 'presupuesto de 80', 'máximo 80 Bs', '80bs', 'sin picante'],
      ['Sin maní'],
    ),
    ['sin picante'],
  );
});
