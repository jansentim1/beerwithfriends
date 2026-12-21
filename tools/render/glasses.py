"""Photoreal glass renders with Blender Cycles (bpy), CPU, from the app's own
2D silhouettes: one PNG per drink per fill level, transparent background with
a soft shadow, for the hero on Home.

usage: ~/.venvs/blender/bin/python tools/render/glasses.py <outdir> [--drinks a,b] [--levels 0,0.5,1] [--samples 48] [--size 480x640]
The catalogue (ids, family, glass, liquid) is read from BeerKit/Sources/BeerKit/Drinks.swift.
"""
import bpy, bmesh, math, os, random, re, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# ---- the 2D silhouettes, ported from App/Sources/Design/DrinkGlass.swift ----
# Unit box: x 0..1 (centre 0.5), y 0 at the top. Each list is a path.
SHAPES = {
 # The Dutch pils glasses: vaasje 13 cm high, rim 6.6 cm, foot 5.2 cm; fluitje
 # 17 cm, rim 5.2, foot 4.6. One unit of height is 17 cm, so the vaasje is the
 # shorter of the two. Both on a thick base (THICK_BASE).
 "vaasje": [("M",.04,.205),("L",.96,.205),("L",.87,.90),("Q",.865,.97,.78,.97),("L",.22,.97),("Q",.135,.97,.13,.90)],
 "fluitje": [("M",.036,.03),("L",.964,.03),("L",.91,.91),("Q",.91,.97,.84,.97),("L",.16,.97),("Q",.09,.97,.09,.91)],
 "pint": [("M",.13,.03),("L",.87,.03),("L",.88,.24),("L",.94,.30),("L",.87,.36),("L",.82,.90),("Q",.81,.96,.74,.96),("L",.26,.96),("Q",.19,.96,.18,.90),("L",.13,.36),("L",.06,.30),("L",.12,.24)],
 "stein": [("M",.08,.05),("L",.64,.05),("L",.64,.88),("Q",.64,.95,.56,.95),("L",.16,.95),("Q",.08,.95,.08,.88)],
 "tulip": [("M",.06,.03),("L",.94,.03),("C",.92,.22,.83,.36,.82,.52),("L",.80,.90),("Q",.79,.96,.72,.96),("L",.28,.96),("Q",.21,.96,.20,.90),("L",.18,.52),("C",.17,.36,.08,.22,.06,.03)],
 # Stemmed beer glasses: Duvel tulp (bulb, waist, flared lip), De Koninck
 # bolleke (round bowl), teku (angular craft glass).
 "tulp": [("M",.10,.03),("L",.90,.03),("C",.87,.09,.86,.12,.87,.16),("C",.89,.22,.96,.28,.96,.36),("C",.96,.50,.76,.62,.50,.62),("C",.24,.62,.04,.50,.04,.36),("C",.04,.28,.11,.22,.13,.16),("C",.14,.12,.13,.09,.10,.03)],
 "bolleke": [("M",.10,.10),("L",.90,.10),("C",.95,.16,.97,.24,.97,.32),("C",.97,.48,.76,.60,.50,.60),("C",.24,.60,.03,.48,.03,.32),("C",.03,.24,.05,.16,.10,.10)],
 "teku": [("M",.10,.03),("L",.90,.03),("L",.86,.12),("L",.97,.40),("L",.52,.62),("L",.48,.62),("L",.03,.40),("L",.14,.12)],
 "chalice": [("M",.05,.04),("L",.95,.04),("C",.93,.32,.81,.55,.62,.55),("Q",.50,.58,.38,.55),("C",.19,.55,.07,.32,.05,.04)],
 "wine": [("M",.08,.04),("C",.09,.34,.24,.52,.50,.52),("C",.76,.52,.91,.34,.92,.04)],
 "flute": [("M",.20,.03),("C",.23,.28,.34,.42,.38,.52),("Q",.50,.60,.62,.52),("C",.66,.42,.77,.28,.80,.03)],
 "martini": [("M",.03,.06),("L",.97,.06),("L",.53,.50),("Q",.50,.53,.47,.50)],
 "tumbler": [("M",.13,.42),("L",.87,.42),("L",.84,.90),("Q",.84,.97,.75,.97),("L",.25,.97),("Q",.16,.97,.16,.90)],
 # Feeding bottle: a narrow neck (the collar screws onto it), a rounded shoulder,
 # a straight body on a rounded base. Collar and teat are built in 3D in build().
 "bottle": [("M",.26,.30),("L",.74,.30),("L",.74,.35),("C",.74,.41,.86,.40,.86,.48),("L",.86,.88),("Q",.86,.97,.76,.97),("L",.24,.97),("Q",.14,.97,.14,.88),("L",.14,.48),("C",.14,.40,.26,.41,.26,.35)],
 "weizen": [("M",.14,.02),("L",.86,.02),("C",.96,.16,.80,.46,.68,.70),("Q",.66,.82,.73,.91),("Q",.74,.97,.64,.97),("L",.36,.97),("Q",.26,.97,.27,.91),("Q",.34,.82,.32,.70),("C",.20,.46,.04,.16,.14,.02)],
 "shot": [("M",.12,.52),("L",.88,.52),("L",.81,.92),("Q",.80,.97,.74,.97),("L",.26,.97),("Q",.20,.97,.19,.92)],
 "highball": [("M",.10,.03),("L",.90,.03),("L",.88,.91),("Q",.88,.97,.80,.97),("L",.20,.97),("Q",.12,.97,.12,.91)],
}
WIDTH = {"vaasje":.42,"fluitje":.33,"tulp":.62,"bolleke":.62,"teku":.60,"pint":.62,"stein":.78,"chalice":.66,"tulip":.62,"wine":.60,"flute":.42,"martini":.64,"tumbler":.62,"bottle":.50,"weizen":.50,"shot":.42,"highball":.46}
BOWL = {"vaasje":(.205,.97),"fluitje":(.03,.97),"tulp":(.03,.62),"bolleke":(.10,.60),"teku":(.03,.62),"pint":(.03,.96),"stein":(.05,.95),"chalice":(.05,.55),"tulip":(.03,.96),"wine":(.04,.52),"flute":(.03,.57),"martini":(.06,.52),"tumbler":(.42,.97),"bottle":(.30,.97),"weizen":(.02,.97),"shot":(.52,.97),"highball":(.03,.97)}
STEM = {"chalice":(.55,.055,.46,.94),"tulp":(.62,.040,.50,.94),"bolleke":(.60,.045,.50,.94),"teku":(.62,.035,.50,.94),"wine":(.52,.035,.54,.94),"flute":(.56,.055,.66,.94),"martini":(.50,.030,.44,.94)}
THICK_BASE = {"tumbler","shot","vaasje","fluitje"}

