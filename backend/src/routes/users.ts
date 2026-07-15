import { Router, Request, Response } from "express";
import { requireAuth } from "../middleware/auth";
import { getExploreUsers, getUserProfile } from "../services/userService";
import { prisma } from "../lib/prisma";

const router = Router();

router.get("/me", requireAuth, async (req: Request, res: Response) => {
  const profile = await getUserProfile(req.authUserId!);
  res.json(profile);
});

router.patch("/me", requireAuth, async (req: Request, res: Response) => {
  const { name, image, language } = req.body;
  const user = await prisma.user.update({
    where: { id: req.authUserId },
    data: { name, image, language },
  });
  res.json(user);
});

router.get("/explore", requireAuth, async (req: Request, res: Response) => {
  const search = req.query.q as string | undefined;
  const users = await getExploreUsers(req.authUserId!, search);
  res.json(users);
});

router.get("/:id", requireAuth, async (req: Request, res: Response) => {
  const userId = req.params.id as string;
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: { id: true, name: true, image: true, online: true, lastActive: true, language: true },
  });
  if (!user) {
    res.status(404).json({ error: "User not found" });
    return;
  }
  res.json(user);
});

export default router;
