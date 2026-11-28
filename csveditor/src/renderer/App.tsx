import { useEffect } from "react";
import { useStore } from "./store";
import { HubScreen } from "./screens/HubScreen";
import { ListScreen } from "./screens/ListScreen";
import { EditScreen } from "./screens/EditScreen";
import { AssetsReportScreen } from "./screens/AssetsReportScreen";

export default function App() {
  const { ready, error, csvDir, schema, nav, init, pickDirAndInit, saveAll } = useStore();

  useEffect(() => {
    init();
  }, [init]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key === "s") {
        e.preventDefault();
        saveAll();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [saveAll]);

  if (!ready) {
    return <div className="p-8 text-ink/60">読み込み中…</div>;
  }

  if (!csvDir) {
    return (
      <div className="p-8 space-y-4">
        <h1 className="text-lg font-bold">CSVディレクトリが未設定です</h1>
        <p className="text-sm text-ink/70">
          プロジェクトの doc/csv 相当のディレクトリ（*.csv と schema.json を置く場所）を選択してください。
        </p>
        <button
          className="px-4 py-2 bg-accent text-white rounded"
          onClick={() => pickDirAndInit()}
        >
          ディレクトリを選択
        </button>
      </div>
    );
  }

  if (!schema) {
    return (
      <div className="p-8 space-y-3 max-w-2xl">
        <h1 className="text-lg font-bold text-warn">schema.json が見つかりません</h1>
        <p className="text-sm text-ink/70 whitespace-pre-wrap">{error}</p>
        <p className="text-sm text-ink/70">
          <code>src/renderer/schema.example.json</code> を <code>{csvDir}\schema.json</code> としてコピーし、
          プロジェクトの実際のCSV構成に書き換えてから、このアプリを再起動してください。
        </p>
      </div>
    );
  }

  return (
    <div className="min-h-screen">
      <header className="flex items-center gap-4 px-4 py-2 border-b border-ink/15 bg-paper2 sticky top-0 z-10">
        <span className="font-bold">{schema.projectName}</span>
        <span className="text-xs text-ink/50 font-mono">{csvDir}</span>
        <div className="flex-1" />
        <button className="text-sm underline" onClick={() => useStore.getState().goto({ screen: "hub" })}>
          Hub
        </button>
        <button className="text-sm underline" onClick={() => useStore.getState().goto({ screen: "assets" })}>
          アセットチェックリスト
        </button>
        <button className="px-3 py-1 bg-accent text-white rounded text-sm" onClick={() => saveAll()}>
          全て保存 (Ctrl+S)
        </button>
      </header>
      <main className="p-4">
        {nav.screen === "hub" && <HubScreen />}
        {nav.screen === "list" && <ListScreen csvId={nav.csvId} />}
        {nav.screen === "edit" && <EditScreen csvId={nav.csvId} index={nav.index} />}
        {nav.screen === "assets" && <AssetsReportScreen />}
      </main>
    </div>
  );
}
