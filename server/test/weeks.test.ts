import { beforeEach, describe, expect, it } from "vitest";
import { env } from "cloudflare:test";
import { ensureCurrentWeek, rollover, weekIdOf, weekStart } from "../src/weeks";
import { api, clearDb, playAndSubmit, register } from "./helpers";

beforeEach(clearDb);

const jst = (s: string) => Date.parse(s + "+09:00");

describe("week ids in JST (§2)", () => {
  it("starts on Monday 0:00 JST", () => {
    expect(weekIdOf(jst("2026-11-30T00:00:00"))).toBe("2026-11-30");
    expect(weekIdOf(jst("2026-11-29T23:59:59"))).toBe("2026-11-23");
    expect(weekIdOf(jst("2026-12-06T23:59:59"))).toBe("2026-11-30");
    expect(weekStart(jst("2026-12-02T12:00:00"))).toBe(jst("2026-11-30T00:00:00"));
    // Cron "0 15 * * SUN" = 日曜 15:00 UTC = 月曜 0:00 JST
    expect(weekIdOf(Date.parse("2026-11-29T15:00:00Z"))).toBe("2026-11-30");
  });
});

describe("rollover (§10)", () => {
  it("creates the first week with master_01 and is idempotent", async () => {
    const t = jst("2026-12-01T10:00:00");
    const w = await ensureCurrentWeek(env, t);
    expect(w.id).toBe("2026-11-30");
    expect(w.champion_name).toBe("Trinity Siege");
    await ensureCurrentWeek(env, t);
    const n = await env.DB.prepare("SELECT COUNT(*) AS n FROM weeks").first<{ n: number }>();
    expect(n?.n).toBe(1);
  });

  it("carries the champion over when nobody won", async () => {
    await ensureCurrentWeek(env, jst("2026-12-01T10:00:00"));
    const closed = await rollover(env, jst("2026-12-07T00:00:00"));
    expect(closed).toEqual(["2026-11-30"]);
    expect(await rollover(env, jst("2026-12-07T00:00:00"))).toEqual([]);
    const next = await env.DB.prepare("SELECT * FROM weeks WHERE id = '2026-12-07'").first<{ champion_name: string; status: string }>();
    expect(next).toMatchObject({ champion_name: "Trinity Siege", status: "open" });
  });

  it("promotes the top entry's 5-round A-side placements to next week's champion", async () => {
    const p = await register("覇者");
    await playAndSubmit(p.token); // 実時間の今週に記録
    const cur = await env.DB.prepare("SELECT * FROM weeks WHERE status = 'open'").first<{ id: string; ends_at: number }>();
    await rollover(env, cur!.ends_at);
    const next = await env.DB.prepare("SELECT * FROM weeks WHERE status = 'open'").first<{ champion_name: string; champion_lineup: string; champion_player_id: string }>();
    expect(next?.champion_name).toBe("覇者");
    expect(next?.champion_player_id).toBe(p.playerId);
    const lineup = JSON.parse(next!.champion_lineup);
    expect(lineup.deck).toEqual(["guardian", "healer", "wizard", "assassin", "archer"]);
    expect(lineup.rounds[0]).toEqual([{ unit: "guardian", lane: 1, row: 0 }, { unit: "wizard", lane: 1, row: 2 }]);
    // 2 回目は何もしない
    expect(await rollover(env, cur!.ends_at)).toEqual([]);
  });

  it("abandons unfinished attempts of the closed week and isMe reflects the champion", async () => {
    const p = await register("覇者");
    const other = await register("挑戦中");
    await playAndSubmit(p.token);
    const a = await api("/v1/challenge/attempts", { token: other.token, body: { rulesVersion: (await api("/v1/challenge/current", { token: other.token })).json.rulesVersion, leaderId: "lumia", deck: ["guardian", "healer", "wizard", "assassin", "archer"] } });
    const cur = await env.DB.prepare("SELECT * FROM weeks WHERE status = 'open'").first<{ ends_at: number }>();
    await rollover(env, cur!.ends_at);
    const st = await env.DB.prepare("SELECT status FROM attempts WHERE id = ?").bind(a.json.attemptId).first<{ status: string }>();
    expect(st?.status).toBe("abandoned");
    const champ = await env.DB.prepare("SELECT champion_player_id FROM weeks WHERE status = 'open'").first<{ champion_player_id: string }>();
    expect(champ?.champion_player_id).toBe(p.playerId);
  });
});
