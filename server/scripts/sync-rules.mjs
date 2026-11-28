// SERVER_SPEC §9：ゲームのルールデータを server/src/rules/ にコピーし、rulesVersion のハッシュ部を生成する。
// また src/ngwords.txt から src/ngwords.generated.ts を作る（Workers / テスト双方で .txt を import せずに済むように）。
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { createHash } from "node:crypto";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const server = join(here, "..");
const data = join(server, "..", "data");
const out = join(server, "src", "rules");
mkdirSync(out, { recursive: true });

const files = ["units.json", "towers.json", "leaders.json", "rules.json"];
const bytes = files.map((f) => readFileSync(join(data, f)));
for (let i = 0; i < files.length; i++) writeFileSync(join(out, files[i]), bytes[i]);
writeFileSync(join(out, "master_01.json"), readFileSync(join(data, "lineups", "master_01.json")));

const h = createHash("sha256");
bytes.forEach((b, i) => {
  if (i > 0) h.update("\n");
  h.update(b);
});
const hash16 = h.digest("hex").slice(0, 16);
writeFileSync(
  join(out, "rulesVersion.ts"),
  `// sync-rules.mjs が生成。編集しない。\nexport const RULES_HASH = "${hash16}";\n`,
);

const ng = readFileSync(join(server, "src", "ngwords.txt"), "utf8")
  .split(/\r?\n/)
  .map((s) => s.trim())
  .filter((s) => s && !s.startsWith("#"));
writeFileSync(
  join(server, "src", "ngwords.generated.ts"),
  `// sync-rules.mjs が src/ngwords.txt から生成。編集しない。\nexport const NG_WORDS: readonly string[] = ${JSON.stringify(ng)};\n`,
);
console.log(`rules synced (hash ${hash16}), ${ng.length} NG words`);
