import { AiServiceError } from './ai-error.js';
import { defaultGeminiModel, generateJson as generateGeminiJson } from './gemini-provider.js';

export interface GenerateJsonInput {
  systemInstruction: string;
  userText: string;
  responseSchema: object;
  maxOutputTokens?: number;
}

export interface AiModel {
  id: string;
  label: string;
}

interface AiProviderDefinition {
  id: string;
  isConfigured: () => boolean;
  model: () => AiModel;
  generate: (input: GenerateJsonInput) => Promise<unknown>;
}

// Registro deliberadamente generico: agregar otro proveedor no requiere cambiar
// los servicios del asistente, solo registrar otro adaptador aqui.
const providers: AiProviderDefinition[] = [{
  id: 'gemini',
  isConfigured: () => Boolean(process.env.GEMINI_API_KEY?.trim()),
  model: () => ({
    id: 'gemini',
    label: `Gemini (${process.env.GEMINI_MODEL?.trim() || defaultGeminiModel})`,
  }),
  generate: generateGeminiJson,
}];

export function availableModels(): AiModel[] {
  return providers.filter((provider) => provider.isConfigured()).map((provider) => provider.model());
}

export function resolveModel(id?: string): AiModel {
  const selected = id ?? (process.env.AI_PROVIDER?.trim() || 'gemini');
  const model = availableModels().find((entry) => entry.id === selected);
  if (!model) {
    throw new AiServiceError(
      `El proveedor de IA "${selected}" no está habilitado.`,
      'El modelo seleccionado no está disponible. Elige otro modelo o consulta al administrador.',
    );
  }
  return model;
}

export function generateJson(input: GenerateJsonInput, model: AiModel): Promise<unknown> {
  const provider = providers.find((entry) => entry.id === model.id && entry.isConfigured());
  if (provider) return provider.generate(input);
  throw new AiServiceError(`Proveedor de IA desconocido o no configurado: ${model.id}`);
}
