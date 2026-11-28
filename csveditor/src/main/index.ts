import { app, BrowserWindow, ipcMain, dialog, shell, protocol } from "electron";
import { join, resolve, sep, normalize, relative } from "path";
import { promises as fs } from "fs";

const isDev = !!process.env["ELECTRON_RENDERER_URL"];
const CONFIG_FILE = "config.json";

interface AppConfig {
  csvDir?: string;
  assetsDir?: string; // 任意の assets ディレクトリ上書き
}

let cachedConfig: AppConfig | null = null;

async function loadConfig(): Promise<AppConfig> {
  if (cachedConfig) return cachedConfig;
  const path = join(app.getPath("userData"), CONFIG_FILE);
  try {
    const buf = await fs.readFile(path, "utf8");
    cachedConfig = JSON.parse(buf) as AppConfig;
  } catch {
    cachedConfig = {};
  }
  return cachedConfig;
}

async function saveConfig(cfg: AppConfig): Promise<void> {
  cachedConfig = { ...cfg };
  const path = join(app.getPath("userData"), CONFIG_FILE);
  await fs.mkdir(app.getPath("userData"), { recursive: true });
  await fs.writeFile(path, JSON.stringify(cfg, null, 2), "utf8");
}

// csvDir (<repo>/docs/csv) → projectRoot (<repo>)。プロジェクトのCSV配置規約が
// 違う場合はここを調整する。
function projectRootOf(csvDir: string): string {
  return resolve(csvDir, "..", "..");
}
function defaultAssetsBaseOf(csvDir: string): string {
  return resolve(projectRootOf(csvDir), "assets");
}

async function dirExists(p: string): Promise<boolean> {
  try {
    return (await fs.stat(p)).isDirectory();
  } catch {
    return false;
  }
}

/** リポジトリ内の docs/csv （*.csv を含むディレクトリ）を自動検出する。 */
async function autodetectCsvDir(): Promise<string | null> {
  const candidates = [
    resolve(app.getAppPath(), "..", "docs", "csv"),
    resolve(app.getAppPath(), "..", "..", "docs", "csv"),
    resolve(process.cwd(), "docs", "csv"),
    resolve(process.cwd(), "..", "docs", "csv"),
  ];
  for (const dir of candidates) {
    if (!(await dirExists(dir))) continue;
    try {
      const entries = await fs.readdir(dir);
      if (entries.some((e) => e.endsWith(".csv"))) return dir;
    } catch {
      // ignore
    }
  }
  return null;
}

async function getEffectiveAssetsBase(): Promise<string | null> {
  const cfg = await loadConfig();
  if (cfg.assetsDir) return cfg.assetsDir;
  if (cfg.csvDir) return defaultAssetsBaseOf(cfg.csvDir);
  return null;
}

function safeResolveUnderRoot(root: string, rel: string): string | null {
  const normRel = normalize(rel).replace(/^[\\/]+/, "");
  if (!normRel) return null;
  const abs = resolve(root, normRel);
  const r = relative(root, abs);
  if (r === "" || r.startsWith("..") || resolve(root, r) !== abs) return null;
  return abs;
}

function mimeTypeOf(filename: string): string {
  const ext = (filename.toLowerCase().split(".").pop() || "").trim();
  switch (ext) {
    case "png": return "image/png";
    case "jpg":
    case "jpeg": return "image/jpeg";
    case "gif": return "image/gif";
    case "webp": return "image/webp";
    case "svg": return "image/svg+xml";
    case "bmp": return "image/bmp";
    case "ogg": return "audio/ogg";
    case "mp3": return "audio/mpeg";
    case "wav": return "audio/wav";
    default: return "application/octet-stream";
  }
}

protocol.registerSchemesAsPrivileged([
  {
    scheme: "csv-editor-asset",
    privileges: { standard: true, secure: true, supportFetchAPI: true, bypassCSP: true, stream: true },
  },
]);

function createWindow(): void {
  const win = new BrowserWindow({
    width: 1600,
    height: 1000,
    minWidth: 1100,
    minHeight: 700,
    backgroundColor: "#0B1222",
    title: "Trinity Siege パラメータエディタ",
    autoHideMenuBar: true,
    webPreferences: {
      preload: join(__dirname, "../preload/index.mjs"),
      sandbox: false,
      contextIsolation: true,
      nodeIntegration: false,
    },
  });

  win.webContents.setWindowOpenHandler(({ url }) => {
    shell.openExternal(url);
    return { action: "deny" };
  });

  if (isDev && process.env["ELECTRON_RENDERER_URL"]) {
    win.loadURL(process.env["ELECTRON_RENDERER_URL"]);
  } else {
    win.loadFile(join(__dirname, "../renderer/index.html"));
  }
}

app.whenReady().then(async () => {
  const cfg = await loadConfig();

  if (!cfg.csvDir || !(await dirExists(cfg.csvDir))) {
    const detected = await autodetectCsvDir();
    if (detected) await saveConfig({ ...cfg, csvDir: detected });
  }

  // csv-editor-asset://local/<rel> の解決規則:
  //   1) cfg.assetsDir があればそれをベースとし、rel が "assets/" 始まりなら剥がす
  //   2) 無ければ csvDir からの projectRoot をベースにし、rel をそのまま使う
  protocol.handle("csv-editor-asset", async (req) => {
    try {
      const u = new URL(req.url);
      let rel = decodeURIComponent(u.pathname).replace(/^\/+/, "");
      if (!rel) return new Response("empty path", { status: 400 });

      const cfg2 = await loadConfig();
      let base: string | null = null;
      if (cfg2.assetsDir) {
        base = cfg2.assetsDir;
        if (rel.startsWith("assets/")) rel = rel.slice("assets/".length);
      } else if (cfg2.csvDir) {
        base = projectRootOf(cfg2.csvDir);
      }
      if (!base) return new Response("not configured", { status: 404 });

      const abs = safeResolveUnderRoot(base, rel);
      if (!abs) return new Response("path traversal denied", { status: 403 });
      try {
        const buf = await fs.readFile(abs);
        return new Response(buf, {
          status: 200,
          headers: { "Content-Type": mimeTypeOf(abs), "Cache-Control": "no-cache" },
        });
      } catch {
        return new Response(`not found: ${abs}`, { status: 404 });
      }
    } catch (err) {
      return new Response(String(err), { status: 500 });
    }
  });

  createWindow();
  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});

