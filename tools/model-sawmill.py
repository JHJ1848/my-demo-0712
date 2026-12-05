"""Generate the named, editable Forma parts for the sawmill (metres, Z up)."""
from pathlib import Path
from math import atan, cos, degrees, hypot, pi, sin
import random

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets/source/blender/sawmill"
SRC.mkdir(parents=True, exist_ok=True)
rng = random.Random(427)
parts = []
colors = dict(
    earth="907946", moss="929348", grass="747e3e", rock="948870", pale="b3a58b",
    darkstone="716857", mortar="796951", lime="e1c899", ochre="cfac77", glass="354247",
    oak="906033", beam="705036", honey="b88242", trim="c79452", pitch="47392f",
    bark="805337", bark2="996541", grain="a57645", sap="d6aa69", end="bc8a51",
    tile="516f86", clay="668497", rust="445e73", ridge="8195a0", brick="ae6046",
    brick2="925440", soot="433934", iron="465050", steel="9da3a1", bright="c6c8ae",
    brass="bc8d4e", engine="516a63", bands="505653", belt="584331")


def vec(values):
    return ",".join(f"{v:.5f}" for v in values)


def part(name, shape, pos, mat, rot=(0, 0, 0)):
    rgb = tuple(int(colors[mat][i:i+2], 16) / 255 for i in (0, 2, 4))
    metal = 0.52 if mat in ("iron", "steel", "bright", "bands", "brass") else 0
    parts.append(f'{name}_{len(parts):03d} = {shape} | rot({vec(rot)}) | move({vec(pos)}) | mat("{mat}",color=({vec(rgb)}),metallic={metal},roughness=0.68)')


def box(name, pos, size, mat, bevel=.025, rot=(0, 0, 0)):
    shape = f"box({vec(size)})"
    if bevel:
        shape += f" | bevel(all,{min(bevel, min(size)*.28):.5f})"
    part(name, shape, pos, mat, rot)


def cyl(name, pos, radius, length, mat, axis="z", segs=24):
    part(name, f"cyl({radius:.5f},{length:.5f},segs={segs})", pos, mat,
         {"x": (0, 90, 0), "y": (90, 0, 0), "z": (0, 0, 0)}[axis])


def rim(name, pos, outer, inner, depth, mat, axis="y"):
    part(name, f"pipe({outer:.5f},{inner:.5f},{depth:.5f},segs=40)", pos, mat,
         (90, 0, 0) if axis == "y" else (0, 90, 0))


def beam(name, p, q, width, mat):
    dx, dy, dz = (b-a for a, b in zip(p, q))
    from math import atan2
    length = hypot(dx, dy, dz)
    box(name, tuple((a+b)/2 for a,b in zip(p,q)), (length,width,width), mat, .02,
        (0, -degrees(atan2(dz,hypot(dx,dy))), degrees(atan2(dy,dx))))


# The yard is cut on a stone plinth. Irregular setts around the working floor
# give the silhouette a worn perimeter without a flat rectangular paving decal.
box("yard_soil", (0,0,.015),(6.65,5.25,.19),"earth",.08)
for side in (-1,1):
    for i in range(12):
        box("yard_edge", ((i-5.5)*.548,side*2.55,.108+rng.uniform(-.015,.015)),
            (.54,.20,.17),rng.choice(["pale","rock","moss","darkstone"]),.045,(0,0,rng.uniform(-3,3)))
    for i in range(9):
        box("yard_edge", (side*3.23,(i-4)*.54,.11),(.20,.52,.16),rng.choice(["rock","pale","moss"]),.05)
for i in range(56):
    x,y=rng.uniform(-3.04,3.04),rng.uniform(-2.38,2.38)
    box("yard_chips",(x,y,.116),(rng.uniform(.08,.24),rng.uniform(.04,.14),.033),
        rng.choice(["pale","rock","grass","moss","end"]),.015,(0,0,rng.randrange(180)))
# Set-in flagstones lead from the loading edge to the bark side of the headrig.
for i in range(10):
    for j in range(2):
        x=-2.85+i*.61+(j-.5)*.12
        box("yard_flag",(x,-2.24+j*.40,.129),(.55+rng.uniform(-.05,.03),.34,.05),
            rng.choice(["rock","rock","pale","darkstone"]),.08,(0,0,rng.uniform(-7,7)))
