import { Router, Request, Response } from "express";
import { Webhook } from "svix";
import { env } from "../config/env";
import { prisma } from "../lib/prisma";
import { upsertStreamUser } from "../lib/stream";
import { generateToken } from "../services/streamService";
import { requireAuth } from "../middleware/auth";

const router = Router();

router.post("/token", requireAuth, async (req: Request, res: Response) => {
  const token = generateToken(req.authUserId!);
  res.json({ token });
});

router.post("/sync-user", requireAuth, async (req: Request, res: Response) => {
  const { name, image } = req.body;
  await upsertStreamUser(req.authUserId!, name || "Guest", image);
  res.json({ success: true, userId: req.authUserId });
});

router.post("/webhooks/clerk", async (req: Request, res: Response) => {
  const payload = JSON.stringify(req.body);
  const headers = req.headers;

  try {
    const wh = new Webhook(env.CLERK_WEBHOOK_SECRET);
    wh.verify(payload, {
      "svix-id": headers["svix-id"] as string || "",
      "svix-timestamp": headers["svix-timestamp"] as string || "",
      "svix-signature": headers["svix-signature"] as string || "",
    });
  } catch {
    res.status(401).json({ error: "Invalid webhook signature" });
    return;
  }

  const { type, data } = req.body;

  switch (type) {
    case "user.created":
    case "user.updated": {
      const userData = await prisma.user.upsert({
        where: { clerkId: data.id },
        update: {
          name: data.full_name || data.username || "Guest",
          email: data.email_addresses?.[0]?.email_address,
          image: data.image_url,
          username: data.username,
        },
        create: {
          id: data.id,
          clerkId: data.id,
          name: data.full_name || data.username || "Guest",
          email: data.email_addresses?.[0]?.email_address,
          image: data.image_url,
          username: data.username,
        },
      });

      await upsertStreamUser(userData.id, userData.name, userData.image ?? undefined);
      break;
    }

    case "user.deleted": {
      await prisma.user.update({
        where: { clerkId: data.id },
        data: { deletedAt: new Date() },
      });
      break;
    }
  }

  res.json({ success: true });
});

export default router;
