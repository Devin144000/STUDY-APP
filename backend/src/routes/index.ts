import { Router } from "express";
import authRoutes from "./auth";
import userRoutes from "./users";
import studyRoutes from "./study";

const router = Router();

router.use("/auth", authRoutes);
router.use("/users", userRoutes);
router.use("/study", studyRoutes);

router.get("/health", (_req, res) => {
  res.json({ status: "ok", timestamp: new Date().toISOString() });
});

export default router;
