// SERVER_SPEC §4.8：記録の入力 JSON（端末で再計算して再生する）
import type { Env } from "./env";
import { num } from "./env";
import { ApiError } from "./errors";
import type { Player } from "./auth";
import { rankOf, type EntryRow } from "./ranking";

export async function loadEntry(env: Env, entryId: string): Promise<EntryRow> {
  const e = await env.DB.prepare("SELECT * FROM entries WHERE id = ?").bind(entryId).first<EntryRow>();
  if (!e) throw new ApiError("NOT_FOUND");
  return e;
}

/** 閲覧できるのは自分の記録と、ランキング上位（RANKING_LIMIT 位以内）の記録 */
export async function canView(env: Env, player: Player, e: EntryRow): Promise<boolean> {
  if (e.player_id === player.id) return true;
  const banned = await env.DB.prepare("SELECT banned FROM players WHERE id = ?").bind(e.player_id).first<{ banned: number }>();
  if (banned?.banned) return false;
  const rank = await rankOf(env, e);
  return rank != null && rank <= num(env.RANKING_LIMIT, 50);
}

export async function handleReplay(env: Env, player: Player, entryId: string): Promise<Response> {
  const e = await loadEntry(env, entryId);
  if (!(await canView(env, player, e))) throw new ApiError("NOT_FOUND");
  return new Response(e.replay, { status: 200, headers: { "content-type": "application/json; charset=utf-8" } });
}
