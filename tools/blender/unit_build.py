"""Shared atlas, skin, preview and clip export for the Trinity Siege battle models."""
import argparse
import json
import math
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils import Quaternion
from bpy_extras.object_utils import world_to_camera_view

import build_guardian as guardian
from build_guardian import Posing, Sculpt, interp, linear, rotation, v

ROOT = Path(__file__).resolve().parents[2]
COMMON = {
    "hit": (8, False, None), "hit_heavy": (12, False, None),
    "death": (18, False, None), "spawn": (15, False, None),
    "victory": (84, False, None),
}
WRISTS = {".L": (.442, .15, .79), ".R": (-.442, .13, .79)}


def bone_rig(label, extra=(), humanoid=True):
    arm = bpy.data.objects.new(label + "Rig", bpy.data.armatures.new(label + "Skeleton"))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    specs = [
        ("root", (0, 0, 0), (0, 0, .14), None),
        ("hips", (0, 0, .68), (0, 0, .85), "root"),
        ("spine", (0, 0, .81), (0, 0, .94), "hips"),
        ("chest", (0, 0, .94), (0, 0, 1.11), "spine"),
        ("neck", (0, 0, 1.10), (0, 0, 1.23), "chest"),
        ("head", (0, 0, 1.22), (0, 0, 1.58), "neck"),
        ("hair", (0, -.13, 1.5), (0, -.25, 1.03), "head"),
        ("cape", (0, -.15, 1.08), (0, -.24, .70), "chest"),
        ("cape_tip", (0, -.24, .70), (0, -.30, .32), "cape"),
        ("tabard", (0, .13, .70), (0, .19, .34), "hips"),
    ] if humanoid else []
    if humanoid:
        for side, sign in ((".L", 1), (".R", -1)):
            wrist = WRISTS[side]
            shoulder, elbow = (.239*sign, 0, 1.04), (.352*sign, .035, .89)
            hip, knee, ankle = (.135*sign, 0, .68), (.155*sign, .067, .405), (.167*sign, .012, .113)
            specs.extend([
                ("upper_arm"+side, shoulder, elbow, "chest"),
                ("lower_arm"+side, elbow, wrist, "upper_arm"+side),
                ("hand"+side, wrist, (wrist[0], wrist[1]+.05, wrist[2]-.06), "lower_arm"+side),
                ("upper_leg"+side, hip, knee, "hips"),
                ("lower_leg"+side, knee, ankle, "upper_leg"+side),
                ("foot"+side, ankle, (ankle[0], .15, .054), "lower_leg"+side),
            ])
        for name, side in (("weapon", ".R"), ("shield", ".L")):
            x, f, h = WRISTS[side]
            specs.append((name, (x,f,h), (x,f,h+.35), "hand"+side))
    for name, head, tail, parent in [*specs, *extra]:
        bone = arm.data.edit_bones.new(name)
        bone.head, bone.tail = v(*head), v(*tail)
        if parent:
            bone.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in arm.pose.bones:
        bone.rotation_mode = "QUATERNION"
    return arm


def mix_weight(z, a, b, bottom, top):
    t = min(1, max(0, (z-a)/(b-a)))
    return {bottom:1-t, top:t}


def torso(g, colors, width=1, depth=1):
    sections = [(.61, .165, .112), (.72, .199, .122), (.81, .181, .112),
                (.91, .209, .147), (1.01, .248, .151), (1.095, .179, .113),
                (1.147, .079, .068)]
    def weights(p):
        if p.z < .84:
            return mix_weight(p.z,.68,.84,"hips","spine")
        return mix_weight(p.z,.84,1.04,"spine","chest")
    first = len(g.vertices)
    def cloth_color(i):
        row, col = divmod(i, 12)
        if row == 1:
            return colors[1]
        return colors[0] if col in (0,1,2,3,4,5) else colors[2]
    g.loft([(z,0,0,x*width,f*depth) for z,x,f in sections],
           cloth_color,weights,n=12,caps=False)
    g.heat_patch = (first,len(g.vertices),12)
    g.loft([(1.09,0,0,.079,.074),(1.255,0,.012,.065,.062)],"skin","neck",n=9)


