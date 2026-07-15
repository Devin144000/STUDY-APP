import { Request, Response, NextFunction } from "express";
import { verifyToken } from "@clerk/backend";
import { clerkClient } from "../lib/clerk";
import { prisma } from "../lib/prisma";
import { env } from "../config/env";

export async function requireAuth(req: Request, res: Response, next: NextFunction) {
  try {
    const header = req.headers.authorization;
    if (!header?.startsWith("Bearer ")) {
      res.status(401).json({ error: "Missing or invalid Authorization header" });
      return;
    }

    const token = header.slice(7);
    const payload = await verifyToken(token, { secretKey: env.CLERK_SECRET_KEY });
    const clerkUserId = payload.sub;

    let user = await prisma.user.findUnique({ where: { clerkId: clerkUserId } });

    if (!user) {
      const clerkUser = await clerkClient.users.getUser(clerkUserId);
      user = await prisma.user.create({
        data: {
          id: clerkUser.id,
          clerkId: clerkUser.id,
          name: clerkUser.fullName || clerkUser.username || "Guest",
          email: clerkUser.primaryEmailAddress?.emailAddress,
          image: clerkUser.imageUrl,
        },
      });
    }

    req.authUserId = user.id;
    req.authUser = user;
    next();
  } catch (error) {
    res.status(401).json({ error: "Invalid or expired token" });
  }
}
