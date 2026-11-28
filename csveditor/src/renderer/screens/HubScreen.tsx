import { useStore } from "../store";

export function HubScreen() {
  const { schema, data, goto } = useStore();
  if (!schema) return null;
  return (
    <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
      {schema.csvs.map((def) => {
        const cs = data[def.id];
        return (
          <button
            key={def.id}
            onClick={() => goto({ screen: "list", csvId: def.id })}
            className="text-left p-4 rounded border border-ink/15 bg-paper2 hover:bg-paper3 transition-colors"
          >
            <div className="font-bold">{def.label}</div>
            <div className="text-xs text-ink/50 font-mono">{def.file}</div>
            <div className="text-sm mt-2">{cs?.rows.length ?? 0} 行{cs?.dirty ? "（未保存）" : ""}</div>
          </button>
        );
      })}
    </div>
  );
}
