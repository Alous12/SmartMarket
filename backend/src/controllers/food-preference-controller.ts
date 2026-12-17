import type { RequestHandler } from 'express';

import { identityOf } from '../middlewares/auth.js';
import * as foodPreferenceRepository from '../repositories/food-preference-repository.js';
import { foodPreferenceOptions, parseFoodPreferences } from '../services/food-preferences.js';

export const getOwnFoodPreferences: RequestHandler = async (_request, response) => {
  const selected = await foodPreferenceRepository.find(identityOf(response).userId);
  response.json({ data: { options: foodPreferenceOptions, selected } });
};

export const replaceOwnFoodPreferences: RequestHandler = async (request, response) => {
  const selected = parseFoodPreferences(request.body);
  await foodPreferenceRepository.replace(identityOf(response).userId, selected);
  response.json({ data: { options: foodPreferenceOptions, selected } });
};
