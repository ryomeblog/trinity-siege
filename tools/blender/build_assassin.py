"""Build the Dark Assassin in Blender 5.3 (run headless, --factory-startup)."""
import math
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))

from unit_build import (COMMON, WRISTS, badge, boot_legs, build, cape, common_pose,
                        face, gait, hands, interp, rod, sleeves, torso, v)

CLIPS={
    "idle":(60,True,None),"run":(30,True,None),"attack":(22,False,8),
    "tp_out":(15,False,None),"tp_in":(18,False,None),"special":(42,False,18),
    **COMMON,
}
PALETTE={
    "hair":("A28C91","E1CED2",.26),"hair_glint":("B39BA4","F5E5E6",.30),
    "ear":("B36B65","E59883",.30),"iris":("6B132D","F1505D",.59),
    "blue_steel":("1C1929","4A3949",.40),"darks":("171721","342B3C",.34),
    "ink":("15121F","3F2937",.30),"leather":("49252D","925849",.35),
    "faction_dark":("95919B","EFDBDD",.26),
}


def mask(g):
    sections=[(1.227,0,.043,.077,.088),(1.260,0,.057,.150,.117),
              (1.323,0,.034,.207,.153),(1.363,0,.028,.206,.160)]
    rings=[]
    for row,(z,x,f,w,d) in enumerate(sections):
        rings.append([v(x+w*math.cos(a),f+d*math.sin(a),
                        z+(.048*(1-abs(math.cos(a))) if row==3 else 0)*max(0,math.sin(a)))
                      for a in (math.tau*i/14 for i in range(14))])
    g.rings(rings,"blue_steel","head",caps=False)


def model(g, corrected):
    boot_legs(g,"blue_steel","leather","darks",.34)
    torso(g,("darks","leather","blue_steel"),width=1.05,depth=1.13)
    sleeves(g,"blue_steel","leather","darks",flare=.081,shoulder=.109)
    face(g,eye_height=1.423,mask=mask)
    for s,side in ((1,".L"),(-1,".R")):
        badge(g,s*.163,.113,.358,.069,"lower_leg"+side,"blue_steel")
        badge(g,s*.343,.112,.907,.057,"upper_arm"+side,"blue_steel")
        g.sweep([(s*.091,.071,1.611,.074,.043),(s*.178,.140,1.528,.073,.036),
                 (s*.205,.157,1.446,.054,.028),(s*.228,.121,1.363,.034,.020),
                 (s*.169,.151,1.324,.004,.004)],
                "hair_glint","head",7)
    g.sweep([(-.019,.089,1.650,.083,.038),(-.012,.175,1.569,.081,.038),
             (.042,.201,1.482,.061,.026),(.113,.196,1.403,.004,.004)],
            "hair","head",8)
    hood=[]
    for row in range(7):
        ring=[]
        for j in range(18):
            a=math.tau*j/18
            fnt=max(0,math.sin(a))
            t=.015+(2.21-.83*fnt)*row/6
            drift=(1-row/6)
            crown = math.sin(t)*(1-.30*drift) if corrected else math.sin(t)
            ring.append(v(.318*crown*math.cos(a)+.07*drift,
                          -.024+.232*crown*math.sin(a)-.105*drift**3+.021*fnt,
                          1.467+.326*math.cos(t)+(.073*drift**3 if corrected else 0)
                          -.052*abs(math.cos(a))*(row/6)**3))
        hood.append(ring)
    rim=hood[-1]
    inner=[v(p.x*.91,-p.y*.925,p.z-.032) for p in rim]
    hood=list(reversed(hood+[inner]))
    g.rings(hood,lambda i:"faction_dark" if i<18 else "gold" if i<36 else "blue_steel",
            "head",caps=False)
    badge(g,.008,.165,1.603,.084,"head","blue_steel")
    if corrected:
        g.sweep([(-.024,-.074,1.854,.007,.006),(-.021,.006,1.785,.009,.009),
                 (-.016,.113,1.710,.010,.010),(.008,.154,1.645,.011,.010)],
                "gold","head",5)
    g.loft([(1.089,0,0,.207,.139),(1.155,-.017,-.015,.215,.139),
            (1.245,.022,-.017,.142,.120)],"darks","chest",n=12)
    badge(g,.095,.164,1.146,.066,"chest","blue_steel")
    for j in (-1,1):
        g.sweep([(.192*j,.140,1.002,.038,.034),(.043*j,.168,.904,.040,.019),
                 (-.131*j,.137,.802,.036,.026)],"leather","chest",6)
    badge(g,0,.144,.749,.076,"hips","blue_steel")
    cape(g,[(1.10,-.139,.210,.063),(.97,-.223,.268,.074),(.77,-.277,.358,.096),
            (.559,-.334,.376,.104),(.370,-.373,.366,.117)],"faction_dark","darks")
    g.sweep([(-.125,-.15,1.151,.072,.020),(-.231,-.257,1.04,.091,.027),
             (-.345,-.351,.91,.082,.023),(-.486,-.411,.84,.057,.018),
             (-.558,-.453,.87,.005,.004)],"faction","cape",7)
    for s,side in ((1,".L"),(-1,".R")):
        x,f,h=WRISTS[side]
        bone="shield" if s>0 else "weapon"
        rod(g,(x,f,h+.058),(x,f,h-.132),((.029,.029),(.029,.029)),
            "leather",bone,7)
        g.loft([(h-.126,x,f,.088,.040),(h-.099,x,f,.101,.050),
                (h-.076,x,f,.069,.036)],"gold_light",bone,n=7,smooth=False)
        badge(g,x,f+.039,h-.102,.059,bone,"darks")
        # Broad crescent section, with separate bevel tones on every ring.
        reach=.106 if corrected else .076
        blade=[
            (h-.125,0,0,.068,.033),(h-.186,.011,.031,.082,.038),
            (h-.278,.041,.076,.076,.032),(h-.360,.093,.116,.055,.027),
            (h-.424,.155,.134,.031,.018),(h-.454,.213,.143,.003,.003),
        ]
        g.sweep([(x+s*dx,f+df,z,w*reach/.10,d) for z,dx,df,w,d in blade],
                lambda i: "bright" if i%6 in (0,1,5) else "steel",bone,6,smooth=False)


