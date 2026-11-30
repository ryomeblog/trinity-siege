"""Build the Ancient Healer in Blender 5.3 (run headless, --factory-startup)."""
import math
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))

from unit_build import (COMMON, badge, boot_legs, build, cape, common_pose, face,
                        gait, hands, interp, mix_weight, rod, scalp, sleeves, torso, v)

CLIPS = {"idle":(108,True,None),"walk":(36,True,None),"heal":(45,False,23),**COMMON}
PALETTE = {
    "hair":("3A685C","A8D8A5",.36), "hair_glint":("5C8E70","CAF1B9",.40),
    "iris":("12635A","55D898",.48), "gem":("078977","5EF5D5",.29),
    "gem_dark":("075E60","31C7AA",.31), "cream":("BBB2BD","FCF0DF",.25),
    "blue_steel":("253661","445684",.22),
}


def model(g, corrected):
    boot_legs(g,"cream","cream","gold",.25)
    torso(g,("cream","gold","blue_steel"))
    sleeves(g,"cream","gold",flare=.109 if corrected else .088)
    face(g)
    scalp(g)
    for sign in (-1,1):
        for j in range(2):
            x=sign*(.094+.109*j)
            depth=-.165-.044*(2-j)
            def hair_weight(p):
                return mix_weight(p.z,1.23,1.57,"hair","head")
            g.sweep([(x*.58,depth+.052,1.63,.060,.044),
                     (x,depth,1.44,.073,.056),
                     (x*1.29,depth-.022,1.19,.084,.063),
                     (x*1.25+sign*.037,depth-.061,.96+.047*j,.065,.048),
                     (x*1.52,depth-.05,.83+.05*j,.040,.031),
                     (x*1.77,depth+.008,.90+.038*j,.004,.006)],
                    "hair_glint" if j==1 else "hair",hair_weight,7)
        g.sweep([(sign*.091,.06,1.65,.061,.048),(sign*.177,.139,1.56,.067,.041),
                 (sign*.207,.152,1.44,.057,.036),(sign*.220,.115,1.30,.047,.033),
                 (sign*.236,.103,1.17,.028,.026),(sign*.176,.161,1.103,.004,.005)],
                "hair","head",7)
        x=sign*.229
        for j in range(5):
            a=math.tau*j/5
            u,w=math.cos(a)*.055,math.sin(a)*.062
            g.sweep([(x,.105,1.452,.012,.012),
                     (x+u,.130,1.452+w,.003,.006)],"cream","head",5)
        g.oval((x,.142,1.452),(.019,.012,.020),"gold_light","head",7,2)
    g.sweep([(.053,.090,1.654,.068,.038),(.039,.162,1.603,.082,.041),
             (.024,.199,1.534,.062,.035),(.002,.216,1.467,.034,.016),
             (-.036,.202,1.442,.003,.004)],"hair_glint","head",8)
    # Solid hood over crown and nape. Scalloped open boundary reveals the face.
    hood=[]
    for row in range(5):
        ring=[]
        for j in range(16):
            a=math.tau*j/16
            front=max(0,math.sin(a))
            t=.015+(2.55-1.55*front)*row/4
            ring.append(v(.29*math.sin(t)*math.cos(a),
                          -.072+.241*math.sin(t)*math.sin(a),
                          1.455+.323*math.cos(t)))
        hood.append(ring)
    inner=[[v(p.x*.944,-p.y*.96,p.z-.012) for p in ring] for ring in hood[-1:]]
    g.rings(list(reversed(hood+inner)),lambda i:"gold" if i<16 else "cream","head",caps=False)
    badge(g,0,.130,1.697,.090,"head")
    # Underskirt and scalloped overskirt with paint zones carried around the body.
    skirts=[]
    for z,x,d,wave in ((.736,.198,.140,0),(.620,.252,.177,.006),
                        (.490,.273,.188,.019),(.354,.329,.236,.029),
                        (.312,.337,.244,.032),(.327,.312,.219,.028)):
        skirts.append([v(x*math.cos(a),d*math.sin(a),
                         z+wave*math.cos(4*a)+.045*math.sin(a))
                       for a in (math.tau*i/16 for i in range(16))])
    def skirt_color(i):
        row,col=divmod(i,16)
        if row==3: return "gold"
        if row>=4: return "blue_steel"
        return "cream" if col in (2,3,4,5,10,11,12,13) else "faction"
    def skirt_weights(p):
        side=".L" if p.x>=0 else ".R"
        amount=min(.44,max(0,(.69-p.z)*1.22))
        return {"hips":1-amount,"upper_leg"+side:amount}
    g.rings(list(reversed(skirts)),lambda i:skirt_color((4-i//16)*16+i%16),
            skirt_weights,caps=False)
    cape(g,[(1.066,-.126,.159,.042),(.90,-.172,.215,.063),(.70,-.210,.235,.072),
            (.50,-.251,.293,.071),(.29,-.285,.334,.080)],"faction_dark")
    outline=[(-.110,.729),(-.119,.414),(0,.346),(.119,.414),(.110,.729)]
    g.plate(outline,lambda x,z:.163+(.73-z)*.29,lambda x,z:.149+(.73-z)*.30,
            "cream","tabard",.82,"gold",.011)
    badge(g,0,.161,.747,.079,"hips")
    badge(g,0,.171,1.010,.068,"chest")
    badge(g,0,.239,.451,.047,"tabard")
    # Deep open halo, triangular prism and wide leaf-shaped gold supports.
    x,f=-.442,.144
    rod(g,(x,f,.123),(x,f,1.563),((.028,.027),(.031,.029)),"gold_light","weapon",9)
    for h, size in ((.19,.053),(.88,.046),(1.50,.061)):
        g.loft([(h-.049,x,f,.032,.026),(h,x,f,size,size*.86),(h+.033,x,f,.028,.025)],
               "gold","weapon",n=8,smooth=False)
    g.loft([(.043,x,f,.003,.003),(.140,x,f,.048,.037),(.181,x,f,.028,.023)],
           "gem","weapon",n=7,smooth=False)
    r=.170 if corrected else .146
    h=1.711
    g.sweep([(x+r*math.cos(a),f,h+r*math.sin(a),.022,.033)
             for a in (math.tau*i/14 for i in range(15))],"gold_light","weapon",7)
    badge(g,x,f+.053,h-.004,.158 if corrected else .126,"weapon")
    badge(g,x,f-.036,h-.004,.126,"weapon")
    for sign in (-1,1):
        g.sweep([(x+.017*sign,f,1.519,.025,.021),(x+.107*sign,f,1.535,.059,.028),
                 (x+.166*sign,f,1.587,.04,.025),(x+.20*sign,f,1.642,.003,.006)],
                "gold","weapon",7)


def pose(p,name,f,duration):
    if name=="walk":
        gait(p,f,duration,distance=.47)
        phase=math.tau*f/duration
        hands(p,".R",(-.442,.14+.044*math.sin(phase),.82+.036*math.cos(phase)),
              (.04,-.09*math.sin(phase),1))
    elif name=="heal":
        pose_keys=[(0,(0,0,0)),(8,(.05,.01,-.04)),(17,(.48,.11,.09)),
                   (21,(.53,.11,.11)),(23,(.50,.21,.17)),(25,(.43,.23,.11)),
                   (34,(.23,.07,.04)),(45,(0,0,0))]
        raise_h,reach,spread=interp(pose_keys,f)
        p.shift("hips",h=.031*raise_h-.031*math.sin(math.pi*f/duration))
        p.rotate("chest",pitch=21*raise_h,yaw=-35*spread)
        p.rotate("head",pitch=25*raise_h,yaw=-38*spread)
        p.rotate("cape",pitch=32*reach)
        p.rotate("hair",pitch=17*interp(pose_keys,max(0,f-3))[1])
        hands(p,".R",(-.442-spread,.13+reach,.79+raise_h),(-spread,.045+reach*1.65,1))
        hands(p,".L",(.442+spread,.15+reach,.79+raise_h*.44),(.38*raise_h,reach,1))
        p.leg(".L",f=.06*reach)
        p.leg(".R",f=-.08*reach)
    else:
        common_pose(p,name,f,duration,"healer")


if __name__=="__main__":
    build("healer","Healer",model,pose,CLIPS,PALETTE)
