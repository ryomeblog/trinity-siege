import type { ZodType } from "zod";
import { ApiError } from "./errors";

export const MAX_BODY = 64 * 1024;

/** ボディを読み、64KB 上限と JSON 形式・スキーマ（C0_FORMAT）を確認する */
export async function readJson<T>(req: Request, schema: ZodType<T>): Promise<T> {
  const len = Number(req.headers.get("content-length") ?? "0");
  if (len > MAX_BODY) throw new ApiError("PAYLOAD_TOO_LARGE");
  const buf = await req.arrayBuffer();
  if (buf.byteLength > MAX_BODY) throw new ApiError("PAYLOAD_TOO_LARGE");
  let data: unknown;
  try {
    data = JSON.parse(new TextDecoder().decode(buf));
  } catch {
    throw new ApiError("BAD_REQUEST", { check: "C0_FORMAT", reason: "invalid json" });
  }
  const r = schema.safeParse(data);
  if (!r.success) {
    const issue = r.error.issues[0];
    throw new ApiError("BAD_REQUEST", { check: "C0_FORMAT", path: issue?.path.join("."), reason: issue?.message });
  }
  return r.data;
}
