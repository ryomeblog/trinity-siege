import { useEffect, useState } from "react";
import { useStore } from "../store";
import { assetPathColumns } from "../schema";

interface Entry {
  csvId: string;
  csvLabel: string;
  rowId: string;
  colKey: string;
  colLabel: string;
  path: string;
}

export function AssetsReportScreen() {
  const { schema, data } = useStore();
  const [status, setStatus] = useState<Record<string, boolean>>({});

  const entries: Entry[] = [];
  if (schema) {
    for (const def of schema.csvs) {
      const cols = assetPathColumns(def);
      if (!cols.length) continue;
      const rows = data[def.id]?.rows ?? [];
      for (const row of rows) {
        for (const col of cols) {
          const path = row[col.key];
          if (path) {
            entries.push({ csvId: def.id, csvLabel: def.label, rowId: row[def.idColumn], colKey: col.key, colLabel: col.label, path });
          }
        }
      }
    }
  }

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const next: Record<string, boolean> = {};
      for (const e of entries) {
        if (!(e.path in next)) next[e.path] = await window.api.assetExists(e.path);
      }
      if (!cancelled) setStatus(next);
    })();
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [entries.length]);

  const missing = entries.filter((e) => status[e.path] === false);
  const present = entries.filter((e) => status[e.path] === true);

  return (
    <div className="space-y-4 max-w-4xl">
      <h1 className="text-lg font-bold">アセットチェックリスト</h1>
      <p className="text-sm text-ink/60">
        全CSVの画像/音声パス列を横断し、参照先ファイルの存在を確認します。存在: {present.length} / 不足: {missing.length} / 総数: {entries.length}
      </p>
      <table className="w-full text-sm bg-paper2 rounded border border-ink/15">
        <thead className="bg-paper3 text-xs">
          <tr>
            <th className="text-left px-3 py-2">状態</th>
            <th className="text-left px-3 py-2">CSV</th>
            <th className="text-left px-3 py-2">行ID</th>
            <th className="text-left px-3 py-2">列</th>
            <th className="text-left px-3 py-2">パス</th>
          </tr>
        </thead>
        <tbody>
          {entries.map((e, i) => (
            <tr key={i} className="border-t border-ink/10">
              <td className="px-3 py-1.5">
                {status[e.path] === undefined ? "…" : status[e.path] ? <span className="text-ok">✓</span> : <span className="text-warn">✕ 不足</span>}
              </td>
              <td className="px-3 py-1.5">{e.csvLabel}</td>
              <td className="px-3 py-1.5 font-mono">{e.rowId}</td>
              <td className="px-3 py-1.5">{e.colLabel}</td>
              <td className="px-3 py-1.5 font-mono text-xs">{e.path}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
