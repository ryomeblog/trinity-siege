"""戦闘画面（塔・アリーナ・VFX）の codex 用プロンプトを書き出す（2026-11 戦闘ビジュアル刷新）。

  python -I tools/art/make_battle_prompts.py .cache/prompts_battle
  codex exec -s workspace-write --skip-git-repo-check -C . - < .cache/prompts_battle/towers_lane.md

生成画像は .cache/gen/<job>/ に保存され、tools/art/process_battle_art.py で assets/ に加工する。
"""
import os, sys

HEAD = """You are generating raster game art for an ORIGINAL fantasy auto-battle strategy game "Trinity Siege". Use your built-in image generation tool (image_gen). Do NOT write code and do NOT modify any repository file other than saving the generated PNG files listed below into `.cache/gen/{job}/` (create the folder). Do not touch git. Generate the images one by one and save each with exactly the given file name. When a step says to use an earlier image as reference, pass that saved image to the image generation tool as a reference/input image so the design stays identical.

Rules for ALL images:
- Everything must be an original design. Do not imitate any existing game (especially NOT Clash Royale / Supercell: no king tower, no princess tower, no cannon towers, no cartoon wooden or brick towers with characters on top), anime, franchise, character, logo or UI.
- ABSOLUTELY NO text, letters, numbers, logos, watermark, signature, UI, frames or borders.
- "MAGENTA BACKGROUND" means: the background is one perfectly flat, uniform pure magenta #FF00FF, edge to edge, no gradient, no floor, no cast shadow, no glow spilling onto the background, no other objects; the subject itself contains NO magenta or pink-purple colors; the subject is fully inside the frame with a margin on all sides.
- "BLACK BACKGROUND" means: pure flat black #000000 background; the subject is a pure WHITE / light-gray glowing shape (no colors at all, grayscale only), so it can be used as an additive VFX texture that is colored by a shader. Soft glow falloff to black is good. Nothing touches the image edges.

Game art style: premium Japanese anime gacha-game art (high production value, "social game" grandeur), clean cel shading with crisp delicate line art, luminous magical lighting, painterly details. World palette: white marble, pale gold, deep navy, with glowing CYAN crystal cores. Signature motif: equilateral TRIANGLES (triangular crystals, triangle sigils, gold triangle ornaments, three-pointed crowns).
"""

VIEW = "seen from a high camera looking down at about 50 degrees (three-quarter top-down game view, the same angle for all buildings), isolated, full object visible, base at the bottom center"

JOBS = {}

JOBS["towers_lane"] = f"""
The towers are arcane CRYSTAL FORTRESS towers: white marble and pale-gold architecture built around a triangular plan with three buttress fins, navy-blue enamel inlay panels with gold triangle sigils, glowing cyan crystal veins running up the body, and at the top an EMPTY open cradle of three curved gold-and-marble prongs (a three-pointed crown). Leave the space above the cradle EMPTY because a separate floating crystal will be placed there in the game. Majestic, elegant, magical, clearly not medieval wood or brick. Standing on its own octagonal base platform, {VIEW}.

Images:
1. `.cache/gen/towers_lane/side_intact.png` - square 1024x1024. The SIDE tower: slim and tall (height about 2.2x its width), triangular-plan spire with three buttress fins, glowing cyan crystal veins and a softly glowing cyan rune band, open three-prong crown cradle at the top (empty). MAGENTA BACKGROUND.
2. `.cache/gen/towers_lane/side_damaged.png` - square. EXACTLY the same tower (use image 1 as reference), now battle-damaged: cracked marble with chunks missing, one prong of the crown broken, cyan veins flickering and partly dark, a few fallen stones at the base. Same size and position in frame. MAGENTA BACKGROUND.
3. `.cache/gen/towers_lane/side_ruin.png` - square. The same tower (image 1 as reference) DESTROYED: only the broken octagonal base platform and a low jagged stump remain, rubble of marble and gold pieces around it, dark extinguished crystal shards, a faint wisp of smoke. Wide and low. MAGENTA BACKGROUND.
4. `.cache/gen/towers_lane/center_intact.png` - square. The CENTER tower: same architectural family as image 1 (use image 1 as style reference) but wider and more powerful (height about 1.6x width), a rapid-fire bastion with three small floating triangular crystal shards orbiting around its waist, a wide open three-prong crown cradle (empty on top), more gold ornaments. MAGENTA BACKGROUND.
5. `.cache/gen/towers_lane/center_damaged.png` - square. Image 4 battle-damaged (same composition): cracks, missing chunks, one orbiting shard fallen, flickering veins. MAGENTA BACKGROUND.
6. `.cache/gen/towers_lane/center_ruin.png` - square. Image 4 destroyed into a low ruined base with rubble and dark shards. MAGENTA BACKGROUND.
7. `.cache/gen/towers_lane/core_side.png` - square. ONLY the floating crystal core that hovers above the tower crown: a single tall elongated three-sided triangular-bipyramid crystal (like a pointed diamond), glowing bright cyan-white from inside, with a thin floating gold triangle ring around its middle. Front view, vertical, centered. MAGENTA BACKGROUND.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["towers_main"] = f"""
The main tower is the leader's ARCANE CITADEL, the grandest building of the battlefield: a compact white-marble and pale-gold citadel on a triangular terraced plinth with a grand staircase facing the viewer, three slender spires at the three corners of a triangle, flying buttresses, navy enamel roofs with gold trim, large glowing cyan crystal windows and veins, a triangle sigil over a radiant gate, and in the center a tall open cradle of three great curved prongs (a three-pointed crown) rising above the roofs. Leave the space above the center cradle EMPTY because a separate giant floating crystal will be placed there. Luxurious, holy, majestic, like the throne of a light-magic princess. Not a European castle with many turrets; not a king tower. {VIEW}. Roughly as wide as tall.