REAL = os.environ.get("GLASS_REAL", "1") == "1"
HDRI = os.environ.get("GLASS_HDRI", os.path.expanduser("~/beerwithme-renders/hdri/studio_small_08_2k.hdr"))
# Drinks that come cold enough to sweat: condensation on the outside of the glass.
# Drinks that carry rising bubbles. Keyed by drink, not by liquid colour: rum
# and Jägermeister borrow the cola colour but are still.
FIZZY = {"bubbles","water","cola","gintonic","mojito","spritz"}
COLD = {"pils","fluitje","witbier","blond","tripel","ipa","pint","stein","white","rose","bubbles","water","gintonic","mojito","cola","vodka","limoncello","margarita"}
try:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from grade import TARGET as TARGET_COLOURS
except Exception:
    TARGET_COLOURS = {}

_BEERS=None
def beer_ids():
    global _BEERS
    if _BEERS is None: _BEERS={d["id"] for d in catalogue() if d["family"]=="beer"}
    return _BEERS

def absorption_for(drink, max_radius):
    """Volume Absorption colour and density so that light crossing the glass's
    width comes out in the drink's reference colour (grade.TARGET: BJCP SRM
    through the olfarve spectral model for beers, swatches for the rest)."""
    t = TARGET_COLOURS.get(drink)
    if not t: return None
    (r, g, b), cloud = t
    width = max(0.12, 2 * max_radius)
    # The camera mostly sees light that crossed about half the glass; make that
    # half-width path carry the reference colour. Beers over a shorter path:
    # with the backlight they came out a shade too light (Tim, 2026-12-21).
    width = width * (float(os.environ.get("GLASS_BEER_PATH","0.36")) if drink in beer_ids() else 0.5)
    # 6, not 2: with 2 every channel darker than exp(-2) clamped to the same
    # absorption, so cola, rum and Jägermeister lost their hue and went mauve.
    density = 6.0 / width
    def ch(c):
        c = max(c, 0.003)
        return max(0.0, min(1.0, 1 + math.log(c) / (density * width)))
    return (ch(r), ch(g), ch(b)), density, cloud

def flatten(cmds, n=24):
    pts=[]; cur=None
    for c in cmds:
        if c[0]=="M": cur=(c[1],c[2]); pts.append(cur)
        elif c[0]=="L": cur=(c[1],c[2]); pts.append(cur)
        elif c[0]=="Q":
            (cx,cy,x,y)=c[1:]; x0,y0=cur
            for i in range(1,n+1):
                t=i/n; pts.append(((1-t)**2*x0+2*(1-t)*t*cx+t*t*x,(1-t)**2*y0+2*(1-t)*t*cy+t*t*y))
            cur=(x,y)
        elif c[0]=="C":
            (c1x,c1y,c2x,c2y,x,y)=c[1:]; x0,y0=cur
            for i in range(1,n+1):
                t=i/n; mt=1-t
                pts.append((mt**3*x0+3*mt*mt*t*c1x+3*mt*t*t*c2x+t**3*x, mt**3*y0+3*mt*mt*t*c1y+3*mt*t*t*c2y+t**3*y))
            cur=(x,y)
    return pts

def profile(shape, n=72):
    """[(z_up, radius)] bottom to top in height units, outer radius of the bowl."""
    poly=flatten(SHAPES[shape]); top,bot=BOWL[shape]; w=WIDTH[shape]
    out=[]
    for i in range(n+1):
        y=bot-(bot-top)*i/n
        xs=[]
        m=len(poly)
        for k in range(m):
            (x1,y1),(x2,y2)=poly[k],poly[(k+1)%m]
            if (y1<=y<y2) or (y2<=y<y1):
                xs.append(x1+(y-y1)*(x2-x1)/(y2-y1))
        if not xs: continue
        # The stein's body sits left of centre in its box (the handle takes the
        # right third), so its axis is x 0.36, not 0.5.
        cx=0.36 if shape=="stein" else 0.5
        r=(max(xs)-cx)*w
        out.append((1-y, max(r,0.0)))
    return out

