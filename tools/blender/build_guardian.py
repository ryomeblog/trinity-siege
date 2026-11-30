"""Build the Trinity Siege Guardian with Blender 5.3.

blender -b --factory-startup -P tools/blender/build_guardian.py -- --version 3
Use --review to render only selected poses, --no-preview to export only.
Coordinates in the sculpt are (right on the front sheet, forward, up).
Blender -Y becomes glTF +Z. Use a PI yaw on the instance for Godot -Z.
"""
import argparse
import json
import math
import os
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector
from bpy_extras.object_utils import world_to_camera_view

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/characters/guardian/model3d"
CACHE = ROOT / ".cache/blender_preview/guardian"
FPS = 60
H = 1.80
# Origin motion is supplied by gameplay. The gait is authored at 0.95 units/s.
WALK_CYCLE_DISTANCE = .95 * 36 / FPS
ALLY = "64D8F5"
ENEMY = "FA7891"
CLIPS = {
    "idle": (120, True, None), "walk": (36, True, None),
    "attack": (30, False, 12), "hit": (8, False, None),
    "hit_heavy": (12, False, None), "death": (18, False, None),
    "spawn": (15, False, None), "victory": (84, False, None),
}


def v(x, f, h):
    return Vector((x, -f, h))


def linear(hex_color):
    rgb = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(channel / 12.92 if channel < .04045 else
                 ((channel + .055) / 1.055) ** 2.4 for channel in rgb)


# The painted atlas uses broad strokes for local material finish. Lighting and
# outlines are left to the renderer. Swatches have gutters for mipmapping.
PALETTE = {
    "steel": ("A6ACBF", "E8E3EA", .14),
    "bright": ("C0C4D1", "F4ECE8", .13),
    "blue_steel": ("4C577A", "9BA5BE", .27),
    "darks": ("20253E", "4C5578", .32),
    "gold": ("A16A38", "EDC277", .19),
    "gold_light": ("C5934F", "FFE0A2", .18),
    "leather": ("543648", "9C6850", .23),
    "cream": ("B4B5CF", "F2E7E7", .25),
    "hair": ("AE774A", "EAC896", .52),
    "hair_glint": ("CA9160", "F3D4A5", .42),
    "skin": ("E58E70", "F7C2A4", .34),
    "ear": ("BE7483", "F6AC9B", .28),
    "ink": ("221D3C", "443052", .23),
    "sclera": ("DDDAEB", "FFF4E4", .12),
    "iris": ("0A2E69", "31AFD5", .40),
    "spark": ("F9EEE2", "FFFFFF", .10),
    "gem": ("0B4C7E", "5BE5F4", .30),
    "gem_dark": ("0B3167", "228BB5", .25),
    "faction": ("B2C0CA", "FFFFFF", .16),
    "faction_dark": ("66778F", "CDDDE8", .24),
    "faction_lit": ("D4E5ED", "FFFFFF", .10),
}
SWATCH = {name: i for i, name in enumerate(PALETTE)}
ATLAS_COLUMNS, TILE, GUTTER = 5, 204, 10


def atlas():
    pixels = np.ones((1024, 1024, 4), dtype=np.float32)
    y, x = np.mgrid[0:TILE, 0:TILE] / (TILE-1)
    for name, (low, high, strength) in PALETTE.items():
        col, row = SWATCH[name] % ATLAS_COLUMNS, SWATCH[name] // ATLAS_COLUMNS
        brush = np.clip(.54 + .42 * np.sin((.36 + .67*x + .40*y) * math.pi)
                        + .038 * np.sin(49*x + 21*y)
                        + .028 * np.sin(87*y - 7*x), 0, 1)
        if name in {"steel", "bright", "gold", "gold_light"}:
            brush -= .16 * np.exp(-((x - .4*y - .46) / .045)**2)
        if name in {"hair", "hair_glint"}:
            brush += .12 * np.cos(24*x + 2*np.sin(y*5)) * np.sin(math.pi*y)
        light = np.array(linear(high))
        dark = np.array(linear(low))
        mix = (1.0 - strength * (1.0 - brush))[..., None]
        pixels[row*TILE:(row+1)*TILE, col*TILE:(col+1)*TILE, :3] = dark + (light-dark) * mix
    img = bpy.data.images.new("Guardian_Albedo", 1024, 1024, alpha=False, float_buffer=False)
    # Byte image stores sRGB values.
    rgb = pixels[:, :, :3]
    pixels[:, :, :3] = np.where(rgb <= .0031308, 12.92*rgb, 1.055*rgb**(1/2.4)-.055)
    img.pixels.foreach_set(pixels.ravel())
    img.filepath_raw = str(CACHE / "guardian_albedo.png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


def material(name, img, tint=(1, 1, 1)):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*tint, 1)
    shader.inputs["Roughness"].default_value = .78
    shader.inputs["Specular IOR Level"].default_value = .21
    texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
    texture.image = img
    if tint != (1, 1, 1):
        mix = mat.node_tree.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.name = "Faction tint"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1
        mix.inputs[7].default_value = (*tint, 1)
        mat.node_tree.links.new(texture.outputs["Color"], mix.inputs[6])
        mat.node_tree.links.new(mix.outputs[2], shader.inputs["Base Color"])
    else:
        mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    return mat