for i in range(7):
    box("yard_flag",(-2.84,-1.55+i*.56,.125),(.50,.48,.065),
        rng.choice(["rock","pale","darkstone"]),.09,(0,0,rng.uniform(-10,10)))

# Engine house runs along X. Its cream gables, blue overlapping tiles, framed
# windows and irregular stone courses echo the settlement's houses and mine.
cx,cy=-.73,.87
for course in range(2):
    for s in (-1,1):
        for i in range(7):
            box("house_stone",(cx+(i-3)*.476,cy+s*.93,.24+course*.23),
                (.465,.22,.225),rng.choice(["rock","pale","darkstone"]),.035)
        for i in range(4):
            box("house_stone",(cx+s*1.59,cy+(i-1.5)*.47,.24+course*.23),
                (.22,.46,.225),rng.choice(["rock","pale"]),.034)
box("house_plaster",(cx,cy,1.39),(3.15,1.84,1.68),"lime")
for y in (cy-.96,cy+.96):
    for x in (cx-1.58,cx-.52,cx+.52,cx+1.58):
        box("house_post",(x,y,1.44),(.14,.14,1.83),"oak")
    for z in (.62,2.21):
        box("house_plate",(cx,y,z),(3.31,.15,.145),"beam")
    for i in (-1,1):
        x=cx+i*1.04
        box("house_window_reveal",(x,y,1.47),(.67,.16,.84),"pitch")
        box("house_window_glass",(x,y+(y-cy)*.091,1.47),(.49,.04,.65),"glass")
        for dx in (-.27,0,.27):
            box("house_casement",(x+dx,y+(y-cy)*.119,1.47),(.045,.05,.72),"trim")
        for z in (1.12,1.49,1.82):
            box("house_sill",(x,y+(y-cy)*.12,z),(.64,.07,.065),"trim")
    beam("house_brace",(cx-.48,y,.71),(cx+.45,y,1.99),.105,"oak")
for s in (-1,1):
    x=cx+s*1.59
    # Triangular timber gables, axis of extrusion along X.
    part("gable_plaster","extrude2d([(-0.93,0),(0.93,0),(0,0.91)],-0.06,0.06)",(x,cy,2.20),"ochre",(90,0,90))
    for dy in (-.92,.92):
        beam("gable_rake",(x,cy+dy,2.23),(x,cy,3.12),.13,"oak")
    box("gable_king",(x,cy,2.61),(.16,.12,.90),"beam")
    for dy in (-.58,0,.58):
        box("gable_board",(x+s*.022,cy+dy,1.39),(.15,.12,1.63),"oak")
    box("gable_lintel",(x,cy,2.20),(.18,1.96,.16),"beam")
    door_y=cy+.04
    for i in range(5):
        box("house_door",(x+s*.105,door_y+(i-2)*.125,1.14),(.09,.12,1.15),"honey" if i%2 else "grain")
    for z in (.79,1.48):
        box("house_door_strap",(x+s*.163,door_y,z),(.043,.59,.06),"bands")
    box("house_threshold",(x+s*.21,door_y,.45),(.42,.83,.21),"pale")
    for dy in (-.31,.31):
        box("gable_doorjamb",(x+s*.15,door_y+dy,1.13),(.13,.085,1.24),"beam",.015)
    box("gable_doorhead",(x+s*.16,door_y,1.78),(.16,.84,.15),"trim")
    cyl("gable_latch",(x+s*.195,door_y-.17,1.17),.055,.08,"brass","x")
    box("gable_vent",(x+s*.107,cy,2.55),(.065,.39,.30),"pitch")
    for z in (2.45,2.54,2.63):
        box("gable_louver",(x+s*.149,cy,z),(.065,.38,.039),"honey",.009)
