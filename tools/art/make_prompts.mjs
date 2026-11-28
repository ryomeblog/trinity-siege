import { writeFileSync, mkdirSync } from "fs";
const dir = process.argv[2];
mkdirSync(dir, { recursive: true });

const HEAD = (job) => `You are generating raster game art for an ORIGINAL fantasy strategy game "Trinity Siege". Use your built-in image generation tool (image_gen). Do NOT write code and do NOT modify any repository file other than saving the generated PNG files listed below into \`.cache/gen/${job}/\` (create the folder). Do not touch git. When a step says to use an earlier image as reference, pass that saved image to the image generation tool as a reference/input image so the character design stays identical.

Rules for ALL images:
- Everything must be an original design. Do not imitate any existing game, anime, franchise, character, logo or UI.
- ABSOLUTELY NO text, letters, numbers, logos, watermark, signature, UI, frames or borders.
- "MAGENTA BACKGROUND" means: the background is one perfectly flat, uniform pure magenta color #FF00FF, edge to edge, with no gradient, no floor, no cast shadow, no vignette, no other objects; and the subject itself contains NO magenta or pink-purple colors. The subject is fully inside the frame with a margin on all sides.
`;
const GAME = "Game art style: high-end Japanese anime game art, clean cel shading (2-tone) with crisp but delicate line art, luminous soft lighting. World palette: deep navy, pale gold, white, ally cyan accents. Signature motif: equilateral triangles (triangle sigils and gold triangle ornaments).";
const CHIBI = "chibi game-sprite proportions (about 3.5 heads tall), full body, standing on the ground, feet at the bottom center, clear readable silhouette";

const jobs = {};

// ---- Lumia ----
const LUMIA = `"Lumia", an original anime girl: elegant and cute with a slightly cool, tsundere impression; pure, graceful. Pale beige-blonde hair (#E7C5A1) flowing straight to the waist, glossy and soft, gently wavy tips, natural side-swept bangs. Large amber gold-brown eyes (#B98149) with bright highlights. Fair translucent skin (#F8DED1), small face, small mouth and nose. Expression: a reserved slightly pouty, dissatisfied look with faintly blushing cheeks. Outfit: white long-sleeved blouse (#E6EDF3, shadows #9EAFC1) with frills at the shoulders, collar and cuffs, a black ribbon at the neck, voluminous puffed sleeves; black high-waisted skirt (#292624); belt with a round gold buckle; classical and refined fashion. Style: bishoujo anime / light-novel illustration, thin delicate soft line art, cel shading combined with soft gradients, bright soft natural light, desaturated pale colors, finely drawn hair strands, three-dimensional cloth wrinkles, eye highlights.`;
jobs.lumia = HEAD("lumia") + `
Character (keep IDENTICAL in every image): ${LUMIA}

Images (save with exactly these names):
1. \`.cache/gen/lumia/card.png\` — portrait 3:4 (e.g. 1024x1365 or closest). Upper-body illustration from an oblique front angle, simple white background, exactly in the style described. This is the master reference for her design.
2. \`.cache/gen/lumia/keyart.png\` — tall portrait 2:3 (e.g. 1024x1536). Full-body standing pose, slightly turned, one hand lightly holding the other arm, glancing at the viewer with the pouty blush. Use image 1 as reference. MAGENTA BACKGROUND.
3. \`.cache/gen/lumia/pose_vs.png\` — portrait 3:4. Upper body to thighs, arms crossed, chin slightly raised, looking sideways at the viewer with a cool, competitive pout. Use image 1 as reference. MAGENTA BACKGROUND.
4. \`.cache/gen/lumia/pose_victory.png\` — portrait 3:4. Upper body, one hand on her hip and the other brushing her long hair back, a proud but embarrassed blushing half-smile. Use image 1 as reference. MAGENTA BACKGROUND.
After saving, reply with the saved paths and pixel sizes.`;