Images:
1. `.cache/gen/towers_main/main_intact.png` - square 1024x1024. The citadel as described. MAGENTA BACKGROUND.
2. `.cache/gen/towers_main/main_damaged.png` - square. EXACTLY the same citadel (use image 1 as reference, same composition) heavily battle-damaged: big cracks with exposed glowing cyan veins, one spire broken off, chunks missing from roofs and walls, fallen stones on the stairs. MAGENTA BACKGROUND.
3. `.cache/gen/towers_main/main_ruin.png` - square. The citadel destroyed (image 1 as reference): only the terraced plinth, the broken stair, stumps of walls and spires, piles of white marble and gold rubble, extinguished dark crystals, a few embers. Wide and low. MAGENTA BACKGROUND.
4. `.cache/gen/towers_main/core_main.png` - square. ONLY the giant floating crystal heart that hovers above the citadel: a large three-sided triangular-bipyramid crystal glowing cyan-white from within, surrounded by two thin floating gold rings carved with triangle runes, three small satellite triangular crystals. Front view, centered. MAGENTA BACKGROUND.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["arena_tiles"] = """
These are textures for the battle arena floor seen from a high camera; they must look rich but stay calm and low-contrast enough that small characters standing on them stay readable. Painterly anime background-art style (like a premium anime film background), evenly lit, no strong cast shadows, straight top-down orthographic view (no perspective).

Images:
1. `.cache/gen/arena_tiles/ground_meadow.png` - square 1024x1024, SEAMLESSLY TILEABLE in both directions. Top-down lush magical meadow: deep emerald and teal grass with soft variation in hue, tiny pale-gold and white flowers scattered sparsely, a few tiny glowing cyan specks. Medium-dark value overall (not bright lime green). No large features, no paths, no rocks.
2. `.cache/gen/arena_tiles/path_paving.png` - square 1024x1024, SEAMLESSLY TILEABLE vertically AND horizontally. Top-down ornate paving of pale cream marble slabs in a pattern of interlocking TRIANGLES, thin pale-gold inlay lines between the slabs, slight wear, subtle moss in a few joints. Mid-light value (not pure white).
3. `.cache/gen/arena_tiles/border_stone.png` - wide 1536x512 (3:1), SEAMLESSLY TILEABLE horizontally (the left edge continues into the right edge). Top-down view of the top of a thick fortress rampart / arena border wall: dark navy-gray stone blocks with a pale-gold engraved band running along the middle with a repeating row of small triangle sigils, square merlon blocks along the top edge. Fills the whole image.
4. `.cache/gen/arena_tiles/riverbank.png` - wide 1536x512 (3:1), SEAMLESSLY TILEABLE horizontally. Top-down view of an ornate stone river embankment edge: the top half is a carved white-marble embankment kerb with a gold trim line, the bottom half is wet mossy stone steps going down into dark water. Fills the whole image.
5. `.cache/gen/arena_tiles/bridge_top.png` - portrait 1024x1536 (2:3). Straight top-down view of an ornate magical bridge running vertically (from the top edge to the bottom edge of the image): white marble deck with triangle-pattern inlay and a central gold triangle emblem, low carved balustrades along the left and right edges with four glowing cyan crystal lanterns on posts near the four corners. The bridge fills the image height and most of the width. MAGENTA BACKGROUND on the left and right of it.
6. `.cache/gen/arena_tiles/plaza_sigil.png` - square 1024x1024. Straight top-down view of a circular ceremonial plaza floor: concentric rings of pale marble paving with gold inlay forming a large triangle sigil inside a circle (three nested triangles and runic dots), slightly worn. Circular, MAGENTA BACKGROUND outside the circle.
7. `.cache/gen/arena_tiles/outer_ground.png` - square 1024x1024, SEAMLESSLY TILEABLE. Top-down dark terrain for OUTSIDE the arena: dark blue-gray rocky ground with patches of dark moss and scattered small pale crystals, low brightness, calm.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["arena_props"] = f"""
These are decoration props placed OUTSIDE the play area around a magical battle arena. Each is a single isolated object, {VIEW}. Same style family as each other.

