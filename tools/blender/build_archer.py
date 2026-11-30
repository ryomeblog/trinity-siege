"""Build the Trident Archer in Blender 5.3 (run headless, --factory-startup)."""
import math
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))

from unit_build import (COMMON, WRISTS, badge, boot_legs, build, cape, common_pose,
                        face, gait, hands, interp, mix_weight, rod, rotation, scalp,
                        sleeves, torso, v)

CLIPS = {"idle":(84,True,None),"walk":(36,True,None),"attack":(29,False,13),
         "triple_shot":(57,False,[13,27,41]),**COMMON}
PALETTE = {
    "hair":("857CA8","D9D3ED",.30),"hair_glint":("A8A0CB","F2E8FF",.36),
    "darks":("17275D","2E4491",.28),"blue_steel":("1B3498","3C70DB",.33),
    "iris":("11357D","249CEC",.52),"cream":("A5AED0","F6F0FE",.24),
    "gem":("064CA9","57CDF7",.30),"gem_dark":("093577","258DDD",.32),
}

BX,BF,BH=WRISTS[".L"]
STRING_BACK=.155
AX=BX-STRING_BACK
EXTRA=(
    ("bowstring",(AX,BF,BH),(AX,BF,BH+.095),"shield"),
    ("arrow",(AX,BF,BH),(AX,BF,BH+.085),"bowstring"),
)


def smile(g):
    g.oval((0,.185,1.338),(.020,.035,.026),"skin","head",7,2)
    g.oval((.008,.170,1.283),(.039,.010,.027),"ink","head",8,3)
    g.oval((.009,.176,1.274),(.027,.009,.010),"ear","head",7,2)


