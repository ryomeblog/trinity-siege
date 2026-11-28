import { beforeEach, describe, expect, it } from "vitest";
import { env } from "cloudflare:test";
import { api, clearDb, clone, FIXTURE, playAndSubmit, register, rulesVersion, start, uuid } from "./helpers";

beforeEach(clearDb);

describe("players (§4.1, §4.2, §8)", () => {
  it("registers, re-registers with a new token, and invalidates the old token", async () => {
    const saveId = uuid();
    const r1 = await api("/v1/players", { body: { saveId, displayName: " ルミア  推し " }, headers: { "cf-connecting-ip": "1.1.1.1" } });
    expect(r1.status).toBe(201);
    expect(r1.json.displayName).toBe("ルミア 推し");
    expect(r1.json.token).toMatch(/^[A-Za-z0-9_-]{43}$/);
    const r2 = await api("/v1/players", { body: { saveId, displayName: "別名" }, headers: { "cf-connecting-ip": "1.1.1.1" } });
    expect(r2.status).toBe(200);
    expect(r2.json.playerId).toBe(r1.json.playerId);
    expect(r2.json.displayName).toBe("ルミア 推し");
    expect((await api("/v1/challenge/current", { token: r1.json.token })).status).toBe(401);
    expect((await api("/v1/challenge/current", { token: r2.json.token })).status).toBe(200);
    const n = await env.DB.prepare("SELECT COUNT(*) AS n FROM players").first<{ n: number }>();
    expect(n?.n).toBe(1);
  });

  it("enforces display name rules and NG words", async () => {
    const bad = async (displayName: string) =>
      (await api("/v1/players", { body: { saveId: uuid(), displayName }, headers: { "cf-connecting-ip": "2.2.2.2" } })).json.error.details.reason;
    expect(await bad("")).toBe("length");
    expect(await bad("あいうえおかきくけこさしす")).toBe("length");
    expect(await bad("名前😀")).toBe("chars");
    expect(await bad("hello<>")).toBe("chars");
    expect(await bad("バカ太郎")).toBe("ng");
    expect(await bad("F U C K")).toBe("ng");
    const ok = await api("/v1/players", { body: { saveId: uuid(), displayName: "あいうえおかきくけこさし" }, headers: { "cf-connecting-ip": "2.2.2.3" } });
    expect(ok.status).toBe(201);
  });

  it("renames via PATCH /v1/players/me", async () => {
    const p = await register();
    const r = await api("/v1/players/me", { method: "PATCH", token: p.token, body: { displayName: "新しい名前" } });
    expect(r.status).toBe(200);
    expect(r.json.displayName).toBe("新しい名前");
    expect((await api("/v1/players/me", { method: "PATCH", token: p.token, body: { displayName: "しね" } })).status).toBe(400);
  });

  it("rate-limits registration per IP (10 per hour)", async () => {
    for (let i = 0; i < 10; i++) {
      const r = await api("/v1/players", { body: { saveId: uuid(), displayName: `p${i}` }, headers: { "cf-connecting-ip": "9.9.9.9" } });
      expect(r.status).toBe(201);
    }
    const r = await api("/v1/players", { body: { saveId: uuid(), displayName: "over" }, headers: { "cf-connecting-ip": "9.9.9.9" } });
    expect(r.status).toBe(429);
    expect(r.json.error.code).toBe("RATE_LIMITED");
  });

  it("rejects old clients and missing auth", async () => {
    const p = await register();
    expect((await api("/v1/challenge/current", { token: p.token, headers: { "x-ts-client": "0.9.0" } })).status).toBe(426);
    expect((await api("/v1/challenge/current")).status).toBe(401);
  });
});