def lathe(name, prof, segments=96):
    bm=bmesh.new(); rings=[]
    for z,r in prof:
        rings.append([bm.verts.new((r*math.cos(2*math.pi*i/segments), r*math.sin(2*math.pi*i/segments), z)) for i in range(segments)])
    for a,b in zip(rings,rings[1:]):
        for i in range(segments):
            j=(i+1)%segments
            quad=[a[i],a[j],b[j],b[i]]
            uniq=[]
            for v in quad:
                if not any((v.co-u.co).length<1e-7 for u in uniq): uniq.append(v)
            if len(uniq)>=3:
                try: bm.faces.new(uniq)
                except ValueError: pass
    # Outward normals matter: Cycles decides "inside the liquid" (where the
    # absorption volume applies) from them.
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh=bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    for p in mesh.polygons: p.use_smooth=True
    obj=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(obj); return obj

def glass_solid(shape):
    outer=profile(shape); wall=0.016
    zbot=outer[0][0]; ztop=outer[-1][0]
    base=0.06 if shape in THICK_BASE else 0.03
    inner=[(z,max(r-wall,0.0)) for z,r in outer if z>=zbot+base]
    if shape=="martini": inner=[(z,max(r-wall,0.0)) for z,r in outer if z>=zbot+0.02]
    prof=[(zbot,0.0)]+outer+[(ztop,inner[-1][1])]+list(reversed(inner))+[(inner[0][0],0.0)]
    return lathe("Glass",prof), outer, inner

def liquid_solid(inner, level):
    zf=inner[0][0]; zr=inner[-1][0]; eps=0.0015
    ztop=zf+(zr-zf)*level
    pts=[(z,r-eps) for z,r in inner if z<=ztop]
    if not pts: return None, ztop, 0
    # radius at the surface by interpolation
    rs=pts[-1][1]
    for (z1,r1),(z2,r2) in zip(inner,inner[1:]):
        if z1<=ztop<=z2 and z2>z1: rs=r1+(r2-r1)*(ztop-z1)/(z2-z1)-eps
    prof=[(zf+eps,0.0)]+[(zf+eps,pts[0][1])]+pts[1:]+[(ztop,rs),(ztop,0.0)]
    return lathe("Liquid",prof), ztop, rs

def mat_glass(tint=True):
    m=bpy.data.materials.new("Glass"); m.use_nodes=True; b=m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value=(1,1,1,1); b.inputs["Roughness"].default_value=0.02
    b.inputs["IOR"].default_value=1.5; b.inputs["Transmission Weight"].default_value=1.0
    if REAL and tint:
        # Real glass is not perfectly clear: a whisper of green in the thick parts.
        vol=m.node_tree.nodes.new("ShaderNodeVolumeAbsorption"); vol.inputs["Color"].default_value=(0.95,1.0,0.97,1); vol.inputs["Density"].default_value=1.0  # softer: the rim drew a green line across a head that now sits in the glass
        m.node_tree.links.new(vol.outputs["Volume"], m.node_tree.nodes["Material Output"].inputs["Volume"])
        b.inputs["Roughness"].default_value=0.01
    return m