Images (each square 1024x1024, MAGENTA BACKGROUND):
1. `.cache/gen/arena_props/crystal_cluster.png` - a cluster of tall glowing cyan triangular crystals growing from a small mossy rock, white highlights.
2. `.cache/gen/arena_props/banner_pole.png` - a tall slim gold pole topped with a gold triangle finial, hanging a long swallow-tailed WHITE banner with pale-gold borders and a simple gold triangle sigil (white so it can be recolored), gently waving, on a small marble base.
3. `.cache/gen/arena_props/lantern_pillar.png` - a slender white-marble pillar with gold bands topped by a triangular crystal lantern glowing warm gold-white inside.
4. `.cache/gen/arena_props/obelisk.png` - a tall three-sided marble obelisk with navy enamel and gold triangle runes glowing faint cyan, a small floating gold triangle above its tip.
5. `.cache/gen/arena_props/broken_column.png` - an ancient broken white-marble column with gold capital pieces, ivy and a few small flowers, a fallen fragment at its foot.
6. `.cache/gen/arena_props/bush_flowers.png` - a round dark-teal ornamental bush with small pale-gold and white flowers.
7. `.cache/gen/arena_props/rune_stone.png` - a waist-high standing stone with a carved triangle rune glowing cyan, moss on top.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["vfx_a"] = """
These are VFX textures for magical attack effects (Final-Fantasy-grade beauty). Each image: square 1024x1024, BLACK BACKGROUND, grayscale white glowing shape only, centered, with soft glow, crisp bright core and elegant tapering ends.

Images:
1. `.cache/gen/vfx_a/slash_heavy.png` - a single huge crescent sword-slash arc (about 200 degrees of a circle), thick bright core tapering to razor-thin ends, with 2-3 fainter echo / afterimage arcs trailing inside it, sparks flying off the leading edge.
2. `.cache/gen/vfx_a/cross_slash.png` - two sharp thin diagonal slash streaks crossing in an X, razor-thin ends, bright flash at the crossing point, tiny shards.
3. `.cache/gen/vfx_a/magic_circle.png` - an intricate flat magic circle seen straight from above: outer double ring with runic dots and tick marks (no letters), an inner circle, a large equilateral triangle and a second inverted triangle, small circles at the triangle vertices, fine geometric filigree. Thin crisp lines.
4. `.cache/gen/vfx_a/arcane_orb.png` - a blazing magic meteor orb: bright round core with a swirling energy corona and a short comet tail pointing up-left.
5. `.cache/gen/vfx_a/shock_ring.png` - a thin bright expanding shockwave ring seen straight from above, slightly irregular energetic edge with a soft inner fade.
6. `.cache/gen/vfx_a/light_column.png` - a vertical pillar of holy light: bright narrow core, soft wide glow, faint vertical streaks and small sparkles, fading at top and bottom. Fills most of the image height.
7. `.cache/gen/vfx_a/beam.png` - a horizontal energy beam spanning the full image width (left edge to right edge, seamlessly repeatable horizontally): bright white core line, softer glow band, fine crackling energy filaments along it.
8. `.cache/gen/vfx_a/starburst.png` - a radiant hit flash: bright core with 4 long sharp star spikes and many fine thinner rays.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["vfx_b"] = """
VFX textures for magical effects. Unless stated otherwise each image: square 1024x1024, BLACK BACKGROUND, grayscale white glowing shape only, centered.

