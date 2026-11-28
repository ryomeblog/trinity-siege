import { beforeEach, describe, expect, it } from "vitest";
import { env } from "cloudflare:test";
import { api, clearDb, clone, FIXTURE, playAndSubmit, register, rulesVersion } from "./helpers";
import { rollover } from "../src/weeks";

beforeEach(clearDb);

const report = (rounds: { result: unknown }[]) => rounds.map((r, i) => ({ index: i + 1, result: clone(r.result) }));

async function setup() {
  const owner = await register("記録者");
  const res = await playAndSubmit(owner.token);
  return { owner, entryId: res.submit!.json.entryId as string };
}

describe("verification reports (§4.9, §6.3)", () => {
  it("counts matches as verified", async () => {
    const { entryId } = await setup();
    const v = await register("検証者");
    const r = await api(`/v1/challenge/entries/${entryId}/verify`, { token: v.token, body: { rulesVersion: await rulesVersion(v.token), rounds: report(FIXTURE.rounds) } });
    expect(r.status).toBe(200);
    expect(r.json).toEqual({ match: true, status: "ok", verified: 1 });
    const rk = await api("/v1/challenge/ranking", { token: v.token });
    expect(rk.json.entries[0].verified).toBe(1);
  });

  it("two different mismatch reporters make the entry suspect; one reporter twice does not", async () => {
    const { owner, entryId } = await setup();
    const wrong = report(FIXTURE.rounds);
    (wrong[0].result as any).ticks = 1799;
    const v1 = await register("検証1");
    const rv = await rulesVersion(v1.token);
    const a = await api(`/v1/challenge/entries/${entryId}/verify`, { token: v1.token, body: { rulesVersion: rv, rounds: wrong } });
    expect(a.json).toMatchObject({ match: false, status: "ok" });
    const again = await api(`/v1/challenge/entries/${entryId}/verify`, { token: v1.token, body: { rulesVersion: rv, rounds: wrong } });
    expect(again.json.status).toBe("ok");
    const v2 = await register("検証2");
    const b = await api(`/v1/challenge/entries/${entryId}/verify`, { token: v2.token, body: { rulesVersion: rv, rounds: wrong } });
    expect(b.json).toMatchObject({ match: false, status: "suspect" });

    const rk = await api("/v1/challenge/ranking", { token: owner.token });
    expect(rk.json.entries.length).toBe(0);
    expect(rk.json.me).toMatchObject({ entryId, status: "suspect", rank: null });
    const cur = await api("/v1/challenge/current", { token: owner.token });
    expect(cur.json.champion.defeatedBy).toBe(0);

    // 週替わりでチャンピオンにならない
    const week = await env.DB.prepare("SELECT ends_at FROM weeks LIMIT 1").first<{ ends_at: number }>();
    await rollover(env, week!.ends_at + 1000);
    const next = await env.DB.prepare("SELECT champion_name FROM weeks WHERE status = 'open'").first<{ champion_name: string }>();
    expect(next?.champion_name).toBe("Trinity Siege");
  });

  it("forbids reporting your own entry and wrong rules versions", async () => {
    const { owner, entryId } = await setup();
    const own = await api(`/v1/challenge/entries/${entryId}/verify`, { token: owner.token, body: { rulesVersion: await rulesVersion(owner.token), rounds: report(FIXTURE.rounds) } });
    expect(own.status).toBe(403);
    const v = await register("検証者");
    const old = await api(`/v1/challenge/entries/${entryId}/verify`, { token: v.token, body: { rulesVersion: "1-0000000000000000", rounds: report(FIXTURE.rounds) } });
    expect(old.status).toBe(409);
  });

  it("admin can restore a suspect entry and it stays ok", async () => {
    const { entryId } = await setup();
    const wrong = report(FIXTURE.rounds);
    (wrong[1].result as any).eventsHash = "0".repeat(64);
    for (const name of ["x1", "x2"]) {
      const v = await register(name);
      await api(`/v1/challenge/entries/${entryId}/verify`, { token: v.token, body: { rulesVersion: await rulesVersion(v.token), rounds: wrong } });
    }
    const admin = (path: string, body: unknown) => api(path, { body, headers: { "x-admin-token": "test-admin-token" } });
    expect((await admin(`/v1/admin/entries/${entryId}/status`, { status: "ok" })).status).toBe(200);
    const v3 = await register("x3");
    const r = await api(`/v1/challenge/entries/${entryId}/verify`, { token: v3.token, body: { rulesVersion: await rulesVersion(v3.token), rounds: wrong } });
    expect(r.json.status).toBe("ok");
    const sus = await api("/v1/admin/suspects", { headers: { "x-admin-token": "test-admin-token" } });
    expect(sus.json.entries[0].verified_ng).toBe(3);
    expect((await api("/v1/admin/rollover", { body: {}, headers: { "x-admin-token": "wrong" } })).status).toBe(401);
  });
});
