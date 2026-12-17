import type {
  IngredientAvailabilityItem,
  ProductChoice,
  ShoppingRoute,
} from '../models/shopping-list.js';

export const maxBudget = 100_000;

/** «1.200,50» y «80.5» como número. */
function readAmount(text: string): number {
  // Un separador seguido de tres cifras es de miles; si no, es decimal.
  return Number(text.replace(/[.,](?=\d{3}(?!\d))/g, '').replace(',', '.'));
}

/**
 * Presupuesto escrito o dictado en la petición: «con 80 Bs», «Bs 80», «80
 * bolivianos» o «presupuesto de 80». Un número suelto no cuenta: pueden ser
 * personas. En «para 4 Bs 80» ambos tocan la moneda; vale el mayor.
 */
export function budgetFromPrompt(prompt: string): number | null {
  const amount = String.raw`(\d+(?:[.,]\d+)*)`;
  const currency = String.raw`(?:bs|bob|bolivianos?)\b`;
  const patterns = [
    new RegExp(String.raw`${amount}\s*${currency}`, 'gi'),
    new RegExp(String.raw`\b${currency}\.?\s*${amount}`, 'gi'),
    new RegExp(String.raw`\bpresupuesto\s+(?:(?:es|de|máximo|maximo)\s+)*${amount}`, 'gi'),
  ];
  const found = patterns
    .flatMap((pattern) => [...prompt.matchAll(pattern)])
    .map((match) => readAmount(match[1]))
    .filter((value) => value > 0 && value <= maxBudget);
  return found.length === 0 ? null : Math.round(Math.max(...found) * 100) / 100;
}

/**
 * Si una ruta supera el presupuesto, cambia productos por otros más baratos del
 * mismo ingrediente, empezando por donde más se ahorra, hasta que alcance. No
 * toca lo que el usuario eligió a mano ni quita ingredientes: si aun así no
 * alcanza, la app muestra cuánto falta.
 */
export function fitRoutesToBudget(
  routes: ShoppingRoute[],
  items: IngredientAvailabilityItem[],
  budget: number | null,
  choices: ProductChoice[],
): ShoppingRoute[] {
  if (budget === null) return routes;
  return routes.map((route) => {
    let total = 0;
    const swaps = route.stops.flatMap((stop, index) => {
      const options = items.find((item) => item.item_id === stop.item_id)
        ?.product_options.filter((option) => option.branch_id === route.branch_id) ?? [];
      const current = options.find((option) => option.product_id === stop.product_id);
      if (!current) return [];
      total += current.price;
      if (choices.some((choice) =>
        choice.item_id === stop.item_id && choice.branch_id === route.branch_id)) return [];
      const cheapest = options
        .filter((option) => option.ingredient_id === current.ingredient_id &&
          option.unit_of_measure === current.unit_of_measure)
        .reduce((best, option) => option.price < best.price ? option : best, current);
      const saving = current.price - cheapest.price;
      return saving > 0 ? [{ index, cheapest, saving }] : [];
    }).sort((a, b) => b.saving - a.saving);

    const stops = [...route.stops];
    for (const { index, cheapest, saving } of swaps) {
      // Los precios son decimales: se compara en centavos.
      if (Math.round(total * 100) <= Math.round(budget * 100)) break;
      stops[index] = {
        ...stops[index],
        product_id: cheapest.product_id,
        product_name: cheapest.name,
        section_name: cheapest.section_name,
        shelf: cheapest.shelf,
      };
      total -= saving;
    }
    return { ...route, stops };
  });
}
