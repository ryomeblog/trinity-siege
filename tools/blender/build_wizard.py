"""Build the High Wizard in Blender 5.3 (run headless, --factory-startup)."""
import math
from pathlib import Path
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))

from unit_build import (COMMON, badge, boot_legs, build, cape, common_pose, face,
                        gait, hands, interp, mix_weight, rod, scalp, sleeves, torso, v)

CLIPS={"idle":(105,True,None),"walk":(36,True,None),"cast":(38,False,20),
       "attack":(36,False,16),**COMMON}
PALETTE={
    "blue_steel":("302052","6243A7",.35),"darks":("201838","362653",.25),
    "hair":("7966AC","D4C5F5",.38),"hair_glint":("A796D1","F1E4FF",.38),
    "iris":("461685","AC62E3",.42),"gem":("6732A4","DC8DF8",.38),
    "gem_dark":("412285","A25BEB",.36),
}
EXTRA=(
    ("hat",(0,-.05,1.45),(0,-.11,1.82),"head"),
    ("staff_core",(-.467,.15,1.574),(-.467,.15,1.676),"weapon"),
)


def model(g, corrected):
    boot_legs(g,"cream","blue_steel","gold",.31)
    torso(g,("blue_steel","gold","darks"),width=1.04)
    sleeves(g,"blue_steel","cream",flare=.107)
    face(g)
    scalp(g)
    for side in (-1,1):
        for j in range(2):
            x=(.121+j*.075)*side
            g.sweep([(x,-.113-.07*j,1.57,.078,.053),
                     (x*1.23,-.125-.095*j,1.335,.076,.057),
                     (x*1.36,-.174-.076*j,1.145,.066,.047),
                     (x*1.77,-.152-.092*j,1.042,.041,.032),
                     (x*2.09,-.091-.092*j,1.072,.004,.005)],
                    "hair" if j==0 else "hair_glint",
                    lambda p:mix_weight(p.z,1.17,1.52,"hair","head"),6)
        g.sweep([(side*.076,.095,1.574,.065,.037),(side*.145,.175,1.503,.060,.041),
                 (side*.193,.154,1.429,.048,.031),(side*.237,.106,1.396,.032,.017),
                 (side*.269,.088,1.423,.004,.004)],"hair_glint","head",7)
    g.sweep([(-.068,.126,1.567,.084,.037),(-.037,.180,1.534,.074,.039),
             (.006,.216,1.462,.041,.024),(.065,.201,1.415,.004,.006)],
            "hair","head",7)
    # Offset crowned cone and a solid rolled brim. Band back remains visible from above.
    width=.468 if corrected else .405
    hat_sections=[
        (1.511,0,-.035,.168,.147),(1.454,0,-.052,width*.97,.288),
        (1.476,0,-.055,width,.304),(1.512,0,-.056,width*.96,.288),
        (1.556,.009,-.068,.243,.186),(1.602,.024,-.073,.225,.178),
        (1.653,.045,-.090,.186,.149),(1.756,.081,-.116,.132,.115),
        (1.842,.149,-.151,.078,.079),(1.853,.230,-.187,.061,.063),
        (1.790,.314,-.205,.049,.053),(1.722,.380,-.210,.005,.008),
    ]
    hat=[]
    for z,x,f,w,d in hat_sections:
        hat.append([v(x+w*math.cos(a),f+d*math.sin(a),
                      z+.087*(w/width)*math.cos(a)
                      +(.014 if corrected else -.038)*(w/width)*math.sin(a))
                    for a in (math.tau*i/18 for i in range(18))])
    def hat_color(i):
        row=i//18
        if row==1: return "gold_light"
        if row==5: return "faction"
        return "darks" if row==0 else "blue_steel"
    g.rings(hat,hat_color,"hat")
    badge(g,.067,.099,1.655,.102,"hat")
    # Open violet coat, padded rear and broad bands. Lining shows through the split.
    cape(g,[(1.055,-.145,.198,.058),(.88,-.193,.230,.083),(.70,-.224,.241,.094),
            (.496,-.254,.300,.11),(.282,-.28,.339,.13)],"faction_dark")
    for s,side in ((1,".L"),(-1,".R")):
        outline=[(.075*s,.698),(.100*s,.376),(.238*s,.305),(.332*s,.393),(.191*s,.723)]
        g.plate(outline,lambda x,h:.133+(.72-h)*.18,lambda x,h:.111+(.72-h)*.16,
                "blue_steel",lambda p:mix_weight(p.z,.33,.74,"upper_leg"+side,"hips"),
                .84,"gold",.012)
    badge(g,0,.166,.737,.075,"hips","faction_dark")
    badge(g,0,.169,1.008,.092,"chest")
    x,f=-.467,.152
    rod(g,(x,f,.116),(x,f,1.475),((.027,.027),(.035,.031)),"blue_steel","weapon")
    g.loft([(.035,x,f,.005,.005),(.153,x,f,.060,.055),(.206,x,f,.034,.031)],
           "gold","weapon",n=7,smooth=False)
    # Deep orbit cage and visible violet geode.
    h=1.574
    for j in (-1,1):
        r=.161 if corrected else .147
        g.sweep([(x+r*math.cos(a),f+j*.083*math.cos(a),h+r*math.sin(a),.020,.027)
                 for a in (math.tau*i/12 for i in range(13))],"gold_light","weapon",6)
    for j in (-1,1):
        g.sweep([(x,f,h-.163,.036,.038),(x+.125*j,f+.042,h-.084,.035,.032),
                 (x+.155*j,f+.028,h+.026,.025,.031),(x+.121*j,f-.026,h+.071,.003,.006)],
                "gold","weapon",6)
    g.oval((x,f,h),(.108,.102,.113),"gem","staff_core",10,4)
    g.oval((x-.036,f+.088,h+.042),(.024,.017,.033),"spark","staff_core",6,2)
    if corrected:
        badge(g,x,f+.064,h-.131,.059,"weapon")
    g.loft([(h+.113,x,f,.019,.018),(h+.164,x,f,.045,.043),(h+.229,x,f,.004,.005)],
           "gold_light","weapon",n=5,smooth=False)


