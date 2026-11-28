// SERVER_SPEC §4.3〜§4.5：今週の情報・挑戦開始・ラウンド報告
import type { Env } from "./env";
import { num } from "./env";
import { ApiError, json } from "./errors";
import { readJson } from "./http";
import type { Player } from "./auth";
import { ensureCurrentWeek, type WeekRow } from "./weeks";
import { completeSchema, startSchema } from "./validate/schema";
import { checkDeck, checkPlacements, checkResult, tally, type CheckFailure, type StoredRound } from "./validate/checks";
import { rulesVersion, type Lineup } from "./validate/rules";
import { newId, randomU32 } from "./util";

export interface AttemptRow {
  id: string;
  player_id: string;
  week_id: string;
  seed: number;
  deck: string;
  leader_id: string;
  rules_version: string;
  rounds_completed: number;
  rounds: string;
  status: "active" | "finished" | "submitted" | "rejected" | "abandoned";
  created_at: number;
}

export async function handleCurrent(env: Env, player: Player): Promise<Response> {
  const w = await ensureCurrentWeek(env);
  const lineup = JSON.parse(w.champion_lineup) as Lineup;
  const [challengers, defeated, used, active, best] = await Promise.all([
    env.DB.prepare("SELECT COUNT(DISTINCT player_id) AS n FROM attempts WHERE week_id = ?").bind(w.id).first<{ n: number }>(),
    env.DB.prepare(
      "SELECT COUNT(*) AS n FROM entries e JOIN players p ON p.id = e.player_id WHERE e.week_id = ? AND e.status = 'ok' AND p.banned = 0",
    ).bind(w.id).first<{ n: number }>(),
    env.DB.prepare("SELECT COUNT(*) AS n FROM attempts WHERE week_id = ? AND player_id = ?").bind(w.id, player.id).first<{ n: number }>(),
    env.DB.prepare("SELECT id FROM attempts WHERE week_id = ? AND player_id = ? AND status = 'active' LIMIT 1").bind(w.id, player.id).first<{ id: string }>(),
    env.DB.prepare("SELECT id FROM entries WHERE week_id = ? AND player_id = ?").bind(w.id, player.id).first<{ id: string }>(),
  ]);
  const perWeek = num(env.ATTEMPTS_PER_WEEK, 5);
  const attemptsUsed = used?.n ?? 0;
  return json({
    weekId: w.id,
    startsAt: w.starts_at,
    endsAt: w.ends_at,
    rulesVersion: rulesVersion(env),
    champion: {
      name: w.champion_name,
      leaderId: lineup.leaderId,
      deck: lineup.deck,
      challengers: challengers?.n ?? 0,
      defeatedBy: defeated?.n ?? 0,
      isMe: w.champion_player_id === player.id,
    },
    me: {
      attemptsUsed,
      attemptsLeft: Math.max(0, perWeek - attemptsUsed),
      activeAttemptId: active?.id ?? null,
      bestEntryId: best?.id ?? null,
    },
  });
}

function championRound(w: WeekRow, round: number) {
  const lineup = JSON.parse(w.champion_lineup) as Lineup;
  return lineup.rounds[round - 1] ?? [];
}