LIQUIDS = {  # transmitted colour, absorption density per glass height, kind
 # kind: "clear" = see-through (the disc shows through, tinted), "hazy" = milky glow, "milk" = opaque, none = beer/dark (keeps colour)
 "amber":((1.0,0.90,0.12),16),"copper":((1.0,0.78,0.10),16),"hazy":((1.0,0.93,0.60),6,"hazy"),"blond":((1.0,0.92,0.30),14),
 "special":((0.85,0.42,0.08),14),"stout":((0.30,0.14,0.06),70),"red":((0.80,0.03,0.08),14),"white":((1.0,0.97,0.78),6,"clear"),
 "rose":((1.0,0.70,0.74),7,"clear"),"orange":((0.98,0.60,0.20),10),"bubbles":((1.0,0.95,0.70),5,"clear"),"whisky":((0.95,0.60,0.12),12),
 "clear":((0.97,0.99,1.0),1,"clear"),"gold":((1.0,0.94,0.45),10,"clear"),"green":((0.78,0.95,0.68),7,"clear"),"cola":((0.30,0.14,0.06),60),
 "water":((0.92,0.97,1.0),1,"clear"),"milk":((0.97,0.95,0.90),0,"milk"),
}
def mat_liquid(liquid, drink=None, max_radius=0.25):
    col,dens,*extra=LIQUIDS[liquid]; extra=extra[0] if extra else None
    if REAL and drink:
        ab = absorption_for(drink, max_radius)
        if ab:
            (ar, ag, abb), density, cloud = ab
            m=bpy.data.materials.new("Liquid-"+drink); m.use_nodes=True; nt=m.node_tree; b=nt.nodes["Principled BSDF"]
            b.inputs["IOR"].default_value=1.34
            if cloud >= 0.8:
                base=TARGET_COLOURS[drink][0]
                b.inputs["Base Color"].default_value=(*base,1); b.inputs["Roughness"].default_value=0.08
                if drink == "babymilk":
                    # Milk is opaque and white: fat droplets scatter all the light
                    # back. The translucent witbier setting made it wax-grey.
                    b.inputs["Transmission Weight"].default_value=0.0; b.inputs["Roughness"].default_value=0.25
                    b.inputs["Subsurface Weight"].default_value=1.0; b.inputs["Subsurface Radius"].default_value=(0.03,0.028,0.024)
                    b.inputs["Specular IOR Level"].default_value=0.3
                    # The studio is dark (-0.9 EV, HDRI at 0.55) and milk gets no
                    # backlight: a touch of self-light lifts it from grey to white.
                    b.inputs["Emission Color"].default_value=(0.98,0.96,0.92,1); b.inputs["Emission Strength"].default_value=float(os.environ.get("GLASS_MILK_GLOW","0.35"))
                elif sum(base) > 1.5:
                    # Pale cloudy drinks (witbier, milk): the backlight has to glow
                    # through or they render as khaki. Translucent, like real haze.
                    b.inputs["Transmission Weight"].default_value=0.55; b.inputs["Roughness"].default_value=0.35
                    b.inputs["Subsurface Weight"].default_value=0.3; b.inputs["Subsurface Radius"].default_value=(0.05,0.04,0.03)
                else:
                    # Dark opaque drinks (stout, cola, Jägermeister): a glossy dark body.
                    b.inputs["Subsurface Weight"].default_value=0.0; b.inputs["Transmission Weight"].default_value=0.0
                return m
            b.inputs["Base Color"].default_value=(1,1,1,1); b.inputs["Transmission Weight"].default_value=1.0
            # 0.05: a real beer is clear, and above the film's 0.02 threshold so the
            # liquid is drawn, not alpha. Pale drinks (white wine, bubbles, tequila)
            # go under it instead: the white disc shows through them, tinted, as it
            # would through a real glass of white wine.
            b.inputs["Roughness"].default_value=0.0 if cloud <= 0.10 else 0.05
            vol=nt.nodes.new("ShaderNodeVolumeAbsorption"); vol.inputs["Color"].default_value=(ar,ag,abb,1); vol.inputs["Density"].default_value=density
            nt.links.new(vol.outputs["Volume"], nt.nodes["Material Output"].inputs["Volume"])
            return m
        # no reference colour: a clear drink
    m=bpy.data.materials.new("Liquid-"+liquid); m.use_nodes=True; nt=m.node_tree; b=nt.nodes["Principled BSDF"]
    if extra=="milk":
        b.inputs["Base Color"].default_value=(*col,1); b.inputs["Roughness"].default_value=0.45
        b.inputs["Subsurface Weight"].default_value=0.4; return m
    if extra=="hazy":
        # A witbier is cloudy: mostly a pale yellow body with a little light
        # getting through, like milk with a tint. Volume scatter went dark in
        # the studio; a near-opaque surface reads right in any light.
        b.inputs["Base Color"].default_value=(*col,1); b.inputs["Roughness"].default_value=0.35
        b.inputs["Subsurface Weight"].default_value=0.5; b.inputs["Transmission Weight"].default_value=0.25
        b.inputs["IOR"].default_value=1.34; return m
    b.inputs["IOR"].default_value=1.34
    # Pure transmission with absorption; the colour comes from the path through
    # the liquid, the brightness from the backlight, the saturation from the
    # dark studio (a bright world washed every liquid towards pastel).
    b.inputs["Base Color"].default_value=(1,1,1,1); b.inputs["Transmission Weight"].default_value=1.0
    # Above the film's transparent-glass roughness threshold (0.1): the liquid keeps
    # its colour on the disc while the glass wall stays see-through. A touch of
    # haze also reads as a real drink rather than coloured glass.
    # "clear" liquids sit under the film's transparent-glass threshold, so the
    # disc shows through them tinted, as it would through a real glass of white
    # wine; beers and dark drinks stay above it and keep their colour.
    b.inputs["Roughness"].default_value={"hazy":0.30,"clear":0.06}.get(extra,0.16)
    out=nt.nodes["Material Output"]
    if dens>0:
        vol=nt.nodes.new("ShaderNodeVolumeAbsorption"); vol.inputs["Color"].default_value=(*col,1); vol.inputs["Density"].default_value=dens
        nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])
    return m

def mat_foam():
    m=bpy.data.materials.new("Foam"); m.use_nodes=True; b=m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value=(0.99,0.97,0.92,1); b.inputs["Roughness"].default_value=0.85
    b.inputs["Subsurface Weight"].default_value=0.5; return m

def add_sphere(r, loc, mat, seg=20, ring=10):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=ring)
    o=bpy.context.active_object; o.data.materials.append(mat)
    for p in o.data.polygons: p.use_smooth=True
    return o

