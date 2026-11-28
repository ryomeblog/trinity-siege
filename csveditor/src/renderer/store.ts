import { create } from "zustand";
import { parseCsv, unparseCsv, type Row } from "./csvIo";
import type { ProjectSchema } from "./schema";

export type Nav =
  | { screen: "hub" }
  | { screen: "list"; csvId: string }
  | { screen: "edit"; csvId: string; index: number | null } // null = 新規行
  | { screen: "assets" };

interface CsvState {
  header: string[];
  rows: Row[];
  dirty: boolean;
}

interface Store {
  ready: boolean;
  error: string | null;
  csvDir: string | null;
  projectRoot: string | null;
  schema: ProjectSchema | null;
  data: Record<string, CsvState>; // csvId -> state
  nav: Nav;

  init(): Promise<void>;
  pickDirAndInit(): Promise<void>;
  reload(): Promise<void>;
  goto(nav: Nav): void;

  setCell(csvId: string, index: number, key: string, value: string): void;
  addRow(csvId: string): number; // 追加した行のindexを返す
  deleteRow(csvId: string, index: number): void;
  save(csvId: string): Promise<void>;
  saveAll(): Promise<void>;
}

export const useStore = create<Store>((set, get) => ({
  ready: false,
  error: null,
  csvDir: null,
  projectRoot: null,
  schema: null,
  data: {},
  nav: { screen: "hub" },

  async init() {
    const paths = await window.api.getPaths();
    if (!paths) {
      set({ ready: true, error: null, csvDir: null });
      return;
    }
    await loadAll(paths.csvDir, paths.projectRoot, set);
  },

  async pickDirAndInit() {
    const dir = await window.api.pickDir();
    if (!dir) return;
    await window.api.setConfigKey("csvDir", dir);
    const paths = await window.api.getPaths();
    if (!paths) return;
    await loadAll(paths.csvDir, paths.projectRoot, set);
  },

  async reload() {
    const { csvDir, projectRoot } = get();
    if (!csvDir || !projectRoot) return;
    await loadAll(csvDir, projectRoot, set);
  },

  goto(nav) {
    set({ nav });
  },

  setCell(csvId, index, key, value) {
    set((s) => {
      const cs = s.data[csvId];
      if (!cs) return s;
      const rows = cs.rows.slice();
      rows[index] = { ...rows[index], [key]: value };
      return { data: { ...s.data, [csvId]: { ...cs, rows, dirty: true } } };
    });
  },

  addRow(csvId) {
    const cs = get().data[csvId];
    const blank: Row = {};
    for (const h of cs?.header ?? []) blank[h] = "";
    let newIndex = 0;
    set((s) => {
      const cur = s.data[csvId];
      if (!cur) return s;
      const rows = [...cur.rows, blank];
      newIndex = rows.length - 1;
      return { data: { ...s.data, [csvId]: { ...cur, rows, dirty: true } } };
    });
    return newIndex;
  },

  deleteRow(csvId, index) {
    set((s) => {
      const cs = s.data[csvId];
      if (!cs) return s;
      const rows = cs.rows.filter((_, i) => i !== index);
      return { data: { ...s.data, [csvId]: { ...cs, rows, dirty: true } } };
    });
  },

  async save(csvId) {
    const { csvDir, data, schema } = get();
    const def = schema?.csvs.find((c) => c.id === csvId);
    const cs = data[csvId];
    if (!csvDir || !def || !cs) return;
    const text = unparseCsv(cs.header, cs.rows);
    await window.api.writeCsv(csvDir, def.file, text);
    set((s) => ({ data: { ...s.data, [csvId]: { ...s.data[csvId], dirty: false } } }));
  },

  async saveAll() {
    const { data } = get();
    for (const csvId of Object.keys(data)) {
      if (data[csvId].dirty) await get().save(csvId);
    }
  },
}));

async function loadAll(
  csvDir: string,
  projectRoot: string,
  set: (partial: Partial<Store>) => void
): Promise<void> {
  try {
    const schemaText = await window.api.readSchema(csvDir);
    if (!schemaText) {
      set({
        ready: true,
        csvDir,
        projectRoot,
        schema: null,
        error: `${csvDir}\\schema.json が見つかりません。schema.example.json をコピーして作成してください。`,
      });
      return;
    }
    const schema: ProjectSchema = JSON.parse(schemaText);
    const data: Record<string, CsvState> = {};
    for (const def of schema.csvs) {
      let text = "";
      try {
        text = await window.api.readCsv(csvDir, def.file);
      } catch {
        // ファイルがまだ無ければヘッダのみで初期化する
        text = def.columns.map((c) => c.key).join(",") + "\n";
      }
      const { header, rows } = parseCsv(text);
      const effectiveHeader = header.length ? header : def.columns.map((c) => c.key);
      data[def.id] = { header: effectiveHeader, rows, dirty: false };
    }
    set({ ready: true, error: null, csvDir, projectRoot, schema, data, nav: { screen: "hub" } });
  } catch (err) {
    set({ ready: true, error: String(err), csvDir, projectRoot });
  }
}