describe("attempts (§4.3–§4.5)", () => {
  it("returns current week with the initial champion (master_01)", async () => {
    const p = await register();
    const c = await api("/v1/challenge/current", { token: p.token });
    expect(c.status).toBe(200);
    expect(c.json.weekId).toMatch(/^\d{4}-\d{2}-\d{2}$/);
    expect(c.json.rulesVersion).toMatch(/^1-[0-9a-f]{16}$/);
    expect(c.json.champion.name).toBe("Trinity Siege");
    expect(c.json.champion.deck).toEqual(["guardian", "healer", "wizard", "assassin", "slime"]);
    expect(c.json.champion.isMe).toBe(false);
    expect(c.json.me.attemptsLeft).toBe(5);
  });

  it("re-fetching an active attempt does not consume another attempt", async () => {
    const p = await register();
    const a = await start(p.token);
    expect(a.status).toBe(201);
    const b = await start(p.token);
    expect(b.status).toBe(200);
    expect(b.json.attemptId).toBe(a.json.attemptId);
    expect(b.json.matchSeed).toBe(a.json.matchSeed);
    const c = await api("/v1/challenge/current", { token: p.token });
    expect(c.json.me.attemptsUsed).toBe(1);
    expect(c.json.me.activeAttemptId).toBe(a.json.attemptId);
  });

  it("allows 5 attempts per week then NO_ATTEMPTS_LEFT", async () => {
    const p = await register();
    for (let i = 0; i < 5; i++) {
      const a = await start(p.token);
      expect(a.status).toBe(201);
      // 配置違反で却下させ、次の挑戦を可能にする
      const bad = clone(FIXTURE.rounds[0]);
      bad.placements = [{ unit: "slime", lane: 0, row: 0 }];
      const r = await api(`/v1/challenge/attempts/${a.json.attemptId}/rounds/1/complete`, { token: p.token, body: bad });
      expect(r.status).toBe(422);
    }
    const last = await start(p.token);
    expect(last.status).toBe(403);
    expect(last.json.error.code).toBe("NO_ATTEMPTS_LEFT");
  });

  it("reveals champion placements round by round and enforces order", async () => {
    const p = await register();
    const a = await start(p.token);
    expect(a.json.round).toBe(1);
    expect(a.json.championPlacements).toEqual([
      { unit: "slime", lane: 0, row: 0 },
      { unit: "assassin", lane: 1, row: 1 },
      { unit: "slime", lane: 2, row: 0 },
    ]);
    const id = a.json.attemptId;
    const skip = await api(`/v1/challenge/attempts/${id}/rounds/2/complete`, { token: p.token, body: FIXTURE.rounds[1] });
    expect(skip.status).toBe(409);
    expect(skip.json.error.code).toBe("ROUND_OUT_OF_ORDER");
    const r1 = await api(`/v1/challenge/attempts/${id}/rounds/1/complete`, { token: p.token, body: FIXTURE.rounds[0] });
    expect(r1.status).toBe(200);
    expect(r1.json.round).toBe(2);
    expect(r1.json.championPlacements.length).toBe(4);
    const again = await api(`/v1/challenge/attempts/${id}/rounds/1/complete`, { token: p.token, body: FIXTURE.rounds[0] });
    expect(again.status).toBe(409);
    const resume = await start(p.token);
    expect(resume.status).toBe(200);
    expect(resume.json.round).toBe(2);
  });

  it("rejects wrong rulesVersion and invalid decks", async () => {
    const p = await register();
    const rv = await rulesVersion(p.token);
    const r1 = await api("/v1/challenge/attempts", { token: p.token, body: { rulesVersion: "1-0000000000000000", leaderId: "lumia", deck: FIXTURE.deck } });
    expect(r1.status).toBe(409);
    expect(r1.json.error.code).toBe("RULES_MISMATCH");
    const r2 = await api("/v1/challenge/attempts", { token: p.token, body: { rulesVersion: rv, leaderId: "lumia", deck: ["guardian", "guardian", "wizard", "assassin", "archer"] } });
    expect(r2.status).toBe(422);
    expect(r2.json.error.details.check).toBe("C1_META");
    const r3 = await api("/v1/challenge/attempts", { token: p.token, body: { rulesVersion: rv, leaderId: "shadow_lord", deck: FIXTURE.deck } });
    expect(r3.status).toBe(422);
  });
});