def model(g, corrected):
    boot_legs(g,"skin","cream","blue_steel",.281)
    torso(g,("cream","blue_steel","darks"),width=.96)
    sleeves(g,"cream","blue_steel","darks",flare=.077)
    face(g,mask=smile)
    scalp(g)
    for s in (-1,1):
        g.sweep([(s*.091,.047,1.647,.076,.047),(s*.168,.112,1.591,.076,.041),
                 (s*.202,.137,1.497,.067,.031),(s*.220,.130,1.363,.042,.030),
                 (s*.166,.167,1.297,.004,.004)],"hair_glint","head",7)
    g.sweep([(.067,.085,1.659,.103,.052),(.039,.172,1.591,.092,.040),
             (-.028,.213,1.529,.069,.033),(-.109,.206,1.489,.036,.021),
             (-.168,.175,1.503,.004,.004)],"hair_glint","head",8)
    g.sweep([(.093,.093,1.640,.065,.039),(.128,.172,1.577,.071,.037),
             (.102,.218,1.519,.040,.022),(.052,.209,1.454,.005,.005)],
            "hair","head",7)
    badge(g,-.147,.202,1.552,.055,"head")
    for j in range(3):
        g.sweep([(-.113,-.129,1.606,.064,.044),(-.215-.047*j,-.193-.025*j,1.705,.080,.050),
                 (-.310-.047*j,-.244-.023*j,1.553,.073,.048),
                 (-.384-.037*j,-.274-.027*j,1.371,.060,.046),
                 (-.439-.032*j,-.212-.026*j,1.231,.037,.034),
                 (-.413-.028*j,-.171-.024*j,1.209,.004,.006)],
                "hair_glint" if j==1 else "hair","hair",7)
    for s in (-1,1):
        g.sweep([(-.142,-.129,1.642,.025,.036),(-.154+s*.078,-.145,1.686,.059,.032),
                 (-.155+s*.105,-.151,1.764,.053,.019),(-.152+s*.092,-.14,1.792,.004,.006)],
                "faction","hair",6)
    g.oval((-.148,-.093,1.638),(.043,.037,.038),"blue_steel","head",8,3)
    # Short petal skirt and gold-bordered two-tone mantle.
    for z_start, z_end, w, d, n, color in [
        (.739,.455,.285,.192,14,"blue_steel"),(.765,.584,.255,.163,14,"cream"),
    ]:
        sections=[(z_end,0,0,w,d),(z_end+.026,0,0,w*1.01,d*1.01),
                  ((z_end+z_start)*.5,0,0,w*.86,d*.90),(z_start,0,0,.171,.123)]
        g.loft(sections,lambda i:"gold" if i<n else color,
               lambda p:mix_weight(p.z,.45,.72,"tabard","hips"),n=n,caps=False)
    cape(g,[(1.075,-.13,.191,.060),(.96,-.175,.216,.067),(.77,-.220,.265,.085),
            (.598,-.261,.288,.094),(.414,-.315,.261,.11)],"faction")
    badge(g,0,.163,1.056,.085,"chest")
    badge(g,.010,.174,.741,.064,"hips")
    for s in (-1,1):
        g.sweep([(s*.155,.038,1.083,.077,.045),(s*.236,.052,1.049,.109,.068),
                 (s*.297,.059,.983,.090,.045)],"cream","chest",7)
        badge(g,s*.250,.125,1.044,.049,"chest","faction")
    # Quiver sits across the back, with fletchings clear of the shoulder.
    rod(g,(.098,-.245,.64),(-.211,-.232,1.171),((.058,.055),(.099,.080)),
        "darks","chest",10)
    rod(g,(-.194,-.232,1.143),(-.227,-.232,1.206),((.097,.079),(.105,.084)),
        "gold","chest",10)
    for i in range(3):
        x=-.268+.049*i
        f=-.224-.043*(i%2)
        h=1.329+i*.031
        rod(g,(x+.047,f,1.14),(x,f,h),((.008,.008),)*2,"bright","chest",5)
        g.sweep([(x+.025,f,h-.075,.013,.016),(x+.005,f,h-.042,.030,.015),
                 (x,f,h+.010,.019,.010)],"cream","chest",5)
    # Bow lies in the artist's X/Z plane at rest. The wrist rotates it to aim +Z.
    rod(g,(BX,BF,BH-.112),(BX,BF,BH+.121),((.039,.040),)*2,"blue_steel","shield")
    for sign in (-1,1):
        length=.63 if sign<0 else .70
        thick=1.20 if corrected else 1
        sections=[(BX,BF,BH+sign*.097,.041*thick,.035),
                  (BX+.060,BF,BH+sign*.198,.056*thick,.039),
                  (BX+.102,BF,BH+sign*.327,.072*thick,.039),
                  (BX+.071,BF,BH+sign*.435,.065*thick,.035),
                  (BX-.015,BF,BH+sign*.535,.045*thick,.032),
                  (BX-STRING_BACK,BF,BH+sign*length,.024,.027)]
        g.sweep(sections,lambda i:"gold_light" if i%8 in (0,1,4,5) else "blue_steel",
                "shield",8,smooth=False)
        tip=sections[-1][:3]
        rod(g,tip,(BX-STRING_BACK,BF,BH),((.009,.009),)*2,"gold_light",
            lambda p:{"shield":1.0} if abs(p.z-BH)>.10 else {"bowstring":1.0},5)
    xt=BX-STRING_BACK
    g.loft([(1.365,xt,BF,.029,.034),(1.50,xt,BF,.064,.048),
            (1.69 if corrected else 1.623,xt,BF,.004,.006)],
           "gold_light","shield",6,smooth=False)
    for s in (-1,1):
        g.sweep([(xt+s*.021,BF,1.442,.035,.036),(xt+s*.093,BF,1.491,.038,.028),
                 (xt+s*.105,BF,1.555,.024,.020),(xt+s*.098,BF,1.612,.003,.005)],
                "gold","shield",6,smooth=False)
    badge(g,xt,BF+.048,1.466,.065,"shield")
    # Nocked arrow scales out precisely at the release. Flight is a runtime effect.
    rod(g,(AX,BF,BH),(AX+.502,BF,BH),((.009,.010),)*2,"cream","arrow",6)
    g.sweep([(AX+.472,BF,BH,.025,.021),(AX+.534,BF,BH,.036,.030),
             (AX+.622,BF,BH,.003,.004)],"gold_light","arrow",5,smooth=False)
    for s in (-1,1):
        g.sweep([(AX+.039,BF,BH,.006,.011),(AX+.058,BF,BH+s*.025,.027,.007),
                 (AX+.137,BF,BH,.005,.010)],"bright","arrow",4)


