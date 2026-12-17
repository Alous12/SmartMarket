import { HttpError } from '../middlewares/http-error.js';
import type { AssistantRequest } from '../models/assistant-request.js';
import type {
  IngredientAvailabilityList,
  IdentifiedIngredient,
  ShoppingList,
} from '../models/shopping-list.js';
import * as assistantRequestRepository from '../repositories/assistant-request-repository.js';
import * as choiceRepository from '../repositories/assistant-choice-repository.js';
import * as branchRepository from '../repositories/branch-repository.js';
import * as foodPreferenceRepository from '../repositories/food-preference-repository.js';
import * as ingredientRepository from '../repositories/ingredient-repository.js';
import * as settingsRepository from '../repositories/assistant-settings-repository.js';
import * as shoppingListRepository from '../repositories/shopping-list-repository.js';
import { applyAssistantSettings } from './assistant-settings-service.js';
import { getIdentity } from './auth-service.js';
import { fitRoutesToBudget } from './budget.js';
import { applyFoodPreferences } from './food-preferences.js';
import { buildIngredientAvailability } from './ingredient-availability.js';
import {
  buildIngredientList,
  normalizeIngredientName,
  parseIdentifiedIngredients,
} from './ingredient-list.js';

async function findOwnRequest(
  userId: number,
  requestId: number,
): Promise<AssistantRequest> {
  const request = await assistantRequestRepository.findById(requestId);
  if (!request || request.user_id !== userId) {
    throw new HttpError(404, 'Petición no encontrada.');
  }
  return request;
}

/**
 * Genera la lista estructurada a partir de los ingredientes identificados,
 * relaciona cada uno con el catálogo y la deja guardada para la sucursal de la
 * petición, lista para consultar el inventario. El paso de identificación con
 * IA debe llamar a esta función cuando exista.
 */
export async function generateIngredientList(
  request: AssistantRequest,
  identified: IdentifiedIngredient[],
): Promise<ShoppingList> {
  if (request.branch_id === null) {
    throw new HttpError(409, 'La petición no tiene una sucursal seleccionada.');
  }

  const entries = buildIngredientList(identified);
  const catalog = await ingredientRepository.findByNames(
    entries.map((entry) => entry.normalized_name),
  );
  const ingredientIds = new Map(
    catalog.map((ingredient) => [
      normalizeIngredientName(ingredient.name),
      ingredient.ingredient_id,
    ]),
  );

  return shoppingListRepository.saveForRequest({
    userId: request.user_id,
    branchId: request.branch_id,
    requestId: request.request_id,
    items: entries.map((entry) => ({
      ...entry,
      ingredient_id: ingredientIds.get(entry.normalized_name) ?? null,
    })),
  });
}

/** Recibe la salida del paso de identificación para una petición del usuario. */
export async function saveIdentifiedIngredients(
  authorization: string | undefined,
  requestId: number,
  body: unknown,
): Promise<ShoppingList> {
  const identity = getIdentity(authorization);
  const identified = parseIdentifiedIngredients(body);
  const request = await findOwnRequest(identity.userId, requestId);
  return generateIngredientList(request, identified);
}

export async function getIngredientList(
  authorization: string | undefined,
  requestId: number,
): Promise<ShoppingList> {
  const identity = getIdentity(authorization);
  await findOwnRequest(identity.userId, requestId);
  const list = await shoppingListRepository.findByRequest(requestId);
  if (!list) {
    throw new HttpError(404, 'La petición todavía no tiene lista de ingredientes.');
  }
  return list;
}

/**
 * Compara la lista con el inventario de la sucursal de la petición (HU-18),
 * arma el recorrido con lo disponible (HU-20) y deja registrado lo que falta
 * para informar al usuario (HU-21).
 */
