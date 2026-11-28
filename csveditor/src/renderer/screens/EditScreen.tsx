import { useStore } from "../store";
import { findCsvDef } from "../schema";
import { FieldRenderer } from "../components/FieldRenderer";

export function EditScreen({ csvId, index }: { csvId: string; index: number | null }) {
  const { schema, data, goto, setCell, deleteRow, save } = useStore();
  const def = schema ? findCsvDef(schema, csvId) : undefined;
  const cs = data[csvId];
  if (!def || !cs || index === null || !cs.rows[index]) return null;
  const row = cs.rows[index];

  const missingRequired = def.columns.filter((c) => c.required && !row[c.key]);

  return (
    <div className="max-w-2xl space-y-4">
      <div className="flex items-center gap-3">
        <button className="text-sm underline" onClick={() => goto({ screen: "list", csvId })}>
          ← {def.label} 一覧へ
        </button>
        <div className="flex-1" />
        <button
          className="px-3 py-1 rounded border border-warn text-warn text-sm"
          onClick={() => {
            deleteRow(csvId, index);
            goto({ screen: "list", csvId });
          }}
        >
          この行を削除
        </button>
        <button
          className="px-3 py-1 bg-accent text-white rounded text-sm disabled:opacity-40"
          disabled={missingRequired.length > 0}
          onClick={() => save(csvId)}
        >
          保存
        </button>
      </div>

      {missingRequired.length > 0 && (
        <p className="text-sm text-warn">必須項目が未入力です: {missingRequired.map((c) => c.label).join(", ")}</p>
      )}

      <div className="space-y-3">
        {def.columns.map((col) => (
          <div key={col.key}>
            <label className="block text-xs text-ink/60 mb-0.5">
              {col.label}
              {col.required && <span className="text-warn"> *</span>}
            </label>
            <FieldRenderer col={col} value={row[col.key] ?? ""} onChange={(v) => setCell(csvId, index, col.key, v)} />
            {col.hint && <p className="text-xs text-ink/40 mt-0.5">{col.hint}</p>}
          </div>
        ))}
      </div>
    </div>
  );
}