Images:
1. `.cache/gen/vfx_b/feather.png` - a single soft glowing angel feather, slightly curved, diagonal.
2. `.cache/gen/vfx_b/arrow_bolt.png` - a glowing magic arrow flying horizontally to the right: sharp triangular arrowhead at the right, thin shaft, long tapering light trail streaming to the left.
3. `.cache/gen/vfx_b/soul_wisp.png` - a small ghostly soul flame / wisp rising upward: round soft head at the bottom, flickering tail going up.
4. `.cache/gen/vfx_b/light_shard.png` - a single sharp triangular crystal shard of light with a bright edge highlight.
5. `.cache/gen/vfx_b/ground_crack.png` - top-down view of glowing ground cracks radiating from the center (lightning-like fissures), bright inner lines, used as an impact decal.
6. `.cache/gen/vfx_b/dust_puff.png` - a soft round cloud puff of dust / smoke, fluffy lobed silhouette, light gray with soft edges.
7. `.cache/gen/vfx_b/splat.png` - a liquid gel splat seen from above: central blob with droplets and splash spikes around it.
8. `.cache/gen/vfx_b/sparkle.png` - a small four-pointed twinkle star with a soft round glow.
9. `.cache/gen/vfx_b/rune_triangle.png` - a glowing equilateral triangle sigil with an inner inverted triangle and three small circles at the corners, fine rune ticks along the edges.
10. `.cache/gen/vfx_b/debris.png` - square, MAGENTA BACKGROUND (this one is in COLOR, not grayscale): a sprite sheet of 9 separate chunks of broken white marble with gold trim and a few dark-cyan crystal fragments, arranged in a 3x3 grid with clear gaps, each chunk centered in its cell, no overlap.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["arena_extra"] = """
More textures for the battle arena floor, seen straight from above (orthographic top-down), painterly premium anime background-art style, evenly lit, calm enough that small characters on top stay readable. Same family as a white-marble / pale-gold / deep-navy / cyan-crystal fantasy world with triangle motifs.

Images:
1. `.cache/gen/arena_extra/path_strip.png` - tall 512x1536 (1:3), SEAMLESSLY TILEABLE VERTICALLY (the top edge continues into the bottom edge). Straight top-down view of an ornate paved road running vertically and filling the full width of the image: pale cream marble slabs in an interlocking triangle pattern, a raised carved marble kerb along the left and right edges with a thin pale-gold inlay line just inside each kerb, slight wear and a little moss in joints. No background visible (the road fills the full image).
2. `.cache/gen/arena_extra/water_surface.png` - square 1024x1024, SEAMLESSLY TILEABLE in both directions. Top-down view of a magical clear river surface: deep navy-teal water with luminous cyan caustic light networks, soft ripples and a few tiny bright sparkles. Painterly anime style.
3. `.cache/gen/arena_extra/tower_base.png` - square 1024x1024. Straight top-down view of a circular ornamental stone platform for a tower to stand on: white marble rings with gold inlay forming a triangle sigil in a circle, small cyan crystal studs at the three triangle corners. Circular, MAGENTA BACKGROUND outside the circle.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["vfx_c"] = """
More VFX textures. Unless stated otherwise each image: square 1024x1024, BLACK BACKGROUND, grayscale white glowing shape only (no colors), centered, nothing touching the edges.