export async function getIngredientAvailability(
  authorization: string | undefined,
  requestId: number,
): Promise<IngredientAvailabilityList> {
  const identity = getIdentity(authorization);
  const request = await findOwnRequest(identity.userId, requestId);
  if (request.branch_id === null) {
    throw new HttpError(409, 'La petición no tiene una sucursal seleccionada.');
  }

  const list = await shoppingListRepository.findByRequest(requestId);
  if (!list) {
    throw new HttpError(404, 'La petición todavía no tiene lista de ingredientes.');
  }

  const ingredientIds = [
    ...new Set(
      list.items.flatMap((item) =>
        item.ingredient_id === null ? [] : [item.ingredient_id],
      ),
    ),
  ];
  const substitutions = await ingredientRepository.findSubstitutions(ingredientIds);
  const [products, branches, choices, recommendations, learnedProfile, settings, frequent, foodPreferences] =
    await Promise.all([
      ingredientRepository.findAvailableProducts([
        ...ingredientIds,
        ...substitutions.map((substitution) => substitution.substitute_ingredient_id),
      ]),
      branchRepository.findActive(),
      choiceRepository.findChoices(list.list_id),
      choiceRepository.findRecommendations(list.list_id),
      choiceRepository.findProfile(identity.userId),
      settingsRepository.find(identity.userId),
      settingsRepository.findFrequentProducts(identity.userId),
      foodPreferenceRepository.find(identity.userId),
    ]);
  // Los interruptores de Perfil ajustan el perfil aprendido; por defecto no cambian nada.
  const profile = applyAssistantSettings(learnedProfile, settings);

  // Se filtra con el perfil actual: también vale al repetir una receta antigua.
  const allowed = applyFoodPreferences(
    foodPreferences, list.items, substitutions, products,
  );
  const { items, routes } = buildIngredientAvailability({
    items: list.items,
    branchId: list.branch_id,
    branches,
    products: allowed.products,
    substitutions,
    choices,
    recommendations,
    ...profile,
  });
  await shoppingListRepository.saveAvailability(items);

  return {
    ...list,
    branch_name:
      branches.find((branch) => branch.branch_id === list.branch_id)?.name ?? null,
    items: items.map((item) => ({
      ...item,
      blocked_by: allowed.blockedItems.get(item.item_id) ?? null,
    })),
    routes: fitRoutesToBudget(routes, items, request.budget, choices),
    budget: request.budget,
    food_preferences: foodPreferences,
    // Para explicar en la app por qué una opción va primero.
    assistant_profile: {
      prefer_lower_price: profile.preferLowerPrice,
      frequent_products: settings.remember_brands ? frequent : [],
    },
  };
}

export async function setIngredientExcluded(
  authorization: string | undefined,
  requestId: number,
  itemId: number,
  body: unknown,
): Promise<IngredientAvailabilityList> {
  const identity = getIdentity(authorization);
  if (typeof body !== 'object' || body === null || Array.isArray(body) ||
      !('excluded' in body) || typeof body.excluded !== 'boolean' ||
      Object.keys(body).some((key) => key !== 'excluded')) {
    throw new HttpError(400, 'Indica si el ingrediente debe excluirse.');
  }
  await choiceRepository.setExcluded({ userId: identity.userId, requestId, itemId, excluded: body.excluded });
  return getIngredientAvailability(authorization, requestId);
}

export async function selectProduct(
  authorization: string | undefined,
  requestId: number,
  itemId: number,
  body: unknown,
): Promise<IngredientAvailabilityList> {
  const identity = getIdentity(authorization);
  if (typeof body !== 'object' || body === null || Array.isArray(body) ||
      !('product_id' in body) || !('branch_id' in body) ||
      Object.keys(body).some((key) => key !== 'product_id' && key !== 'branch_id') ||
      typeof body.product_id !== 'number' || !Number.isSafeInteger(body.product_id) || body.product_id <= 0 ||
      typeof body.branch_id !== 'number' || !Number.isSafeInteger(body.branch_id) || body.branch_id <= 0) {
    throw new HttpError(400, 'Indica un producto y una sucursal válidos.');
  }
  await choiceRepository.saveChoice({
    userId: identity.userId, requestId, itemId,
    productId: body.product_id, branchId: body.branch_id,
  });
  return getIngredientAvailability(authorization, requestId);
}