def stance(p, dip=0, fwd=0, yaw=0, pitch=0, spread=0):
    p.shift("hips",f=fwd,h=-.10-dip)
    p.rotate("hips",pitch=11,yaw=yaw*.38)
    p.rotate("chest",pitch=17+pitch,yaw=yaw*.62)
    p.rotate("head",pitch=-16-pitch*.40,yaw=-yaw*.26)
    p.leg(".L",x=.055+.05*spread,f=.095+.07*spread)
    p.leg(".R",x=-.055-.05*spread,f=-.051)
    p.rotate("cape",pitch=-12+pitch*.45,yaw=-yaw*.40)
    p.rotate("cape_tip",pitch=2)
    p.rotate("tabard",pitch=11)


def aim_blade(p,side,target,heading,elevation,roll):
    a,e=map(math.radians,(heading,elevation))
    hands(p,side,target,(-math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),-math.sin(e)),roll)


def pose(p,name,f,duration):
    if name=="run":
        gait(p,f,duration,distance=.83,run=True)
        phase=math.tau*f/duration
        p.rotate("hips",pitch=13,yaw=6*math.cos(phase))
        p.rotate("chest",pitch=18,yaw=-7*math.cos(phase))
        for s,side in ((1,".L"),(-1,".R")):
            swing=s*.105*math.cos(phase)
            aim_blade(p,side,(s*.416,.251+swing,.745+swing*.77),
                      s*(135+17*math.cos(phase)), -13+10*s*math.cos(phase),s*22)
        p.rotate("head",pitch=-19)
        return
    if name in {"attack","special"}:
        special=name=="special"
        if special:
            keys=[(0,(0,0,0,116,-116)),(10,(.092,.01,-18,112,-115)),
                  (15,(.118,.022,-21,114,-118)),(18,(.082,.146,9,-31,27)),
                  (21,(.064,.174,17,5,8)),(25,(.056,.102,12,-28,31)),
                  (32,(.016,.064,3,-62,59)),(42,(0,0,0,116,-116))]
        else:
            keys=[(0,(0,0,0,116,-116)),(4,(.126,0,-27,130,-92)),
                  (6,(.126,.013,-29,113,-106)),(8,(.080,.202,20,4,-111)),
                  (10,(.061,.215,34,-26,-61)),(13,(.048,.136,29,-42,-16)),
                  (17,(.023,.060,13,-49,-28)),(22,(0,0,0,116,-116))]
        dip,reach,yaw,right,left=interp(keys,f)
        stance(p,dip,reach,yaw,64*reach,2*reach)
        pulse=min(1,reach/.15)
        aim_blade(p,".R",(-.44+.27*pulse,.18+.42*pulse,.733+.18*pulse),
                  -right,-43+(75 if special else 58)*pulse,-24)
        aim_blade(p,".L",(.44-(.28 if special else .15)*pulse,.182+.31*pulse,
                          .744+(.21 if special else -.018)*pulse),-left,-47+(38 if special else 25)*pulse,21)
        delayed=interp(keys,max(0,f-3))[1]
        p.rotate("cape",pitch=-12+80*delayed,yaw=-yaw*.51)
        p.rotate("cape_tip",pitch=2+52*delayed,yaw=-yaw*.39)
        return
    if name in {"tp_out","tp_in"}:
        t=f if name=="tp_out" else duration-f
        a=interp([(0,0),(5,.18),(10,.44),(15,1),(18,1)],t)
        stance(p,.17*a,-.14*a,48*a,-10*a)
        p.bones["root"].scale=(1-.94*a,1-.94*a,1-.94*a)
        p.rotate("cape",pitch=16+41*a,yaw=-37*a)
        p.rotate("cape_tip",pitch=12+34*a)
        aim_blade(p,".R",(-.442,.18,.733),-116,-43,-24)
        aim_blade(p,".L",(.442,.182,.744),116,-47,21)
        return
    if name=="idle":
        phase=math.tau*f/duration
        stance(p,.014*math.sin(phase),yaw=4*math.sin(phase))
        aim_blade(p,".R",(-.442,.18,.733),-116,-43,-24)
        aim_blade(p,".L",(.442,.182,.744),116,-47,21)
        p.rotate("cape_tip",pitch=2+6*math.sin(phase-.54))
        return
    common_pose(p,name,f,duration,"assassin")
    if name!="death":
        p.shift("hips",h=-.10)
        p.rotate("chest",pitch=16)
        p.rotate("head",pitch=-11)
        for s,side in ((1,".L"),(-1,".R")):
            p.leg(side,x=s*.055,f=.092 if s>0 else -.048)
    if name=="hit" or name=="hit_heavy":
        a=interp([(0,0),(3 if name=="hit_heavy" else 2,1),(duration,0)],f)
        p.rotate("chest",pitch=16-(15 if name=="hit_heavy" else 7)*a,roll=-6*a)
        p.shift("hips",h=-.10-.035*a)


if __name__=="__main__":
    build("assassin","Assassin",model,pose,CLIPS,PALETTE)
