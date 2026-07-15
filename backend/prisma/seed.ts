import { PrismaClient } from "@prisma/client";

const prisma = new PrismaClient();

async function main() {
  const channelTypes = [
    { name: "messaging", description: "Direct 1-on-1 messaging", maxMembers: 2 },
    { name: "team", description: "Group study room", maxMembers: 100 },
    { name: "video", description: "Video call room", maxMembers: 16 },
  ];

  for (const ct of channelTypes) {
    await prisma.channelTypeConfig.upsert({
      where: { name: ct.name },
      update: ct,
      create: ct,
    });
  }

  const commands = [
    { name: "giphy", description: "Send a GIF from GIPHY" },
    { name: "poll", description: "Create a poll" },
    { name: "shrug", description: "¯\\_(ツ)_/¯" },
    { name: "tableflip", description: "(╯°□°)╯︵ ┻━┻" },
  ];

  for (const cmd of commands) {
    await prisma.command.upsert({
      where: { name: cmd.name },
      update: cmd,
      create: cmd,
    });
  }

  console.log("Seed complete");
}

main()
  .catch(console.error)
  .finally(() => prisma.$disconnect());
