"""The glass silhouettes shared by the Cycles renders (glasses.py) and the
pen-and-hatching sketches (tools/sketch/sketch_glasses.py): unit box, x 0..1
(centre 0.5), y 0 at the top, ported from App/Sources/Design/DrinkGlass.swift.
"""
import math

# Unit box: x 0..1 (centre 0.5), y 0 at the top. Each list is a path.
SHAPES = {
 # The Dutch pils glasses: vaasje 13 cm high, rim 6.6 cm, foot 5.2 cm; fluitje
 # 17 cm. One unit of height is 17 cm, so the vaasje is the shorter of the
 # two; it stands on a thick base (THICK_BASE), the fluitje on a stem.
 "vaasje": [("M",.04,.205),("L",.96,.205),("L",.87,.90),("Q",.865,.97,.78,.97),("L",.22,.97),("Q",.135,.97,.13,.90)],
 # Fluitje, as Gijs drew the beer glass (2026-12-21): a tall slender bowl
 # on a short stem and a foot, widest a little under the middle, the rim a
 # touch narrower, the bowl tapering to the stem in one long curve.
 "fluitje": [("M",.13,.03),("L",.87,.03),("C",.91,.18,.93,.32,.91,.42),("C",.90,.58,.70,.70,.56,.76),("Q",.50,.79,.44,.76),("C",.30,.70,.10,.58,.09,.42),("C",.07,.32,.09,.18,.13,.03)],
 "pint": [("M",.13,.03),("L",.87,.03),("L",.88,.24),("L",.94,.30),("L",.87,.36),("L",.82,.90),("Q",.81,.96,.74,.96),("L",.26,.96),("Q",.19,.96,.18,.90),("L",.13,.36),("L",.06,.30),("L",.12,.24)],
 "stein": [("M",.08,.05),("L",.64,.05),("L",.64,.88),("Q",.64,.95,.56,.95),("L",.16,.95),("Q",.08,.95,.08,.88)],
 # The Guinness pint: a rim a touch narrower than the bulge under it, then a
 # long inward curve to a slim lower body on a rounded base (Tim, 2026-12-21:
 # "glas moet ook echt Guinness-vorm zijn").
 # The Guinness gravity pint: the rim a touch narrower than the shoulder a
 # fifth of the way down, then one long gentle taper to a narrow foot. No
 # waist: the first try bulged like a vase (Tim, 2026-12-21).
 "tulip": [("M",.11,.03),("L",.89,.03),("C",.92,.08,.935,.14,.925,.22),("L",.80,.90),("Q",.79,.96,.72,.96),("L",.28,.96),("Q",.21,.96,.20,.90),("L",.075,.22),("C",.065,.14,.08,.08,.11,.03)],
 # Stemmed beer glasses: Duvel tulp (bulb, waist, flared lip), De Koninck
 # bolleke (round bowl), teku (angular craft glass).
 "tulp": [("M",.10,.03),("L",.90,.03),("C",.87,.09,.86,.12,.87,.16),("C",.89,.22,.96,.28,.96,.36),("C",.96,.50,.76,.62,.50,.62),("C",.24,.62,.04,.50,.04,.36),("C",.04,.28,.11,.22,.13,.16),("C",.14,.12,.13,.09,.10,.03)],
 "bolleke": [("M",.10,.10),("L",.90,.10),("C",.95,.16,.97,.24,.97,.32),("C",.97,.48,.76,.60,.50,.60),("C",.24,.60,.03,.48,.03,.32),("C",.03,.24,.05,.16,.10,.10)],
 "teku": [("M",.10,.03),("L",.90,.03),("L",.86,.12),("L",.97,.40),("L",.52,.62),("L",.48,.62),("L",.03,.40),("L",.14,.12)],
 "chalice": [("M",.05,.04),("L",.95,.04),("C",.93,.32,.81,.55,.62,.55),("Q",.50,.58,.38,.55),("C",.19,.55,.07,.32,.05,.04)],
 # Wine, as Gijs drew it: a tall egg, the rim a shade narrower than the belly.
 "wine": [("M",.12,.04),("C",.11,.14,.05,.22,.05,.30),("C",.05,.46,.26,.56,.50,.56),("C",.74,.56,.95,.46,.95,.30),("C",.95,.22,.89,.14,.88,.04)],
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
WIDTH = {"vaasje":.42,"fluitje":.40,"tulp":.62,"bolleke":.62,"teku":.60,"pint":.62,"stein":.78,"chalice":.66,"tulip":.62,"wine":.52,"flute":.42,"martini":.64,"tumbler":.62,"bottle":.50,"weizen":.50,"shot":.42,"highball":.46}
BOWL = {"vaasje":(.205,.97),"fluitje":(.03,.76),"tulp":(.03,.62),"bolleke":(.10,.60),"teku":(.03,.62),"pint":(.03,.96),"stein":(.05,.95),"chalice":(.05,.55),"tulip":(.03,.96),"wine":(.04,.56),"flute":(.03,.57),"martini":(.06,.52),"tumbler":(.42,.97),"bottle":(.30,.97),"weizen":(.02,.97),"shot":(.52,.97),"highball":(.03,.97)}
STEM = {"chalice":(.55,.055,.46,.94),"fluitje":(.76,.030,.46,.94),"tulp":(.62,.040,.50,.94),"bolleke":(.60,.045,.50,.94),"teku":(.62,.035,.50,.94),"wine":(.56,.035,.56,.94),"flute":(.56,.055,.66,.94),"martini":(.50,.030,.44,.94)}
THICK_BASE = {"tumbler","shot","vaasje"}
# Height of each glass relative to the tallest (weizen/flute/bottle/teku = 1).
# Gijs's sheet sets the ratios for his six: fluitje = Guinness tulip, wine 0.9,
# martini 0.84, tumbler 0.62, shot 0.40 of that; the rest sit in between.
SCALE = {"weizen":1.0,"flute":1.0,"bottle":1.0,"teku":1.0,"tulp":.95,"pint":.92,"stein":.92,"tulip":.92,"fluitje":.92,
         "highball":.85,"wine":.83,"chalice":.82,"vaasje":.80,"martini":.77,"bolleke":.72,"tumbler":.57,"shot":.37}
FLOOR = 0.97                        # unit y every glass stands on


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


# ---- Gijs's six glasses, traced from his sheet (tools/sketch/trace_gijs.py) ----
# They replace the hand-set paths above for the same shape names, so the app's
# fluitje, wine glass, Guinness pint, shot, martini and tumbler ARE his drawings.
# UNDER holds a traced stem-and-foot profile (right edge, top to bottom);
# RIM_RATIO the rim ellipse's half height over its width, as he drew it.
UNDER = {}
RIM_RATIO = {}
try:
    from shapes_gijs import TRACED
except ImportError:  # pragma: no cover
    TRACED = {}
for _name, _t in TRACED.items():
    _right = _t["bowl"]; _left = [(1 - x, y) for x, y in reversed(_right)]
    SHAPES[_name] = [("M", *_right[0])] + [("L", x, y) for x, y in _right[1:]] + [("L", x, y) for x, y in _left]
    WIDTH[_name] = _t["width"]; BOWL[_name] = (_right[0][1], _right[-1][1]); RIM_RATIO[_name] = _t["rim_ratio"]
    if _t.get("under"):
        UNDER[_name] = _t["under"]; STEM.pop(_name, None); THICK_BASE.discard(_name)
    else:
        THICK_BASE.add(_name)