Images:
1. `.cache/gen/vfx_c/spark.png` - a single short bright spark streak (thin elongated lens-shaped glint, horizontal) with a soft glow.
2. `.cache/gen/vfx_c/glow_dot.png` - a soft round glowing light particle: bright small core with a smooth wide radial falloff.
3. `.cache/gen/vfx_c/flare.png` - a big bright impact flash: round blinding core, soft halo and subtle thin horizontal anamorphic streak.
4. `.cache/gen/vfx_c/light_rays.png` - radial god rays: many thin and thick light rays bursting outward from the center in all directions, fading out.
5. `.cache/gen/vfx_c/smoke.png` - a soft billowing smoke cloud, wispy edges, varied density, light gray.
6. `.cache/gen/vfx_c/mist.png` - a swirling wisp of shadow mist / dark magic vapor, curling tendrils, light gray on black.
7. `.cache/gen/vfx_c/blob_shadow.png` - a soft round blurred spot (like a contact shadow seen from above, drawn in white), smooth falloff, slightly flattened ellipse.
8. `.cache/gen/vfx_c/noise_tile.png` - SEAMLESSLY TILEABLE in both directions, filling the whole image (no black border): soft cloudy fractal noise in grayscale with medium detail, evenly distributed mid tones.
9. `.cache/gen/vfx_c/light_pool.png` - a soft round pool of light on the ground seen from above with a faint thin ring near its edge.
After saving, reply with the saved paths and pixel sizes.
"""

# ---- v3：docs/DESIGN_REVIEW_CR.md（§3 全体のアート方針・戦場・タワー、§4 発注仕様）に合わせた作り直し ----
PAL = """Palette for this battlefield (strict): night navy #111829 for darks, desaturated blue-grey cut stone #747F89, dull antique brass #A68A58 for metal, small glowing parts in ice blue #64D8F5. Low saturation overall, broad clean light/shadow planes, fine stone texture only subtle. No bright white marble, no shiny gold, no rainbow colors. The brightest pixels must be only the small glowing crystal/prism parts."""
TVIEW = "seen from a high game camera looking down at about 50 degrees (three-quarter top-down view, exactly the same angle for every building), isolated, full object visible with margin, base footprint at the bottom center, no ground, no cast shadow"

JOBS["v3_tower_side"] = f"""
{PAL}
Tower family rule: the three tower types must be identifiable by their BLACK SILHOUETTE alone. All share the same cut blue-grey stone and dull brass, with small ice-blue glowing prisms/crystals.

Images (MAGENTA BACKGROUND for all):
1. `.cache/gen/v3_tower_side/side_intact.png` - portrait 768x1024. SIDE TOWER: a SLIM tall square-section cut-stone pillar (height about 3x its width) on a small stepped square plinth, brass bands, a small ice-blue prism set in the front face, and at the top a flat brass platform with an EMPTY bracket where a separate sighting device will be attached (leave the top empty). Simple, strong, readable silhouette like a lighthouse-obelisk. {TVIEW}.
2. `.cache/gen/v3_tower_side/side_sight.png` - square 768x768. ONLY the separate sighting device that sits on top of the side tower: a cantilevered brass arm holding a long triangular glowing ice-blue prism lens pointing to the RIGHT, small counterweight on the left, compact. Same camera angle.
3. `.cache/gen/v3_tower_side/side_damaged.png` - portrait 768x1024. Image 1 (use as reference, identical composition, same plinth position) damaged: chipped corners, cracks, one brass band broken, the prism cracked and dim.
4. `.cache/gen/v3_tower_side/side_ruin.png` - landscape 1024x768. Image 1 destroyed: ONLY the stepped plinth remains with a LOW snapped stump (no taller than the plinth height), a few stone blocks and the broken brass top lying beside it. Must be LOW and flat so it never hides small characters behind it.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["v3_tower_center"] = f"""
{PAL}
Tower family rule: the three tower types must be identifiable by their BLACK SILHOUETTE alone. All share the same cut blue-grey stone and dull brass, with small ice-blue glowing parts.