def build(drink, level):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc=bpy.context.scene
    shape, liquid, family = drink["glass"], drink["liquid"], drink["family"]
    g, outer, inner = glass_solid(shape); gm=mat_glass(); g.data.materials.append(gm)
    w=WIDTH[shape]; zmin=outer[0][0]
    if shape in STEM:
        top,hw,fw,fy=STEM[shape]; ztop=1-top; zfoot=1-fy; zmin=zfoot-0.02
        stem=lathe("Stem",[(zfoot,0.0),(zfoot,fw/2*w),(zfoot+0.02,fw/2*w*0.92),(zfoot+0.03,hw*w),(ztop+0.01,hw*w),(ztop+0.01,0.0)]); stem.data.materials.append(gm)
    if shape=="stein":
        bpy.ops.mesh.primitive_torus_add(major_radius=0.13, minor_radius=0.03, location=(0.28*w+0.11,0,0.50), rotation=(math.pi/2,0,0), major_segments=48, minor_segments=16)
        h=bpy.context.active_object; h.data.materials.append(gm)
        for p in h.data.polygons: p.use_smooth=True
    if shape=="bottle":
        # A real feeding bottle, not a cylinder with a ball on it: the screw
        # collar is a ring WIDER than the neck and sits over it, the teat is a
        # bell-shaped silicone skirt rising from inside the collar to a short
        # nipple, and the body carries printed measuring marks on the front.
        # Proportions from a classic narrow-neck bottle: body 55 mm, neck 40 mm,
        # collar 46 mm, teat skirt 38 mm, nipple 14 mm.
        rn=0.24*w; rc=0.29*w; rt=0.23*w; rnip=0.075*w; zc=outer[-1][0]
        # The bottle is clear plastic, no green cast: swap the glass material.
        gm_clear=mat_glass(tint=False); g.data.materials.clear(); g.data.materials.append(gm_clear); gm=gm_clear
        cm=bpy.data.materials.new("Cap"); cm.use_nodes=True; cb=cm.node_tree.nodes["Principled BSDF"]
        cb.inputs["Base Color"].default_value=(0.66,0.80,0.92,1); cb.inputs["Roughness"].default_value=0.45; cb.inputs["Specular IOR Level"].default_value=0.4
        # Collar: starts a hair below the neck top (it screws over the neck), a
        # soft chamfer at the top edge, closed over the neck opening.
        # An annulus around the neck (the milk stays out of it), closed on top.
        zb=zc-0.045
        collar=lathe("Collar",[(zb,rn+0.001),(zb,rc),(zc+0.028,rc),(zc+0.036,rc-0.008),(zc+0.036,0.0),(zc+0.002,0.0),(zc+0.002,rn+0.001),(zb,rn+0.001)])
        collar.data.materials.append(cm)
        # Vertical ribs around the collar: the grip of every screw cap.
        for i in range(36):
            a=2*math.pi*i/36
            bpy.ops.mesh.primitive_cube_add(size=1, location=((rc+0.001)*math.cos(a),(rc+0.001)*math.sin(a),zc-0.006), rotation=(0,0,a), scale=(0.006,0.006,0.060))
            rib=bpy.context.active_object; rib.data.materials.append(cm)
        # Teat: translucent matte silicone.
        tm=bpy.data.materials.new("Teat"); tm.use_nodes=True; tb=tm.node_tree.nodes["Principled BSDF"]
        tb.inputs["Base Color"].default_value=(0.97,0.95,0.90,1); tb.inputs["Roughness"].default_value=0.5
        tb.inputs["Subsurface Weight"].default_value=0.8; tb.inputs["Subsurface Radius"].default_value=(0.03,0.022,0.015); tb.inputs["Specular IOR Level"].default_value=0.35
        zt=zc+0.036
        teat=lathe("Teat",[(zt-0.002,0.0),(zt-0.002,rt),(zt+0.020,rt*0.97),(zt+0.045,rt*0.86),(zt+0.070,rt*0.68),(zt+0.092,rt*0.50),
                           (zt+0.110,rnip*1.12),(zt+0.125,rnip),(zt+0.160,rnip),(zt+0.178,rnip*0.90),(zt+0.190,rnip*0.62),(zt+0.197,rnip*0.25),(zt+0.199,0.0)])
        teat.data.materials.append(tm)
        # Measuring marks: a long bar every 60 ml and a short one between, printed
        # on the front of the body, from just above the base to the shoulder.
        mm=bpy.data.materials.new("Marks"); mm.use_nodes=True; mb=mm.node_tree.nodes["Principled BSDF"]
        mb.inputs["Base Color"].default_value=(0.16,0.17,0.20,1); mb.inputs["Roughness"].default_value=0.8
        rb=max(r for _, r in outer)
        for k in range(9):
            z=outer[0][0]+0.09+k*0.052
            if z>outer[-1][0]-0.26: break
            long_=(k%2==0)
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0,-(rb+0.0008),z), scale=((0.048 if long_ else 0.026),0.003,0.0032))
            bar=bpy.context.active_object; bar.data.materials.append(mm)
    liq=None; ztop=None; rs=0
    # Head size for beers, a fraction of the glass height: two fingers on the
    # Dutch pils glasses (Tim, 2026-12-21: "ik wil meer schuim"), a touch less
    # on the others. GLASS_HEAD scales it for the pour's thick-head frame.
    head_base=({"vaasje":0.15,"fluitje":0.15,"tulip":0.13}.get(shape,0.12)) if family=="beer" else 0.0
    head=head_base*float(os.environ.get("GLASS_HEAD","1.0"))*(0.5+0.5*level)
    if level>0.01:
        lv=level
        if family=="beer":
            # The foam takes the top of the pour: the beer line sits under it
            # and the crown rises a little above the rim on a full glass.
            zf=inner[0][0]; zr=inner[-1][0]
            lv=max(0.03, level-0.7*head_base*(0.5+0.5*level)/(zr-zf))
        liq, ztop, rs = liquid_solid(inner, lv)
        if liq: liq.data.materials.append(mat_liquid(liquid, drink["id"], max(r for _, r in inner)))
        if liq and REAL and (family=="beer" or drink["id"] in FIZZY):
            # Bubbles: a few rising columns plus scatter, tiny.
            random.seed(11)
            for col_i in range(3):
                a=random.uniform(0,2*math.pi); rr=random.uniform(0.2,0.7)*rs
                for k in range(14):
                    z=inner[0][0]+0.02+(ztop-inner[0][0]-0.04)*k/14+random.uniform(-0.01,0.01)
                    add_sphere(random.uniform(0.0025,0.005),(rr*math.cos(a)+random.uniform(-0.01,0.01),rr*math.sin(a)+random.uniform(-0.01,0.01),z),gm,8,4)
            for i in range(40):
                a=random.uniform(0,2*math.pi); rr=math.sqrt(random.uniform(0,1))*rs*0.85
                add_sphere(random.uniform(0.002,0.006),(rr*math.cos(a),rr*math.sin(a),random.uniform(inner[0][0]+0.02, ztop-0.02)),gm,8,4)
    if liq and family=="beer":
        fm=mat_foam(); random.seed(hash(drink["id"])%1000)
        if REAL:
            # A real head is hundreds of small bubbles, smaller and denser on a
            # stout (nitrogen, cream) than on a lager (CO2, white and coarse).
            stouty = drink["id"] == "stout"
            fb=fm.node_tree.nodes["Principled BSDF"]
            fb.inputs["Base Color"].default_value=(0.84,0.78,0.66,1) if stouty else (0.84,0.83,0.80,1)
            fb.inputs["Subsurface Weight"].default_value=0.0; fb.inputs["Roughness"].default_value=0.9
            fb.inputs["Specular IOR Level"].default_value=0.3
            # The studio is dark (-0.9 EV) and the head gets no backlight: seen
            # through the wall it rendered khaki. A touch of self-light keeps it
            # the white (or cream) it is; GLASS_FOAM_GLOW tunes it.
            fb.inputs["Base Color"].default_value=(0.90,0.84,0.72,1) if stouty else (0.93,0.92,0.89,1)
            fb.inputs["Emission Color"].default_value=(0.92,0.86,0.74,1) if stouty else (0.97,0.96,0.93,1)
            fb.inputs["Emission Strength"].default_value=float(os.environ.get("GLASS_FOAM_GLOW","0.6"))
            # A domed crown: highest in the middle, settling towards the wall.
            def dome(r): return ztop+head*(0.90-0.30*(r/max(rs,1e-3))**2)
            prof=[(ztop-0.002,0.0),(ztop-0.002,rs-0.002)]+[(dome(rs*k/8)-0.004, rs*k/8-0.003) for k in range(8,0,-1)]+[(dome(0.0)-0.004,0.0)]
            cap=lathe("Head",prof); cap.data.materials.append(fm)
            n=min(2400, int((1400 if stouty else 900)*(rs/0.25)**2*(head/0.07)))
            lo,hi=(0.003,0.010) if stouty else (0.004,0.016)
            for i in range(max(n,80)):
                a=random.uniform(0,2*math.pi); sz=random.uniform(lo,hi)
                # Inside the rim: a bubble's edge stays within the glass wall.
                rr=math.sqrt(random.uniform(0,1))*max(rs-sz-0.002, 0.0)
                zz=dome(rr)+random.uniform(-sz*0.8, sz*0.4)
                add_sphere(sz,(rr*math.cos(a),rr*math.sin(a),zz),fm,8,4)
        else:
            # a dense cap of small bubbles on a smooth base: reads as a head, not as balls
            cap=lathe("Head",[(ztop-0.002,0.0),(ztop-0.002,rs-0.002),(ztop+head*0.7,rs-0.003),(ztop+head*0.7,0.0)]); cap.data.materials.append(fm)
            n=int(260*(rs/0.25)**2)
            for i in range(max(n,40)):
                a=random.uniform(0,2*math.pi); rr=math.sqrt(random.uniform(0,1))*(rs-0.008)
                s=random.uniform(0.008,0.02)
                add_sphere(s,(rr*math.cos(a),rr*math.sin(a),ztop+head*0.7+random.uniform(-s,s*0.6)),fm,10,5)
    if liq and (family=="beer" or liquid in ("bubbles","water","cola")):
        random.seed(7)
        for i in range(14):
            a=random.uniform(0,2*math.pi); rr=math.sqrt(random.uniform(0,1))*rs*0.8
            z=random.uniform(inner[0][0]+0.03, ztop-0.02)
            add_sphere(random.uniform(0.004,0.008),(rr*math.cos(a),rr*math.sin(a),z),gm,10,5)
    cloudy = (TARGET_COLOURS.get(drink["id"]) or ((0,0,0),0))[1] >= 0.8
    if REAL and drink["id"] in COLD and not cloudy and liq:
        # Condensation: small flattened water drops on the outside of the glass,
        # on the side that faces the camera, denser low on the glass.
        random.seed(5)
        wm=bpy.data.materials.new("Water"); wm.use_nodes=True; wb=wm.node_tree.nodes["Principled BSDF"]
        wb.inputs["Transmission Weight"].default_value=1.0; wb.inputs["IOR"].default_value=1.33; wb.inputs["Roughness"].default_value=0.02
        # Only where the cold drink stands behind the wall: never above the beer
        # line, never on the head (Tim, 2026-12-21).
        zlo=outer[0][0]+0.06; zhi=ztop-0.012
        if zhi<=zlo: zhi=zlo
        # A drop on glass is a flat lens, not a ball: it hugs the wall and
        # shows as a refraction, never as a bump on the silhouette (Tim,
        # 2026-12-21: "die bubbels uit het glas is lelijk"). So: flattened to a
        # third of its radius along the wall normal, and kept off the outline
        # (within 65 degrees of the camera axis).
        for i in range(220):
            z=zlo+(zhi-zlo)*(random.random()**1.4)
            # radius at this height
            rz=min(outer, key=lambda t: abs(t[0]-z))[1]
            if rz<0.03: continue
            a=random.uniform(-math.pi*0.36, math.pi*0.36)-math.pi/2   # camera side (y negative)
            sz=random.uniform(0.004,0.010)
            d=add_sphere(sz,((rz+sz*0.02)*math.cos(a),(rz+sz*0.02)*math.sin(a),z),wm,10,5)
            d.rotation_euler=(0,0,a); d.scale=(0.3,1,random.uniform(0.8,1.1))
    # ground as shadow catcher at the lowest point
    bpy.ops.mesh.primitive_plane_add(size=8, location=(0,0,zmin)); floor=bpy.context.active_object; floor.is_shadow_catcher=True
    if REAL and family != "beer":
        # The shadow catcher is only transparent to the camera: seen through a
        # wine bowl it is a grey plane, and that was the dark band in the wine.
        floor.visible_transmission=False; floor.visible_glossy=False; floor.visible_diffuse=False
    # light
    world=bpy.data.worlds.new("W"); sc.world=world; world.use_nodes=True
    if REAL and os.path.exists(HDRI):
        env=world.node_tree.nodes.new("ShaderNodeTexEnvironment"); env.image=bpy.data.images.load(HDRI)
        mapn=world.node_tree.nodes.new("ShaderNodeMapping"); tex=world.node_tree.nodes.new("ShaderNodeTexCoord")
        mapn.inputs["Rotation"].default_value=(0,0,math.radians(float(os.environ.get("GLASS_HDRI_ROT","35"))))
        world.node_tree.links.new(tex.outputs["Generated"], mapn.inputs["Vector"]); world.node_tree.links.new(mapn.outputs["Vector"], env.inputs["Vector"])
        bgn=world.node_tree.nodes["Background"]; bgn.inputs["Strength"].default_value=float(os.environ.get("GLASS_HDRI_STRENGTH","0.55"))
        world.node_tree.links.new(env.outputs["Color"], bgn.inputs["Color"])
        if family != "beer":
            # Rays that have passed through glass or liquid see a white studio
            # instead of the dark HDRI: the body shows its own colour everywhere,
            # like a product shot on white, while reflections stay the softboxes.
            # Beers keep the soft wall of light behind them (already tuned).
            nt=world.node_tree; lp=nt.nodes.new("ShaderNodeLightPath")
            white=nt.nodes.new("ShaderNodeBackground"); white.inputs["Color"].default_value=(1,1,1,1)
            white.inputs["Strength"].default_value=float(os.environ.get("GLASS_TWHITE","1.0"))
            # Reflections see the softboxes plus a soft white fill, so the mirror
            # image of a dark room never lies as a grey band across the bowl.
            fill=nt.nodes.new("ShaderNodeBackground"); fill.inputs["Color"].default_value=(1,1,1,1)
            fill.inputs["Strength"].default_value=float(os.environ.get("GLASS_GFILL","0.3"))
            addn=nt.nodes.new("ShaderNodeAddShader")
            nt.links.new(bgn.outputs["Background"], addn.inputs[0]); nt.links.new(fill.outputs["Background"], addn.inputs[1])
            mixg=nt.nodes.new("ShaderNodeMixShader")
            nt.links.new(lp.outputs["Is Glossy Ray"], mixg.inputs["Fac"])
            nt.links.new(bgn.outputs["Background"], mixg.inputs[1]); nt.links.new(addn.outputs["Shader"], mixg.inputs[2])
            mix=nt.nodes.new("ShaderNodeMixShader"); out=nt.nodes["World Output"]
            nt.links.new(lp.outputs["Is Transmission Ray"], mix.inputs["Fac"])
            nt.links.new(mixg.outputs["Shader"], mix.inputs[1]); nt.links.new(white.outputs["Background"], mix.inputs[2])
            nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    # A dark studio: highlights come from the softboxes, not from a bright world
    # mirrored all over the glass (a uniform bright world turned a stout grey).
    # GLASS_WORLD / GLASS_LIGHT let a test run try other values.
    wv=float(os.environ.get("GLASS_WORLD","0.30")); lm=float(os.environ.get("GLASS_LIGHT","1.8"))
    if not (REAL and os.path.exists(HDRI)):
        bg=world.node_tree.nodes["Background"]; bg.inputs["Color"].default_value=(wv,wv*0.98,wv*0.94,1); bg.inputs["Strength"].default_value=1.0
    bpy.ops.object.light_add(type='AREA', location=(-1.4,-1.4,2.0)); k=bpy.context.active_object; k.data.energy=90*lm; k.data.size=0.7; k.rotation_euler=(math.radians(48),0,math.radians(-45))
    bpy.ops.object.light_add(type='AREA', location=(2.0,-0.6,1.0)); f=bpy.context.active_object; f.data.energy=30*lm; f.data.size=1.6; f.rotation_euler=(math.radians(70),0,math.radians(75))
    bpy.ops.object.light_add(type='AREA', location=(0.4,1.9,1.5)); r=bpy.context.active_object; r.data.energy=70*lm; r.data.size=0.6; r.rotation_euler=(math.radians(-52),0,math.radians(168))
    # Backlight straight behind the glass, aimed at the camera: light that
    # travels through the liquid is what makes a beer glow golden instead of
    # sitting there as brown (Gijs, 2026-12-20: "zeker als ze vol zitten").
    bl=float(os.environ.get("GLASS_BACK","0.6"))
    if bl>0:
        # Big and far: a wall of soft light behind the glass, so the liquid glows
        # without a lamp-shaped stripe showing through a tumbler.
        bpy.ops.object.light_add(type='AREA', location=(0.0,3.6,0.6)); b=bpy.context.active_object; b.data.energy=420*lm*bl; b.data.size=5.0; b.rotation_euler=(math.radians(-90),0,0)
        b.data.use_shadow=False   # a glow through the liquid, never a shadow thrown at the camera
    # camera: the glass fills ~85% of the frame height; a touch above eye level
    bpy.ops.object.camera_add(location=(0,-3.0,0.62+zmin)); cam=bpy.context.active_object
    cam.rotation_euler=(math.radians(84),0,0); cam.data.lens=62; sc.camera=cam
    if REAL:
        cam.data.dof.use_dof=True; cam.data.dof.focus_distance=3.0; cam.data.dof.aperture_fstop=5.6
    return sc