def draw_pose(p,f,name,duration):
    if name=="attack":
        segments=[(0,13),(29, None)]
    else:
        segments=[(0,13),(15,27),(29,41),(57,None)]
    for i,(start,event) in enumerate(segments[:-1]):
        next_start=segments[i+1][0]
        if start<=f<=next_start:
            break
    # The line from the bow tip to the archer's cheek is held F10–12.
    local=f-start
    draw_time=event-start
    final=next_start==duration
    keys=[(0,(0 if i==0 else .89,0)),(draw_time-4,(1,.99)),
          (draw_time-1,(1,1)),(draw_time,(1,1)),
          (draw_time+2,(.89,0))]
    if final:
        keys.append((next_start-start,(0,0)))
    brace,pull=interp(keys,local)
    kicked=interp([(0,0),(draw_time,0),(draw_time+2,1),(draw_time+5,0)],local)
    p.shift("hips",h=-.026*brace)
    p.rotate("chest",yaw=-18*brace,pitch=2*brace)
    p.rotate("head",yaw=13*brace,pitch=-4*brace)
    p.leg(".L",f=.077*brace,h=0)
    p.leg(".R",f=-.066*brace,h=0)
    yaw=-102*brace
    pitch=-7*kicked
    aim=rotation(0,17*brace,0) @ rotation(pitch,0,yaw)
    hands(p,".L",(.442-.362*brace,.15+.164*brace,.79+.27*brace))
    for joint in ("hand.L","shield"):
        p.orient(joint,aim @ p.rest[joint].to_quaternion())
    p.shift("bowstring",x=-.272*pull)
    nock=p.matrix("bowstring").translation
    x,forward,z=nock.x,-nock.y,nock.z
    # During release, the drawing hand continues past the cheek independently of the string.
    right=(-.442*(1-brace)+(x-.035*kicked)*brace,
           .13*(1-brace)+(forward-.31*kicked)*brace,
           .79*(1-brace)+(z+.114*brace*kicked)*brace)
    if local>=draw_time:
        right=(-.442*(1-brace)+.090*brace,.13*(1-brace)-(.19+.06*kicked)*brace,
               .79+.34*brace)
    hands(p,".R",right)
    arrow_size=1 if draw_time-8<=local<draw_time else .002
    p.bones["arrow"].scale=(arrow_size,)*3
    p.rotate("hair",roll=9*brace-12*kicked)
    p.rotate("cape",pitch=8*brace,yaw=-17*brace)
    p.rotate("cape_tip",pitch=12*brace-12*kicked)


def pose(p,name,f,duration):
    p.bones["arrow"].scale=(.002,)*3
    if name in ("attack","triple_shot"):
        draw_pose(p,f,name,duration)
    elif name=="walk":
        gait(p,f,duration,distance=.55)
        phase=math.tau*f/duration
        hands(p,".L",(.438,.18+.07*math.sin(phase),.83+.029*math.cos(phase)),
              (.31,-.054*math.cos(phase),1),-14)
        p.rotate("hair",yaw=10*math.sin(phase-.3),roll=7*math.cos(phase-.75))
    else:
        common_pose(p,name,f,duration,"archer")
        if name=="victory":
            a=interp([(0,0),(15,.27),(31,1),(61,.87),(84,0)],f)
            hands(p,".L",(.442-.03*a,.15+.23*a,.79+.35*a),(.75*a,.10*a,1))
        if name=="death":
            a=interp([(0,0),(9,.65),(18,1)],f)
            p.rotate("shield",pitch=26*a,roll=40*a)


if __name__=="__main__":
    build("archer","Archer",model,pose,CLIPS,PALETTE,extra=EXTRA)
