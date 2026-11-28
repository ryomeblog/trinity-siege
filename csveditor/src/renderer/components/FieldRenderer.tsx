import { useEffect, useState } from "react";
import type { ColumnDef } from "../schema";
import { useStore } from "../store";

interface Props {
  col: ColumnDef;
  value: string;
  onChange(value: string): void;
}

/** 列種別(FieldType.kind)ごとの入力欄を出し分ける。新しい種別を足す場合は
 * schema.ts の FieldType にケースを足してから、ここに描画分岐を足す。 */
export function FieldRenderer({ col, value, onChange }: Props) {
  const t = col.type;
  const base = "w-full px-2 py-1 rounded border border-ink/20 bg-white text-sm";

  switch (t.kind) {
    case "id":
      return <input className={base + " font-mono"} value={value} onChange={(e) => onChange(e.target.value)} placeholder="snake_case" />;
    case "text":
      return <input className={base} value={value} onChange={(e) => onChange(e.target.value)} />;
    case "textarea":
    case "notes":
      return <textarea className={base + " min-h-20"} value={value} onChange={(e) => onChange(e.target.value)} />;
    case "int":
      return (
        <input
          type="number"
          className={base}
          value={value}
          min={t.min}
          max={t.max}
          onChange={(e) => onChange(e.target.value)}
        />
      );
    case "float":
      return <input type="number" step="any" className={base} value={value} onChange={(e) => onChange(e.target.value)} />;
    case "bool":
      return (
        <select className={base} value={value || "false"} onChange={(e) => onChange(e.target.value)}>
          <option value="true">true</option>
          <option value="false">false</option>
        </select>
      );
    case "enum":
      return (
        <select className={base} value={value} onChange={(e) => onChange(e.target.value)}>
          <option value=""></option>
          {t.values.map((v) => (
            <option key={v} value={v}>
              {t.labels?.[v] ?? v}
            </option>
          ))}
        </select>
      );
    case "multiEnum": {
      const selected = new Set(value ? value.split(t.sep) : []);
      const toggle = (v: string) => {
        const next = new Set(selected);
        if (next.has(v)) next.delete(v);
        else next.add(v);
        onChange(Array.from(next).join(t.sep));
      };
      return (
        <div className="flex flex-wrap gap-1">
          {t.values.map((v) => (
            <button
              type="button"
              key={v}
              onClick={() => toggle(v)}
              className={
                "px-2 py-0.5 rounded-full text-xs border " +
                (selected.has(v) ? "bg-accent text-white border-accent" : "border-ink/25 text-ink/70")
              }
            >
              {t.labels?.[v] ?? v}
            </button>
          ))}
        </div>
      );
    }
    case "ref":
      return <RefField csvId={t.csv} value={value} onChange={onChange} allowEmpty={t.allowEmpty} multi={false} sep="" />;
    case "refMulti":
      return <RefField csvId={t.csv} value={value} onChange={onChange} allowEmpty multi sep={t.sep} />;
    case "assetPath":
      return <AssetPathField assetKind={t.assetKind} value={value} onChange={onChange} />;
    default:
      return <input className={base} value={value} onChange={(e) => onChange(e.target.value)} />;
  }
}

function RefField({
  csvId,
  value,
  onChange,
  allowEmpty,
  multi,
  sep,
}: {
  csvId: string;
  value: string;
  onChange(v: string): void;
  allowEmpty?: boolean;
  multi: boolean;
  sep: string;
}) {
  const { schema, data } = useStore();
  const def = schema?.csvs.find((c) => c.id === csvId);
  const rows = data[csvId]?.rows ?? [];
  const idCol = def?.idColumn ?? "id";
  const base = "w-full px-2 py-1 rounded border border-ink/20 bg-white text-sm";

  if (!multi) {
    const known = value === "" || rows.some((r) => r[idCol] === value);
    return (
      <div>
        <select className={base} value={value} onChange={(e) => onChange(e.target.value)}>
          {allowEmpty && <option value=""></option>}
          {rows.map((r) => (
            <option key={r[idCol]} value={r[idCol]}>
              {r[idCol]}
            </option>
          ))}
        </select>
        {!known && <p className="text-xs text-warn mt-0.5">"{value}" は {csvId} に存在しません</p>}
      </div>
    );
  }

  const selected = value ? value.split(sep) : [];
  const unknown = selected.filter((v) => v && !rows.some((r) => r[idCol] === v));
  const toggle = (id: string) => {
    const set = new Set(selected);
    if (set.has(id)) set.delete(id);
    else set.add(id);
    onChange(Array.from(set).filter(Boolean).join(sep));
  };
  return (
    <div>
      <div className="flex flex-wrap gap-1 max-h-32 overflow-y-auto border border-ink/15 rounded p-1.5 bg-white">
        {rows.map((r) => (
          <button
            type="button"
            key={r[idCol]}
            onClick={() => toggle(r[idCol])}
            className={
              "px-2 py-0.5 rounded-full text-xs border " +
              (selected.includes(r[idCol]) ? "bg-accent text-white border-accent" : "border-ink/25 text-ink/70")
            }
          >
            {r[idCol]}
          </button>
        ))}
      </div>
      {unknown.length > 0 && <p className="text-xs text-warn mt-0.5">未知の参照: {unknown.join(", ")}</p>}
    </div>
  );
}

function AssetPathField({
  assetKind,
  value,
  onChange,
}: {
  assetKind: "image" | "audio" | "any";
  value: string;
  onChange(v: string): void;
}) {
  const [exists, setExists] = useState<boolean | null>(null);

  useEffect(() => {
    let cancelled = false;
    if (!value) {
      setExists(null);
      return;
    }
    window.api.assetExists(value).then((r) => {
      if (!cancelled) setExists(r);
    });
    return () => {
      cancelled = true;
    };
  }, [value]);

  const pick = async () => {
    const picked = await window.api.pickAsset(assetKind, value || undefined);
    if (picked) onChange(picked.relPath);
  };

  return (
    <div className="space-y-1">
      <div className="flex gap-1.5">
        <input
          className="flex-1 px-2 py-1 rounded border border-ink/20 bg-white text-sm font-mono"
          value={value}
          onChange={(e) => onChange(e.target.value)}
          placeholder="assets/..."
        />
        <button type="button" className="px-2 py-1 rounded border border-ink/25 text-sm" onClick={pick}>
          📁 選択
        </button>
      </div>
      {value && (
        <div className="flex items-center gap-2 text-xs">
          <span className={exists ? "text-ok" : "text-warn"}>{exists === null ? "確認中…" : exists ? "存在" : "不足"}</span>
          {assetKind === "image" && exists && (
            <img src={window.api.toAssetUrl(value)} className="h-12 rounded border border-ink/15" />
          )}
        </div>
      )}
    </div>
  );
}