def boot_legs(g, pants, boot, trim, cuff=.28):
    for sign, side in ((1,".L"),(-1,".R")):
        x = .167*sign
        g.sweep([(.135*sign,0,.692,.092,.094),(.147*sign,.023,.53,.085,.078),
                 (.155*sign,.067,.405,.068,.061)],pants,"upper_leg"+side,9)
        g.sweep([(.155*sign,.067,.44,.071,.067),(.162*sign,.050,.34,.065,.064),
                 (x,.012,.12,.066,.068)],pants,"lower_leg"+side,9)
        g.loft([(.10,x,.018,.074,.073),(.16,x,.014,.075,.075),
                (cuff-.035,x,.033,.080,.075),(cuff,x,.035,.089,.077),
                (cuff+.020,x,.035,.088,.075)],
               lambda i: trim if 27 <= i < 36 else boot,"lower_leg"+side,n=9)
        g.loft([(0,x,.079,.078,.122),(.026,x,.083,.090,.133),
                (.057,x,.085,.086,.129),(.091,x,.065,.081,.109),
                (.135,x,.025,.071,.071)],
               lambda i: "darks" if i<18 else boot,"foot"+side,n=9)


def sleeves(g, color, accent, glove="skin", flare=.073, shoulder=.095):
    for s, side in ((1,".L"),(-1,".R")):
        x,f,h = WRISTS[side]
        g.sweep([(.232*s,0,1.055,shoulder,shoulder),
                 (.299*s,.017,.988,shoulder*.88,shoulder*.87),
                 (.352*s,.035,.884,.071,.071)],
                color,"upper_arm"+side,9)
        g.sweep([(.344*s,.027,.897,.073,.069),(.375*s,.060,.864,.064,.067),
                 (x-.023*s,f-.026,h+.018,flare,flare*.90),
                 (x-.008*s,f-.008,h+.008,flare,flare*.91)],
                lambda i: accent if i>=18 else color,"lower_arm"+side,9)
        g.oval((x,f+.015,h-.023),(.051,.055,.069),glove,"hand"+side,9,3)
        g.oval((x-s*.036,f+.038,h-.009),(.023,.035,.033),glove,"hand"+side,7,2)


def face(g, eye_height=1.407, width=1., mask=None):
    # Crown, temples, rounded cheeks and a small chin.
    g.loft([(1.211,0,.036,.046,.051),(1.239,0,.037,.112,.10),
            (1.288,0,.025,.176,.138),(1.365,0,.010,.219,.180),
            (1.454,0,0,.226,.183),(1.536,0,-.012,.201,.170),
            (1.619,0,-.025,.123,.112)],
           "skin","head",n=16,phase=math.pi/16)
    for s in (-1,1):
        x=.098*s*width
        h=eye_height
        outline=[(x-.064,h-.002),(x-.049,h+.028),(x-.015,h+.046),
                 (x+.031,h+.044),(x+.064,h+.025),(x+.049,h-.022),
                 (x+.007,h-.040),(x-.039,h-.029)]
        def eye_panel(points, lift, color):
            surface=[v(a,.192-.99*a*a+lift,b) for a,b in points]
            surface.append(v(x,.193+lift,h))
            g.surface(surface,[(i,(i+1)%len(points),len(points)) for i in range(len(points))],
                      color,"head",smooth=True)
        eye_panel(outline,.004,"ink")
        eye_panel([(x+(a-x)*.85,h+(b-h)*.79-.003) for a,b in outline],.009,"sclera")
        g.oval((x,.205,h),(.033,.010,.038),"iris","head",9,3)
        g.oval((x,.214,h+.002),(.018,.007,.027),"ink","head",7,2)
        g.oval((x-.011,.220,h+.019),(.009,.004,.010),"spark","head",6,2)
        g.oval((.217*s,.012,1.352),(.035,.041,.049),"skin","head",7,3)
        g.sweep([(x-.057,.190, h+.073,.008,.005),(x-.005,.203,h+.082,.012,.007),
                 (x+.053,.186,h+.070,.005,.004)],"hair","head",5)
    if mask:
        mask(g)
    else:
        g.oval((0,.183,1.336),(.022,.036,.030),"skin","head",8,3)
        g.sweep([(-.035,.159,1.284,.004,.004),(0,.171,1.276,.005,.006),
                 (.037,.157,1.289,.004,.004)],"ear","head",5)


def scalp(g, color="hair", exaggerate=1):
    rings = []
    for row in range(6):
        points = []
        for j in range(16):
            a = math.tau*j/16
            limit = 2.46 - 1.43*max(0,math.sin(a))
            t = .015 + (limit-.015)*row/5
            points.append(v(.249*math.sin(t)*math.cos(a)*exaggerate,
                            -.03+.208*math.sin(t)*math.sin(a),
                            1.423+.264*math.cos(t)))
        rings.append(points)
    g.rings(list(reversed(rings)),color,"head",caps=False)


