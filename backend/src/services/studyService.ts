import { prisma } from "../lib/prisma";
import type { ChannelType } from "@prisma/client";

export async function logStudySession(params: {
  userId: string;
  durationMinutes: number;
  channelType?: ChannelType;
  channelId?: string;
  note?: string;
}) {
  const session = await prisma.studySession.create({
    data: {
      userId: params.userId,
      durationMinutes: params.durationMinutes,
      channelType: params.channelType,
      channelId: params.channelId,
      note: params.note,
      endedAt: new Date(),
    },
  });

  await updateStudyStreak(params.userId);
  await updateStudyPartner(params.userId, params.channelType, params.channelId, params.durationMinutes);

  return session;
}

export async function getStudySessions(userId: string, limit = 20) {
  return prisma.studySession.findMany({
    where: { userId },
    orderBy: { startedAt: "desc" },
    take: limit,
  });
}

export async function getStudyPartners(userId: string) {
  return prisma.studyPartner.findMany({
    where: { userId },
    include: { partner: { select: { id: true, name: true, image: true } } },
    orderBy: { lastStudyAt: "desc" },
  });
}

async function updateStudyStreak(userId: string) {
  const today = new Date();
  today.setHours(0, 0, 0, 0);

  let streak = await prisma.studyStreak.findUnique({ where: { userId } });

  if (!streak) {
    streak = await prisma.studyStreak.create({
      data: { userId, currentStreak: 1, longestStreak: 1, lastStudyDate: today },
    });
    return streak;
  }

  const lastDate = streak.lastStudyDate ? new Date(streak.lastStudyDate) : null;
  const diffDays = lastDate ? Math.floor((today.getTime() - lastDate.getTime()) / (1000 * 60 * 60 * 24)) : null;

  let newStreak = streak.currentStreak;

  if (diffDays === null || diffDays > 1) {
    newStreak = 1;
  } else if (diffDays === 1) {
    newStreak += 1;
  }

  const longestStreak = Math.max(newStreak, streak.longestStreak);

  return prisma.studyStreak.update({
    where: { userId },
    data: { currentStreak: newStreak, longestStreak, lastStudyDate: today },
  });
}

async function updateStudyPartner(
  userId: string,
  channelType?: ChannelType,
  channelId?: string,
  durationMinutes?: number,
) {
  if (!channelType || !channelId) return;

  const members = await prisma.channelMember.findMany({
    where: { channelType, channelId, userId: { not: userId } },
    select: { userId: true },
  });

  for (const member of members) {
    await prisma.studyPartner.upsert({
      where: { userId_partnerId: { userId, partnerId: member.userId } },
      update: {
        sessionsCount: { increment: 1 },
        totalDurationMinutes: { increment: durationMinutes ?? 0 },
        lastStudyAt: new Date(),
      },
      create: {
        userId,
        partnerId: member.userId,
        channelType,
        channelId,
        sessionsCount: 1,
        totalDurationMinutes: durationMinutes ?? 0,
        lastStudyAt: new Date(),
      },
    });
  }
}
