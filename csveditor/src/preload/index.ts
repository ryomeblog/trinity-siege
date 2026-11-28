import { contextBridge, ipcRenderer } from "electron";

interface AppConfig {
  csvDir?: string;
  assetsDir?: string;
}
interface PickedAsset {
  relPath: string;
  absPath: string;
  outsideRoot: boolean;
}
interface AppPaths {
  csvDir: string;
  projectRoot: string;
  assetsBase: string;
}
export type AssetKind = "image" | "audio" | "any";

const api = {
  getConfig: (): Promise<AppConfig> => ipcRenderer.invoke("config:get"),
  setConfigKey: (key: keyof AppConfig, value: string | undefined): Promise<void> =>
    ipcRenderer.invoke("config:setKey", key, value),
  pickDir: (defaultPath?: string): Promise<string | null> => ipcRenderer.invoke("dialog:pickDir", defaultPath),
  listCsv: (dir: string): Promise<string[]> => ipcRenderer.invoke("fs:listCsv", dir),
  readCsv: (dir: string, name: string): Promise<string> => ipcRenderer.invoke("fs:readCsv", dir, name),
  writeCsv: (dir: string, name: string, content: string): Promise<void> =>
    ipcRenderer.invoke("fs:writeCsv", dir, name, content),
  readSchema: (dir: string): Promise<string | null> => ipcRenderer.invoke("fs:readSchema", dir),
  pickAsset: (kind: AssetKind, currentRel?: string): Promise<PickedAsset | null> =>
    ipcRenderer.invoke("dialog:pickAsset", kind, currentRel),
  assetExists: (relPath: string): Promise<boolean> => ipcRenderer.invoke("fs:assetExists", relPath),
  getPaths: (): Promise<AppPaths | null> => ipcRenderer.invoke("app:getPaths"),
  toAssetUrl: (relPath: string): string => {
    if (!relPath) return "";
    const norm = relPath.replace(/\\/g, "/").replace(/^\/+/, "");
    const segs = norm.split("/").map((s) => encodeURIComponent(s));
    return `csv-editor-asset://local/${segs.join("/")}`;
  },
};

contextBridge.exposeInMainWorld("api", api);

export type Api = typeof api;