// ---- Units ----
const units = {
  guardian: "a girl holy knight with blonde high ponytail tied with a cyan ribbon, small gold tiara with a cyan gem, heavy silver plate armor with gold trim and cyan accents, white tabard with a triangle emblem, large tower shield with a gold triangle emblem in her left hand, short sword in her right hand",
  healer: "a gentle girl healer priestess with long mint-green hair, white and jade robes with gold embroidery, a golden staff topped with a triangle crystal, soft calm expression",
  wizard: "a confident young high wizard with long silver hair, deep violet robe and a wide pointed hat with gold trim and triangle ornaments, a staff with a glowing white-violet orb",
  assassin: "a mysterious dark assassin with a hooded black cloak with crimson lining, a mask covering the lower face, glowing red eyes in the hood shadow, twin curved daggers, light leather armor",
  archer: "a lively archer girl with silver-blue hair in a side ponytail with a blue ribbon, white and blue tunic with gold trim, an ornate gold bow shaped like a trident that fires three arrows, quiver on the back",
  slime: "a small cute slime monster: a round translucent sky-blue gel blob with big shiny eyes, a tiny gold triangle crest floating inside its body (no limbs)",
};
for (const [id, desc] of Object.entries(units)) {
  const isGuardian = id === "guardian";
  const isSlime = id === "slime";
  const conceptStep = isGuardian
    ? `1. The character design reference is ALREADY attached to this conversation as an input image (a front/back turnaround sheet). Do not generate a concept; use that attached image as the reference for all images below.`
    : `1. \`.cache/gen/${id}/concept.png\` — landscape 3:2 (e.g. 1536x1024). Character turnaround sheet: the same character twice side by side — left: front three-quarter view facing the camera; right: back three-quarter view walking away — ${CHIBI}, same scale, flat dark navy (#0B1222) background, nothing else. This is the master reference.`;
  const ref = isGuardian ? "the attached reference image" : "image 1";
  jobs[id] = HEAD(id) + `
${GAME}
Character: ${desc}.

Images (save with exactly these names):
${conceptStep}
2. \`.cache/gen/${id}/front.png\` — square 1:1 (1024x1024). The character alone, ${CHIBI}, front three-quarter view facing the camera, neutral ready idle pose. Use ${ref} as reference (identical design). MAGENTA BACKGROUND.
3. \`.cache/gen/${id}/back.png\` — square 1:1 (1024x1024). The same character alone, ${CHIBI}, back three-quarter view facing away from the camera (as seen from behind, walking forward into the distance). Use ${ref} as reference. MAGENTA BACKGROUND.
4. \`.cache/gen/${id}/card.png\` — portrait 3:4 (e.g. 1024x1365). Card illustration: ${isSlime ? "the slime close-up, cute and dynamic" : "bust-up portrait with NORMAL (non-chibi) anime proportions"}, same design, dramatic golden light and soft magic particles behind on a deep navy background, the bottom 30% of the image darker and calmer. Use ${ref} as reference.
5. \`.cache/gen/${id}/parts.png\` — square 1:1 (1024x1024). A 2D cut-out animation PARTS SHEET of the same chibi character (front three-quarter view): ${isSlime ? "body blob, eyes, the gold crest, and two squashed/stretched body variants" : "head with hair, torso, upper arms, forearms with hands, thighs, lower legs with feet, and each weapon/shield/cape as separate pieces"}, laid out in a grid with clear gaps between pieces, no overlap. Use ${ref} as reference. MAGENTA BACKGROUND.
${id === "assassin" ? `6. \`.cache/gen/${id}/cutin.png\` — wide 2:1 (e.g. 1536x768). Extreme close-up of the assassin's eyes in the hood shadow, glowing crimson eyes, dramatic, dark navy and crimson, for a special-move cut-in banner.\n` : ""}After saving, reply with the saved paths and pixel sizes.`;
}

// ---- Towers ----
const towerBase = "elegant original fantasy defense tower of white marble with gold trim and a floating cyan crystal on top, gold triangle ornaments, viewed from an elevated camera at about 50 degrees, standing on its own small base, isolated";
jobs.towers = HEAD("towers") + `
${GAME}
Images (save with exactly these names). For each tower type, image "intact" is the master; the damaged and ruin versions must keep the same design (use the intact image as reference).
1. \`.cache/gen/towers/side_intact.png\` — square. A slim lane tower: ${towerBase}. MAGENTA BACKGROUND.
2. \`.cache/gen/towers/side_damaged.png\` — same tower, cracked, chipped, crystal flickering, small rubble. MAGENTA BACKGROUND.
3. \`.cache/gen/towers/side_ruin.png\` — same tower collapsed into a low pile of rubble with a broken base, crystal shattered. MAGENTA BACKGROUND.
4. \`.cache/gen/towers/center_intact.png\` — square. A center lane tower, slightly larger, with twin crystal spikes (rapid-fire): ${towerBase}. MAGENTA BACKGROUND.
5. \`.cache/gen/towers/center_damaged.png\` — damaged version. MAGENTA BACKGROUND.
6. \`.cache/gen/towers/center_ruin.png\` — ruined version. MAGENTA BACKGROUND.
7. \`.cache/gen/towers/main_intact.png\` — square. The grand main castle keep: a larger white-and-gold castle tower with a big floating cyan crystal and a triangle crest gate, ${towerBase.replace("defense tower", "castle keep")}. MAGENTA BACKGROUND.
8. \`.cache/gen/towers/main_damaged.png\` — damaged version. MAGENTA BACKGROUND.
9. \`.cache/gen/towers/main_ruin.png\` — ruined version. MAGENTA BACKGROUND.
10. \`.cache/gen/towers/bridge.png\` — portrait 2:3. A stone bridge seen straight from above (top-down), white stone with gold inlay, a small triangle emblem in the middle, four small glowing lanterns at the corners, running vertically. MAGENTA BACKGROUND.
After saving, reply with the saved paths and pixel sizes.`;