def badge(g, x, f, h, r, bone, color="gem"):
    outline = [(x+r*math.cos(a),h+r*math.sin(a))
               for a in (math.pi/2,math.pi/2+math.tau/3,math.pi/2+2*math.tau/3)]
    g.plate(outline,lambda x,h:f,lambda x,h:f-.022,"gold",bone,.80,"gold_light",.012)
    jewel = [v(x+(a-x)*.63,f+.016,h+(b-h)*.63) for a,b in outline]
    jewel.append(v(x-.006,f+.046,h+.011))
    g.surface(jewel,[(0,1,3),(1,2,3),(2,0,3)],
              lambda i: color if i!=1 else "gem_dark",bone)


def rod(g, a, b, radii, color, bone, sides=8):
    g.sweep([(*a,*radii[0]),(*b,*radii[1])],color,bone,sides)


def cape(g, rows, color, border="gold"):
    """A lined drape spanning the shoulders and swinging on its own bones."""
    rings = []
    for z, depth, width, arc in rows:
        rings.append([v(width*t,depth+arc*t*t,z+.044*t*t)
                      for t in (-1,-.76,-.42,0,.42,.76,1)])
    points = [p for row in rings for p in row]
    back = [p+v(0,.020,0) for p in points]
    n, rows_n = len(rings[0]), len(rings)
    sheet = [(r*n+j,r*n+j+1,(r+1)*n+j+1,(r+1)*n+j)
             for r in range(rows_n-1) for j in range(n-1)]
    m = len(points)
    faces = sheet + [tuple(m+i for i in reversed(f)) for f in sheet]
    seam = list(range(n)) + [r*n+n-1 for r in range(1,rows_n)]
    seam += list(range(m-2,m-n-1,-1)) + [r*n for r in range(rows_n-2,0,-1)]
    faces += [(a,b,b+m,a+m) for a,b in zip(seam,seam[1:]+seam[:1])]
    def tone(i):
        if i >= len(sheet)*2:
            return border
        if i >= len(sheet):
            return "darks"
        return border if i%(n-1) in (0,n-2) else color
    def weight(p):
        if p.z>.78:
            return mix_weight(p.z,.78,1.08,"cape","chest")
        return mix_weight(p.z,.32,.78,"cape_tip","cape")
    g.surface(points+back,faces,tone,weight,smooth=True)


def albedo(label, overrides, folder):
    palette = guardian.PALETTE | overrides
    original, cache = guardian.PALETTE, guardian.CACHE
    guardian.PALETTE, guardian.CACHE = palette, folder
    try:
        img = guardian.atlas()
        img.name = label + "_Albedo"
        return img
    finally:
        guardian.PALETTE, guardian.CACHE = original, cache


def gait(p, frame, duration, distance=.54, run=False):
    cycle = frame%duration/duration
    phase = math.tau*cycle
    stride = distance*.44
    contact = .34 if not run else .28
    dip = interp([(0,0),(.11,-.041),(.25,.016),(.5,0),(.61,-.041),(.75,.016),(1,0)],cycle)
    p.shift("hips",x=.054*math.sin(phase),h=dip-(.090 if run else .034))
    p.rotate("hips",pitch=-13 if run else -1,yaw=6*math.cos(phase))
    p.rotate("chest",pitch=-13 if run else 0,yaw=-7*math.cos(phase))
    for side, off in ((".L",0),(".R",.5)):
        t = (cycle+off)%1
        f = stride*.53-distance*t if t <= contact else interp(
            [(contact,stride*.53-distance*contact),(.51,-stride*.67),
             (.80,stride*.31),(1,stride*.53)],t)
        lift = interp([(0,0),(contact,0),(.57,.17 if run else .124),
                       (.75,.145 if run else .115),(1,0)],t)
        p.leg(side,f=f,h=lift)
        p.rotate("upper_arm"+side,pitch=(29 if run else 15)*math.cos(phase+off*math.tau))
    p.rotate("cape",pitch=14 if run else 5*math.sin(phase-.42),yaw=7*math.cos(phase-.6))
    p.rotate("cape_tip",pitch=12*math.sin(phase-.85))
    p.rotate("hair",roll=5*math.sin(phase-.62))
    p.rotate("tabard",pitch=9+6*math.cos(phase))