def render(drink, level, out, samples, size):
    sc=build(drink, level)
    sc.render.engine='CYCLES'; sc.cycles.device='CPU'; sc.cycles.samples=samples; sc.cycles.use_denoising=True
    if REAL:
        # Blender's default AgX view transform squashes saturated colours to
        # pastel; a product shot wants the colour it was given.
        sc.view_settings.view_transform=os.environ.get('GLASS_VIEW','Standard'); sc.view_settings.look='None'; sc.view_settings.exposure=float(os.environ.get("GLASS_EXPOSURE","-0.9"))
    # Deep limits: a path through a condensation drop, the bowl, the liquid and
    # the stem crosses more than twelve interfaces; with the default it ended
    # black and drew a dark band across every wine glass.
    sc.cycles.max_bounces=48; sc.cycles.transmission_bounces=48; sc.cycles.glossy_bounces=8; sc.cycles.transparent_max_bounces=48; sc.cycles.volume_bounces=2
    sc.render.resolution_x, sc.render.resolution_y = size
    # See-through glass: rays that leave through the glass into the world count
    # as transparency, so an empty glass on the amber disc shows the disc, not grey.
    sc.render.film_transparent=True; sc.cycles.film_transparent_glass=True; sc.cycles.film_transparent_roughness=(0.02 if REAL else 0.1); sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'
    sc.render.filepath=out
    t=time.time(); bpy.ops.render.render(write_still=True); return time.time()-t

