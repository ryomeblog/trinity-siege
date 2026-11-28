import Papa from "papaparse";

export type Row = Record<string, string>;

export interface ParsedCsv {
  header: string[];
  rows: Row[];
}

export function parseCsv(text: string): ParsedCsv {
  const result = Papa.parse<Row>(text, { header: true, skipEmptyLines: true });
  const header = (result.meta.fields ?? []).slice();
  const rows = (result.data ?? []).map((r) => {
    const out: Row = {};
    for (const k of header) out[k] = r[k] ?? "";
    return out;
  });
  return { header, rows };
}

export function unparseCsv(header: string[], rows: Row[]): string {
  const data = rows.map((r) => header.map((h) => r[h] ?? ""));
  // UTF-8 BOMなし・LF改行（doc/csv/README.md 相当の共通仕様に合わせる）。
  return Papa.unparse({ fields: header, data }, { newline: "\n" }) + "\n";
}