class Sculpt:
    def __init__(self):
        self.vertices = []
        self.weights = []
        self.faces = []
        self.surfaces = []
        self.heat_patch = None

    def surface(self, vertices, faces, color, bone, smooth=False, uv=None):
        start = len(self.vertices)
        self.vertices.extend(vertices)
        self.weights.extend({bone: 1.0} if isinstance(bone, str) else bone(p)
                            for p in vertices)
        if uv is None:
            # Planar UV for relief ornaments and profile caps.
            axis = sorted(range(3), key=lambda i: max(p[i] for p in vertices)
                          - min(p[i] for p in vertices), reverse=True)[:2]
            lo = [min(p[i] for p in vertices) for i in axis]
            span = [max(max(p[i] for p in vertices)-a, .001) for i, a in zip(axis, lo)]
            uv = [tuple((p[i]-a)/d for i, a, d in zip(axis, lo, span)) for p in vertices]
        for fi, face in enumerate(faces):
            tone = color(fi) if callable(color) else color
            coords = [uv[i] for i in face]
            if max(p[0] for p in coords) - min(p[0] for p in coords) > .69 and smooth:
                # Cylindrical seam, except on broad planar caps.
                if len(face) < 5 and all(p[0] >= .74 or p[0] <= .26 for p in coords):
                    coords = [(1.0 if u == 0 else u, t) for u, t in coords]
            self.faces.append(tuple(start+i for i in face))
            self.surfaces.append((tone, smooth, coords))

    def rings(self, rings, color, bone, smooth=True, caps=True, wrap=True):
        n = len(rings[0])
        faces = [(r*n+j, r*n+(j+1)%n, (r+1)*n+(j+1)%n, (r+1)*n+j)
                 for r in range(len(rings)-1) for j in range(n if wrap else n-1)]
        if caps:
            faces.extend([tuple(reversed(range(n))),
                          tuple((len(rings)-1)*n+j for j in range(n))])
        uv = [(j/(n if wrap else n-1), r/(len(rings)-1))
              for r in range(len(rings)) for j in range(n)]
        self.surface([p for row in rings for p in row], faces, color, bone, smooth, uv)

    def loft(self, sections, color, bone, n=10, smooth=True, phase=0, caps=True):
        # Each cross-section specifies height, center X/forward, half-width and depth.
        rings = [[v(x + w*math.cos(a), f + d*math.sin(a), h)
                  for a in (phase + math.tau*j/n for j in range(n))]
                 for h, x, f, w, d in sections]
        self.rings(rings, color, bone, smooth, caps=caps)

    def sweep(self, sections, color, bone, n=6, smooth=True):
        # The section normal follows a curved centerline, used on hair and armor.
        centers = [v(*section[:3]) for section in sections]
        rings = []
        for i, (p, (*_, width, depth)) in enumerate(zip(centers, sections)):
            tangent = (centers[min(i+1,len(centers)-1)] - centers[max(0,i-1)]).normalized()
            across = (Vector((1,0,0)) - tangent*tangent.x).normalized()
            if across.length < .2:
                across = tangent.cross(Vector((0,1,0))).normalized()
            side = tangent.cross(across)
            rings.append([p + across*(width*math.cos(a)) + side*(depth*math.sin(a))
                          for a in (math.tau*j/n for j in range(n))])
        self.rings(rings, color, bone, smooth)

    def oval(self, center, size, color, bone, n=10, m=4):
        x, f, h = center
        w, d, tall = size
        rings = [(h+tall*math.sin(a), x, f, w*math.cos(a), d*math.cos(a))
                 for a in (-1.54 + 3.08*i/m for i in range(m+1))]
        self.loft(rings, color, bone, n)

    def plate(self, outline, front, back, color, bone, bevel=.83, edge=None, bevel_depth=.023):
        """A solid beveled plate. Front can vary with local X and height."""
        cx = sum(x for x,h in outline)/len(outline)
        ch = sum(h for x,h in outline)/len(outline)
        rings = []
        for scale, depth in [(1, back), (1, front), (bevel, lambda x,h: front(x,h)+bevel_depth)]:
            rings.append([v(x, depth(x,h), h) for x,h in
                          [(cx+(x-cx)*scale, ch+(h-ch)*scale) for x,h in outline]])
        n = len(outline)
        self.rings(rings, lambda i: (edge or color) if i < 2*n+1 else color,
                   bone, smooth=False)

    def bind_core(self, arm):
        """Heat-bind the continuous undercoat, then retain the corrected plate weights."""
        start, end, ring_size = self.heat_patch
        faces = [tuple(i-start for i in face) for face in self.faces
                 if start <= min(face) and max(face) < end]
        faces += [tuple(range(ring_size-1,-1,-1)),
                  tuple(range(end-start-ring_size,end-start))]
        proxy_mesh = bpy.data.meshes.new("Temporary heat binding proxy")
        proxy_mesh.from_pydata(self.vertices[start:end], [], faces)
        proxy = bpy.data.objects.new("Temporary heat binding proxy",proxy_mesh)
        bpy.context.collection.objects.link(proxy)
        bpy.ops.object.select_all(action="DESELECT")
        arm.select_set(True)
        proxy.select_set(True)
        bpy.context.view_layer.objects.active = arm
        core_bones = {"hips","spine","chest"}
        for b in arm.data.bones:
            b.use_deform = b.name in core_bones
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        for vert in proxy_mesh.vertices:
            heat = {proxy.vertex_groups[g.group].name:g.weight for g in vert.groups
                    if g.weight > .001}
            total = sum(heat.values())
            if total > 0:
                corrected = self.weights[start+vert.index]
                self.weights[start+vert.index] = {
                    key:.6*heat.get(key,0)/total + .4*corrected.get(key,0)
                    for key in core_bones
                }
        for b in arm.data.bones:
            b.use_deform = True
        bpy.data.objects.remove(proxy,do_unlink=True)
        bpy.data.meshes.remove(proxy_mesh)

    def finish(self, arm, mats):
        if self.heat_patch:
            self.bind_core(arm)
        mesh = bpy.data.meshes.new("Guardian armored sculpt")
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        obj = bpy.data.objects.new("Guardian", mesh)
        bpy.context.collection.objects.link(obj)
        for mat in mats:
            mesh.materials.append(mat)
        uv_layer = mesh.uv_layers.new(name="Guardian_Albedo")
        for polygon, (tone, smooth, coords) in zip(mesh.polygons, self.surfaces):
            polygon.use_smooth = smooth
            polygon.material_index = int(tone.startswith("faction"))
            swatch = SWATCH[tone]
            for li, (u,t) in zip(polygon.loop_indices, coords):
                span = TILE - 2*GUTTER
                uv_layer.data[li].uv = (
                    (TILE*(swatch%ATLAS_COLUMNS)+GUTTER+span*u)/1024,
                    (TILE*(swatch//ATLAS_COLUMNS)+GUTTER+span*t)/1024)
        for name in arm.data.bones.keys():
            obj.vertex_groups.new(name=name)
        for i, weights in enumerate(self.weights):
            for name, weight in weights.items():
                if weight > 0:
                    obj.vertex_groups[name].add([i], weight, "REPLACE")
        obj.parent = arm
        modifier = obj.modifiers.new("Skin", "ARMATURE")
        modifier.object = arm
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.select_set(False)
        mesh.calc_loop_triangles()
        print("GUARDIAN TRIANGLES", len(mesh.loop_triangles), flush=True)
        return obj


def skeleton():
    arm = bpy.data.objects.new("GuardianRig", bpy.data.armatures.new("GuardianSkeleton"))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    def add(name, head, tail, parent=None):
        bone = arm.data.edit_bones.new(name)
        bone.head, bone.tail = v(*head), v(*tail)
        if parent:
            bone.parent = arm.data.edit_bones[parent]
        return bone
    add("root",(0,0,0),(0,0,.14))
    add("hips",(0,0,.68),(0,0,.85),"root")
    add("spine",(0,0,.81),(0,0,.94),"hips")
    add("chest",(0,0,.94),(0,0,1.13),"spine")
    add("neck",(0,0,1.12),(0,0,1.25),"chest")
    add("head",(0,0,1.22),(0,0,1.58),"neck")
    add("hair",(-.06,-.13,1.62),(-.11,-.37,1.43),"head")
    add("cape",(0,-.17,1.09),(0,-.25,.72),"chest")
    add("cape_tip",(0,-.25,.72),(0,-.30,.31),"cape")
    add("tabard",(0,.134,.72),(0,.186,.38),"hips")
    for s, suffix in [(1, ".L"), (-1, ".R")]:
        sh = (.269*s,0,1.03)
        elbow = (.347*s,.015 if s < 0 else .065,.85)
        hand = (.435*s,.078 if s < 0 else .207,.71 if s < 0 else .79)
        knuckle = (hand[0]+.025*s,hand[1]+.019,hand[2]-.085)
        add("upper_arm"+suffix,sh,elbow,"chest")
        add("lower_arm"+suffix,elbow,hand,"upper_arm"+suffix)
        add("hand"+suffix,hand,knuckle,"lower_arm"+suffix)
        hip = (.144*s,0,.69)
        knee = (.168*s,.039,.409)
        ankle = (.188*s,.012,.117)
        add("upper_leg"+suffix,hip,knee,"hips")
        add("lower_leg"+suffix,knee,ankle,"upper_leg"+suffix)
        add("foot"+suffix,ankle,(ankle[0],.148,.061),"lower_leg"+suffix)
        if s > 0:
            add("shield", hand, (hand[0],hand[1]+.16,hand[2]),"hand.L")
        else:
            p = v(*hand)
            tip = p + SWORD_AXIS*.64
            add("weapon", hand, (tip.x,-tip.y,tip.z),"hand.R")
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in arm.pose.bones:
        bone.rotation_mode = "QUATERNION"
    arm.show_in_front = True
    arm["walk_cycle_distance"] = WALK_CYCLE_DISTANCE
    return arm


SWORD_AXIS = v(-.42,.43,-.80).normalized()


def face_and_hair(g, version):
    # Anatomical sections use a fuller forehead, cheekbones and a short tapered chin.
    g.loft([(1.194,0,.018,.045,.055),(1.228,0,.038,.116,.102),
            (1.288,0,.034,.186,.135),(1.367,0,.014,.216,.157),
            (1.450,0,.003,.216,.166),(1.532,0,-.008,.194,.160),
            (1.607,0,-.02,.127,.119)],
           "skin","head",n=14,phase=math.pi/14)
    for s in (-1,1):
        g.oval((s*.204,.004,1.345),(.042,.039,.055),"skin","head",7,3)
        g.oval((s*.219,.030,1.345),(.020,.012,.031),"ear","head",6,2)

    def makeup(outline, tone, lift):
        points = [v(x, .176 - 1.42*x*x - .57*(h-1.39)**2 + lift, h)
                  for x,h in outline]
        cx = sum(p.x for p in points)/len(points)
        ch = sum(p.z for p in points)/len(points)
        points.append(v(cx,.177-1.42*cx*cx-.57*(ch-1.39)**2+lift,ch))
        g.surface(points, [(i,(i+1)%len(outline),len(outline))
                           for i in range(len(outline))], tone, "head")

    for s in (-1,1):
        def eye(items, tone, lift):
            makeup([(s*x,h) for x,h in items],tone,lift)
        eye([(.025,1.389),(.057,1.422),(.114,1.440),(.173,1.425),
             (.158,1.394),(.143,1.359),(.101,1.342),(.058,1.348)],"ink",.009)
        eye([(.037,1.386),(.065,1.409),(.111,1.425),(.154,1.415),
             (.150,1.389),(.134,1.363),(.097,1.351),(.061,1.358)],"sclera",.013)
        g.oval((s*.094,.172,1.389),(.033,.012,.032),"iris","head",8,2)
        g.oval((s*.091,.182,1.396),(.015,.008,.024),"ink","head",7,2)
        eye([(.073,1.412),(.080,1.422),(.088,1.413),(.081,1.404)],"spark",.030)
        eye([(.036,1.439),(.086,1.463),(.151,1.471),(.142,1.456),
             (.085,1.453),(.040,1.433)],"ink",.008)
        eye([(.128,1.339),(.166,1.356),(.172,1.339),(.154,1.331)],"ear",.002)
    g.loft([(1.319,0,.163,.014,.010),(1.337,0,.173,.020,.023),
            (1.371,0,.160,.012,.013)],"skin","head",8)
    makeup([(-.032,1.285),(-.009,1.294),(.013,1.294),(.030,1.285),
            (.012,1.288),(-.008,1.288)],"ink",-.007)

    # Scalp cap has a shaped hairline and a low nape.
    scalp = []
    for ring in range(5):
        points = []
        for j in range(16):
            a = math.tau*j/16
            front = max(0, math.sin(a))
            limit = 2.30 - 1.10*front
            t = .02 + (limit-.02)*ring/4
            points.append(v(.239*math.sin(t)*math.cos(a),
                            -.025+.195*math.sin(t)*math.sin(a),
                            1.413+.255*math.cos(t)))
        scalp.append(points)
    g.rings(scalp,"hair","head",caps=False)
    g.loft([(1.143,0,0,.056,.062),(1.258,0,.009,.076,.070)],"skin","neck",n=8,caps=False)
    locks = [
        [(-.08,.040,1.642,.075,.046),(-.139,.139,1.570,.091,.039),
         (-.183,.164,1.467,.076,.032),(-.197,.150,1.372,.040,.023),
         (-.157,.145,1.274,.003,.006)],
        [(.067,.050,1.642,.084,.044),(.149,.141,1.574,.080,.049),
         (.190,.155,1.463,.055,.039),(.204,.132,1.359,.038,.027),
         (.164,.121,1.285,.004,.004)],
        [(.077,.124,1.624,.086,.038),(.028,.189,1.571,.075,.037),
         (-.028,.200,1.509,.057,.027),(-.080,.198,1.465,.032,.018),
         (-.119,.163,1.443,.003,.004)],
        [(.123,.100,1.607,.059,.039),(.110,.181,1.547,.066,.029),
         (.085,.207,1.490,.044,.022),(.043,.200,1.441,.018,.010),
         (.017,.184,1.425,.003,.003)],
        [(-.117,.090,1.599,.050,.026),(-.187,.118,1.521,.060,.036),
         (-.229,.090,1.446,.049,.026),(-.258,.058,1.420,.023,.014),
         (-.279,.035,1.429,.003,.004)],
    ]
    for i, lock in enumerate(locks):
        g.sweep(lock, "hair_glint" if i in (2,3) else "hair", "head", 5)
    def tail_weight(p):
        weight = min(1,max(.12,(p.y + .18)*8))
        return {"hair":weight,"head":1-weight}
    g.oval((-.052,-.150,1.631),(.104,.076,.075),"gem_dark","head",8,2)
    tail_depth = .055 if version >= 2 else 0
    tail = [(-.060,-.178,1.650,.081,.066),(-.100,-.237,1.706,.116,.093),
            (-.137,-.311-tail_depth,1.663,.129,.123),
            (-.177,-.361-tail_depth,1.505,.125,.101),
            (-.205,-.354-tail_depth,1.335,.082,.067),
            (-.224,-.302-tail_depth,1.233,.038,.037),
            (-.183,-.260-tail_depth,1.205,.004,.005)]
    g.sweep(tail,"hair",tail_weight,8)
    for s in (-1,1):
        g.sweep([(-.07+s*.035,-.221,1.687,.055,.047),
                 (-.12+s*.075,-.312-tail_depth,1.653,.057,.065),
                 (-.15+s*.087,-.393-tail_depth,1.508,.053,.069),
                 (-.19+s*.063,-.402-tail_depth,1.384,.039,.043),
                 (-.224+s*.070,-.400-tail_depth,1.278+s*.028,.003,.005)],
                "hair_glint" if s < 0 else "hair",tail_weight,5)
    g.sweep([(-.127,-.204,1.642,.034,.031),(-.241,-.256,1.609,.067,.021),
             (-.312,-.296,1.566,.064,.017),(-.363,-.318,1.493,.025,.007)],
            "faction","hair",6)
    g.sweep([(-.122,-.198,1.643,.030,.026),(-.178,-.252,1.556,.049,.015),
             (-.207,-.311,1.451,.048,.012),(-.254,-.344,1.398,.020,.004)],
            "faction_dark","hair",6)
    # Diadem sits proud of the fringe, with a faceted blue center.
    g.sweep([(-.168,.121,1.579,.020,.016),(-.088,.165,1.607,.019,.018),
             (0,.166,1.620,.022,.016),(.099,.144,1.594,.021,.017),
             (.169,.106,1.555,.018,.013)],"gold","head",6)
    diamond(g,.024,1.597,.079,.090,.183,"head")


def diamond(g,x,h,w,high,f,bone):
    outline = [(x,h-high),(x+w,h+.007),(x,h+high),(x-w,h+.007)]
    front = lambda x,h: f
    g.plate(outline, front, lambda x,h: f-.022, "gold",bone,.81,"gold_light")
    points = [v(x+(a-x)*.69,f+.025,h+(b-h)*.68) for a,b in outline]
    points.append(v(x-.007,f+.056,h+.012))
    g.surface(points,[(i,(i+1)%4,4) for i in range(4)],
              lambda i: ["gem_dark","gem","gem","gem_dark"][i],bone)

def armor(g, version):
    def core_weight(p):
        t = min(1,max(0,(p.z-.86)/.19))
        return {"spine":1-t,"chest":t}
    core_start = len(g.vertices)
    g.loft([(.64,0,0,.161,.112),(.73,0,0,.221,.151),
            (.89,0,0,.204,.143),(1.061,0,0,.260,.159),
            (1.104,0,0,.197,.137)],"darks",core_weight,caps=False)
    g.heat_patch = (core_start,len(g.vertices),10)
    g.loft([(.793,0,.010,.157,.137),(.854,0,.013,.221,.157),
            (.928,0,.016,.266,.170),(1.035,0,.002,.265,.168),
            (1.106,0,-.002,.169,.129)],"steel","chest",n=12)
    # The breastplate ridge and lower band are stepped away from the undercoat.
    g.loft([(.805,0,.002,.168,.137),(.845,0,.006,.216,.164)],
           "blue_steel","spine",n=10,caps=False)
    chest_panel = [(-.205,1.014),(-.132,1.083),(0,1.068),(.132,1.083),
                   (.205,1.014),(.139,.934),(0,.881),(-.139,.934)]
    g.plate(chest_panel,lambda x,h:.174-.60*x*x,lambda x,h:.139-.60*x*x,
            "steel","chest",.80,"blue_steel")
    g.loft([(1.083,0,0,.121,.112),(1.134,0,0,.115,.104),
            (1.157,0,0,.103,.099)],"blue_steel","neck")
    g.loft([(1.144,0,0,.098,.092),(1.161,0,0,.113,.103),(1.172,0,0,.102,.093)],
           "gold","neck",n=10)
    diamond(g,0,1.047,.059,.060,.187,"chest")
    g.loft([(.706,0,0,.224,.154),(.746,0,0,.224,.162),(.767,0,0,.215,.146)],
           "leather","hips",n=10,caps=False)
    diamond(g,0,.737,.049,.045,.160,"hips")

    for s, side in [(1,".L"),(-1,".R")]:
        upper_arm, lower_arm, hand = ["%s%s"%(part,side) for part in
                                      ("upper_arm","lower_arm","hand")]
        upper_leg, lower_leg, foot = ["%s%s"%(part,side) for part in
                                      ("upper_leg","lower_leg","foot")]
        ef, hf, hh = (.065,.207,.79) if s > 0 else (.015,.078,.71)
        g.sweep([(.252*s,0,1.054,.083,.089),(.312*s,ef*.4,.969,.090,.090),
                 (.360*s,ef+.012,.832,.069,.069)],
                "darks",upper_arm,7)
        for z, x, w in [(1.001,.288,.144),(.927,.322,.114)]:
            layer = "gold" if z < .94 else "steel"
            g.loft([(z-.025,x*s,ef*.30,w*.90,w*.98),
                    (z+.002,x*s,ef*.25,w,w*1.08),
                    (z+.059,x*s,ef*.25,w*.72,w*.75),
                    (z+.083,x*s,ef*.20,w*.43,w*.48)],
                   layer,upper_arm,n=8)
        g.sweep([(.345*s,ef,.861,.071,.071),(.371*s,(ef+hf)*.50,(.85+hh)*.50,.090,.080),
                 (.408*s,hf-.025,hh+.029,.073,.065),(.429*s,hf-.006,hh+.003,.060,.060)],
                "steel",lower_arm,8)
        g.sweep([(.407*s,hf-.029,hh+.025,.065,.065),(.422*s,hf-.01,hh+.005,.067,.065)],
                "gold",lower_arm,7)
        g.oval((.450*s,hf+.016,hh-.030),(.071,.070,.076),"darks",hand,7,3)
        g.oval((.470*s,hf+.034,hh-.024),(.040,.065,.052),"blue_steel",hand,7,2)

        g.sweep([(.130*s,-.011,.702,.105,.120),(.153*s,.010,.575,.126,.129),
                 (.165*s,.036,.429,.092,.101),(.173*s,.037,.377,.082,.086)],
                "darks",upper_leg,7)
        for z, x, width in [(.665,.173,.131),(.578,.190,.137)]:
            outline = [(s*(x-width),z+.014),(s*(x+.072),z+.045),
                       (s*(x+width),z-.067),(s*(x+.048),z-.100),
                       (s*(x-width*.85),z-.079)]
            g.plate(outline,lambda x,h:.158-.44*abs(x),lambda x,h:.114-.44*abs(x),
                    "steel",upper_leg,.86,"gold" if z < .64 else "blue_steel")
        g.loft([(.097,.189*s,.006,.076,.087),(.165,.186*s,.004,.089,.103),
                (.258,.182*s,.008,.111,.119),(.373,.174*s,.034,.105,.105),
                (.444,.166*s,.035,.092,.093)],"steel",lower_leg,n=8)
        outline = [(s*.093,.427),(s*.163,.501),(s*.259,.435),(s*.242,.374),
                   (s*.164,.346),(s*.090,.386)]
        g.plate(outline,lambda x,h:.134,lambda x,h:.102,"steel",lower_leg,.75,"gold")
        g.loft([(0,.191*s,.059,.108,.168),(.033,.191*s,.06,.118,.177),
                (.068,.190*s,.06,.113,.168)],"gold",foot,n=9)
        g.loft([(.057,.191*s,.062,.106,.164),(.103,.191*s,.071,.101,.143),
                (.154,.190*s,.033,.087,.117),(.181,.190*s,.018,.077,.091)],
               "steel",foot,n=9)


    cloth(g,version)


def cloth(g, version):
    # Closed cape, with each side coming forward around the hips and a broad
    # tintable center visible from the allied (rear) camera.
    n = 8
    def cape_weights(p):
        t = min(1,max(0,(.87-p.z)/.26))
        return {"cape":1-t,"cape_tip":t}
    rows = []
    for z, width, setback in [(1.089,.232,.153),(.955,.276,.224),
                              (.525,.331,.317),(.282,.366,.396),(.250,.370,.405)]:
        rows.append([(width*u,-setback+.157*abs(u)**2+.019*math.cos(3.4*math.pi*u),
                      z+(.035 if z < .3 else .018)*math.cos(math.pi*u))
                     for u in [-1+2*j/(n-1) for j in range(n)]])
    for offset in (0,.023):
        layer = [[v(x,f+offset,h) for x,f,h in row] for row in rows]
        def cloth_tone(i):
            col = i%(n-1)
            if i//(n-1) == len(rows)-2 or col in (0, n-2):
                return "gold"
            if col in (1, n-3):
                return "gold"
            if 2 <= col <= n-4:
                return "faction" if col%3 else "faction_dark"
            return "cream"
        g.rings(layer,cloth_tone,cape_weights,caps=False,wrap=False)
    border = rows[0] + [r[-1] for r in rows[1:-1]] + rows[-1][::-1] + [r[0] for r in rows[-2:0:-1]]
    g.rings([[v(x,f+offset,h) for x,f,h in border] for offset in (0,.023)],
            "gold",cape_weights,smooth=False,caps=False)
    # Rear clasp is oriented towards the rear.
    points = [(-.069,1.079),(0,.956),(.069,1.079)]
    back_clasp = lambda x,h: -.183 + (h-1.025)*.52
    g.plate(points,lambda x,h:back_clasp(x,h)-.021,back_clasp,
            "gold","cape",.78,bevel_depth=-.012)
    g.surface([v(x,back_clasp(x,h)-.037,h) for x,h in [(-.047,1.067),(0,.984),(.047,1.067)]],
              [(0,1,2)],"gem","cape")
    panel = [(-.112,.725),(-.098,.419),(0,.324),(.098,.419),(.112,.725)]
    g.plate(panel,lambda x,h:.183+(.72-h)*.16,
            lambda x,h:.145+(.72-h)*.16,"gold","tabard",.90)
    cx, cz = 0, .53
    core = [(cx+x*.76,cz+(h-cz)*.88) for x,h in panel]
    g.plate(core,lambda x,h:.205+(.72-h)*.16,
            lambda x,h:.201+(.72-h)*.16,"faction","tabard",.94)
    tri = [(-.051,.424),(.051,.424),(0,.516)]
    g.plate(tri,lambda x,h:.264,lambda x,h:.251,"gold","tabard",.86)
    g.surface([v(-.030,.291,.437),v(.030,.291,.437),v(0,.291,.493)],
              [(0,1,2)],"faction_dark","tabard")


def equipment(g, version):
    # Thick lens-section kite shield with a canted, compound-curved front.
    section_start = len(g.vertices)
    x0, z0 = .500, .767
    width = .267 if version == 1 else .291
    perimeter = [(0,.448),(.56,.371),(1,.247),(.98,-.045),(.79,-.250),
                 (.43,-.386),(0,-.472),(-.43,-.386),(-.79,-.250),
                 (-.98,-.045),(-1,.247),(-.56,.371)]
    def rim(scale, depth):
        return [v(x0+width*x*scale, depth-.082*(x*scale)**2-.038*(z*scale/.47)**2,
                  z0+z*scale) for x,z in perimeter]
    rings = [rim(.93,.231),rim(1,.260),rim(1,.335),rim(.88,.381),
             rim(.71,.386),rim(.37,.401)]
    n = len(perimeter)
    g.rings(rings,lambda i: (
        "darks" if i < n or i == 5*n else
        ("gold" if i//n in (1,2) else ("gold_light" if i//n == 3 else "faction"))),
        "shield",smooth=False)
    # Central ridge and wide blue plate sit above the steel side fields.
    for s in (-1,1):
        panel = [(x0+s*xx,z0+z) for xx,z in
                 [(.063,.307),(.199,.242),(.205,.011),(.171,-.185),(.060,-.327)]]
        g.plate(panel,lambda x,h:.407-.91*(x-x0)**2-.20*(h-z0)**2,
                lambda x,h:.381-.91*(x-x0)**2-.20*(h-z0)**2,
                "steel" if s < 0 else "blue_steel","shield",.92,"blue_steel")
    tri = [(x0-.180,z0-.165),(x0+.180,z0-.165),(x0,z0+.186)]
    g.plate(tri,lambda x,h:.453-.55*(x-x0)**2,lambda x,h:.421-.55*(x-x0)**2,
            "gold_light","shield",.87,"gold")
    tri_in = [(x0-.113,z0-.124),(x0+.113,z0-.124),(x0,z0+.110)]
    g.surface([v(x,.478-.18*(x-x0)**2,h) for x,h in tri_in],[(0,1,2)],
              "faction_dark","shield")
    for h in (.690,.860):
        g.sweep([(.344,.235,h,.029,.025),(.375,.172,h,.029,.024),
                 (.485,.145,h,.028,.024),(.618,.170,h,.028,.024),
                 (.664,.235,h,.028,.024)],"leather","shield",6)
    axis = Quaternion(Vector((0,0,1)), math.radians(-13 if version >= 2 else -8))
    pivot = v(.435,.223,.79)
    for i in range(section_start,len(g.vertices)):
        g.vertices[i] = pivot + axis @ (g.vertices[i]-pivot)

    hand = v(-.450,.100,.683)
    normal = v(0,1,0)
    normal = (normal-SWORD_AXIS*normal.dot(SWORD_AXIS)).normalized()
    across = normal.cross(SWORD_AXIS).normalized()
    def coords(x,t,f):
        return hand + SWORD_AXIS*t + across*x + normal*f
    def slice(t, w, d):
        return [coords(-w,t,0),coords(-.62*w,t,d),coords(.62*w,t,d),coords(w,t,0),
                coords(.62*w,t,-d),coords(-.62*w,t,-d)]
    g.rings([slice(t,w,d) for t,w,d in [
        (.074,.056,.028),(.142,.101,.038),(.454,.089,.031),
        (.538,.069,.019),(.660,.003,.002)]],
        lambda i: "steel" if i%3 == 1 else "bright","weapon",smooth=False)
    for s in (-1,1):
        g.surface([coords(x,t,s*f) for x,t,f in
                   [(-.036,.152,.039),(.036,.152,.039),(.033,.468,.032),
                    (0,.577,.016),(-.033,.468,.032)]],[(0,1,2,3,4)],
                  "gem","weapon")
    g.rings([slice(t,w,d) for t,w,d in [(-.133,.041,.039),(-.10,.052,.053),
                                       (-.077,.034,.035),(.018,.035,.034)]],
            "darks","weapon")
    g.rings([slice(t,w,d) for t,w,d in [(-.142,.010,.015),(-.120,.047,.039),
                                       (-.094,.037,.032)]],"gold","weapon",smooth=False)
    g.rings([slice(t,w,d) for t,w,d in [(.018,.099,.033),(.041,.161,.058),
                                       (.088,.141,.046),(.110,.073,.044)]],
            "gold","weapon",smooth=False)
    for s in (-1,1):
        g.surface([coords(x,t,s*f) for x,t,f in
                   [(0,.023,.055),(.049,.064,.055),(0,.120,.051),
                    (-.049,.064,.055),(0,.067,.076)]],
                  [(0,1,4),(1,2,4),(2,3,4),(3,0,4)],
                  lambda i: "gem" if i in (0,3) else "gem_dark","weapon")

def interp(keys, frame, ease=True):
    for (a, start), (b, end) in zip(keys, keys[1:]):
        if frame <= b:
            t = max(0,(frame-a)/(b-a))
            if ease:
                t = t*t*(3-2*t)
            if isinstance(start, tuple):
                return tuple(x+(y-x)*t for x,y in zip(start,end))
            return start+(end-start)*t
    return keys[-1][1]


def rotation(pitch=0, roll=0, yaw=0):
    return Euler(tuple(math.radians(a) for a in (pitch,roll,yaw)), "XYZ").to_quaternion()


class Posing:
    def __init__(self, arm):
        self.bones = arm.pose.bones
        self.rest = {b.name:b.bone.matrix_local for b in self.bones}
        self.link = {b.name:self.rest[b.parent.name].inverted() @ self.rest[b.name]
                     if b.parent else self.rest[b.name] for b in self.bones}
        self.reset()

    def reset(self):
        for b in self.bones:
            b.location = (0,0,0)
            b.rotation_quaternion = Quaternion()
            b.scale = (1,1,1)

    def base(self, name):
        parent = self.bones[name].parent
        return self.matrix(parent.name) @ self.link[name] if parent else self.link[name]

    def matrix(self, name):
        b = self.bones[name]
        return self.base(name) @ self.transform(b)

    @staticmethod
    def transform(b):
        return Matrix.LocRotScale(b.location,b.rotation_quaternion,b.scale)

    def rotate(self, name, pitch=0, roll=0, yaw=0):
        rest = self.rest[name].to_quaternion()
        self.bones[name].rotation_quaternion = rest.inverted() @ rotation(pitch,roll,yaw) @ rest

    def shift(self, name, x=0, f=0, h=0):
        self.bones[name].location = self.rest[name].to_quaternion().inverted() @ v(x,f,h)

    def orient(self, name, rot):
        self.bones[name].rotation_quaternion = self.base(name).to_quaternion().inverted() @ rot

    def aim(self, name, direction):
        current = self.base(name).to_quaternion()
        axis = current @ Vector((0,1,0))
        self.orient(name, axis.rotation_difference(direction.normalized()) @ current)

    def limb(self, upper, lower, target, pole):
        origin = self.base(upper).translation
        direction = target-origin
        a, b = self.bones[upper].length, self.bones[lower].length
        reach = min(a+b-.0004,max(abs(a-b)+.0004,direction.length))
        direction.normalize()
        projected = (a*a - b*b + reach*reach)/(2*reach)
        normal = (pole - direction*pole.dot(direction)).normalized()
        joint = origin + direction*projected + normal*math.sqrt(max(0,a*a-projected*projected))
        self.aim(upper,joint-origin)
        self.aim(lower,origin+direction*reach-joint)

    def leg(self, side, x=0, f=0, h=0, pitch=0, pole=None):
        foot = "foot"+side
        ankle = self.rest[foot].translation
        self.limb("upper_leg"+side, "lower_leg"+side, ankle+v(x,f,h), v(0,1,0) if pole is None else pole)
        self.orient(foot,rotation(pitch) @ self.rest[foot].to_quaternion())

    def sword(self, target, angle, tilt, roll=0):
        self.limb("upper_arm.R","lower_arm.R",v(*target),v(-.90,-.45,-.26))
        az,el = map(math.radians,(angle,tilt))
        axis = v(math.sin(az)*math.cos(el),math.cos(az)*math.cos(el),math.sin(el))
        delta = Quaternion(axis,math.radians(roll)) @ SWORD_AXIS.rotation_difference(axis)
        for name in ("hand.R","weapon"):
            self.orient(name,delta @ self.rest[name].to_quaternion())


def gait(p, frame):
    for side, offset in [(".L",0),(".R",18)]:
        t = (frame+offset)%36
        follow = WALK_CYCLE_DISTANCE / 36
        # Foot's world X/F are fixed over the 12F contact; root mover cancels -follow.
        forward = (.103-follow*t if t <= 12 else
                   interp([(12,.103-follow*12),(16,-.173),(22,-.174),(29,.043),
                           (34,.101),(36,.103)],t))
        lift = interp([(0,0),(12,0),(16,.036),(22,.111),(25,.126),
                       (31,.061),(36,0)],t)
        pitch = interp([(0,0),(12,0),(17,19),(23,10),(29,-10),(34,-5),(36,0)],t)
        p.leg(side,f=forward,h=max(lift,.23*abs(math.sin(math.radians(pitch)))),pitch=pitch)


def pose(p, name, frame, version):
    p.reset()
    if name == "idle":
        phase = math.tau*frame/120
        beat = math.sin(phase)
        p.shift("hips",x=.008*beat,h=-.012+.008*beat)
        p.rotate("chest",pitch=2*beat,yaw=2.2*beat)
        p.rotate("head",pitch=-1.5*beat,roll=2*math.sin(phase+.6))
        p.rotate("hair",pitch=3*math.sin(phase-.54),roll=2*beat)
        p.rotate("cape_tip",pitch=4*math.sin(phase-.8))
        p.rotate("lower_arm.L",pitch=2*beat)
    elif name == "walk":
        phi = math.tau*frame/36
        dip = interp([(0,-.019),(4,-.045),(10,-.021),(16,-.010),(18,-.019),
                      (22,-.045),(28,-.021),(34,-.010),(36,-.019)],frame)
        p.shift("hips",x=.054*math.sin(phi),h=dip)
        p.rotate("hips",yaw=6*math.cos(phi))
        p.rotate("chest",pitch=6,roll=-4*math.sin(phi),yaw=-12*math.cos(phi))
        p.rotate("head",pitch=-4,roll=3*math.sin(phi),yaw=3*math.cos(phi))
        p.rotate("upper_arm.R",pitch=-12*math.cos(phi),roll=2)
        p.rotate("lower_arm.R",pitch=8*math.cos(phi))
        p.rotate("upper_arm.L",pitch=7*math.cos(phi),roll=-2)
        p.rotate("shield",pitch=3*math.cos(phi),yaw=3*math.sin(phi))
        p.rotate("cape",pitch=7+4*math.sin(phi-.6),roll=5*math.sin(phi-.65))
        p.rotate("cape_tip",pitch=7*math.sin(phi-1.1))
        p.rotate("hair",pitch=7*math.cos(2*phi-.7),roll=8*math.sin(phi-.8))
        p.rotate("tabard",pitch=6*math.sin(phi-.4))
        gait(p,frame)
        return
    elif name == "attack":
        hip = interp([(0,0),(6,-12),(9,-12),(12,10),(17,17),(30,0)],frame)
        chest = interp([(0,0),(6,-13),(9,-13),(12,17),(17,24),(30,0)],frame)
        move = interp([(0,(0,0,0)),(6,(-.048,-.077,-.028)),(9,(-.051,-.077,-.032)),
                       (12,(-.019,.144,-.054)),(17,(.027,.133,-.071)),(30,(0,0,0))],frame)
        p.shift("hips",*move)
        p.rotate("hips",yaw=hip)
        p.rotate("chest",pitch=interp([(0,0),(8,-7),(12,13),(17,17),(30,0)],frame),
                 yaw=chest)
        p.rotate("head",pitch=-5*math.sin(math.pi*frame/30),yaw=-.55*(hip+chest))
        p.rotate("upper_arm.L",roll=-9,yaw=interp([(0,0),(7,15),(12,11),(17,18),(30,0)],frame))
        p.rotate("shield",pitch=interp([(0,0),(8,-10),(12,10),(17,16),(30,0)],frame))
        p.rotate("cape",pitch=interp([(0,0),(7,-6),(11,-9),(16,24),(20,12),(30,0)],frame),
                 yaw=interp([(0,0),(9,-10),(12,-9),(19,24),(30,0)],frame))
        p.rotate("cape_tip", pitch=interp([(0,0),(11,-7),(19,17),(30,0)],frame))
        p.rotate("hair",pitch=interp([(0,0),(10,-9),(14,11),(19,21),(30,0)],frame),
                 yaw=interp([(0,0),(10,-17),(13,-16),(19,27),(30,0)],frame))
        target = interp([(0,(-.435,.078,.71)),(6,(-.566,-.146,1.196)),
                         (9,(-.563,-.155,1.187)),(10,(-.567,-.096,1.160)),
                         (11,(-.520,.160,1.096)),(12,(-.435,.410,.979)),
                         (17,(-.310,.436,.766)),(21,(-.327,.302,.706)),
                         (30,(-.435,.078,.71))],frame)
        # In the strike plane yaw moves 104 degrees across F10–12,
        # then 23 degrees further. The edge pitches down through contact.
        az,el,roll = interp([(0,(-44,-54,0)),(6,(-123,28,9)),(9,(-123,25,9)),
                             (10,(-117,20,8)),(11,(-68,12,-5)),(12,(-13,-1,-12)),
                             (17,(10,-22,-21)),(21,(10,-43,-14)),(30,(-44,-54,0))],
                            frame)
        if version >= 3:
            az += interp([(0,0),(9,0),(10,0),(11,-2),(12,0),(17,0),(30,0)],frame)
            roll -= interp([(0,0),(9,0),(12,23),(17,15),(30,0)],frame)
        if frame not in (0,30):
            p.sword(target,az,el,roll)
        step = interp([(0,(0,0)),(6,(-.041,.043)),(9,(.118,.108)),
                       (12,(.259,0)),(18,(.259,0)),(23,(.127,.098)),(30,(0,0))],frame)
        p.leg(".R",x=0,f=step[0],h=step[1])
        p.leg(".L",f=interp([(0,0),(13,0),(19,.024),(30,0)],frame),
              h=interp([(0,0),(14,0),(19,.028),(30,0)],frame))
        return
    elif name in ("hit","hit_heavy"):
        heavy = name == "hit_heavy"
        peak, end = (3,12) if heavy else (2,8)
        recoil = interp([(0,0),(peak,1),(peak+2,.48),(end,0)],frame)
        p.shift("spine",f=(-.106 if heavy else -.045)*recoil)
        p.rotate("chest",pitch=(-14 if heavy else -7)*recoil,roll=-4*recoil,yaw=8*recoil)
        p.rotate("upper_arm.L",pitch=-21*recoil,roll=9*recoil)
        first = interp([(0,0),(1,1),(peak,.89),(end,0)],frame)
        p.rotate("shield",pitch=(-20 if heavy else -12)*first,yaw=14*first)
        late = interp([(0,0),(peak+1,1),(end,0)],frame)
        p.rotate("head",pitch=-8*late,roll=7*late)
        p.rotate("hair",pitch=17*late,roll=11*late)
        p.rotate("cape_tip",pitch=-16*late)
    elif name == "death":
        fall = interp([(0,0),(3,.13),(9,1),(18,1.12)],frame)
        p.shift("hips",x=-.111*fall,f=-.06*fall,h=-.45*fall)
        p.rotate("hips",pitch=9*fall,roll=22*fall,yaw=10*fall)
        p.rotate("chest",pitch=30*fall,roll=-11*fall,yaw=13*fall)
        p.rotate("head",pitch=28*fall,roll=18*fall)
        p.rotate("upper_arm.L",pitch=-10*fall,roll=13*fall)
        p.rotate("cape",pitch=15*fall,yaw=-15*fall)
        p.rotate("cape_tip",pitch=3*fall)
        p.rotate("tabard",pitch=-69*fall)
        p.rotate("hair",pitch=-23*fall,roll=14*fall)
        if frame:
            p.sword((-.435-.12*fall,.078+.10*fall,.71-.48*fall),-80, -46+30*fall)
            grip = v(.435-.025*fall,.207+.20*fall,.79-.30*fall)
            p.limb("upper_arm.L","lower_arm.L",grip,v(.85,.1,-.65))
            shield_drop = rotation(35*fall,-55*fall,-24*fall)
            for name in ("hand.L","shield"):
                p.orient(name,shield_drop @ p.rest[name].to_quaternion())
        p.leg(".L",f=.074*fall,pole=v(.12*fall,1,.80*fall))
        p.leg(".R",x=-.071*fall,f=-.096*fall,pole=v(-.44*fall,1,1.2*fall))
        return
    elif name == "spawn":
        scale = interp([(0,1),(5,.85),(9,1.05),(12,.982),(15,1)],frame)
        p.bones["root"].scale = (1+(1-scale)*.30,scale,1+(1-scale)*.30)
        # Root's local Y points up. The unit lands at F5.
        p.shift("root",h=interp([(0,.237),(3,.121),(5,0),(15,0)],frame))
        brace = interp([(0,0),(5,1),(9,-.24),(15,0)],frame)
        p.rotate("chest",pitch=11*brace)
        p.rotate("upper_arm.L",pitch=12*brace)
        p.rotate("upper_arm.R",roll=-14*brace)
        p.rotate("cape",pitch=20*brace)
        p.rotate("hair",pitch=interp([(0,-12),(5,21),(9,-12),(15,0)],frame))
        return
    elif name == "victory":
        yay = interp([(0,0),(10,-.28),(25,1),(40,.74),(54,1),(66,.88),(84,0)],frame)
        p.shift("hips",x=-.040*yay,h=-.017*max(0,-yay))
        p.rotate("chest",pitch=-8*yay,roll=-9*yay,yaw=7*yay)
        p.rotate("head",pitch=-10*yay,roll=7*yay,yaw=-8*yay)
        if frame not in (0,84):
            p.sword((-.435-.03*yay,.078-.04*yay,.71+.58*yay),
                    -44-52*yay,-54+131*max(0,yay)+24*min(0,yay),15*yay)
        p.rotate("shield",pitch=-13*yay,roll=11*yay)
        p.rotate("cape_tip",pitch=9*math.sin(frame*.24)*abs(yay))
        p.rotate("hair",pitch=11*math.sin(frame*.24-.6)*abs(yay))
    p.leg(".L")
    p.leg(".R")


def animate(arm, version):
    p = Posing(arm)
    actions = {}
    for name,(duration,_,_) in CLIPS.items():
        action = bpy.data.actions.new(name)
        arm.animation_data_create()
        arm.animation_data.action = action
        last_rotations = {}
        for frame in range(duration+1):
            pose(p,name,frame,version)
            for bone in arm.pose.bones:
                quat = bone.rotation_quaternion
                if bone.name in last_rotations and quat.dot(last_rotations[bone.name]) < 0:
                    quat.negate()
                last_rotations[bone.name] = quat.copy()
                for prop in ("location","rotation_quaternion","scale"):
                    bone.keyframe_insert(data_path=prop,frame=frame,group=bone.name)
        for curve in action.layers[0].strips[0].channelbag(action.slots[0]).fcurves:
            for key in curve.keyframe_points:
                key.interpolation = "LINEAR"
        actions[name] = action
    arm.animation_data.action = None
    p.reset()
    return actions, p


def preview(arm, mesh, actions, p, target, review):
    scene = bpy.context.scene
    renderer = os.environ.get("GUARDIAN_PREVIEW_ENGINE","BLENDER_EEVEE")
    scene.render.engine = renderer
    scene.render.film_transparent = True
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.file_format = "PNG"
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("Studio ambient")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (.34,.40,.53,1)
    bg.inputs["Strength"].default_value = .43
    if renderer == "CYCLES":
        scene.cycles.device = "CPU"
        scene.cycles.samples = 8
        scene.cycles.use_denoising = True
    elif renderer == "BLENDER_WORKBENCH":
        scene.display.shading.light = "STUDIO"
        scene.display.shading.color_type = "TEXTURE"
        scene.display.shading.show_cavity = True
        scene.display.shading.show_shadows = False
        scene.display.shading.show_object_outline = True

    def area(name, pos, energy, color, size):
        data = bpy.data.lights.new(name,"AREA")
        data.energy, data.color, data.shape, data.size = energy,color,"DISK",size
        light = bpy.data.objects.new(name,data)
        bpy.context.collection.objects.link(light)
        light.location = v(*pos)
        light.rotation_euler = (v(0,0,.92)-light.location).to_track_quat("-Z","Y").to_euler()

    area("Ivory key",(-3,4,7),355,(1,.87,.73),4.5)
    area("Cool fill",(4,1,3.8),205,(.67,.81,1),4)
    area("Rear rim",(-1,-3,4.7),235,(.80,.88,1),3.5)
    data = bpy.data.cameras.new("Review camera")
    camera = bpy.data.objects.new("Review camera",data)
    bpy.context.collection.objects.link(camera)
    scene.camera = camera
    data.clip_end = 100
    data.sensor_fit = "VERTICAL"
    data.lens = data.sensor_height/(2*math.tan(math.radians(13)))

    def place(azimuth, elevation, distance, center):
        a,e = map(math.radians,(azimuth,elevation))
        camera.location = center + v(math.sin(a)*math.cos(e),
                                     math.cos(a)*math.cos(e),math.sin(e))*distance
        camera.rotation_euler = (center-camera.location).to_track_quat("-Z","Y").to_euler()
        bpy.context.view_layer.update()

    def draw(path):
        path.parent.mkdir(parents=True,exist_ok=True)
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)

    arm.animation_data.action = None
    p.reset()
    scene.render.resolution_x, scene.render.resolution_y = 448,448
    data.type,data.ortho_scale = "ORTHO",2.17
    for angle in ([0,45,90,135,180,225,270,315] if not review else [0,45,90,180,270]):
        place(angle,0,5,v(0,0,.9))
        draw(target / "turntable" / f"{angle:03}.png")
    if not review:
        for angle in range(15,360,15):
            if angle % 45:
                place(angle,0,5,v(0,0,.9))
                draw(target / "azimuth_checks" / f"{angle:03}.png")
    place(0,90,5,v(0,0,.9))
    draw(target / "turntable" / "top.png")

    data.type = "PERSP"
    scene.render.resolution_x, scene.render.resolution_y = 960,540
    center = v(0,0,.79)
    # Calibrate from projected mesh extents, including equipment, in the rest pose.
    def projected_height():
        values = [world_to_camera_view(scene,camera,p.co).y for p in mesh.data.vertices]
        return max(values)-min(values)
    frames = {
        "idle":(0,30,60,90,120), "walk":(0,4,9,12,18,22,27,30,36),
        "attack":(0,4,6,9,10,11,12,14,17,21,26,30),
        "hit":(0,1,2,4,6,8), "hit_heavy":(0,1,3,6,9,12),
        "death":(0,3,6,9,12,15,18), "spawn":(0,3,5,7,9,12,15),
        "victory":(0,10,18,25,40,54,66,84),
    }
    angles = [20] if review else [20,200]
    for angle in angles:
        place(angle,55,32,center)
        distance = 32*projected_height()/.08
        place(angle,55,distance,center)
        print("GUARDIAN BATTLE COVERAGE", angle, projected_height(), flush=True)
        if angle == 20:
            tint = mesh.data.materials[1].node_tree.nodes["Faction tint"].inputs[7]
            tint.default_value = (*linear(ENEMY),1)
        else:
            tint.default_value = (*linear(ALLY),1)
        for name, samples in frames.items():
            if review and name not in ("walk","attack","death"):
                continue
            arm.animation_data.action = actions[name]
            for frame in samples:
                if review and frame not in (0,6,9,12,17,18,30):
                    continue
                scene.frame_set(frame)
                draw(target / ("battle_front_rose" if angle==20 else "battle_rear_ally") / name / f"{frame:03}.png")


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--version",type=int,choices=(1,2,3),default=3)
    args.add_argument("--review",action="store_true")
    args.add_argument("--no-preview",action="store_true")
    args.add_argument("--no-export",action="store_true")
    options = args.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    CACHE.mkdir(parents=True,exist_ok=True)
    temporary = ROOT / ".cache/blender_tmp"
    temporary.mkdir(parents=True,exist_ok=True)
    bpy.context.preferences.filepaths.temporary_directory = str(temporary)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start = 0
    scene.frame_end = max(n for n,_,_ in CLIPS.values())
    arm = skeleton()
    sculpt = Sculpt()
    for build in (face_and_hair,armor,equipment):
        first = len(sculpt.faces)
        build(sculpt,options.version)
        print(build.__name__,sum(len(face)-2 for face in sculpt.faces[first:]),flush=True)
    img = atlas()
    mats = [material("Guardian_Albedo",img),material("Guardian_Faction",img,linear(ALLY))]
    mats[1]["ally_srgb"] = "#" + ALLY
    mats[1]["enemy_srgb"] = "#" + ENEMY
    mesh = sculpt.finish(arm,mats)
    actions,p = animate(arm,options.version)
    if not options.no_export:
        OUT.mkdir(parents=True,exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        arm.select_set(True)
        mesh.select_set(True)
        bpy.context.view_layer.objects.active = arm
        # One NLA track per clip keeps the clip names and independent F0 origins.
        for name, action in actions.items():
            track = arm.animation_data.nla_tracks.new()
            track.name = name
            strip = track.strips.new(name,0,action)
            strip.action_slot = action.slots[0]
        bpy.ops.export_scene.gltf(filepath=str(OUT/"guardian.glb"),use_selection=True,
                                  export_format="GLB",export_yup=True,
                                  export_animation_mode="NLA_TRACKS",export_force_sampling=True,
                                  export_frame_range=False,export_optimize_animation_size=True,
                                  export_extras=True)
        for track in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(track)
        (OUT/"guardian_anim.json").write_text(json.dumps({
            name:{"frames":frames,"fps":FPS,"loop":loop,"impact":impact}
            for name,(frames,loop,impact) in CLIPS.items()
        },indent=2)+"\n",encoding="utf-8")
    if not options.no_preview:
        target = CACHE / f"v{options.version}" if options.review else CACHE
        preview(arm,mesh,actions,p,target,options.review)


if __name__ == "__main__":
    main()
