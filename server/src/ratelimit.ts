// 登録のレート制限（IP ごと 1 時間 10 回、D1 の rate_counters）
import type { Env } from "./env";
import { ApiError } from "./errors";

export const REGISTER_LIMIT = 10;

export async function hitRegisterLimit(env: Env, ip: string, now = Date.now()): Promise<void> {
  const hour = Math.floor(now / 3_600_000);
  const key = `register:${ip}:${hour}`;
  const row = await env.DB.prepare(
    "INSERT INTO rate_counters (key, count, expires_at) VALUES (?, 1, ?) ON CONFLICT(key) DO UPDATE SET count = count + 1 RETURNING count",
  )
    .bind(key, (hour + 1) * 3_600_000)
    .first<{ count: number }>();
  if ((row?.count ?? 0) > REGISTER_LIMIT) throw new ApiError("RATE_LIMITED");
}

export async function purgeExpired(env: Env, now = Date.now()): Promise<void> {
  await env.DB.prepare("DELETE FROM rate_counters WHERE expires_at <= ?").bind(now).run();
}