describe("submit and ranking (§4.6, §4.7)", () => {
  it("accepts a valid win and lists it in the ranking", async () => {
    const p = await register("勝者");
    const res = await playAndSubmit(p.token);
    expect(res.last.json).toEqual({ finished: true, challengeWon: true });
    expect(res.submit!.status).toBe(201);
    expect(res.submit!.json.isBest).toBe(true);
    expect(res.submit!.json.rank).toBe(1);
    const again = await api(`/v1/challenge/attempts/${res.attemptId}/submit`, {
      token: p.token,
      body: { attemptId: res.attemptId, weekId: (await api("/v1/challenge/current", { token: p.token })).json.weekId, rulesVersion: await rulesVersion(p.token) },
    });
    expect(again.status).toBe(409);
    expect(again.json.error.code).toBe("ALREADY_SUBMITTED");
    const rk = await api("/v1/challenge/ranking", { token: p.token });
    expect(rk.json.entries.length).toBe(1);
    expect(rk.json.entries[0]).toMatchObject({ rank: 1, displayName: "勝者", roundWins: 3, roundLosses: 1, towersDestroyed: 6, verified: 0, status: "ok" });
    expect(rk.json.me.rank).toBe(1);
  });

  it("orders by wins, towers destroyed, own tower HP, then submission time", async () => {
    const a = await register("A");
    const b = await register("B");
    const c = await register("C");
    // B：同じ勝ち数で破壊数が 1 少ない（R1 の破壊を 0→ 引分には変えず、R5 を towers 勝ちで 1 破壊）
    const fb = clone(FIXTURE);
    fb.rounds[4].result = { winner: "A", reason: "towers", destroyed: [1, 0], towerHp: [[3052, 3052, 3052, 4824], [0, 3052, 3052, 4824]], ticks: 1800, eventsHash: "6".repeat(64) };
    await playAndSubmit(a.token);
    await playAndSubmit(b.token, fb);
    await playAndSubmit(c.token);
    const rk = await api("/v1/challenge/ranking", { token: a.token });
    expect(rk.json.entries.map((e: any) => e.displayName)).toEqual(["A", "C", "B"]);
  });

  it("keeps only the best record per player", async () => {
    const p = await register();
    const worse = clone(FIXTURE);
    worse.rounds[4].result = { winner: "A", reason: "towers", destroyed: [1, 0], towerHp: [[3052, 3052, 3052, 4824], [0, 3052, 3052, 4824]], ticks: 1800, eventsHash: "6".repeat(64) };
    const first = await playAndSubmit(p.token, worse);
    expect(first.submit!.json.isBest).toBe(true);
    const second = await playAndSubmit(p.token);
    expect(second.submit!.json.isBest).toBe(true);
    const third = await playAndSubmit(p.token, worse);
    expect(third.submit!.json.isBest).toBe(false);
    expect(third.submit!.json.entryId).toBe(second.submit!.json.entryId);
    const n = await env.DB.prepare("SELECT COUNT(*) AS n FROM entries").first<{ n: number }>();
    expect(n?.n).toBe(1);
  });

  it("refuses to submit a loss", async () => {
    const p = await register();
    const lose = clone(FIXTURE);
    for (const i of [0, 2, 4]) {
      lose.rounds[i].result = { winner: "B", reason: "towers", destroyed: [0, 1], towerHp: [[0, 3052, 3052, 4824], [3052, 3052, 3052, 4824]], ticks: 1800, eventsHash: "7".repeat(64) };
    }
    const r = await playAndSubmit(p.token, lose);
    expect(r.last.json.challengeWon).toBe(false);
    expect(r.submit!.status).toBe(409);
    expect(r.submit!.json.error.code).toBe("NOT_A_WIN");
  });

  it("serves the replay input for ranked entries", async () => {
    const owner = await register("記録者");
    const viewer = await register("閲覧者");
    const res = await playAndSubmit(owner.token);
    const rp = await api(`/v1/challenge/entries/${res.submit!.json.entryId}/replay`, { token: viewer.token });
    expect(rp.status).toBe(200);
    expect(rp.json.rounds.length).toBe(5);
    expect(rp.json.rounds[0].placementsA).toEqual(FIXTURE.rounds[0].placements);
    expect(rp.json.rounds[0].placementsB.length).toBe(3);
    expect(typeof rp.json.matchSeed).toBe("number");
    expect(rp.json.championDeck).toEqual(["guardian", "healer", "wizard", "assassin", "slime"]);
    expect((await api(`/v1/challenge/entries/e_nope/replay`, { token: viewer.token })).status).toBe(404);
  });
});

describe("limits (§7)", () => {
  it("returns 413 for bodies over 64KB", async () => {
    const p = await register();
    const big = JSON.stringify({ displayName: "x".repeat(70 * 1024) });
    const r = await api("/v1/players/me", { method: "PATCH", token: p.token, raw: big });
    expect(r.status).toBe(413);
  });

  it("rejects unknown keys (C0_FORMAT)", async () => {
    const p = await register();
    const r = await api("/v1/players/me", { method: "PATCH", token: p.token, body: { displayName: "ok", extra: 1 } });
    expect(r.status).toBe(400);
    expect(r.json.error.details.check).toBe("C0_FORMAT");
  });
});
