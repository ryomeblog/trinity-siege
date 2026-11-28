// SERVER_SPEC §8 表示名
import { NG_WORDS } from "./ngwords.generated";
import { ApiError } from "./errors";

const ALLOWED = /^[\p{L}\p{M}\p{N} ー・_\-.]+$/u;

function foldForNg(s: string): string {
  return s
    .normalize("NFKC")
    .replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60))
    .toLowerCase()
    .replace(/\s+/g, "");
}

const NG_FOLDED = NG_WORDS.map(foldForNg).filter((w) => w.length > 0);

export function graphemeLength(s: string): number {
  const seg = new Intl.Segmenter("ja", { granularity: "grapheme" });
  let n = 0;
  for (const _ of seg.segment(s)) n++;
  return n;
}

/** 正規化した表示名を返す。ルール違反は ApiError(400) */
export function normalizeDisplayName(raw: string): string {
  const name = raw.normalize("NFKC").trim().replace(/\s+/g, " ");
  const len = graphemeLength(name);
  if (len < 1 || len > 12) {
    throw new ApiError("BAD_REQUEST", { field: "displayName", reason: "length" }, "表示名は 1〜12 文字で入力してください");
  }
  if (!ALLOWED.test(name)) {
    throw new ApiError("BAD_REQUEST", { field: "displayName", reason: "chars" }, "表示名に使えない文字が含まれています");
  }
  const folded = foldForNg(name);
  if (NG_FOLDED.some((w) => folded.includes(w))) {
    throw new ApiError("BAD_REQUEST", { field: "displayName", reason: "ng" }, "その表示名は使えません");
  }
  return name;
}
