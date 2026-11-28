import { useStore } from "../store";
import { findCsvDef } from "../schema";

export function ListScreen({ csvId }: { csvId: string }) {
  const { schema, data, goto, addRow } = useStore();
  const def = schema ? findCsvDef(schema, csvId) : undefined;
  const cs = data[csvId];
  if (!def || !cs) return null;

  // 表示列は主キー + 先頭5列程度（多列CSVでも一覧が横に伸びすぎないように）。
  const cols = [def.idColumn, ...def.columns.map((c) => c.key).filter((k) => k !== def.idColumn)].slice(0, 6);

  return (
    <div className="space-y-3">
      <div className="flex items-center gap-3">
        <h1 className="text-lg font-bold">{def.label}</h1>
        <span className="text-xs text-ink/50">{cs.rows.length} 行</span>
        <div className="flex-1" />
        <button
          className="px-3 py-1 bg-accent text-white rounded text-sm"
          onClick={() => {
            const idx = addRow(csvId);
            goto({ screen: "edit", csvId, index: idx });
          }}
        >
          + 新規行
        </button>
      </div>
      <div className="overflow-x-auto rounded border border-ink/15">
        <table className="w-full text-sm bg-paper2">
          <thead className="bg-paper3 text-xs">
            <tr>
              {cols.map((k) => (
                <th key={k} className="text-left px-3 py-2 whitespace-nowrap">
                  {def.columns.find((c) => c.key === k)?.label ?? k}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {cs.rows.map((r, i) => (
              <tr
                key={i}
                className="border-t border-ink/10 hover:bg-paper cursor-pointer"
                onClick={() => goto({ screen: "edit", csvId, index: i })}
              >
                {cols.map((k) => (
                  <td key={k} className="px-3 py-1.5 whitespace-nowrap max-w-xs truncate">
                    {r[k] || <span className="text-ink/30">(空)</span>}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  );
}
