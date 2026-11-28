export interface Env {
  DB: D1Database;
  ADMIN_TOKEN?: string;
  RULES_CODE_VERSION: string;
  MIN_CLIENT_VERSION: string;
  ATTEMPTS_PER_WEEK: string;
  RANKING_LIMIT: string;
  SUSPECT_THRESHOLD: string;
}

export const num = (v: string | undefined, d: number): number => {
  const n = Number(v);
  return Number.isFinite(n) && n > 0 ? n : d;
};
