// SERVER_SPEC §4.6：勝利の確定 → 記録作成・ランキング更新
import type { Env } from "./env";
import { ApiError, json } from "./errors";
import { readJson } from "./http";
import type { Player } from "./auth";
import { loadAttempt, loadOpenWeek } from "./attempts";
import { submitSchema } from "./validate/schema";
import { checkSummary, tally, type StoredRound } from "./validate/checks";
import { rulesVersion, type Lineup } from "./validate/rules";
import { better, rankOf, type EntryRow } from "./ranking";
import { newId } from "./util";

export async function handleSubmit(req: Request, env: Env, player: Player, attemptId: string): Promise<Response> {
  const body = await readJson(req, submitSchema);
  if (body.attemptId !== attemptId) {
    throw new ApiError("VALIDATION_FAILED", { check: "C1_META", reason: "attemptId does not match path" });
  }
  const a = await loadAttempt(env, player, attemptId);
  if (a.status === "submitted" || a.status === "rejected") throw new ApiError("ALREADY_SUBMITTED");
  if (a.status !== "finished" || a.rounds_completed < 5) throw new ApiError("ROUND_OUT_OF_ORDER", { expected: a.rounds_completed + 1 });
  const rv = rulesVersion(env);
  if (body.rulesVersion !== rv || a.rules_version !== rv) throw new ApiError("RULES_MISMATCH", { server: rv });
  if (body.weekId !== a.week_id) throw new ApiError("VALIDATION_FAILED", { check: "C1_META", reason: "weekId does not match attempt" });
  const w = await loadOpenWeek(env, a.week_id);

  const rounds = JSON.parse(a.rounds) as StoredRound[];
  const fail = checkSummary(rounds);
  if (fail) {
    if (fail.reason === "not a win") throw new ApiError("NOT_A_WIN");
    throw new ApiError("VALIDATION_FAILED", { ...fail });
  }
  const t = tally(rounds);
  const champion = JSON.parse(w.champion_lineup) as Lineup;
  const now = Date.now();
  const candidate = {
    round_wins: t.wins,
    towers_destroyed: t.towersDestroyed,
    own_tower_hp: t.ownTowerHp,
    submitted_at: now,
  };
  const existing = await env.DB.prepare("SELECT * FROM entries WHERE week_id = ? AND player_id = ?").bind(a.week_id, player.id).first<EntryRow>();
  const markSubmitted = env.DB.prepare("UPDATE attempts SET status = 'submitted', updated_at = ? WHERE id = ?").bind(now, a.id);

  if (existing && !better(candidate, existing)) {
    await markSubmitted.run();
    return json({ entryId: existing.id, rank: await rankOf(env, existing), isBest: false }, 201);
  }

  const entryId = newId("e");
  const replay = {
    entryId,
    weekId: a.week_id,
    rulesVersion: a.rules_version,
    matchSeed: a.seed,
    leaderId: a.leader_id,
    deck: JSON.parse(a.deck) as string[],
    championLeaderId: champion.leaderId,
    championDeck: champion.deck,
    rounds: rounds.map((r) => ({ index: r.index, placementsA: r.placementsA, placementsB: r.placementsB, result: r.result })),
  };
  const stmts = [markSubmitted];
  if (existing) {
    stmts.push(env.DB.prepare("DELETE FROM verifications WHERE entry_id = ?").bind(existing.id));
    stmts.push(env.DB.prepare("DELETE FROM entries WHERE id = ?").bind(existing.id));
  }
  stmts.push(
    env.DB.prepare(
      `INSERT INTO entries (id, week_id, player_id, attempt_id, round_wins, round_losses, towers_destroyed, own_tower_hp, replay, rules_version, status, submitted_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'ok', ?)`,
    ).bind(entryId, a.week_id, player.id, a.id, t.wins, t.losses, t.towersDestroyed, t.ownTowerHp, JSON.stringify(replay), a.rules_version, now),
  );
  await env.DB.batch(stmts);
  const row = (await env.DB.prepare("SELECT * FROM entries WHERE id = ?").bind(entryId).first<EntryRow>())!;
  return json({ entryId, rank: await rankOf(env, row), isBest: true }, 201);
}
