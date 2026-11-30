// SERVER_SPEC §6.2 の軽量チェック C1〜C4（C0 はスキーマ）。失敗理由の文字列を返し、問題なければ null。
import { LEADERS, ROUND_COSTS, UNITS, towerMaxHp, type Placement } from "./rules";
import type { RoundResult } from "./schema";

export type CheckId = "C0_FORMAT" | "C1_META" | "C2_PLACEMENT" | "C3_RESULT" | "C4_SUMMARY";
export interface CheckFailure { check: CheckId; reason: string; round?: number }

/** C1：リーダーとデッキ */
export function checkDeck(leaderId: string, deck: string[]): CheckFailure | null {
  const l = LEADERS.get(leaderId);
  if (!l || !l.enabled) return { check: "C1_META", reason: `unknown leader: ${leaderId}` };
  if (deck.length !== 5) return { check: "C1_META", reason: "deck must have 5 units" };
  if (new Set(deck).size !== 5) return { check: "C1_META", reason: "deck has duplicates" };
  for (const u of deck) if (!l.allowedUnitIds.includes(u)) return { check: "C1_META", reason: `unit not allowed: ${u}` };
  return null;
}

/** C2：配置（round は 1 始まり） */
export function checkPlacements(deck: string[], round: number, placements: Placement[]): CheckFailure | null {
  const fail = (reason: string): CheckFailure => ({ check: "C2_PLACEMENT", reason, round });
  if (placements.length > 40) return fail("too many placements");
  let cost = 0;
  const used = new Set<number>();
  for (const p of placements) {
    if (!deck.includes(p.unit)) return fail(`unit not in deck: ${p.unit}`);
    // 占有マス（DESIGN §3.2）：(x,y) は左下の角。全マスが置けて、ほかの配置と重ならないこと
    const u = UNITS.get(p.unit);
    const w = u?.footprintW ?? 1;
    const h = u?.footprintH ?? 1;
    for (let dy = 0; dy < h; dy++) {
      for (let dx = 0; dx < w; dx++) {
        const cx = p.x + dx;
        const cy = p.y + dy;
        if (!cellOk(cx, cy)) return fail(`cell not placeable: ${cx},${cy}`);
        const key = cy * 100 + cx;
        if (used.has(key)) return fail(`two placements in one cell: ${cx},${cy}`);
        used.add(key);
      }
    }
    cost += u?.cost ?? 999;
  }
  const budget = ROUND_COSTS[round - 1];
  if (budget == null) return fail("round out of range");
  if (cost > budget) return fail(`cost ${cost} > ${budget}`);
  return null;
}

/** 配置できるマスか（core/battle/geometry.gd の cell_ok と同じ。DESIGN §3.2） */
const TOWER_FOOT: [number, number, number][] = [[-6000, 5000, 1500], [0, 5000, 1500], [6000, 5000, 1500], [0, 0, 2000]];
export function cellOk(cx: number, cy: number): boolean {
  if (!Number.isInteger(cx) || !Number.isInteger(cy) || cx < 0 || cx >= 18 || cy < 0 || cy >= 13) return false;
  const x = -8500 + cx * 1000;
  const y = 1500 + cy * 1000;
  for (const [tx, ty, r] of TOWER_FOOT) {
    const lim = r + 500;
    if (Math.abs(x - tx) < lim && Math.abs(y - ty) < lim) return false;
  }
  return true;
}

const SIDE = { A: 0, B: 1 } as const;
const MAX_TICKS = 2800;
const NORMAL_TICKS = 1800;

