// SERVER_SPEC §2, §10：週 ID（JST）、週の作成、週替わり
import type { Env } from "./env";
import { INITIAL_CHAMPION, INITIAL_CHAMPION_NAME, type Lineup, type Placement } from "./validate/rules";
import { RANK_ORDER } from "./ranking";
import { purgeExpired } from "./ratelimit";

const DAY = 86_400_000;
const JST = 9 * 3_600_000;

export interface WeekRow {
  id: string;
  starts_at: number;
  ends_at: number;
  champion_lineup: string;
  champion_name: string;
  champion_player_id: string | null;
  status: "open" | "closed";
  closed_at: number | null;
}

/** 時刻 t を含む週の開始（月曜 0:00 JST）の UNIX ミリ秒 */
export function weekStart(t: number): number {
  const j = new Date(t + JST);
  const daysSinceMon = (j.getUTCDay() + 6) % 7;
  return Date.UTC(j.getUTCFullYear(), j.getUTCMonth(), j.getUTCDate() - daysSinceMon) - JST;
}

export function weekIdOf(t: number): string {
  return new Date(weekStart(t) + JST).toISOString().slice(0, 10);
}

async function insertWeek(env: Env, start: number, lineup: Lineup, name: string, playerId: string | null): Promise<void> {
  await env.DB.prepare(
    `INSERT OR IGNORE INTO weeks (id, starts_at, ends_at, champion_lineup, champion_name, champion_player_id, status)
     VALUES (?, ?, ?, ?, ?, ?, 'open')`,
  )
    .bind(weekIdOf(start), start, start + 7 * DAY, JSON.stringify(lineup), name, playerId)
    .run();
}

/** 終了した週を締めて翌週を作る（冪等）。締めた週 ID の一覧を返す */
export async function rollover(env: Env, now = Date.now()): Promise<string[]> {
  const closed: string[] = [];
  for (let guard = 0; guard < 120; guard++) {
    const w = await env.DB.prepare("SELECT * FROM weeks WHERE status = 'open' AND ends_at <= ? ORDER BY starts_at ASC LIMIT 1")
      .bind(now)
      .first<WeekRow>();
    if (!w) break;
    const top = await env.DB.prepare(
      `SELECT e.player_id, e.replay, p.display_name FROM entries e JOIN players p ON p.id = e.player_id
       WHERE e.week_id = ? AND e.status = 'ok' AND p.banned = 0 ORDER BY ${RANK_ORDER} LIMIT 1`,
    )
      .bind(w.id)
      .first<{ player_id: string; replay: string; display_name: string }>();
    let lineup: Lineup, name: string, pid: string | null;
    if (top) {
      lineup = lineupFromReplay(top.replay);
      name = top.display_name;
      pid = top.player_id;
    } else {
      lineup = JSON.parse(w.champion_lineup) as Lineup;
      name = w.champion_name;
      pid = w.champion_player_id;
    }
    await env.DB.batch([
      env.DB.prepare("UPDATE weeks SET status = 'closed', closed_at = ? WHERE id = ? AND status = 'open'").bind(now, w.id),
      env.DB.prepare("UPDATE attempts SET status = 'abandoned', updated_at = ? WHERE week_id = ? AND status IN ('active','finished')").bind(now, w.id),
      env.DB.prepare(
        `INSERT OR IGNORE INTO weeks (id, starts_at, ends_at, champion_lineup, champion_name, champion_player_id, status)
         VALUES (?, ?, ?, ?, ?, ?, 'open')`,
      ).bind(weekIdOf(w.ends_at), w.ends_at, w.ends_at + 7 * DAY, JSON.stringify(lineup), name, pid),
    ]);
    closed.push(w.id);
  }
  await purgeExpired(env, now);
  return closed;
}

/** 今週の行を返す。無ければ（初回・Cron 失敗時）作る */
export async function ensureCurrentWeek(env: Env, now = Date.now()): Promise<WeekRow> {
  const id = weekIdOf(now);
  let w = await env.DB.prepare("SELECT * FROM weeks WHERE id = ?").bind(id).first<WeekRow>();
  if (w && w.status === "open") return w;
  await rollover(env, now);
  w = await env.DB.prepare("SELECT * FROM weeks WHERE id = ?").bind(id).first<WeekRow>();
  if (w) return w;
  // 空、または飛び飛び：直近の週のチャンピオンを引き継いで今週を作る
  const last = await env.DB.prepare("SELECT * FROM weeks ORDER BY starts_at DESC LIMIT 1").first<WeekRow>();
  if (last) await insertWeek(env, weekStart(now), JSON.parse(last.champion_lineup) as Lineup, last.champion_name, last.champion_player_id);
  else await insertWeek(env, weekStart(now), INITIAL_CHAMPION, INITIAL_CHAMPION_NAME, null);
  return (await env.DB.prepare("SELECT * FROM weeks WHERE id = ?").bind(id).first<WeekRow>())!;
}

export function lineupFromReplay(replayJson: string): Lineup {
  const r = JSON.parse(replayJson) as { leaderId: string; deck: string[]; rounds: { placementsA: Placement[] }[] };
  return { leaderId: r.leaderId, deck: r.deck, rounds: r.rounds.map((x) => x.placementsA) };
}
