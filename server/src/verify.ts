// SERVER_SPEC §4.9, §6.3：再計算結果の報告と suspect 判定
import type { Env } from "./env";
import { num } from "./env";
import { ApiError, json } from "./errors";
import { readJson } from "./http";
import type { Player } from "./auth";
import { verifySchema } from "./validate/schema";
import { sameResult, type StoredRound } from "./validate/checks";
import { canView, loadEntry } from "./replay";

export async function handleVerify(req: Request, env: Env, player: Player, entryId: string): Promise<Response> {
  const body = await readJson(req, verifySchema);
  const e = await loadEntry(env, entryId);
  if (e.player_id === player.id) throw new ApiError("FORBIDDEN", {}, "自分の記録は検証報告できません");
  if (!(await canView(env, player, e))) throw new ApiError("NOT_FOUND");
  if (body.rulesVersion !== e.rules_version) throw new ApiError("RULES_MISMATCH", { server: e.rules_version });

  const stored = (JSON.parse(e.replay) as { rounds: StoredRound[] }).rounds;
  const byIndex = new Map(body.rounds.map((r) => [r.index, r.result]));
  const match = stored.every((s) => {
    const got = byIndex.get(s.index);
    return got != null && sameResult(s.result, got);
  }) && byIndex.size === stored.length;

  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO verifications (entry_id, player_id, match, rounds, created_at) VALUES (?, ?, ?, ?, ?)
     ON CONFLICT(entry_id, player_id) DO UPDATE SET match = excluded.match, rounds = excluded.rounds, created_at = excluded.created_at`,
  )
    .bind(e.id, player.id, match ? 1 : 0, JSON.stringify(body.rounds), now)
    .run();
  const agg = await env.DB.prepare(
    "SELECT COALESCE(SUM(match), 0) AS ok, COUNT(*) - COALESCE(SUM(match), 0) AS ng FROM verifications WHERE entry_id = ?",
  )
    .bind(e.id)
    .first<{ ok: number; ng: number }>();
  const ok = agg?.ok ?? 0;
  const ng = agg?.ng ?? 0;
  const locked = (await env.DB.prepare("SELECT status_locked FROM entries WHERE id = ?").bind(e.id).first<{ status_locked: number }>())?.status_locked;
  let status = e.status;
  if (!locked && ng >= num(env.SUSPECT_THRESHOLD, 2)) status = "suspect";
  await env.DB.prepare("UPDATE entries SET verified_ok = ?, verified_ng = ?, status = ? WHERE id = ?").bind(ok, ng, status, e.id).run();
  return json({ match, status, verified: ok });
}
