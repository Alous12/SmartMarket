import { HttpError } from '../middlewares/http-error.js';
import type {
  IngredientProductMatch,
  IngredientSubstitution,
  ShoppingListItem,
} from '../models/shopping-list.js';

export const maxFoodPreferences = 20;
export const maxFoodPreferenceLength = 60;

/** Qué productos descarta una preferencia. */
interface FoodRule {
  label: string;
  /** Palabras o frases que no pueden aparecer en el producto ni en su ingrediente. */
  blocked: string[];
  /** Excepciones del producto: «leche deslactosada» sí va con «Sin lactosa». */
  allowed: string[];
}

const meat = [
  'carne', 'res', 'pollo', 'cerdo', 'pavo', 'pato', 'cordero', 'higado', 'jamon',
  'chorizo', 'salchicha', 'tocino', 'mortadela', 'pescado', 'trucha', 'salmon',
  'atun', 'sardina', 'anchoa', 'marisco', 'camaron', 'langostino', 'langosta',
  'cangrejo', 'calamar', 'pulpo', 'mejillon', 'almeja', 'gelatina',
];
const dairy = ['leche', 'queso', 'mantequilla', 'crema', 'yogur', 'yogurt', 'nata', 'requeson', 'manjar'];
const plantBased = [
  'leche de coco', 'leche de almendra', 'leche de soya', 'leche de avena', 'leche de arroz',
  'crema de coco', 'crema de mani', 'crema de almendra', 'mantequilla de mani',
  'vegano', 'vegana', 'vegetal',
];
const meatless = ['carne de soya', 'carne vegetal', 'vegetariano', 'vegetariana', 'vegano', 'vegana'];

/**
 * Opciones que ofrece la app en «Perfil alimentario». Las que no tienen palabras
 * bloqueadas (bajo en azúcar, bajo en sal) solo orientan a la IA.
 */
const presets: FoodRule[] = [
  { label: 'Vegetariano', blocked: meat, allowed: meatless },
  {
    label: 'Vegano',
    blocked: [...meat, ...dairy, 'huevo', 'mayonesa', 'miel'],
    allowed: [...meatless, ...plantBased],
  },
  {
    label: 'Sin gluten',
    blocked: [
      'trigo', 'harina', 'pan', 'fideo', 'pasta', 'lasana', 'lasagna', 'galleta',
      'avena', 'cebada', 'centeno', 'semola', 'salsa de soya',
    ],
    allowed: [
      'pasta de tomate', 'harina de maiz', 'harina de arroz', 'harina de quinua',
      'harina de yuca', 'fideo de arroz', 'pan de arroz',
    ],
  },
  {
    label: 'Sin lactosa',
    blocked: dairy,
    allowed: [...plantBased, 'deslactosada', 'deslactosado'],
  },
  { label: 'Sin maní', blocked: ['mani', 'cacahuate', 'cacahuete'], allowed: [] },
  {
    label: 'Sin frutos secos',
    blocked: ['frutos secos', 'nuez', 'almendra', 'avellana', 'pistacho', 'castana', 'pecana', 'anacardo'],
    allowed: [],
  },
  {
    label: 'Sin mariscos',
    blocked: [
      'marisco', 'camaron', 'langostino', 'langosta', 'cangrejo', 'calamar',
      'pulpo', 'mejillon', 'almeja',
    ],
    allowed: [],
  },
  { label: 'Sin huevo', blocked: ['huevo', 'yema', 'mayonesa', 'merengue'], allowed: ['vegana', 'vegano'] },
  {
    label: 'Sin cerdo',
    blocked: ['cerdo', 'chancho', 'jamon', 'chorizo', 'salchicha', 'tocino', 'panceta', 'mortadela'],
    allowed: ['jamon de pavo', 'jamon de pollo', 'salchicha de pollo', 'salchicha de pavo', 'chorizo de pollo', 'vegetariano', 'vegano'],
  },
  { label: 'Bajo en azúcar', blocked: [], allowed: [] },
  { label: 'Bajo en sal', blocked: [], allowed: [] },
];

export const foodPreferenceOptions = presets.map((preset) => preset.label);

function words(text: string): string[] {
  return text
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter(Boolean);
}

/** Igual en singular o plural: huevo/huevos, camarón/camarones, nuez/nueces. */
function sameWord(a: string, b: string): boolean {
  const plurals = (word: string) => [word, `${word}s`, `${word}es`, word.replace(/z$/, 'ces')];
  return plurals(a).includes(b) || plurals(b).includes(a);
}

/** La frase aparece completa en el texto. «Galletas sin maní» no contiene maní. */
function contains(text: string[], phrase: string): boolean {
  const target = words(phrase);
  if (target.length === 0) return false;
  return text.some((_, start) =>
    text[start - 1] !== 'sin' &&
    target.every((word, offset) => {
      const candidate = text[start + offset];
      return candidate !== undefined && sameWord(candidate, word);
    }));
}

const avoidPattern =
  /^(?:(?:soy |tengo )?(?:alergic[oa]|alergia|intolerante|intolerancia) al? |(?:sin|nada de|evitar|evito|odio|no (?:me gustan?|como|quiero|consumo|tolero|puedo comer)) )/;

