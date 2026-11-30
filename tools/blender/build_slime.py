"""Build one Legion Slime in Blender 5.3 (run headless, --factory-startup)."""
import math
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))

from unit_build import badge, build, interp, mix_weight, v

HEIGHT=1.015
JUMP_DISTANCE=.502
CLIPS = {"idle":(66,True,None),"move":(32,True,None),"attack":(30,False,12),
         "hit":(8,False,None),"death":(18,False,None),"spawn":(15,False,None)}
PALETTE = {
    "blue_steel":("194C9D","4794EB",.29),"darks":("0D2964","234D90",.33),
    "ink":("111D49","1E3974",.25),"iris":("1477C6","41DAF6",.42),
    "spark":("D1F3FF","F1FAFF",.33),"gold":("BA8539","F9C860",.20),
    "gold_light":("DFA746","FFE387",.24),
    "gem_dark":("CA8C32","F1B955",.24),
    "faction":("C7DCEB","F1FEFF",.19),"faction_dark":("8193AE","C2D9EC",.26),
}
BONES=(
    ("body",(0,0,0),(0,0,.83),None),
    ("face",(0,.235,.49),(0,.235,.77),"body"),
    ("mouth",(0,.462,.287),(0,.462,.38),"face"),
)


def model(g, corrected):
    # Continuous gel surface from the flattened contact patch to off-centre crown.
    foot=.604 if corrected else .552
    profile=[
        (0,0,-.023,.240,.199),(.024,0,-.022,.425,.329),
        (.075,0,-.008,foot*.91,.411),(.165,.005,0,foot,.455),
        (.268,.002,.011,foot*.992,.471),(.388,-.006,.015,foot*.932,.457),
        (.540,-.015,.016,.504,.425),(.700,-.020,.004,.409,.350),
        (.819,-.019,-.009,.296,.263),(.907,-.011,-.028,.167,.169),
        (.967,-.004,-.046,.069,.079),(HEIGHT,.022,-.058,.004,.006),
    ]
    n=20
    def wave(a):
        return .044*math.sin(2*a+.7)+.023*math.cos(3*a-.46)
    sections=[]
    for row,(z,x,forward,w,d) in enumerate(profile):
        points=[]
        for i in range(n):
            a=math.tau*i/n
            r=1+.024*math.cos(a*3+.2)+.015*math.cos(a*5)
            amplitude=1 if row in (4,5) else .40 if row in (3,6) else .07
            # The team band climbs around the back so it stays visible at 55 degrees.
            rear_band=({4:.157,5:.111,6:.049}.get(row,0)*max(0,-math.sin(a))
                       if corrected else 0)
            height=z+wave(a)*amplitude+rear_band if row not in (0,len(profile)-1) else z
            points.append(v(x+w*math.cos(a)*r,forward+d*math.sin(a)*r,height))
        sections.append(points)
    def body_weight(p):
        w=max(0,min(.72,(-p.y-.265)*4.2))*max(0,min(1,(p.z-.14)*5))
        return {"body":1-w,"face":w}
    def tone(i):
        row=i//n
        if row<2:
            return "faction_dark"
        if row<4:
            return "faction"
        return "blue_steel"
    g.rings(sections,tone,body_weight)

    def on_skin(angle,z,lift):
        # Interpolate the actual tessellated surface, including the scalloped band.
        j=(angle%math.tau)*n/math.tau
        col=int(j)%n
        rings=[row[col].lerp(row[(col+1)%n],j-int(j)) for row in sections]
        for a,b in zip(rings,rings[1:]):
            if z<=b.z:
                point=a.lerp(b,max(0,(z-a.z)/(b.z-a.z)))
                return point+v(lift*math.cos(angle),lift*math.sin(angle),0)
        return rings[-1]

    def front_surface(x,z):
        center,forward,w,d=interp([(h,(cx,f,rx,ry)) for h,cx,f,rx,ry in profile],z)
        cos=max(-1,min(1,(x-center)/w))
        return forward+d*math.sqrt(1-cos*cos)*1.02

    def patch(x,z,wide,tall,color,lift,n=12,tilt=0):
        ring=[]
        for i in range(n):
            a=math.tau*i/n
            u,k=math.cos(a)*wide,math.sin(a)*tall
            u,k=u*math.cos(tilt)-k*math.sin(tilt),u*math.sin(tilt)+k*math.cos(tilt)
            ring.append(v(x+u,front_surface(x+u,z+k)+lift,z+k))
        ring.append(v(x,front_surface(x,z)+lift+.009,z))
        g.surface(ring,[(i,(i+1)%n,n) for i in range(n)],color,"face",smooth=True)
    for s in (-1,1):
        x=.178*s
        h=.519+(.008 if s<0 else 0)
        patch(x,h,.105,.142,"ink",.025,n=14,tilt=-.095*s)
        patch(x,h,.084,.119,"darks",.039,n=14,tilt=-.095*s)
        patch(x+.008,h-.066,.045,.045,"iris",.053,n=10)
        patch(x-.023,h+.066,.035,.052,"spark",.053,n=10,tilt=-.38)
    patch(-.210,.737,.061,.123,"spark",.031,n=12,tilt=-.45)
    badge(g,0,front_surface(0,.706)+.025,.709,.087,"face","gold_light")
    if corrected:
        patch(.259,.669,.021,.040,"faction_lit",.027,n=8,tilt=.36)
        for s in (-1,1):
            points=[]
            for a,z in ((-.31,.570),(-.07,.696),(.20,.564),(-.04,.394),(-.05,.558)):
                angle=a if s>0 else math.pi-a
                points.append(on_skin(angle,z,.006 if len(points)<4 else .023))
            g.surface(points,[(i,(i+1)%4,4) for i in range(4)],
                      lambda i:"gold_light" if i in (0,3) else "gold","body")
        ripple=[]
        for a,z in ((3.98,.716),(4.13,.743),(4.38,.737),(4.59,.697),(4.83,.677),
                    (5.05,.691),(4.87,.648),(4.63,.650),(4.40,.685),(4.18,.709)):
            ripple.append(on_skin(a,z,.010))
        g.surface(ripple,[(0,1,9),(1,2,9),(9,2,8),(8,2,3),
                          (8,3,7),(7,3,4),(7,4,6),(6,4,5)],"faction","body")
    # Small closed smile opens into a cavity on the bite frame. The lip is a gel edge.
    g.oval((0,.470,.288),(.102,.028,.038),"ink","mouth",12,4)
    g.oval((0,.493,.283),(.057,.012,.017),"ear","mouth",8,2)
    for s in (-1,1):
        g.loft([(.291,s*.053,.490,.007,.006),(.321,s*.053,.493,.021,.014),
                (.330,s*.053,.480,.016,.009)],
                "bright","mouth",n=5,smooth=False)


