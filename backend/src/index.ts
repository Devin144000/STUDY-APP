import app from "./app";
import { env } from "./config/env";
import { prisma } from "./lib/prisma";
import { getStreamClient } from "./lib/stream";

async function main() {
  await prisma.$connect();
  console.log("[DB] Connected to PostgreSQL");

  getStreamClient();
  console.log("[Stream] Stream Chat client initialized");

  app.listen(env.PORT, () => {
    console.log(`[Server] StudyBuddy API running on port ${env.PORT}`);
  });
}

main().catch((err) => {
  console.error("[FATAL]", err);
  process.exit(1);
});

process.on("SIGINT", async () => {
  await prisma.$disconnect();
  process.exit(0);
});

process.on("SIGTERM", async () => {
  await prisma.$disconnect();
  process.exit(0);
});
