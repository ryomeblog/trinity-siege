// SERVER_SPEC §4.1, §4.2
import type { Env } from "./env";
import { ApiError, json } from "./errors";
import { readJson } from "./http";
import { normalizeDisplayName } from "./names";
import { hitRegisterLimit } from "./ratelimit";
import { registerSchema, renameSchema } from "./validate/schema";
import { newId, newToken, sha256Hex } from "./util";
import type { Player } from "./auth";

export async function handleRegister(req: Request, env: Env): Promise<Response> {
  const ip = req.headers.get("cf-connecting-ip") ?? "unknown";
  await hitRegisterLimit(env, ip);
  const body = await readJson(req, registerSchema);
  const saveId = body.saveId.toLowerCase();
  const now = Date.now();
  const token = newToken();
  const hash = await sha256Hex(token);
  const existing = await env.DB.prepare("SELECT id, display_name, banned FROM players WHERE auth_kind = 'save' AND auth_key = ?")
    .bind(saveId)
    .first<Player>();
  if (existing) {
    if (existing.banned) throw new ApiError("BANNED");
    await env.DB.prepare("UPDATE players SET token_hash = ?, updated_at = ? WHERE id = ?").bind(hash, now, existing.id).run();
    return json({ playerId: existing.id, token, displayName: existing.display_name }, 200);
  }
  const name = normalizeDisplayName(body.displayName);
  const id = newId("p");
  await env.DB.prepare(
    "INSERT INTO players (id, auth_kind, auth_key, display_name, token_hash, banned, created_at, updated_at) VALUES (?, 'save', ?, ?, ?, 0, ?, ?)",
  )
    .bind(id, saveId, name, hash, now, now)
    .run();
  return json({ playerId: id, token, displayName: name }, 201);
}

export async function handleRename(req: Request, env: Env, player: Player): Promise<Response> {
  const body = await readJson(req, renameSchema);
  const name = normalizeDisplayName(body.displayName);
  await env.DB.prepare("UPDATE players SET display_name = ?, updated_at = ? WHERE id = ?").bind(name, Date.now(), player.id).run();
  return json({ displayName: name });
}