def catalogue():
    s=open(os.path.join(ROOT,"BeerKit/Sources/BeerKit/Drinks.swift")).read()
    rows=re.findall(r'Drink\(id: "(\w+)", family: \.(\w+), label: "[^"]+", pushPhrase: "[^"]+", glass: \.(\w+), liquid: \.(\w+)', s)
    return [{"id":i,"family":f,"glass":g,"liquid":l} for i,f,g,l in rows]

if __name__=="__main__":
    args=sys.argv[1:]; outdir=args[0]; os.makedirs(outdir, exist_ok=True)
    def opt(name, default):
        return args[args.index(name)+1] if name in args else default
    ids=opt("--drinks", None); levels=[float(x) for x in opt("--levels","0,0.2,0.4,0.6,0.8,1").split(",")]
    samples=int(opt("--samples","48")); size=tuple(int(x) for x in opt("--size","480x640").split("x"))
    cat=catalogue()
    if ids: cat=[d for d in cat if d["id"] in ids.split(",")]
    for d in cat:
        for lv in levels:
            out=os.path.join(outdir, f"{d['id']}_{int(round(lv*100)):03d}{opt('--suffix','')}.png")
            if os.path.exists(out): continue
            secs=render(d, lv, out, samples, size)
            print(f"{d['id']} {lv:.1f} -> {out} ({secs:.0f}s)", flush=True)