export async function handleStart(req: Request, env: Env, player: Player): Promise<Response> {
  const body = await readJson(req, startSchema);
  const rv = rulesVersion(env);
  if (body.rulesVersion !== rv) throw new ApiError("RULES_MISMATCH", { server: rv });
  const fail = checkDeck(body.leaderId, body.deck);
  if (fail) throw new ApiError("VALIDATION_FAILED", { ...fail });
  const w = await ensureCurrentWeek(env);

  const active = await env.DB.prepare("SELECT * FROM attempts WHERE week_id = ? AND player_id = ? AND status = 'active' LIMIT 1")
    .bind(w.id, player.id)
    .first<AttemptRow>();
  if (active) {
    const round = active.rounds_completed + 1;
    return json({ attemptId: active.id, matchSeed: active.seed, round, championPlacements: championRound(w, round) }, 200);
  }
  const used = await env.DB.prepare("SELECT COUNT(*) AS n FROM attempts WHERE week_id = ? AND player_id = ?").bind(w.id, player.id).first<{ n: number }>();
  if ((used?.n ?? 0) >= num(env.ATTEMPTS_PER_WEEK, 5)) throw new ApiError("NO_ATTEMPTS_LEFT");

  const id = newId("a");
  const seed = randomU32();
  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO attempts (id, player_id, week_id, seed, deck, leader_id, rules_version, rounds_completed, rounds, status, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, 0, '[]', 'active', ?, ?)`,
  )
    .bind(id, player.id, w.id, seed, JSON.stringify(body.deck), body.leaderId, rv, now, now)
    .run();
  return json({ attemptId: id, matchSeed: seed, round: 1, championPlacements: championRound(w, 1) }, 201);
}

export async function loadAttempt(env: Env, player: Player, attemptId: string): Promise<AttemptRow> {
  const a = await env.DB.prepare("SELECT * FROM attempts WHERE id = ?").bind(attemptId).first<AttemptRow>();
  if (!a || a.player_id !== player.id) throw new ApiError("NOT_FOUND");
  return a;
}

export async function loadOpenWeek(env: Env, weekId: string, now = Date.now()): Promise<WeekRow> {
  const w = await env.DB.prepare("SELECT * FROM weeks WHERE id = ?").bind(weekId).first<WeekRow>();
  if (!w || w.status !== "open" || now >= w.ends_at) throw new ApiError("WEEK_CLOSED");
  return w;
}

async function reject(env: Env, a: AttemptRow, fail: CheckFailure): Promise<never> {
  const now = Date.now();
  await env.DB.batch([
    env.DB.prepare("UPDATE attempts SET status = 'rejected', updated_at = ? WHERE id = ?").bind(now, a.id),
    env.DB.prepare("INSERT INTO rejections (attempt_id, player_id, check_id, detail, created_at) VALUES (?, ?, ?, ?, ?)")
      .bind(a.id, a.player_id, fail.check, JSON.stringify(fail), now),
  ]);
  throw new ApiError("VALIDATION_FAILED", { ...fail });
}

export async function handleComplete(req: Request, env: Env, player: Player, attemptId: string, n: number): Promise<Response> {
  const body = await readJson(req, completeSchema);
  const a = await loadAttempt(env, player, attemptId);
  if (a.status === "submitted" || a.status === "rejected") throw new ApiError("ALREADY_SUBMITTED");
  if (a.status !== "active") throw new ApiError("ROUND_OUT_OF_ORDER", { expected: a.rounds_completed + 1 });
  const w = await loadOpenWeek(env, a.week_id);
  if (n !== a.rounds_completed + 1) throw new ApiError("ROUND_OUT_OF_ORDER", { expected: a.rounds_completed + 1 });

  const deck = JSON.parse(a.deck) as string[];
  const champion = JSON.parse(w.champion_lineup) as Lineup;
  const fail = checkPlacements(deck, n, body.placements) ?? checkResult(body.result, a.leader_id, champion.leaderId, n);
  if (fail) await reject(env, a, fail);

  const rounds = JSON.parse(a.rounds) as StoredRound[];
  rounds.push({ index: n, placementsA: body.placements, placementsB: championRound(w, n), result: body.result });
  const finished = n === 5;
  await env.DB.prepare("UPDATE attempts SET rounds = ?, rounds_completed = ?, status = ?, updated_at = ? WHERE id = ? AND rounds_completed = ?")
    .bind(JSON.stringify(rounds), n, finished ? "finished" : "active", Date.now(), a.id, n - 1)
    .run();
  if (!finished) return json({ round: n + 1, championPlacements: championRound(w, n + 1) });
  const t = tally(rounds);
  return json({ finished: true, challengeWon: t.wins > t.losses });
}
