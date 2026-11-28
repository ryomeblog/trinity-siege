// SERVER_SPEC §5
export type ErrorCode =
  | "BAD_REQUEST"
  | "UNAUTHORIZED"
  | "BANNED"
  | "NO_ATTEMPTS_LEFT"
  | "FORBIDDEN"
  | "NOT_FOUND"
  | "RULES_MISMATCH"
  | "WEEK_CLOSED"
  | "ROUND_OUT_OF_ORDER"
  | "ALREADY_SUBMITTED"
  | "NOT_A_WIN"
  | "PAYLOAD_TOO_LARGE"
  | "VALIDATION_FAILED"
  | "CLIENT_OUTDATED"
  | "RATE_LIMITED"
  | "INTERNAL";

const STATUS: Record<ErrorCode, number> = {
  BAD_REQUEST: 400,
  UNAUTHORIZED: 401,
  BANNED: 403,
  NO_ATTEMPTS_LEFT: 403,
  FORBIDDEN: 403,
  NOT_FOUND: 404,
  RULES_MISMATCH: 409,
  WEEK_CLOSED: 409,
  ROUND_OUT_OF_ORDER: 409,
  ALREADY_SUBMITTED: 409,
  NOT_A_WIN: 409,
  PAYLOAD_TOO_LARGE: 413,
  VALIDATION_FAILED: 422,
  CLIENT_OUTDATED: 426,
  RATE_LIMITED: 429,
  INTERNAL: 500,
};

const MESSAGE: Record<ErrorCode, string> = {
  BAD_REQUEST: "リクエストの形式が正しくありません",
  UNAUTHORIZED: "認証できませんでした。再登録してください",
  BANNED: "このアカウントは利用できません",
  NO_ATTEMPTS_LEFT: "今週の挑戦回数を使い切りました",
  FORBIDDEN: "この操作はできません",
  NOT_FOUND: "見つかりませんでした",
  RULES_MISMATCH: "ゲームを最新版に更新してください",
  WEEK_CLOSED: "この週のチャレンジは終了しました",
  ROUND_OUT_OF_ORDER: "ラウンドの順番が正しくありません",
  ALREADY_SUBMITTED: "この挑戦はすでに送信済みです",
  NOT_A_WIN: "勝利した挑戦だけ送信できます",
  PAYLOAD_TOO_LARGE: "送信データが大きすぎます",
  VALIDATION_FAILED: "記録の内容に矛盾があるため受け付けられません",
  CLIENT_OUTDATED: "ゲームを最新版に更新してください",
  RATE_LIMITED: "混雑しています。時間をおいて再度お試しください",
  INTERNAL: "サーバーでエラーが発生しました",
};

export class ApiError extends Error {
  constructor(
    public code: ErrorCode,
    public details: Record<string, unknown> = {},
    message?: string,
  ) {
    super(message ?? MESSAGE[code]);
  }
  get status(): number {
    return STATUS[this.code];
  }
  toResponse(): Response {
    return json({ error: { code: this.code, message: this.message, details: this.details } }, this.status);
  }
}

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}
