// SERVER_SPEC §4.10 管理 API
import type { Env } from "./env";
import { ApiError, json } from "./errors";
import { readJson } from "./http";
import { banSchema, championSchema, entryStatusSchema } from "./validate/schema";
import { checkDeck, checkPlacements } from "./validate/checks";
import type { Lineup } from "./validate/rules";
import { ensureCurrentWeek, lineupFromReplay, rollover } from "./weeks";
import { loadEntry } from "./replay";

export async function adminBan(req: Request, env: Env, playerId: string): Promise<Response> {
  const body = await readJson(req, banSchema);
  const r = await env.DB.prepare("UPDATE players SET banned = ?, updated_at = ? WHERE id = ?").bind(body.banned ? 1 : 0, Date.now(), playerId).run();
  if (!r.meta.changes) throw new ApiError("NOT_FOUND");
  return json({ playerId, banned: body.banned });
}

export async function adminEntryStatus(req: Request, env: Env, entryId: string): Promise<Response> {
  const body = await readJson(req, entryStatusSchema);
  await loadEntry(env, entryId);
  await env.DB.prepare("UPDATE entries SET status = ?, status_locked = 1 WHERE id = ?").bind(body.status, entryId).run();
  return json({ entryId, status: body.status });
}

export async function adminChampion(req: Request, env: Env, weekId: string): Promise<Response> {
  const body = await readJson(req, championSchema);
  await ensureCurrentWeek(env);
  const w = await env.DB.prepare("SELECT id FROM weeks WHERE id = ?").bind(weekId).first<{ id: string }>();
  if (!w) throw new ApiError("NOT_FOUND");
  let lineup: Lineup, name: string, pid: string | null;
  if ("entryId" in body) {
    const e = await loadEntry(env, body.entryId);
    lineup = lineupFromReplay(e.replay);
    const p = await env.DB.prepare("SELECT display_name FROM players WHERE id = ?").bind(e.player_id).first<{ display_name: string }>();
    name = p?.display_name ?? "?";
    pid = e.player_id;
  } else {
    const l = body.lineup;
    const fail = checkDeck(l.leaderId, l.deck) ?? l.rounds.map((r, i) => checkPlacements(l.deck, i + 1, r)).find((x) => x) ?? null;
    if (fail) throw new ApiError("VALIDATION_FAILED", { ...fail });
    lineup = { leaderId: l.leaderId, deck: l.deck, rounds: l.rounds };
    name = l.name ?? "Trinity Siege";
    pid = null;
  }
  await env.DB.prepare("UPDATE weeks SET champion_lineup = ?, champion_name = ?, champion_player_id = ? WHERE id = ?")
    .bind(JSON.stringify(lineup), name, pid, weekId)
    .run();
  return json({ weekId, championName: name });
}

export async function adminRollover(env: Env): Promise<Response> {
  const closed = await rollover(env);
  const w = await ensureCurrentWeek(env);
  return json({ closed, current: w.id });
}

export async function adminSuspects(req: Request, env: Env): Promise<Response> {
  const url = new URL(req.url);
  const weekId = url.searchParams.get("week") ?? (await ensureCurrentWeek(env)).id;
  const rs = await env.DB.prepare(
    `SELECT e.id, e.player_id, e.status, e.status_locked, e.verified_ok, e.verified_ng, p.display_name
     FROM entries e JOIN players p ON p.id = e.player_id
     WHERE e.week_id = ? AND (e.status = 'suspect' OR e.verified_ng > 0) ORDER BY e.verified_ng DESC`,
  )
    .bind(weekId)
    .all<{ id: string }>();
  const out = [];
  for (const e of rs.results) {
    const v = await env.DB.prepare("SELECT player_id, match, created_at FROM verifications WHERE entry_id = ?").bind(e.id).all();
    out.push({ ...e, reports: v.results });
  }
  return json({ weekId, entries: out });
}
