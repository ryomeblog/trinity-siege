import { SELF, env } from "cloudflare:test";
import fixture from "./fixtures/handmade_win.json";

export type Fixture = typeof fixture;
export const FIXTURE: Fixture = fixture;
export const clone = <T>(x: T): T => JSON.parse(JSON.stringify(x)) as T;

let ipSeq = 0;

export async function api(
  path: string,
  opts: { method?: string; body?: unknown; token?: string; headers?: Record<string, string>; raw?: string } = {},
): Promise<{ status: number; json: any }> {
  const headers: Record<string, string> = { "x-ts-client": "1.0.0", "content-type": "application/json", ...opts.headers };
  if (opts.token) headers.authorization = `Bearer ${opts.token}`;
  const res = await SELF.fetch(`https://api.test${path}`, {
    method: opts.method ?? (opts.body !== undefined || opts.raw !== undefined ? "POST" : "GET"),
    headers,
    body: opts.raw ?? (opts.body !== undefined ? JSON.stringify(opts.body) : undefined),
  });
  const text = await res.text();
  return { status: res.status, json: text ? JSON.parse(text) : null };
}

export function uuid(): string {
  return crypto.randomUUID();
}

export async function register(name = "テスター"): Promise<{ token: string; playerId: string; saveId: string }> {
  const saveId = uuid();
  const r = await api("/v1/players", { body: { saveId, displayName: name }, headers: { "cf-connecting-ip": `10.0.${Math.floor(ipSeq / 200)}.${ipSeq++ % 200}` } });
  if (r.status !== 201) throw new Error(`register failed ${r.status} ${JSON.stringify(r.json)}`);
  return { token: r.json.token, playerId: r.json.playerId, saveId };
}

export async function rulesVersion(token: string): Promise<string> {
  return (await api("/v1/challenge/current", { token })).json.rulesVersion;
}

export async function start(token: string, f: Fixture = FIXTURE) {
  return api("/v1/challenge/attempts", { token, body: { rulesVersion: await rulesVersion(token), leaderId: f.leaderId, deck: f.deck } });
}

/** 5 ラウンドを報告して確定まで行う。tweak で各ラウンドの結果を書き換えられる */
export async function playAndSubmit(token: string, f: Fixture = FIXTURE) {
  const s = await start(token, f);
  if (s.status !== 201 && s.status !== 200) throw new Error(`start failed ${s.status} ${JSON.stringify(s.json)}`);
  const attemptId: string = s.json.attemptId;
  let last: any;
  for (let n = 1; n <= 5; n++) {
    last = await api(`/v1/challenge/attempts/${attemptId}/rounds/${n}/complete`, { token, body: f.rounds[n - 1] });
    if (last.status !== 200) return { attemptId, failed: last };
  }
  const cur = await api("/v1/challenge/current", { token });
  const sub = await api(`/v1/challenge/attempts/${attemptId}/submit`, {
    token,
    body: { attemptId, weekId: cur.json.weekId, rulesVersion: cur.json.rulesVersion },
  });
  return { attemptId, last, submit: sub };
}

export async function clearDb(): Promise<void> {
  await env.DB.batch(
    ["verifications", "rejections", "entries", "attempts", "weeks", "players", "rate_counters"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)),
  );
}
