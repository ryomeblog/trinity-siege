export type AssetKind = "image" | "audio" | "any";

export interface PickedAsset {
  relPath: string;
  absPath: string;
  outsideRoot: boolean;
}
export interface AppPaths {
  csvDir: string;
  projectRoot: string;
  assetsBase: string;
}
export interface AppConfig {
  csvDir?: string;
  assetsDir?: string;
}

export interface Api {
  getConfig(): Promise<AppConfig>;
  setConfigKey(key: keyof AppConfig, value: string | undefined): Promise<void>;
  pickDir(defaultPath?: string): Promise<string | null>;
  listCsv(dir: string): Promise<string[]>;
  readCsv(dir: string, name: string): Promise<string>;
  writeCsv(dir: string, name: string, content: string): Promise<void>;
  readSchema(dir: string): Promise<string | null>;
  pickAsset(kind: AssetKind, currentRel?: string): Promise<PickedAsset | null>;
  assetExists(relPath: string): Promise<boolean>;
  getPaths(): Promise<AppPaths | null>;
  toAssetUrl(relPath: string): string;
}

declare global {
  interface Window {
    api: Api;
  }
}
export {};