run,rise=1.18,1.03
angle=degrees(atan(rise/run))
for s in (-1,1):
    box("roof_deck",(cx,cy+s*run/2,3.22-rise/2),(3.72,hypot(run,rise),.095),"pitch",.018,(-s*angle,0,0))
    for row in range(5):
        t=(row+.5)/5
        count=10 if row%2==0 else 11
        for j in range(count):
            width=.366 if count==10 or 0<j<count-1 else .183
            edge=-1.83+(j*.366 if count==10 else max(0,j-.5)*.366)
            box("roof_tile",(cx+edge+width/2,cy+s*run*t,3.302-rise*t+.012*(4-row)),
                (width-.012,.394,.108),rng.choice(["tile","tile","clay","rust"]),.029,(-s*angle,0,0))
    box("roof_fascia",(cx,cy+s*1.20,2.155),(3.78,.12,.145),"honey")
for j in range(11):
    box("roof_ridge",(cx+(j-5)*.344,cy,3.355),(.354,.25,.177),"ridge",.045)

# Open kiln flue: real hollow brick cap with a dark throat below the rim.
chimney=(-1.55,1.18)
for k in range(14):
    z=.23+k*.256
    for s in (-1,1):
        for j in range(2):
            x,y=(s*.213,(j-.5)*.275) if k%2 else ((j-.5)*.275,s*.213)
            dims=(.15,.264,.242) if k%2 else (.264,.15,.242)
            box("flue_brick",(chimney[0]+x,chimney[1]+y,z),dims,rng.choice(["brick","brick","brick2"]),.016)
        x,y=(0,s*.215) if k%2 else (s*.215,0)
        dims=(.25,.15,.242) if k%2 else (.15,.25,.242)
        box("flue_brick",(chimney[0]+x,chimney[1]+y,z),dims,"brick2",.015)
for s in (-1,1):
    box("flue_cap",(chimney[0],chimney[1]+s*.265,3.83),(.7,.17,.19),"pale")
    box("flue_cap",(chimney[0]+s*.265,chimney[1],3.83),(.17,.36,.19),"pale")
box("flue_throat",(*chimney,3.69),(.39,.39,.055),"soot")

# Front cutting floor and loading dock. Continuous longitudinals carry the
# roller bed; the slotted table leaves the blade and live edge visible.
for x in (-2.15,-.72,.7,2.15):
    for y in (-1.49,-.47):
        box("mill_foot",(x,y,.30),(.34,.34,.37),"darkstone")
        box("mill_leg",(x,y,.57),(.21,.22,.79),"oak")
for y in (-1.51,-.46):
    box("mill_stringer",(0,y,.75),(4.78,.20,.25),"honey")
for x in (-2.15,-.72,.7,2.15):
    for y in (-1.626,-.347):
        cyl("mill_bolt",(x,y,.757),.048,.045,"bands","y",6)
for x in (-2.2,-1.57,-.95,-.34,.29,.92,1.55,2.18):
    cyl("mill_roller",(x,-.98,.985),.106,1.01,"steel","y")
for y in (-1.40,-.64):
    box("mill_rail",(0,y,.992),(4.79,.09,.12),"iron")
for x in (1.75,2.8):
    for y in (-.08,1.8):
        box("dock_pier",(x,y,.30),(.29,.28,.38),"darkstone")
for i in range(11):
    box("dock_plank",(2.23,-.11+i*.192,.53),(1.47,.185,.16),
        rng.choice(["honey","oak","grain"]),.016)
for layer in range(4):
    for j in range(3):
        box("dock_finished",(2.21,.60+j*.251,.695+layer*.14),
            (1.55+.08*sin(layer+j),.233,.10),"sap" if (layer+j)%3 else "end",.015)
    for x in (1.69,2.72):
        box("dock_sticker",(x,.85,.762+layer*.14),(.068,.76,.038),"beam",.005)

def log(group,x,y,z,length,radius):
    cyl(group+"_bark",(x,y,z),radius,length,"bark","x",14)
    for s in (-1,1):
        end=x+s*(length/2+.004)
        cyl(group+"_crosscut",(end,y,z),radius*.927,.018,"sap","x",16)
        for rr in (.68,.35):
            rim(group+"_growth",(end+s*.012,y,z),radius*rr,radius*rr-.017,.009,"end","x")
    for j in range(7):
        a=2*pi*j/7+.17
        box(group+"_furrow",(x+.07*cos(a),y+radius*.96*cos(a),z+radius*.96*sin(a)),
            (length*.85,.039,.04),"bark2",.008,(degrees(a),0,0))

