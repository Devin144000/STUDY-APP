import { generateToken, upsertStreamUser, createStreamChannel } from "../lib/stream";
import { prisma } from "../lib/prisma";

export { generateToken, upsertStreamUser };

export async function startChat(userId: string, targetUserId: string) {
  const channelId = [userId, targetUserId].sort().join("__");

  let channel = await prisma.channel.findUnique({
    where: { cid: `messaging:${channelId}` },
  });

  if (!channel) {
    await createStreamChannel("messaging", channelId, [userId, targetUserId]);

    channel = await prisma.channel.create({
      data: {
        id: channelId,
        type: "messaging",
        createdById: userId,
        memberCount: 2,
      },
    });

    await prisma.channelMember.createMany({
      data: [
        { channelType: "messaging", channelId, userId, role: "member" },
        { channelType: "messaging", channelId, userId: targetUserId, role: "member" },
      ],
    });
  }

  return channel;
}
