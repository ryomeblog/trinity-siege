// Godot が出力した正しい勝利記録（tools/export_challenge_fixture.gd → fixtures/valid_win.json）が
// ラウンド報告 → 確定 → 記録の取得 → 別プレイヤーの検証報告（一致）まで通ること（SERVER_SPEC §14 の 4・5）。
import { beforeEach, describe, expect, it } from "vitest";
import { api, clearDb, playAndSubmit, register, rulesVersion, type Fixture } from "./helpers";
import valid from "./fixtures/valid_win.json";

beforeEach(clearDb);

const FIX = valid as unknown as Fixture & {
  rulesVersion: string;
  replay: { rounds: { index: number; placementsA: unknown[]; placementsB: unknown[]; result: unknown }[] };
};

describe("valid_win.json (Godot fixture)", () => {
  it("was generated with the current rules", async () => {
    const p = await register();
    expect(FIX.rulesVersion).toBe(await rulesVersion(p.token));
  });

  it("passes every round check and is accepted on submit", async () => {
    const p = await register("フィクスチャ");
    const r = await playAndSubmit(p.token, FIX);
    expect(r.failed).toBeUndefined();
    expect(r.last.status).toBe(200);
    expect(r.last.json).toEqual({ finished: true, challengeWon: true });
    expect(r.submit!.status).toBe(201);
    expect(r.submit!.json.rank).toBe(1);
    expect(r.submit!.json.isBest).toBe(true);

    const entryId: string = r.submit!.json.entryId;
    const rep = await api(`/v1/challenge/entries/${entryId}/replay`, { token: p.token });
    expect(rep.status).toBe(200);
    expect(rep.json.leaderId).toBe(FIX.leaderId);
    expect(rep.json.deck).toEqual(FIX.deck);
    // サーバーに保存された入力（配置）と要約が、Godot の記録と一致する（placementsB = master_01）
    for (let i = 0; i < 5; i++) {
      expect(rep.json.rounds[i].index).toBe(i + 1);
      expect(rep.json.rounds[i].placementsA).toEqual(FIX.replay.rounds[i].placementsA);
      expect(rep.json.rounds[i].placementsB).toEqual(FIX.replay.rounds[i].placementsB);
      expect(rep.json.rounds[i].result).toEqual(FIX.replay.rounds[i].result);
    }

    // 別プレイヤーが同じ要約で検証報告 → 一致
    const q = await register("検証者");
    const v = await api(`/v1/challenge/entries/${entryId}/verify`, {
      token: q.token,
      body: { rulesVersion: FIX.rulesVersion, rounds: FIX.replay.rounds.map((x) => ({ index: x.index, result: x.result })) },
    });
    expect(v.status).toBe(200);
    expect(v.json).toEqual({ match: true, status: "ok", verified: 1 });

    const rk = await api("/v1/challenge/ranking", { token: q.token });
    expect(rk.json.entries[0].entryId).toBe(entryId);
    expect(rk.json.entries[0].verified).toBe(1);
  });
});
