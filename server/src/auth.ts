// SERVER_SPEC §3：token の検証、管理トークン、クライアント版
import type { Env } from "./env";
import { ApiError } from "./errors";
import { compareVersion, sha256Hex } from "./util";

export interface Player {
  id: string;
  display_name: string;
  banned: number;
}

export function checkClientVersion(req: Request, env: Env): void {
  const v = req.headers.get("x-ts-client");
  if (!v || compareVersion(v, env.MIN_CLIENT_VERSION) < 0) throw new ApiError("CLIENT_OUTDATED", { min: env.MIN_CLIENT_VERSION });
}

export async function requirePlayer(req: Request, env: Env): Promise<Player> {
  const h = req.headers.get("authorization") ?? "";
  const m = /^Bearer\s+([A-Za-z0-9_-]{20,100})$/.exec(h);
  if (!m) throw new ApiError("UNAUTHORIZED");
  const hash = await sha256Hex(m[1]);
  const p = await env.DB.prepare("SELECT id, display_name, banned FROM players WHERE token_hash = ?").bind(hash).first<Player>();
  if (!p) throw new ApiError("UNAUTHORIZED");
  if (p.banned) throw new ApiError("BANNED");
  return p;
}

export function requireAdmin(req: Request, env: Env): void {
  const t = req.headers.get("x-admin-token");
  if (!env.ADMIN_TOKEN || !t || t !== env.ADMIN_TOKEN) throw new ApiError("UNAUTHORIZED");
}
