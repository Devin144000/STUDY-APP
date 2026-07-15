import { Router, Request, Response } from "express";
import { requireAuth } from "../middleware/auth";
import { logStudySession, getStudySessions, getStudyPartners } from "../services/studyService";

const router = Router();

router.get("/stats", requireAuth, async (req: Request, res: Response) => {
  const { getUserProfile } = await import("../services/userService");
  const profile = await getUserProfile(req.authUserId!);
  res.json(profile.stats);
});

router.get("/sessions", requireAuth, async (req: Request, res: Response) => {
  const limit = parseInt(req.query.limit as string) || 20;
  const sessions = await getStudySessions(req.authUserId!, limit);
  res.json(sessions);
});

router.post("/sessions", requireAuth, async (req: Request, res: Response) => {
  const { durationMinutes, channelType, channelId, note } = req.body;
  const session = await logStudySession({
    userId: req.authUserId!,
    durationMinutes,
    channelType,
    channelId,
    note,
  });
  res.status(201).json(session);
});

router.get("/partners", requireAuth, async (req: Request, res: Response) => {
  const partners = await getStudyPartners(req.authUserId!);
  res.json(partners);
});

router.get("/streak", requireAuth, async (req: Request, res: Response) => {
  const { prisma } = await import("../lib/prisma");
  const streak = await prisma.studyStreak.findUnique({
    where: { userId: req.authUserId },
  });
  res.json(streak ?? { currentStreak: 0, longestStreak: 0, lastStudyDate: null });
});

export default router;
