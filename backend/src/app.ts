import express from 'express';

import { errorHandler } from './middlewares/error-handler.js';
import { HttpError } from './middlewares/http-error.js';
import { apiRouter } from './routes/index.js';

export const app = express();

app.use(express.json());
// Usado por el hosting para saber si el servicio está vivo.
app.get('/api/health', (_request, response) => {
  response.json({ status: 'ok' });
});
app.use('/api', apiRouter);
app.use((_request, _response, next) => {
  next(new HttpError(404, 'Ruta no encontrada.'));
});
app.use(errorHandler);