def hands(p, side, target, axis=(0,0,1), roll=0):
    sign = 1 if side==".L" else -1
    p.limb("upper_arm"+side,"lower_arm"+side,v(*target),v(sign,-.63,-.57))
    equipment = "shield" if side==".L" else "weapon"
    aim = v(*axis).normalized()
    turn = Quaternion(aim,math.radians(roll)) @ v(0,0,1).rotation_difference(aim)
    for name in ("hand"+side,equipment):
        p.orient(name,turn @ p.rest[name].to_quaternion())


def common_pose(p, name, f, duration, style):
    staff = style in {"healer","wizard"}
    if name=="idle":
        phase=math.tau*f/duration
        p.shift("hips",h=.012*(math.cos(phase)-1))
        p.rotate("chest",pitch=2*math.sin(phase),yaw=3*math.sin(phase))
        p.rotate("head",roll=2*math.sin(phase-.3))
        p.rotate("hair",pitch=3*math.sin(phase-.45))
        p.rotate("cape_tip",pitch=4*math.sin(phase-.65))
        return
    if name in {"hit","hit_heavy"}:
        heavy=name=="hit_heavy"
        a=interp([(0,0),(3 if heavy else 2,1),(duration,0)],f)
        p.shift("chest",f=-(.108 if heavy else .045)*a)
        p.rotate("chest",pitch=(15 if heavy else 7)*a,roll=-5*a)
        p.rotate("head",pitch=(11 if heavy else 5)*a)
        p.rotate("hips",pitch=4*a if style=="assassin" else 0)
        p.rotate("lower_arm.L",pitch=14*a if style=="archer" else 0)
        p.rotate("weapon",pitch=15*a if staff else 5*a,roll=-5*a)
        return
    if name=="death":
        a=interp([(0,0),(3,.10),(9,.68),(14,.95),(18,1)],f)
        p.shift("hips",x=.14*a,f=-.23*a,h=-(.54 if style=="assassin" else .44)*a)
        p.rotate("hips",pitch=56*a,roll=-24*a)
        p.rotate("chest",pitch=-24*a,roll=-18*a)
        p.rotate("head",pitch=-21*a,roll=-13*a)
        p.rotate("upper_arm.L",pitch=-40*a if style=="archer" else -16*a,roll=-30*a)
        p.rotate("upper_arm.R",pitch=36*a,roll=17*a)
        p.rotate("cape",pitch=-28*a)
        p.rotate("cape_tip",pitch=-24*a)
        p.leg(".L",x=.10*a,f=.07*a)
        p.leg(".R",x=-.07*a,f=-.16*a)
        return
    if name=="spawn":
        a=interp([(0,.64),(5,.85),(9,1.05),(15,1)],f)
        p.bones["root"].scale=(1+(1-a)*.32,a,1+(1-a)*.32)
        p.shift("root",h=interp([(0,.14),(5,0),(9,.022),(12,0),(15,0)],f))
        p.rotate("chest",pitch=interp([(0,-12),(5,-23),(9,5),(15,0)],f))
        p.rotate("weapon",pitch=interp([(0,20),(5,-22),(9,9),(15,0)],f))
        p.rotate("cape",pitch=interp([(0,-17),(5,8),(9,29),(15,0)],f))
        return
    if name=="victory":
        a=interp([(0,0),(12,.14),(23,1),(44,.87),(60,.94),(84,0)],f)
        p.shift("hips",h=-.036*a)
        p.rotate("chest",pitch=8*a,yaw=13*a)
        p.rotate("head",pitch=13*a,roll=-7*a)
        p.rotate("upper_arm.L",pitch=-58*a,roll=0 if style=="archer" else 18*a)
        hands(p,".R",(-.442-.06*a,.13,.79+.52*a),(.24*a,.29*a,1))
        p.rotate("cape",pitch=12*a)
        p.rotate("hair",roll=-8*a)


def animate(arm, clips, pose):
    p=Posing(arm)
    actions={}
    arm.animation_data_create()
    for name,(duration,_,_) in clips.items():
        action=bpy.data.actions.new(name)
        arm.animation_data.action=action
        last={}
        for frame in range(duration+1):
            p.reset()
            pose(p,name,frame,duration)
            for bone in arm.pose.bones:
                q=bone.rotation_quaternion
                if bone.name in last and q.dot(last[bone.name])<0:
                    q.negate()
                last[bone.name]=q.copy()
                for prop in ("location","rotation_quaternion","scale"):
                    bone.keyframe_insert(data_path=prop,frame=frame,group=bone.name)
        for curve in action.layers[0].strips[0].channelbag(action.slots[0]).fcurves:
            for key in curve.keyframe_points:
                key.interpolation="LINEAR"
        actions[name]=action
    arm.animation_data.action=None
    p.reset()
    return actions