/** C3：結果要約の妥当性。leaderA = 挑戦者、leaderB = チャンピオン */
export function checkResult(r: RoundResult, leaderA: string, leaderB: string, round: number): CheckFailure | null {
  const fail = (reason: string): CheckFailure => ({ check: "C3_RESULT", reason, round });
  const maxA = towerMaxHp(leaderA);
  const maxB = towerMaxHp(leaderB);
  if (!maxA || !maxB) return fail("unknown leader towers");
  const maxes = [maxA, maxB];
  for (let s = 0; s < 2; s++) {
    for (let i = 0; i < 4; i++) {
      const hp = r.towerHp[s][i];
      if (hp < 0 || hp > maxes[s][i]) return fail(`towerHp[${s}][${i}] out of range: ${hp}`);
    }
  }
  const zeros = (s: number) => r.towerHp[s].filter((h) => h === 0).length;
  if (r.destroyed[0] !== zeros(1)) return fail("destroyed[A] does not match B tower HP");
  if (r.destroyed[1] !== zeros(0)) return fail("destroyed[B] does not match A tower HP");
  if (r.ticks < 1 || r.ticks > MAX_TICKS) return fail(`ticks out of range: ${r.ticks}`);
  if (!/^[0-9a-f]{64}$/.test(r.eventsHash)) return fail("eventsHash must be 64 hex chars");

  if (r.reason === "draw" || r.winner === "draw") {
    if (r.reason !== "draw" || r.winner !== "draw") return fail("draw must have winner=draw and reason=draw");
    const bothMains = r.towerHp[0][3] === 0 && r.towerHp[1][3] === 0;
    if (r.destroyed[0] !== r.destroyed[1] && !bothMains) return fail("draw requires equal destroyed or both mains down");
    return null;
  }
  const w = SIDE[r.winner];
  const l = 1 - w;
  switch (r.reason) {
    case "main":
      if (r.towerHp[l][3] !== 0 || r.towerHp[w][3] <= 0) return fail("main: loser main must be 0 and winner main > 0");
      break;
    case "towers":
      if (r.ticks > NORMAL_TICKS) return fail("towers: ticks must be <= 1800");
      if (r.destroyed[w] <= r.destroyed[l]) return fail("towers: winner must have destroyed more");
      break;
    case "sudden":
      // サドンデスでは同じ Tick に同じ陣営のタワーが複数壊れることがある（同じ HP の塔が同時に倒れる）
      if (r.destroyed[w] <= r.destroyed[l]) return fail("sudden: winner must have destroyed more");
      break;
  }
  return null;
}

export interface StoredRound {
  index: number;
  placementsA: Placement[];
  placementsB: Placement[];
  result: RoundResult;
}

export function tally(rounds: StoredRound[]): { wins: number; losses: number; towersDestroyed: number; ownTowerHp: number } {
  let wins = 0, losses = 0, towersDestroyed = 0, ownTowerHp = 0;
  for (const r of rounds) {
    if (r.result.winner === "A") wins++;
    else if (r.result.winner === "B") losses++;
    towersDestroyed += r.result.destroyed[0];
    ownTowerHp += r.result.towerHp[0].reduce((a, b) => a + b, 0);
  }
  return { wins, losses, towersDestroyed, ownTowerHp };
}

/** C4：5 ラウンド報告済みで勝ち越し */
export function checkSummary(rounds: StoredRound[]): CheckFailure | null {
  if (rounds.length !== 5) return { check: "C4_SUMMARY", reason: "5 rounds required" };
  const t = tally(rounds);
  if (t.wins <= t.losses) return { check: "C4_SUMMARY", reason: "not a win" };
  return null;
}

/** 検証報告の比較（§4.9）：winner, reason, destroyed, towerHp, ticks, eventsHash が全一致 */
export function sameResult(a: RoundResult, b: RoundResult): boolean {
  return (
    a.winner === b.winner &&
    a.reason === b.reason &&
    a.ticks === b.ticks &&
    a.eventsHash === b.eventsHash &&
    a.destroyed[0] === b.destroyed[0] &&
    a.destroyed[1] === b.destroyed[1] &&
    a.towerHp.every((row, s) => row.every((v, i) => v === b.towerHp[s][i]))
  );
}
