# 退場（全滅）アイコン

組み込みの `image_gen` に以下のプロンプトと、`assets/ui/icons/` 内の `role_tank.png`、`state_destroyed.png`、`role_area.png`、`stat_count.png` をこの順に渡した。

```text
Generate one new original raster battle HUD status icon for the fantasy strategy game Trinity Siege. The four supplied images are visual style references only, in order: role_tank.png, state_destroyed.png, role_area.png, stat_count.png. Match the first three icons' silhouette-driven graphic style, matte flat ivory fill, clean slim dark contour, and lack of texture. Use the fourth only as a reference for the consistent crisp edge treatment and restrained geometric polish. The new icon means an entire unit has been eliminated from the battle roster.

One unmistakable human skull pictogram, seen directly from the front, centered. A broad angular domed cranium, a little cheekbone taper, a distinct short squared jaw with three broad ivory teeth separated by two short dark slots, two very large chunky dark eye sockets, and one solid dark triangular nasal cavity as the sole Trinity motif. Keep generous ivory bridges between the features. A few subtly diagonal cuts give the outer silhouette a stylish graphic edge, and balanced proportions give the mark a dignified fantasy feel. Ivory to off-white (#F2E8D5 to #F4F1EA) flat matte faces with a crisp continuous deep navy (#111829) outline, proportionally like the supplied role/state icons. Deep navy sockets and gaps. Strong, clear silhouette and interior shapes that remain legible at 24px and 32px. No visual noise, cracks, shine, bevel effects, gradients, texture, crossbones, glowing outline, badge, framing, shadow, text, extra elements or gore.

One square canvas, skull roughly 74% of the square with broad empty margins. The entire background, edge to edge, is perfectly flat pure magenta #FF00FF for chroma key. No pink, magenta, or purple in the skull. Produce a single finished centered icon.
```

生成原画は `.cache/gen/state_dead_skull/icon.png`（1254×1254）。`tools/art/process_cards.py` が使う `key_magenta` で背景を透過し、`trim` で余白を詰めた後、正方形の中央に配置して `fit` で256×256に縮小した。