Images (MAGENTA BACKGROUND for all):
1. `.cache/gen/v3_tower_center/center_intact.png` - landscape 1024x768. CENTER TOWER: a LOW and WIDE octagonal stone bastion (width about 1.6x its height), thick brass rim, an open circular brass socket on top in the middle (leave it EMPTY: a separate rotating mechanism will sit there), small ice-blue vents around the rim. Squat, heavy, mechanical. {TVIEW}.
2. `.cache/gen/v3_tower_center/center_rotor.png` - square 768x768. ONLY the separate rapid-fire mechanism that sits in that socket: an exposed brass rotating hub with THREE short arms spaced 120 degrees apart, each arm ending in a small glowing ice-blue crystal emitter, seen from the same camera angle, compact.
3. `.cache/gen/v3_tower_center/center_damaged.png` - landscape 1024x768. Image 1 (use as reference, identical composition) damaged: cracked rim, a missing chunk, dim vents.
4. `.cache/gen/v3_tower_center/center_ruin.png` - landscape 1024x768. Image 1 destroyed: a LOW broken octagonal ring of stone with fallen brass arms inside, flat and low, never taller than a knee.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["v3_tower_main"] = f"""
{PAL}
Images (MAGENTA BACKGROUND for all):
1. `.cache/gen/v3_tower_main/main_intact.png` - landscape 1536x1024. MAIN TOWER: a LOW and WIDE stone citadel (width about 2x its height) on a triangular terraced plinth, broad clean wall planes in blue-grey stone with deep shadows, dull brass roof edges and buttresses, a short stair at the front, and on top an open brass cradle of three prongs with the space above it EMPTY (a separate large floating triangular crystal core will hover there). Majestic but calm. {TVIEW}.
2. `.cache/gen/v3_tower_main/main_damaged.png` - landscape 1536x1024. Image 1 (use as reference, identical composition) damaged: one prong broken, cracked walls, fallen stones on the stair.
3. `.cache/gen/v3_tower_main/main_ruin.png` - landscape 1536x1024. Image 1 destroyed: only the terraced plinth and LOW broken wall stumps with rubble, flat and low.
4. `.cache/gen/v3_tower_main/core_main.png` - square 1024x1024. ONLY the floating core: a large upward-pointing triangular crystal (tetrahedron-like, three-sided) glowing ice blue from within, held by a thin dull-brass triangular frame. Front view, centered.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["v3_arena"] = f"""
{PAL}
These are battlefield textures seen STRAIGHT FROM ABOVE (orthographic top-down, no perspective). They must stay DARK and calm so small characters are the brightest things on screen.

Images:
1. `.cache/gen/v3_arena/ground_soil.png` - square 1024x1024, SEAMLESSLY TILEABLE both directions, opaque. Dark earth with short sparse dark-green undergrowth and a little moss, low brightness (overall value around 25-35%), no large features.
2. `.cache/gen/v3_arena/path_strip.png` - 512x1536 (1:3), SEAMLESSLY TILEABLE VERTICALLY, opaque, filling the full image. A road of large desaturated blue-grey cut stone slabs running vertically, a low dark stone kerb along the left and right edges, a little moss in joints. Medium-dark value.
3. `.cache/gen/v3_arena/water_deep.png` - square 1024x1024, SEAMLESSLY TILEABLE, opaque. Deep dark blue-green river water seen from above with subtle soft ripples and faint light caustics, dark overall.
4. `.cache/gen/v3_arena/riverbank.png` - 1536x512 (3:1), SEAMLESSLY TILEABLE horizontally, opaque, filling the image. Top half: blue-grey cut stone embankment kerb with a thin dull brass trim line; bottom half: dark wet mossy stone steps into dark water.
5. `.cache/gen/v3_arena/bridge_1.png` - 1024x512, MAGENTA BACKGROUND around the bridge. A wide stone bridge running HORIZONTALLY across the image (left edge to right edge), seen from directly above: broad blue-grey stone deck, LOW thin stone rails along the top and bottom edges, and engraved into the deck center ONE single brass inlay stripe across the deck (perpendicular to the walking direction). Plain otherwise.
6. `.cache/gen/v3_arena/bridge_2.png` - same as image 5 (use it as reference, identical bridge) but with TWO parallel engraved brass stripes in the deck center.
7. `.cache/gen/v3_arena/bridge_3.png` - same as image 5 (reference) but with THREE parallel engraved brass stripes.
8. `.cache/gen/v3_arena/tower_base.png` - square 1024x1024. A round stone tower foundation pad seen from above: blue-grey cut stone rings with a dull brass ring, simple. MAGENTA BACKGROUND outside the circle.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["v3_props"] = f"""
{PAL}
Sparse decoration props placed OUTSIDE a battle arena, each a single isolated object {TVIEW}. Keep large dark planes; small and modest.

Images (each square 1024x1024, MAGENTA BACKGROUND):
1. `.cache/gen/v3_props/flag.png` - a tall dark iron pole with a brass triangle finial and a long hanging pennant banner of pale off-white cloth (it will be recolored by the game), with a simple brass triangle crest, gently waving.
2. `.cache/gen/v3_props/balustrade.png` - a short section of broken blue-grey stone balustrade (railing with a few balusters, one broken), low.
3. `.cache/gen/v3_props/stone_lantern.png` - a squat blue-grey stone lantern with a small warm amber light inside, moss on the cap.
4. `.cache/gen/v3_props/backdrop.png` - wide 2560x1440 (16:9), opaque, NOT magenta. Panoramic far background seen from the battlefield: a distant dusk castle silhouette on cliffs along the TOP edge, deep navy and blue-grey valley, cold mist filling the lower middle, sunset colors only in the top sky band; everything far away, hazy and low-contrast so it recedes. Nothing bright in the lower 60%.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["v3_vfx"] = """
VFX textures. Each square 1024x1024, BLACK BACKGROUND, grayscale white glowing shape only, centered, nothing touching the edges.