def jelly(p, width=1, height=1, depth=1, lift=0, forward=0):
    p.bones["body"].scale=(width,height,depth)
    p.shift("body",f=forward,h=lift)


def pose(p,name,f,duration):
    p.bones["mouth"].scale=(.85,.18,.82)
    if name=="idle":
        wave=math.sin(math.tau*f/duration)
        jelly(p,1-.035*wave,1+.039*wave,1-.021*wave)
        p.shift("face",f=.008*wave,h=.012*wave)
    elif name=="move":
        width,height,depth,lift,progress=interp([
            (0,(1.25,.72,1.22,0,0)),(4,(.85,1.25,.88,.018,.061)),
            (8,(.95,1.10,.93,.103,.24)),(11,(1.0,1.04,.99,.143,.385)),
            (16,(.98,1.12,.96,.110,.607)),(21,(1.18,.83,1.12,0,.761)),
            (23,(1.32,.68,1.28,0,.805)),(28,(1.14,.94,1.09,0,.916)),
            (31,(1.23,.74,1.20,0,.979)),(32,(1.25,.72,1.22,0,1)),
        ],f)
        jelly(p,width,height,depth,lift,JUMP_DISTANCE*(progress-f/duration))
        p.shift("face",h=.025*math.sin(math.tau*(f-3)/32))
        p.rotate("face",pitch=interp([(0,0),(4,-9),(11,-3),(21,9),(27,-4),(32,0)],f))
    elif name=="attack":
        w,h,d,z,reach,bite=interp([
            (0,(1,1,1,0,0,0)),(5,(1.22,.72,1.06,0,-.095,.22)),
            (8,(1.09,.92,1.15,.025,-.045,.70)),(10,(.89,1.19,1.12,.075,.087,1)),
            (12,(1.04,1.06,1.20,.060,.235,.77)),(14,(1.22,.74,1.14,0,.204,.12)),
            (17,(1.21,.78,1.13,0,.156,0)),(23,(.97,1.03,1.01,0,.050,0)),
            (30,(1,1,1,0,0,0)),
        ],f)
        jelly(p,w,h,d,z,reach)
        p.rotate("face",pitch=-18*bite)
        p.shift("face",h=.035*bite,f=.026*bite)
        p.bones["mouth"].scale=(.85+.72*bite,.18+3.58*bite,.82+.10*bite)
        p.shift("mouth",h=.079*bite,f=.082*bite)
    elif name=="hit":
        a=interp([(0,0),(2,1),(4,.69),(8,0)],f)
        jelly(p,1+.15*a,1-.17*a,1+.025*a)
        p.shift("face",f=-.081*a,h=-.044*a)
        p.rotate("face",pitch=-11*a,roll=-9*a)
    elif name=="death":
        a=interp([(0,0),(3,.19),(8,.69),(12,.91),(18,1)],f)
        jelly(p,1+.4*a,1-.65*a,1+.39*a,0,.055*a)
        p.shift("face",h=-.135*a,f=-.05*a)
        p.rotate("face",pitch=13*a,roll=29*a)
        p.bones["mouth"].scale=(.85+.47*a,.18+.37*a,.82)
    elif name=="spawn":
        w,h,d,z=interp([(0,(.82,.59,.83,.20)),(5,(1.18,.85,1.13,0)),
                        (7,(1.21,.80,1.19,0)),(9,(.96,1.05,.97,.034)),
                        (12,(1.10,.94,1.05,0)),(15,(1,1,1,0))],f)
        jelly(p,w,h,d,z)
        p.shift("face",h=interp([(0,.015),(7,-.047),(11,.023),(15,0)],f))


if __name__=="__main__":
    build("slime","Slime",model,pose,CLIPS,PALETTE,height=HEIGHT,extra=BONES,humanoid=False)
