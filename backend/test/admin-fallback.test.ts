import assert from 'node:assert/strict';
import { afterEach, beforeEach, test } from 'node:test';

import { adminFallbackModels } from '../src/services/assistant-service.js';

const original = { ...process.env };

beforeEach(() => {
  process.env.GEMINI_API_KEY = 'test-key';
});

afterEach(() => {
  for (const key of ['GEMINI_API_KEY']) {
    if (original[key] === undefined) delete process.env[key];
    else process.env[key] = original[key];
  }
});

test('el administrador prueba los demás modelos después del seleccionado', () => {
  assert.deepEqual(adminFallbackModels({ id: 'gemini', label: 'Gemini' }), [
    {
      id: 'gemini',
      label: 'Gemini',
    },
  ]);
});