// ---- Arena / ranks / silhouettes ----
jobs.misc = HEAD("misc") + `
${GAME}
Images (save with exactly these names):
1. \`.cache/gen/misc/ground_grass.png\` — square 1024x1024. Seamless tileable top-down lush grass texture with tiny flowers, painterly anime style, evenly lit, no large features.
2. \`.cache/gen/misc/lane_stone.png\` — square 1024x1024. Seamless tileable top-down pale stone paved road with thin gold inlay lines and subtle triangle patterns, painterly anime style, evenly lit.
3. \`.cache/gen/misc/backdrop.png\` — wide 21:9 or 16:9. Panoramic distant fantasy castle of dark crimson and gold on cliffs, beyond a misty valley, under a twilight purple-blue sky with soft clouds; the lower third fades into mist.
4-9. Rank badges, each square, MAGENTA BACKGROUND, front view, polished game UI emblem built around an upward triangle shape, consistent family design, increasing grandeur:
   \`.cache/gen/misc/rank_beginner.png\` (simple wood and iron), \`.cache/gen/misc/rank_bronze.png\` (bronze), \`.cache/gen/misc/rank_silver.png\` (silver with a small blue gem), \`.cache/gen/misc/rank_gold.png\` (gold with a red gem), \`.cache/gen/misc/rank_platinum.png\` (platinum with cyan crystals), \`.cache/gen/misc/rank_master.png\` (radiant white-gold with wings of light and a violet crystal).
10-13. Future leader silhouettes, each portrait 2:3, MAGENTA BACKGROUND: a solid near-black silhouette of the full body with a thin glowing rim light, mysterious:
   \`.cache/gen/misc/sil_ancient_wizard.png\` (old archmage with long beard, tall staff, cape), \`.cache/gen/misc/sil_shadow_lord.png\` (armored dark lord with horned helm and greatsword), \`.cache/gen/misc/sil_beast_king.png\` (lion-maned beast warrior king with a great axe), \`.cache/gen/misc/sil_iron_emperor.png\` (emperor in heavy mechanical iron armor with a cape and spear).
After saving, reply with the saved paths and pixel sizes.`;

for (const [k, v] of Object.entries(jobs)) writeFileSync(`${dir}/${k}.md`, v, "utf8");
console.log(Object.keys(jobs).join(" "));
