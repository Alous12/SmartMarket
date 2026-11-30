import "dotenv/config";
import { defineConfig } from "prisma/config";

// Usa DATABASE_URL si existe; si no, la arma con las variables DB_* del backend.
function databaseUrl(): string | undefined {
  if (process.env.DATABASE_URL) return process.env.DATABASE_URL;
  const { DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_NAME } = process.env;
  if (!DB_HOST || !DB_USER || !DB_NAME) return undefined;
  const user = encodeURIComponent(DB_USER);
  const password = encodeURIComponent(DB_PASSWORD ?? "");
  const url = `mysql://${user}:${password}@${DB_HOST}:${DB_PORT ?? "3306"}/${DB_NAME}`;
  if (process.env.DB_SSL?.trim().toLowerCase() !== "true") return url;
  const rejectUnauthorized =
    process.env.DB_SSL_REJECT_UNAUTHORIZED?.trim().toLowerCase() !== "false";
  return `${url}?sslaccept=${rejectUnauthorized ? "strict" : "accept_invalid_certs"}`;
}

export default defineConfig({
  schema: "prisma/schema.prisma",
  migrations: {
    path: "prisma/migrations",
  },
  datasource: {
    url: databaseUrl(),
  },
});