def preview(folder, arm, mesh, actions, clips, height, draft, renderer):
    scene=bpy.context.scene
    scene.render.engine=renderer
    scene.render.film_transparent=True
    scene.render.image_settings.color_mode="RGBA"
    scene.view_settings.view_transform="Standard"
    scene.eevee.taa_render_samples=4
    studio = scene.display.shading
    studio.light="STUDIO"
    studio.color_type="TEXTURE"
    studio.show_cavity=True
    studio.show_shadows=False
    studio.show_object_outline=True
    faction = mesh.data.materials[1].node_tree.nodes
    faction_texture = next(node for node in faction if node.type=="TEX_IMAGE")
    base_image = faction_texture.image

    def preview_tint(color):
        faction["Faction tint"].inputs[7].default_value=(*linear(color),1)
        if renderer!="BLENDER_WORKBENCH":
            return
        # Workbench samples the active texture directly, without the shader.
        # Bake the preview tint into a disposable copy of the shared atlas.
        old = faction_texture.image
        pixels=np.empty(1024*1024*4,dtype=np.float32)
        base_image.pixels.foreach_get(pixels)
        rgb=np.array([int(color[i:i+2],16)/255 for i in (0,2,4)])
        pixels.reshape(1024,1024,4)[:,:,:3]*=rgb
        image=bpy.data.images.new("Preview team tint",1024,1024,alpha=False)
        image.pixels.foreach_set(pixels)
        image.update()
        faction_texture.image=image
        if old!=base_image:
            bpy.data.images.remove(old)

    preview_tint(guardian.ALLY)
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value=(.34,.40,.53,1)
    bg.inputs["Strength"].default_value=.43
    for name, position, power, color in (
        ("Key",(-3,4,7),450,(1,.89,.78)),("Fill",(4,1,3.8),270,(.72,.83,1)),
        ("Rim",(-1,-3,4.7),254,(.84,.91,1)),
    ):
        light_data=bpy.data.lights.new(name,"AREA")
        light_data.energy,light_data.color,light_data.size=power,color,4
        light=bpy.data.objects.new(name,light_data)
        bpy.context.collection.objects.link(light)
        light.location=v(*position)
        light.rotation_euler=(v(0,0,height*.5)-light.location).to_track_quat("-Z","Y").to_euler()
    cam_data=bpy.data.cameras.new("Review camera")
    cam=bpy.data.objects.new("Review camera",cam_data)
    bpy.context.collection.objects.link(cam)
    scene.camera=cam
    cam_data.sensor_fit="VERTICAL"
    cam_data.lens=cam_data.sensor_height/(2*math.tan(math.radians(13)))
    cam_data.clip_end=120

    def place(azimuth, elevation, distance, center):
        a,e=map(math.radians,(azimuth,elevation))
        cam.location=center+v(math.sin(a)*math.cos(e),math.cos(a)*math.cos(e),math.sin(e))*distance
        target=(center-cam.location).to_track_quat("-Z","Y")
        cam.rotation_euler=target.to_euler()
        bpy.context.view_layer.update()

    def draw(path):
        path.parent.mkdir(parents=True,exist_ok=True)
        scene.render.filepath=str(path)
        bpy.ops.render.render(write_still=True)

    arm.animation_data.action=actions["idle"]
    scene.frame_set(0)
    scene.render.resolution_x=scene.render.resolution_y=352
    center=v(0,0,height*.535)
    cam_data.type="ORTHO"
    cam_data.ortho_scale=height*1.36
    for angle in ((0,90,180,270) if draft else range(0,360,45)):
        place(angle,0,5,center)
        draw(folder/"turntable"/f"{angle:03}.png")
    place(0,89.99,5,center)
    draw(folder/"turntable"/"top.png")
    cam_data.type="PERSP"
    scene.render.resolution_x,scene.render.resolution_y=960,540
    coverage=.08*min(1,height/1.8)
    for angle, team, color in ((20,"front_rose",guardian.ENEMY),(200,"rear_ally",guardian.ALLY)):
        if draft and angle==200:
            continue
        arm.animation_data.action=actions["idle"]
        scene.frame_set(0)
        posed_mesh=mesh.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        place(angle,55,30,center)
        for _ in range(3):
            coords=[world_to_camera_view(scene,cam,vert.co).y for vert in posed_mesh.vertices]
            distance=(cam.location-center).length*(max(coords)-min(coords))/coverage
            place(angle,55,distance,center)
        preview_tint(color)
        for name,(duration,_,impact) in clips.items():
            impacts=impact if isinstance(impact,list) else ([] if impact is None else [impact])
            if draft and not impacts and name not in {"walk","run","move"}:
                continue
            authored = {
                "walk": (4,9,12,18,22,27,30), "run": (4,8,15,19,23),
                "move": (4,11,21,23,31), "spawn": (3,5,9,12),
                "hit": (1,2,5), "hit_heavy": (2,3,8), "death": (3,6,9,13),
            }
            frames = {0,duration,*authored.get(name,(duration//4,duration//2,3*duration//4))}
            for event in impacts:
                frames.update(range(max(0,event-3),min(duration,event+2)+1))
            arm.animation_data.action=actions[name]
            for frame in sorted(frames):
                scene.frame_set(frame)
                draw(folder/f"battle_{team}"/name/f"{frame:03}.png")
    arm.animation_data.action=None


def build(unit, label, model, pose, clips, palette, *, height=1.8, extra=(), humanoid=True):
    parser=argparse.ArgumentParser()
    parser.add_argument("--draft",action="store_true")
    parser.add_argument("--no-preview",action="store_true")
    parser.add_argument("--renderer",default="BLENDER_WORKBENCH",
                        choices=("BLENDER_EEVEE","BLENDER_WORKBENCH"))
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    cache=ROOT/".cache/blender_preview"/unit
    folder=cache/"draft" if args.draft else cache
    folder.mkdir(parents=True,exist_ok=True)
    temporary=ROOT/".cache/blender_tmp"
    temporary.mkdir(parents=True,exist_ok=True)
    bpy.context.preferences.filepaths.temporary_directory=str(temporary)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene=bpy.context.scene
    scene.render.fps=60
    scene.frame_start,scene.frame_end=0,max(clip[0] for clip in clips.values())
    arm=bone_rig(label,extra,humanoid)
    sculpt=Sculpt()
    model(sculpt,not args.draft)
    img=albedo(label,palette,folder)
    mats=[guardian.material(label+"_Albedo",img),
          guardian.material(label+"_Faction",img,linear(guardian.ALLY))]
    mats[1]["ally_srgb"]="#"+guardian.ALLY
    mats[1]["enemy_srgb"]="#"+guardian.ENEMY
    for mat in mats:
        tex=next(n for n in mat.node_tree.nodes if n.type=="TEX_IMAGE")
        mat.node_tree.nodes.active=tex
        tex.select=True
    mesh=sculpt.finish(arm,mats)
    mesh.name,mesh.data.name=label,label+" sculpt"
    mesh.data.uv_layers.active.name="Albedo"
    triangles=len(mesh.data.loop_triangles)
    box=[(min(p[i] for p in sculpt.vertices),max(p[i] for p in sculpt.vertices)) for i in range(3)]
    bounds=(2500,4000) if humanoid else (600,1000)
    print(f"{unit}: {triangles} triangles, {len(arm.data.bones)} bones, bounds {box}",flush=True)
    if not args.draft and not bounds[0]<=triangles<=bounds[1]:
        raise ValueError(f"{triangles} triangles outside {bounds}")
    if any(not math.isclose(sum(w.values()),1,abs_tol=.001) for w in sculpt.weights):
        raise ValueError("Unnormalized skin weight")
    actions=animate(arm,clips,pose)
    if not args.draft:
        out=ROOT/"assets/characters"/unit/"model3d"
        out.mkdir(parents=True,exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        arm.select_set(True)
        mesh.select_set(True)
        bpy.context.view_layer.objects.active=arm
        for name,action in actions.items():
            track=arm.animation_data.nla_tracks.new()
            track.name=name
            track.strips.new(name,0,action).action_slot=action.slots[0]
        bpy.ops.export_scene.gltf(filepath=str(out/(unit+".glb")),use_selection=True,
                                  export_format="GLB",export_yup=True,
                                  export_animation_mode="NLA_TRACKS",export_force_sampling=True,
                                  export_frame_range=False,export_optimize_animation_size=True,
                                  export_extras=True)
        for track in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(track)
        (out/(unit+"_anim.json")).write_text(json.dumps({
            name:{"frames":n,"fps":60,"loop":loop,"impact":impact}
            for name,(n,loop,impact) in clips.items()
        },indent=2)+"\n",encoding="utf-8")
    if not args.no_preview:
        preview(folder,arm,mesh,actions,clips,height,args.draft,args.renderer)