for y in (-2.17,-1.85):
    log("yard_logs",-1.73,y,.29,2.18,.17)
log("yard_logs",-1.76,-2.02,.55,2.02,.165)
log("feed",-.44,-1.09,1.32,2.76,.246)
for x in (-1.18,.26):
    box("feed_saddle",(x,-1.09,1.09),(.18,.73,.115),"iron")
    box("feed_dog",(x,-1.35,1.28),(.13,.097,.32),"bands")

# A rack-fed circular headrig and belted flywheel share a lateral shaft. The
# irregular tooth profile and the polished slots are part of the rotating blade.
blade=(.58,-1.17,1.37)
points=[]
for i in range(22):
    for offset,r in ((0,.612),(.66,.685),(.84,.614)):
        a=(i+offset)*2*pi/22
        points.append((r*cos(a),r*sin(a)))
profile=",".join("("+vec(p)+")" for p in points)
part("saw_disc",f"extrude2d([{profile}],-0.035,0.035)",blade,"steel",(90,0,0))
for s in (-1,1):
    cyl("saw_collar",(blade[0],blade[1]+s*.05,blade[2]),.156,.05,"brass","y")
    for i in range(5):
        a=2*pi*i/5+.19
        box("saw_slot",(blade[0]+.44*cos(a),blade[1]+s*.038,blade[2]+.44*sin(a)),
            (.16,.009,.035),"iron",.009,(0,-degrees(a)-24,0))
cyl("mill_spindle",(.58,-1.19,1.37),.078,1.39,"iron","y")
for y in (-1.57,-.53):
    box("mill_bearing",(.58,y,1.18),(.31,.15,.34),"engine")
wheel=(.58,-1.88,1.37)
rim("drive_rim",wheel,.615,.495,.141,"engine")
rim("drive_tire",(wheel[0],wheel[1]-.049,wheel[2]),.622,.573,.065,"brass")
for i in range(6):
    a=i*pi/3
    beam("drive_spoke",wheel,(wheel[0]+.535*cos(a),wheel[1],wheel[2]+.535*sin(a)),.088,"engine")
cyl("drive_hub",wheel,.144,.203,"brass","y")
box("drive_crank",(.58+.26,-1.992,1.37),(.48,.07,.09),"iron")
cyl("drive_pin",(.58+.42,-2.045,1.37),.092,.092,"brass","y")
# Rear-face machinery remains readable at the two opposite orientations.
for x in (-.97,.14):
    box("power_pedestal",(x,2.04,.31),(.36,.61,.37),"rock")
cyl("power_boiler",(-.42,2.02,.72),.355,1.63,"engine","x")
for x in (-1.19,-.77,-.13,.34):
    rim("power_band",(x,2.02,.72),.37,.33,.079,"bands","x")
cyl("power_gauge",(.43,2.02,.72),.19,.065,"brass","x")
for z in (.44,.72,1.0):
    box("power_guard",(-.36,2.42,z),(1.99,.078,.048),"oak")
for x in (-1.36,.63):
    box("power_rail",(x,2.42,.58),(.09,.09,1.02),"beam")

rear=(.66,2.05,1.04)
rim("rear_rim",rear,.43,.35,.11,"brass")
for i in range(5):
    a=i*2*pi/5
    beam("rear_spoke",rear,(rear[0]+.38*cos(a),rear[1],rear[2]+.38*sin(a)),.066,"engine")
cyl("rear_boss",rear,.11,.18,"iron","y")
cyl("power_crosshaft",(.66,.9,1.04),.07,2.49,"steel","y")
for s in (-1,1):
    beam("power_leg",(.66+s*.35,1.94,.18),(.66,1.94,1.04),.13,"oak")
for i,(x,y) in enumerate([(-2.93,1.86),(2.89,-1.92),(-2.97,-2.12),(1.48,2.23),(.33,-2.3)]):
    for j in range(5):
        part("yard_grass",f"cone(0.055,0.005,{.14+.033*(j%3):.3f},segs=5)",
             (x+.075*cos(j),y+.07*sin(j),.195),"moss" if j%2 else "grass",(j*3,j*6,70*j))

(SRC/"sawmill.forma").write_text("\n".join(parts)+"\n",encoding="utf-8")
print(f"{len(parts)} named parts")
