// SERVER_SPEC §4.7, §10 ランキング
import type { Env } from "./env";
import { num } from "./env";
import { ApiError, json } from "./errors";
import type { Player } from "./auth";
import { ensureCurrentWeek } from "./weeks";

export const RANK_ORDER = "e.round_wins DESC, e.towers_destroyed DESC, e.own_tower_hp DESC, e.submitted_at ASC";

export interface EntryRow {
  id: string;
  week_id: string;
  player_id: string;
  round_wins: number;
  round_losses: number;
  towers_destroyed: number;
  own_tower_hp: number;
  submitted_at: number;
  status: string;
  verified_ok: number;
  replay: string;
  rules_version: string;
}

/** a が b より上位なら true（§10 の並び順） */
export function better(
  a: { round_wins: number; towers_destroyed: number; own_tower_hp: number; submitted_at: number },
  b: { round_wins: number; towers_destroyed: number; own_tower_hp: number; submitted_at: number },
): boolean {
  if (a.round_wins !== b.round_wins) return a.round_wins > b.round_wins;
  if (a.towers_destroyed !== b.towers_destroyed) return a.towers_destroyed > b.towers_destroyed;
  if (a.own_tower_hp !== b.own_tower_hp) return a.own_tower_hp > b.own_tower_hp;
  return a.submitted_at < b.submitted_at;
}

/** 表示対象（status=ok、BAN 除外）の中での順位。対象外なら null */
export async function rankOf(env: Env, e: EntryRow): Promise<number | null> {
  if (e.status !== "ok") return null;
  const r = await env.DB.prepare(
    `SELECT COUNT(*) AS n FROM entries e JOIN players p ON p.id = e.player_id
     WHERE e.week_id = ?1 AND e.status = 'ok' AND p.banned = 0 AND (
       e.round_wins > ?2 OR (e.round_wins = ?2 AND (e.towers_destroyed > ?3 OR (e.towers_destroyed = ?3 AND (
         e.own_tower_hp > ?4 OR (e.own_tower_hp = ?4 AND e.submitted_at < ?5))))))`,
  )
    .bind(e.week_id, e.round_wins, e.towers_destroyed, e.own_tower_hp, e.submitted_at)
    .first<{ n: number }>();
  return (r?.n ?? 0) + 1;
}

export async function topEntries(env: Env, weekId: string, limit: number): Promise<(EntryRow & { display_name: string })[]> {
  const rs = await env.DB.prepare(
    `SELECT e.*, p.display_name FROM entries e JOIN players p ON p.id = e.player_id
     WHERE e.week_id = ? AND e.status = 'ok' AND p.banned = 0 ORDER BY ${RANK_ORDER} LIMIT ?`,
  )
    .bind(weekId, limit)
    .all<EntryRow & { display_name: string }>();
  return rs.results;
}

export async function handleRanking(req: Request, env: Env, player: Player): Promise<Response> {
  const url = new URL(req.url);
  const cap = num(env.RANKING_LIMIT, 50);
  const limitRaw = url.searchParams.get("limit");
  const limit = limitRaw == null ? cap : Number(limitRaw);
  if (!Number.isInteger(limit) || limit < 1 || limit > cap) throw new ApiError("BAD_REQUEST", { field: "limit" });
  let weekId = url.searchParams.get("week");
  if (weekId == null) weekId = (await ensureCurrentWeek(env)).id;
  else if (!/^\d{4}-\d{2}-\d{2}$/.test(weekId)) throw new ApiError("BAD_REQUEST", { field: "week" });

  const rows = await topEntries(env, weekId, limit);
  const entries = rows.map((e, i) => ({
    rank: i + 1,
    entryId: e.id,
    displayName: e.display_name,
    roundWins: e.round_wins,
    roundLosses: e.round_losses,
    towersDestroyed: e.towers_destroyed,
    ownTowerHp: e.own_tower_hp,
    submittedAt: e.submitted_at,
    verified: e.verified_ok,
    status: e.status,
  }));
  const mine = await env.DB.prepare("SELECT * FROM entries WHERE week_id = ? AND player_id = ?").bind(weekId, player.id).first<EntryRow>();
  const me = mine ? { rank: await rankOf(env, mine), entryId: mine.id, status: mine.status } : null;
  return json({ weekId, entries, me });
}
