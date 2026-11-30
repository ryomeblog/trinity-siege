import { beforeEach, describe, expect, it } from "vitest";
import { checkDeck, checkPlacements, checkResult, checkSummary, sameResult } from "../src/validate/checks";
import { api, clearDb, clone, FIXTURE, register, start } from "./helpers";

type R = Parameters<typeof checkResult>[0];
const res = (i: number): R => clone(FIXTURE.rounds[i].result) as R;

describe("C1–C4 unit checks", () => {
  it("accepts every round of the handmade fixture", () => {
    expect(checkDeck(FIXTURE.leaderId, FIXTURE.deck)).toBeNull();
    FIXTURE.rounds.forEach((r, i) => {
      expect(checkPlacements(FIXTURE.deck, i + 1, r.placements)).toBeNull();
      expect(checkResult(r.result as R, "lumia", "lumia", i + 1)).toBeNull();
    });
  });

  it("C2: cost over budget, unit not in deck, cell out of grid / on a tower / duplicated", () => {
    expect(checkPlacements(FIXTURE.deck, 1, [{ unit: "guardian", x: 0, y: 0 }, { unit: "guardian", x: 1, y: 0 }, { unit: "healer", x: 2, y: 0 }])?.check).toBe("C2_PLACEMENT");
    expect(checkPlacements(FIXTURE.deck, 1, [{ unit: "slime", x: 2, y: 10 }])?.reason).toContain("not in deck");
    expect(checkPlacements(FIXTURE.deck, 1, [{ unit: "archer", x: 18, y: 0 }])?.reason).toContain("cell");
    expect(checkPlacements(FIXTURE.deck, 1, [{ unit: "archer", x: 9, y: 0 }])?.reason).toContain("cell");
    expect(checkPlacements(FIXTURE.deck, 1, [{ unit: "archer", x: 5, y: 7 }, { unit: "healer", x: 5, y: 7 }])?.reason).toContain("one cell");
    expect(checkPlacements(FIXTURE.deck, 1, [])).toBeNull();
  });

  it("C3: impossible HP, destroyed/HP mismatch, rewritten winner, bad ticks/hash", () => {
    const hp = res(0); hp.towerHp[0][3] = 9999;
    expect(checkResult(hp, "lumia", "lumia", 1)?.check).toBe("C3_RESULT");
    const mismatch = res(0); mismatch.destroyed = [2, 0];
    expect(checkResult(mismatch, "lumia", "lumia", 1)?.reason).toContain("destroyed[A]");
    const flipped = res(1); flipped.winner = "A";
    expect(checkResult(flipped, "lumia", "lumia", 2)?.reason).toContain("towers");
    const mainLie = res(2); mainLie.towerHp[1][3] = 100; mainLie.destroyed = [1, 0];
    expect(checkResult(mainLie, "lumia", "lumia", 3)?.reason).toContain("main");
    const longTowers = res(0); longTowers.ticks = 1900;
    expect(checkResult(longTowers, "lumia", "lumia", 1)?.reason).toContain("1800");
    const tooLong = res(4); tooLong.ticks = 2801;
    expect(checkResult(tooLong, "lumia", "lumia", 5)?.reason).toContain("ticks");
    const sudden = res(4); sudden.destroyed = [2, 1]; sudden.towerHp[1] = [0, 0, 0, 4200]; sudden.destroyed[0] = 3;
    // 同じ Tick に 2 本以上壊れることがあるので、勝者の破壊数が多ければ有効（差は 1 に限らない）
    expect(checkResult(sudden, "lumia", "lumia", 5)).toBeNull();
    const suddenBad = res(4); suddenBad.destroyed = [1, 1]; suddenBad.towerHp[0] = [0, 2600, 2600, 4200]; suddenBad.towerHp[1] = [0, 2600, 2600, 4200];
    expect(checkResult(suddenBad, "lumia", "lumia", 5)?.reason).toContain("sudden");
    const hash = res(0); hash.eventsHash = "xyz";
    expect(checkResult(hash, "lumia", "lumia", 1)?.reason).toContain("eventsHash");
    const draw = res(3); draw.winner = "A";
    expect(checkResult(draw, "lumia", "lumia", 4)?.check).toBe("C3_RESULT");
  });

  it("C4: needs 5 rounds and more wins than losses", () => {
    const rounds = FIXTURE.rounds.map((r, i) => ({ index: i + 1, placementsA: r.placements, placementsB: [], result: r.result as R }));
    expect(checkSummary(rounds)).toBeNull();
    expect(checkSummary(rounds.slice(0, 4))?.check).toBe("C4_SUMMARY");
    const lost = clone(rounds); lost[0].result.winner = "B"; lost[2].result.winner = "B";
    expect(checkSummary(lost)?.reason).toBe("not a win");
  });

  it("sameResult compares every field", () => {
    const a = res(0);
    expect(sameResult(a, clone(a))).toBe(true);
    const b = clone(a); b.towerHp[1][2] -= 1;
    expect(sameResult(a, b)).toBe(false);
    const c = clone(a); c.eventsHash = "f".repeat(64);
    expect(sameResult(a, c)).toBe(false);
  });
});

describe("C2/C3 through the API reject the attempt", () => {
  beforeEach(clearDb);

  it("tampered round report → 422 and the attempt becomes rejected", async () => {
    const p = await register();
    const a = await start(p.token);
    const bad = clone(FIXTURE.rounds[0]);
    bad.result.towerHp[1][1] = 50; // B 中央が残っているのに destroyed[A]=1 のまま
    const r = await api(`/v1/challenge/attempts/${a.json.attemptId}/rounds/1/complete`, { token: p.token, body: bad });
    expect(r.status).toBe(422);
    expect(r.json.error.details.check).toBe("C3_RESULT");
    const next = await api(`/v1/challenge/attempts/${a.json.attemptId}/rounds/1/complete`, { token: p.token, body: FIXTURE.rounds[0] });
    expect(next.status).toBe(409);
    expect(next.json.error.code).toBe("ALREADY_SUBMITTED");
  });
});
