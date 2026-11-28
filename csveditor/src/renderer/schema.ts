// 汎用CSVスキーマ定義。プロジェクトごとの実体は doc/csv/schema.json に置く
// （schema.example.json をコピーして書き換える）。
//
// ここに無い列種別が必要になったら FieldType に追加し、
// components/FieldRenderer.tsx に対応する描画を足す（このリポジトリの
// csveditor/ にある rarity / cardType / traits 等の追加列種別が実例）。

export type FieldType =
  | { kind: "id" }
  | { kind: "text" }
  | { kind: "textarea" }
  | { kind: "int"; min?: number; max?: number }
  | { kind: "float" }
  | { kind: "bool" }
  | { kind: "enum"; values: string[]; labels?: Record<string, string> }
  | { kind: "multiEnum"; values: string[]; sep: string; labels?: Record<string, string> }
  | { kind: "ref"; csv: string; allowEmpty?: boolean }
  | { kind: "refMulti"; csv: string; sep: string }
  | { kind: "assetPath"; assetKind: "image" | "audio" | "any" }
  | { kind: "notes" };

export interface ColumnDef {
  key: string;
  label: string;
  type: FieldType;
  required?: boolean;
  hint?: string;
}

export interface CsvDef {
  /** スキーマ内で一意。他CSVの ref/refMulti 列から参照される。 */
  id: string;
  /** 実ファイル名（例: "characters.csv"）。 */
  file: string;
  /** 画面表示名。 */
  label: string;
  /** 主キー列名（この列の値が csvId 内で一意である必要がある）。 */
  idColumn: string;
  columns: ColumnDef[];
}

export interface ProjectSchema {
  projectName: string;
  csvs: CsvDef[];
}

export function findCsvDef(schema: ProjectSchema, csvId: string): CsvDef | undefined {
  return schema.csvs.find((c) => c.id === csvId);
}

export function assetPathColumns(def: CsvDef): ColumnDef[] {
  return def.columns.filter((c) => c.type.kind === "assetPath");
}
