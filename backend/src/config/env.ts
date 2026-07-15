import dotenv from "dotenv";
dotenv.config();

function required(key: string): string {
  const value = process.env[key];
  if (!value) throw new Error(`Missing required env var: ${key}`);
  return value;
}

function optional(key: string, fallback: string): string {
  return process.env[key] ?? fallback;
}

export const env = {
  PORT: parseInt(optional("PORT", "3000"), 10),
  NODE_ENV: optional("NODE_ENV", "development"),
  CORS_ORIGIN: optional("CORS_ORIGIN", "*"),

  DATABASE_URL: required("DATABASE_URL"),

  CLERK_SECRET_KEY: required("CLERK_SECRET_KEY"),
  CLERK_WEBHOOK_SECRET: optional("CLERK_WEBHOOK_SECRET", ""),

  STREAM_API_KEY: required("STREAM_API_KEY"),
  STREAM_SECRET_KEY: required("STREAM_SECRET_KEY"),
} as const;
