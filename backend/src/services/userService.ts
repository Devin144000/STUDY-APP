import { prisma } from "../lib/prisma";
import { queryStreamUsers, upsertStreamUser } from "../lib/stream";

export async function getOrCreateUser(clerkUserId: string, clerkUser: { fullName?: string | null; username?: string | null; imageUrl?: string; primaryEmailAddress?: { emailAddress: string } | null }) {
  let user = await prisma.user.findUnique({ where: { clerkId: clerkUserId } });

  if (!user) {
    user = await prisma.user.create({
      data: {
        id: clerkUserId,
        clerkId: clerkUserId,
        name: clerkUser.fullName || clerkUser.username || "Guest",
        email: clerkUser.primaryEmailAddress?.emailAddress,
        image: clerkUser.imageUrl,
      },
    });

    await upsertStreamUser(user.id, user.name, user.image ?? undefined);
  }

  return user;
}

export async function getExploreUsers(currentUserId: string, search?: string) {
  const streamUsers = await queryStreamUsers({
    excludeRoles: ["admin"],
    limit: 50,
  });

  const users = streamUsers.users.filter((u) => u.id !== currentUserId);

  if (search) {
    const q = search.toLowerCase();
    return users.filter(
      (u) =>
        u.name?.toLowerCase().includes(q) ||
        u.id.toLowerCase().includes(q),
    );
  }

  return users;
}

export async function getUserProfile(userId: string) {
  const user = await prisma.user.findUniqueOrThrow({ where: { id: userId } });

  const [sessionCount, partnerCount, studyMinutes, streak] = await Promise.all([
    prisma.studySession.count({ where: { userId } }),
    prisma.studyPartner.count({ where: { userId } }),
    prisma.studySession.aggregate({
      where: { userId },
      _sum: { durationMinutes: true },
    }),
    prisma.studyStreak.findUnique({ where: { userId } }),
  ]);

  return {
    ...user,
    stats: {
      sessions: sessionCount,
      partners: partnerCount,
      totalStudyMinutes: studyMinutes._sum.durationMinutes ?? 0,
      currentStreak: streak?.currentStreak ?? 0,
      longestStreak: streak?.longestStreak ?? 0,
    },
  };
}
