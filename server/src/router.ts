// パス → ハンドラ
import type { Env } from "./env";
import { ApiError } from "./errors";
import { checkClientVersion, requireAdmin, requirePlayer } from "./auth";
import { handleRegister, handleRename } from "./players";
import { handleComplete, handleCurrent, handleStart } from "./attempts";
import { handleSubmit } from "./submit";
import { handleRanking } from "./ranking";
import { handleReplay } from "./replay";
import { handleVerify } from "./verify";
import { adminBan, adminChampion, adminEntryStatus, adminRollover, adminSuspects } from "./admin";

const ID = "([A-Za-z0-9_]{1,64})";

export async function route(req: Request, env: Env): Promise<Response> {
  const url = new URL(req.url);
  const path = url.pathname.replace(/\/+$/, "");
  const m = req.method;
  let g: RegExpExecArray | null;

  // 管理 API
  if (path.startsWith("/v1/admin/")) {
    requireAdmin(req, env);
    if (m === "POST" && (g = new RegExp(`^/v1/admin/players/${ID}/ban$`).exec(path))) return adminBan(req, env, g[1]);
    if (m === "POST" && (g = new RegExp(`^/v1/admin/entries/${ID}/status$`).exec(path))) return adminEntryStatus(req, env, g[1]);
    if (m === "POST" && (g = /^\/v1\/admin\/weeks\/(\d{4}-\d{2}-\d{2})\/champion$/.exec(path))) return adminChampion(req, env, g[1]);
    if (m === "POST" && path === "/v1/admin/rollover") return adminRollover(env);
    if (m === "GET" && path === "/v1/admin/suspects") return adminSuspects(req, env);
    throw new ApiError("NOT_FOUND");
  }

  checkClientVersion(req, env);
  if (m === "POST" && path === "/v1/players") return handleRegister(req, env);

  const player = await requirePlayer(req, env);
  if (m === "PATCH" && path === "/v1/players/me") return handleRename(req, env, player);
  if (m === "GET" && path === "/v1/challenge/current") return handleCurrent(env, player);
  if (m === "POST" && path === "/v1/challenge/attempts") return handleStart(req, env, player);
  if (m === "POST" && (g = new RegExp(`^/v1/challenge/attempts/${ID}/rounds/(\\d{1,2})/complete$`).exec(path))) {
    return handleComplete(req, env, player, g[1], Number(g[2]));
  }
  if (m === "POST" && (g = new RegExp(`^/v1/challenge/attempts/${ID}/submit$`).exec(path))) return handleSubmit(req, env, player, g[1]);
  if (m === "GET" && path === "/v1/challenge/ranking") return handleRanking(req, env, player);
  if (m === "GET" && (g = new RegExp(`^/v1/challenge/entries/${ID}/replay$`).exec(path))) return handleReplay(env, player, g[1]);
  if (m === "POST" && (g = new RegExp(`^/v1/challenge/entries/${ID}/verify$`).exec(path))) return handleVerify(req, env, player, g[1]);
  throw new ApiError("NOT_FOUND");
}