Images:
1. `.cache/gen/v3_vfx/faction_sigil.png` - a faction crest seen from above for under a unit's feet: a single upward-pointing equilateral triangle outline with a small diamond gem at its center, enclosed in a thin circle, a few short tick marks on the circle. Clean, bold, simple. NOT a triangle subdivided into smaller triangles.
2. `.cache/gen/v3_vfx/sigil_ring.png` - a thin magic ring seen from above: a circle with fine tick marks and three small dots spaced 120 degrees apart, one thin single triangle inscribed. Minimal and elegant.
3. `.cache/gen/v3_vfx/heal_arc.png` - a horizontal thin curved arc of soft light (like a gentle thrown ribbon of light) going from the left edge to the right edge, with tiny leaf-like sparkles along it.
After saving, reply with the saved paths and pixel sizes.
"""

# ---- v4：BATTLE_REVIEW_CR_2（中央塔＝低い二重環＋回転機構、橋の敷居と側面の影） ----
JOBS["v4_center"] = f"""
{PAL}
The CENTER TOWER must be identifiable at a small size by its BLACK SILHOUETTE alone: it is LOW and WIDE, built as TWO CONCENTRIC LOW STONE RINGS (an outer ring wall and a slightly higher inner ring, like a squat double-walled drum), dull brass bands on both ring tops, small ice-blue vents, and in the middle an open round brass socket (leave the socket EMPTY: a separate rotor sits there). Height about 0.45x its width. Clearly different from a slim pillar tower and from a wide triangular citadel. {TVIEW}.

Images (MAGENTA BACKGROUND for all):
1. `.cache/gen/v4_center/center_intact.png` - landscape 1024x768. The tower as described.
2. `.cache/gen/v4_center/center_damaged.png` - landscape 1024x768. Image 1 (use as reference, identical composition) damaged: a section of the outer ring broken, cracks, dim vents.
3. `.cache/gen/v4_center/center_ruin.png` - landscape 1024x768. Image 1 destroyed: only LOW broken ring stubs and rubble, flat.
4. `.cache/gen/v4_center/center_rotor.png` - square 768x768. ONLY the rotor that sits in the socket, seen from the same high camera: a BIG chunky brass hub with THREE long thick arms at 120 degrees, each ending in a bright ice-blue crystal emitter; strong readable silhouette (like a three-bladed turret), filling most of the image.
After saving, reply with the saved paths and pixel sizes.
"""

JOBS["v4_bridge"] = f"""
{PAL}
Images:
1. `.cache/gen/v4_bridge/bridge_sill.png` - wide 1024x256, straight top-down view, MAGENTA BACKGROUND around it: a stone threshold sill for the end of a bridge: one long block of blue-grey cut stone with a slightly raised edge, a thin dull brass inlay line along it, chamfered ends. Fills the width.
2. `.cache/gen/v4_bridge/bridge_side_shadow.png` - wide 1024x256, BLACK BACKGROUND, grayscale only: a soft elongated horizontal shadow band (white = shadow strength), strongest along the top edge and fading softly downward and at both ends, like the shadow a bridge casts on water below its side.
After saving, reply with the saved paths and pixel sizes.
"""


def main() -> None:
    out = sys.argv[1] if len(sys.argv) > 1 else ".cache/prompts_battle"
    os.makedirs(out, exist_ok=True)
    for k, v in JOBS.items():
        with open(os.path.join(out, k + ".md"), "w", encoding="utf-8", newline="\n") as f:
            f.write(HEAD.format(job=k) + v)
    print(" ".join(JOBS))


if __name__ == "__main__":
    main()