ipcMain.handle("config:get", async () => loadConfig());

ipcMain.handle("config:setKey", async (_e, key: keyof AppConfig, value: string | undefined) => {
  const cur = await loadConfig();
  const next: AppConfig = { ...cur };
  if (value === undefined || value === "") delete next[key];
  else next[key] = value;
  await saveConfig(next);
});

ipcMain.handle("dialog:pickDir", async (e, defaultPath?: string) => {
  const win = BrowserWindow.fromWebContents(e.sender);
  const result = await dialog.showOpenDialog(win!, {
    title: "CSV ディレクトリを選択（docs/csv）",
    properties: ["openDirectory"],
    defaultPath,
  });
  if (result.canceled || result.filePaths.length === 0) return null;
  return result.filePaths[0];
});

ipcMain.handle("fs:listCsv", async (_e, dir: string) => {
  const entries = await fs.readdir(dir, { withFileTypes: true });
  return entries.filter((e) => e.isFile() && e.name.endsWith(".csv")).map((e) => e.name).sort();
});

ipcMain.handle("fs:readCsv", async (_e, dir: string, name: string) => {
  return await fs.readFile(resolve(dir, name), "utf8");
});

ipcMain.handle("fs:writeCsv", async (_e, dir: string, name: string, content: string) => {
  await fs.writeFile(resolve(dir, name), content, { encoding: "utf8" });
});

// docs/csv/schema.json（プロジェクトごとのCSVスキーマ定義）を読む。無ければ null。
ipcMain.handle("fs:readSchema", async (_e, dir: string) => {
  try {
    return await fs.readFile(resolve(dir, "schema.json"), "utf8");
  } catch {
    return null;
  }
});

type AssetKind = "image" | "audio" | "any";
const ASSET_FILTERS: Record<AssetKind, { name: string; extensions: string[] }[]> = {
  image: [{ name: "画像", extensions: ["png", "jpg", "jpeg", "webp", "svg", "gif"] }, { name: "すべて", extensions: ["*"] }],
  audio: [{ name: "音声", extensions: ["ogg", "mp3", "wav"] }, { name: "すべて", extensions: ["*"] }],
  any: [{ name: "すべて", extensions: ["*"] }],
};

ipcMain.handle("dialog:pickAsset", async (e, kind: AssetKind = "image", currentRel?: string) => {
  const win = BrowserWindow.fromWebContents(e.sender);
  const cfg = await loadConfig();
  const assetsBase = await getEffectiveAssetsBase();
  if (!assetsBase) return null;

  let defaultPath: string | undefined = assetsBase;
  if (currentRel) {
    let candidate: string;
    if (cfg.assetsDir && currentRel.startsWith("assets/")) {
      candidate = resolve(cfg.assetsDir, currentRel.slice("assets/".length));
    } else if (cfg.csvDir) {
      candidate = resolve(projectRootOf(cfg.csvDir), currentRel);
    } else {
      candidate = resolve(assetsBase, currentRel);
    }
    try {
      await fs.access(candidate);
      defaultPath = candidate;
    } catch {
      // ignore
    }
  }
  const result = await dialog.showOpenDialog(win!, {
    title: "アセットを選択",
    defaultPath,
    properties: ["openFile"],
    filters: ASSET_FILTERS[kind] ?? ASSET_FILTERS.any,
  });
  if (result.canceled || result.filePaths.length === 0) return null;
  const picked = result.filePaths[0];

  const r = relative(assetsBase, picked);
  if (!r.startsWith("..") && r !== "" && resolve(assetsBase, r) === picked) {
    return { relPath: "assets/" + r.split(sep).join("/"), absPath: picked, outsideRoot: false };
  }
  return { relPath: picked.replace(/\\/g, "/"), absPath: picked, outsideRoot: true };
});

ipcMain.handle("fs:assetExists", async (_e, relPath: string) => {
  if (!relPath) return false;
  const cfg = await loadConfig();
  let abs: string | null = null;
  if (cfg.assetsDir && relPath.startsWith("assets/")) {
    abs = safeResolveUnderRoot(cfg.assetsDir, relPath.slice("assets/".length));
  } else if (cfg.csvDir) {
    abs = safeResolveUnderRoot(projectRootOf(cfg.csvDir), relPath);
  }
  const check = async (p: string) => {
    try {
      return (await fs.stat(p)).isFile();
    } catch {
      return false;
    }
  };
  return abs ? check(abs) : check(relPath);
});

ipcMain.handle("app:getPaths", async () => {
  const cfg = await loadConfig();
  if (!cfg.csvDir) return null;
  return {
    csvDir: cfg.csvDir,
    projectRoot: projectRootOf(cfg.csvDir),
    assetsBase: (await getEffectiveAssetsBase()) ?? defaultAssetsBaseOf(cfg.csvDir),
  };
});