/** Regla de una preferencia escrita: «sin cilantro», «alergia al camarón»… */
function customRule(label: string): FoodRule {
  const text = words(label.replace(/,/g, ' y ')).join(' ');
  const match = avoidPattern.exec(text);
  // Lo que no dice qué evitar («keto», «me gusta el picante») solo orienta a la IA.
  if (!match) return { label, blocked: [], allowed: [] };
  const blocked: string[] = [];
  const allowed: string[] = [];
  for (const part of text.slice(match[0].length).split(/ (?:y|e|ni|o) /)) {
    const term = part.replace(/^(?:el|la|los|las|al|del?|sin) /, '').trim();
    if (!term) continue;
    // «alergia al gluten» descarta lo mismo que «Sin gluten».
    const known = presets.find((preset) => {
      const key = words(preset.label);
      const wanted = words(term);
      return key[0] === 'sin' && key.length === wanted.length + 1 &&
        wanted.every((word, index) => sameWord(word, key[index + 1]));
    });
    blocked.push(...(known?.blocked ?? [term]));
    allowed.push(...(known?.allowed ?? []));
  }
  return { label, blocked, allowed };
}

function ruleFor(label: string): FoodRule {
  return presets.find((preset) => preset.label === label) ?? customRule(label);
}

/** Preferencia que descarta el producto, o null si ninguna lo hace. */
export function blockingPreference(
  preferences: string[],
  productName: string,
  ingredientName = '',
): string | null {
  const product = words(productName);
  const ingredient = words(ingredientName);
  const blocking = preferences.map(ruleFor).find((rule) =>
    !rule.allowed.some((phrase) => contains(product, phrase)) &&
    rule.blocked.some((phrase) => contains(product, phrase) || contains(ingredient, phrase)));
  return blocking?.label ?? null;
}

/**
 * Quita del inventario los productos que no van con el perfil, sin depender de
 * que la IA lo haya respetado. `blockedItems` dice qué ingredientes de la lista
 * se quedaron sin producto por eso y por cuál preferencia.
 */
export function applyFoodPreferences(
  preferences: string[],
  items: ShoppingListItem[],
  substitutions: IngredientSubstitution[],
  products: IngredientProductMatch[],
): { products: IngredientProductMatch[]; blockedItems: Map<number, string> } {
  const blockedItems = new Map<number, string>();
  if (preferences.length === 0) return { products, blockedItems };

  const names = new Map<number, string>();
  for (const entry of substitutions) {
    names.set(entry.substitute_ingredient_id, entry.substitute_name);
  }
  for (const item of items) {
    if (item.ingredient_id !== null) names.set(item.ingredient_id, item.name);
  }
  const reasons = new Map<number, string>();
  const allowed = products.filter((product) => {
    const reason = blockingPreference(
      preferences, product.name, names.get(product.ingredient_id),
    );
    if (reason) reasons.set(product.ingredient_id, reason);
    return reason === null;
  });
  const stocked = new Set(allowed.map((product) => product.ingredient_id));
  for (const item of items) {
    if (item.ingredient_id !== null && stocked.has(item.ingredient_id)) continue;
    const reason = (item.ingredient_id === null ? undefined : reasons.get(item.ingredient_id)) ??
      blockingPreference(preferences, item.name);
    if (reason) blockedItems.set(item.item_id, reason);
  }
  return { products: allowed, blockedItems };
}

/** Valida la lista completa que envía Perfil y quita las repetidas. */
export function parseFoodPreferences(body: unknown): string[] {
  if (typeof body !== 'object' || body === null || Array.isArray(body) ||
      Object.keys(body).some((key) => key !== 'preferences') ||
      !('preferences' in body) || !Array.isArray(body.preferences)) {
    throw new HttpError(400, 'Envía tus preferencias en una lista.');
  }
  const result = new Map<string, string>();
  for (const value of body.preferences as unknown[]) {
    if (typeof value !== 'string') {
      throw new HttpError(400, 'Cada preferencia debe ser un texto.');
    }
    const label = value.normalize('NFC').replace(/\s+/g, ' ').trim();
    const key = words(label).join(' ');
    if (key.length < 2) {
      throw new HttpError(400, 'Escribe una preferencia de al menos 2 letras.');
    }
    if (label.length > maxFoodPreferenceLength) {
      throw new HttpError(400, `Cada preferencia puede tener hasta ${maxFoodPreferenceLength} caracteres.`);
    }
    // «sin mani» escrito a mano es la misma opción «Sin maní» de la lista.
    const preset = foodPreferenceOptions.find((option) => words(option).join(' ') === key);
    if (!result.has(key)) result.set(key, preset ?? label);
  }
  if (result.size > maxFoodPreferences) {
    throw new HttpError(400, `Puedes guardar hasta ${maxFoodPreferences} preferencias.`);
  }
  return [...result.values()];
}

/**
 * Preferencias que la IA extrajo del mensaje y vale la pena recordar. El
 * presupuesto es de una sola compra, y el perfil alimentario ya se guarda
 * aparte: si se repitiera aquí, seguiría activo después de quitarlo de Perfil.
 */
export function rememberableIntents(intents: string[], preferences: string[]): string[] {
  const own = new Set(preferences.map((label) => words(label).join(' ')));
  return intents.filter((intent) => {
    const text = words(intent).join(' ');
    return !own.has(text) && !/\b(?:presupuesto|bs|bob|bolivianos?)\b|\d ?bs\b/.test(text);
  });
}