def pose(p,name,f,duration):
    if name=="walk":
        gait(p,f,duration,distance=.50)
        phase=math.tau*f/duration
        hands(p,".R",(-.452,.13+.061*math.sin(phase),.83+.030*math.cos(phase)),
              (-.03,.04*math.cos(phase),1))
        p.rotate("hat",roll=4*math.sin(phase-.38))
    elif name in ("cast","attack"):
        launch=20 if name=="cast" else 16
        if name=="cast":
            keys=[(0,(0,0,0)),(12,(.22,-.075,-36)),(17,(.23,-.075,-37)),
                  (20,(.20,.210,20)),(24,(.13,.24,36)),(27,(.095,.18,28)),(38,(0,0,0))]
        else:
            keys=[(0,(0,0,0)),(9,(.12,-.070,-24)),(13,(.14,-.072,-25)),
                  (16,(.06,.23,28)),(20,(.025,.22,35)),(36,(0,0,0))]
        lift,reach,angle=interp(keys,f)
        a=math.radians(angle)
        dip=interp([(0,0),(launch,0),(launch+4,.072),(duration,0)],f)
        p.shift("hips",h=-dip)
        p.rotate("chest",pitch=-67*reach,yaw=-52*reach)
        p.rotate("head",pitch=26*lift)
        hand_x=-.442-(.115 if name=="cast" else .060)*min(1,abs(angle)/18)
        hands(p,".R",(hand_x,.13+reach,.79+lift),
              (-.33*min(1,abs(angle)/36),math.sin(a),math.cos(a)))
        hands(p,".L",(.442,.15+reach*.50,.79+lift*.65),(.18,reach,1))
        lag=interp(keys,max(0,f-3))[2]
        p.rotate("hat",pitch=-.26*lag)
        p.rotate("hair",pitch=-.26*lag)
        p.rotate("cape",pitch=-.38*lag)
        p.rotate("cape_tip",pitch=-.5*lag)
        p.leg(".L",f=.28*reach)
        p.leg(".R",f=-.15*reach)
        core=interp([(0,1),(launch-6,.52),(launch-1,1.28),(launch,1.36),
                     (launch+3,.58),(duration,1)],f)
        p.bones["staff_core"].scale=(core,)*3
    else:
        common_pose(p,name,f,duration,"wizard")
        if name=="death":
            scale=interp([(0,1),(3,.06),(18,.06)],f)
            p.bones["staff_core"].scale=(scale,)*3


if __name__=="__main__":
    build("wizard","Wizard",model,pose,CLIPS,PALETTE,extra=EXTRA)
