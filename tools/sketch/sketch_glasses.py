"""Pen-and-hatching glasses in Gijs's hand (his sheet of 2026-12-21,
tools/sketch/ref/gijs_drankglazen_2026-12-21.jpg): one calm pen line with a
little wobble, short slanted ticks for shade down the right wall and a few up
the left, the rim and every surface an ellipse seen a little from above (its
half height 5 to 7 % of its width), two or three short reflection strokes, a
heavy glass standing on a ribbed base under a floor ellipse, a stemmed glass
on an elliptical foot with a scribble of ticks, a flat colour for the drink
with darker ticks along its right wall, a paper-white head with a scalloped
crown over the rim, ice cubes straddling the surface, an olive on a pick.

Six of the seventeen shapes (fluitje, wine, Guinness pint, shot, martini,
tumbler) are his drawings traced (trace_gijs.py -> tools/render/shapes_gijs.py);
the other eleven are drawn by the same hand (Tim, 2026-12-21: "maak 'm gewoon
precies hetzelfde", "extrapoleer die stijl ook naar de andere glazen").

Twenty-one fill frames (every 5 %) plus a thick-head pour frame per drink, in
the framing DrinkGlassImageView expects (unit y -> 0.105 + 0.728 y of the frame
height); `--cavity` prints the floor/rim table for DrinkGlassImageView.cavity.

usage: python3 tools/sketch/sketch_glasses.py <outdir> [--drinks a,b] [--install] [--sheet sheet.png] [--levels 0,50,100] [--cavity]
  --install  also writes App/Resources/Glasses.xcassets/glass-<id>-<fill>.imageset
"""
import json, math, os, random, re, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools/render"))
from shapes import SHAPES, WIDTH, BOWL, STEM, THICK_BASE, UNDER, RIM_RATIO, TRACED, SCALE, FLOOR, flatten  # noqa: E402

W, H, SS = 360, 590, 3              # frame, supersampling
UH = 0.728 * H                      # one unit of glass height in px (see cavity())
Y0 = 0.105 * H
LEVELS = list(range(0, 101, 5))     # every 5 %: sketches are cheap, so the drain is smooth
RIM = 0.065                         # rim ellipse half height / width for the shapes he did not draw

INK = (46, 33, 25)                  # his pen, a warm near-black
PAPER_FOAM = (251, 248, 241)
STOUT_HEAD = (242, 228, 202)
ICE_WHITE = (248, 244, 236)
# Flat drink colours, keyed by the catalogue's Liquid token. Sampled from his
# sheet where it had one (beer, wine, stout, cocktail, whisky).
LIQUID = {
    "amber": (240, 206, 136), "copper": (224, 168, 90), "hazy": (243, 223, 160), "blond": (242, 205, 120),
    "special": (184, 116, 47), "stout": (40, 22, 20), "red": (202, 86, 107), "white": (243, 230, 176),
    "rose": (240, 183, 189), "orange": (232, 150, 74), "bubbles": (243, 227, 166), "whisky": (226, 158, 86),
    "clear": (232, 236, 234), "gold": (236, 210, 122), "green": (207, 227, 168), "cola": (74, 42, 28),
    "water": (219, 232, 238), "milk": (246, 241, 228),
}
TRANSLUCENT = {"clear", "water"}
HEAD = {"vaasje": 0.15, "fluitje": 0.15, "tulip": 0.10}     # head as a fraction of the unit height
HEAD_DEFAULT = 0.12
ICE = {"whisky", "rum", "gin", "cognac", "gintonic", "mojito", "cola"}
# How high a "full" glass is poured, as a fraction of the cavity, read off his
# sheet: whisky two fingers, wine a third of the bowl, the shot and the cocktail
# most of the way. Beers go to the rim with the head above it.
FILL_MAX = {"tumbler": 0.50, "wine": 0.46, "martini": 0.85, "shot": 0.62, "flute": 0.80}
FILL_DEFAULT = 0.92
# The heavy glass's base as a fraction of the bowl's height, read off his sheet.
BASE_FRAC = {"tumbler": 0.22, "shot": 0.27, "tulip": 0.10, "vaasje": 0.11}
BASE_THIN = 0.025                   # the floor of a thin glass, as a fraction of the bowl's height


def catalogue():
    s = open(os.path.join(ROOT, "BeerKit/Sources/BeerKit/Drinks.swift")).read()
    rows = re.findall(r'Drink\(id: "(\w+)", family: \.(\w+), label: "[^"]+", pushPhrase: "[^"]+", glass: \.(\w+), liquid: \.(\w+)', s)
    return [{"id": i, "family": f, "glass": g, "liquid": l} for i, f, g, l in rows]

# ---- unit box -> supersampled pixels ----
_S = 1.0                            # scale of the glass being drawn (SCALE[shape]); set by draw_frame
def X(x, w): return (W / 2 + (x - 0.5) * w * UH * _S) * SS
def Y(y): return (Y0 + UH * (FLOOR * (1 - _S) + _S * y)) * SS      # every glass stands on FLOOR
def Yinv(y_px): return ((y_px / SS - Y0) / UH - FLOOR * (1 - _S)) / _S

def unit_pts(shape): return flatten(SHAPES[shape], n=32)
def poly_px(shape):
    w = WIDTH[shape]
    return [(X(x, w), Y(y)) for x, y in unit_pts(shape)]

def jitter(pts, amp, seed):
    """A hand holds the pen: a slow wobble along the path, never a zigzag."""
    rnd = random.Random(seed)
    out = []; n = len(pts)
    ph1, ph2 = rnd.uniform(0, 6.28), rnd.uniform(0, 6.28)
    f1, f2 = rnd.uniform(1.5, 3.0), rnd.uniform(4.0, 7.0)
    for i, (x, y) in enumerate(pts):
        t = i / max(n - 1, 1)
        d = amp * (0.7 * math.sin(2 * math.pi * f1 * t + ph1) + 0.3 * math.sin(2 * math.pi * f2 * t + ph2))
        out.append((x + d, y + d * 0.6))
    return out

def ellipse_pts(cx, cy, rx, ry, t0=0.0, t1=2 * math.pi, n=48):
    return [(cx + rx * math.cos(t0 + (t1 - t0) * i / n), cy + ry * math.sin(t0 + (t1 - t0) * i / n)) for i in range(n + 1)]

def mask_of(polys, size):
    m = Image.new("L", size, 0); d = ImageDraw.Draw(m)
    for p in polys: d.polygon(p, fill=255)
    return m

def ell_mask(cx, cy, rx, ry, size): return mask_of([ellipse_pts(cx, cy, rx, ry, n=64)], size)
def union(a, b): return ImageChops.lighter(a, b)
def intersect(a, b): return ImageChops.darker(a, b)

def erode(mask, r):
    """MinFilter on the mask's bounding box only (the full frame is slow)."""
    bb = mask.getbbox()
    if not bb: return mask
    k = int(r) * 2 + 1
    x0, y0, x1, y1 = max(bb[0] - k, 0), max(bb[1] - k, 0), min(bb[2] + k, mask.width), min(bb[3] + k, mask.height)
    out = Image.new("L", mask.size, 0)
    out.paste(mask.crop((x0, y0, x1, y1)).filter(ImageFilter.MinFilter(k)), (x0, y0))
    return out

def fill_through(canvas, colour, mask, alpha=255):
    bb = mask.getbbox()
    if not bb: return
    layer = Image.new("RGBA", (bb[2] - bb[0], bb[3] - bb[1]), colour + (alpha,))
    region = mask.crop(bb)
    cut = Image.composite(layer, Image.new("RGBA", layer.size, (0, 0, 0, 0)), region)
    canvas.alpha_composite(cut, (bb[0], bb[1]))

def band_mask(bmask, y_top, y_bot):
    band = Image.new("L", bmask.size, 0); ImageDraw.Draw(band).rectangle((0, y_top, bmask.width, y_bot), fill=255)
    return Image.composite(bmask, Image.new("L", bmask.size, 0), band)

def bowl_extent(shape):
    pts = unit_pts(shape)
    return min(y for _, y in pts), max(y for _, y in pts), min(x for x, _ in pts), max(x for x, _ in pts)

def width_at(shape, y):
    """Left and right x of the silhouette at unit height y."""
    pts = unit_pts(shape); xs = []
    m = len(pts)
    for k in range(m):
        (x1, y1), (x2, y2) = pts[k], pts[(k + 1) % m]
        if (y1 <= y < y2) or (y2 <= y < y1):
            xs.append(x1 + (y - y1) * (x2 - x1) / (y2 - y1))
    if len(xs) < 2: return None
    return min(xs), max(xs)

def lighter(c, k=0.18): return tuple(int(v + (255 - v) * k) for v in c)
def darker(c, k=0.18): return tuple(int(v * (1 - k)) for v in c)


class Pen:
    """His pen on this glass: the line weight follows the glass's width on the
    sheet (about 1.9 % of it), so a shot glass and a pint sit in one hand."""
    def __init__(self, draw, canvas, lw):
        self.d, self.img, self.lw = draw, canvas, lw

    def line(self, pts, k=1.0, alpha=255, seed=0, closed=False, colour=INK, wobble=0.5):
        if closed: pts = pts + pts[:1]
        main = jitter(pts, wobble * SS, seed)
        wpx = max(1, int(round(self.lw * k * SS)))
        self.d.line(main, fill=colour + (alpha,), width=wpx, joint="curve")
        ghost = [(x + 0.9 * SS, y + 0.4 * SS) for x, y in jitter(pts, 1.1 * SS, seed + 7)]
        self.d.line(ghost, fill=colour + (int(alpha * 0.22),), width=max(1, int(wpx * 0.55)), joint="curve")
        r = wpx / 2
        for (x, y) in (main[0], main[-1]):
            self.d.ellipse((x - r, y - r, x + r, y + r), fill=colour + (alpha,))

    def ticks(self, mask, wall, band, y0, y1, angle=26, spacing=None, length=(0.012, 0.03), alpha=170,
              seed=0, colour=INK, density=lambda u: 0.12 + 0.88 * u ** 3, k=0.45, side="right"):
        """Short slanted ticks in a band that follows the wall: `wall(y_px)` gives
        the wall's x at a height, the band is `band` px wide inward from it,
        and `density(u)` (u 0 at the inner edge, 1 at the wall) thins them out."""
        rnd = random.Random(seed)
        sp = spacing or 2.2 * SS
        layer = Image.new("RGBA", mask.size, (0, 0, 0, 0)); d = ImageDraw.Draw(layer)
        a = math.radians(angle); dx, dy = math.sin(a), math.cos(a)
        wpx = max(1, int(round(self.lw * k * SS)))
        step_y = 0.02 * UH * _S * SS
        y = y0
        while y < y1:
            xw = wall(y)
            if xw is not None:
                n = int(band / sp) + 1
                for i in range(n):
                    u = 1 - i / max(n - 1, 1)
                    if rnd.random() > density(u): continue
                    off = (i * sp + rnd.uniform(-0.4, 0.4) * sp)
                    x = xw - off if side == "right" else xw + off
                    L = rnd.uniform(*length) * UH * _S * SS
                    yy = y + rnd.uniform(-0.5, 0.5) * step_y
                    d.line([(x - dx * L / 2, yy - dy * L / 2), (x + dx * L / 2, yy + dy * L / 2)],
                           fill=colour + (int(alpha * rnd.uniform(0.7, 1.0)),), width=wpx)
            y += step_y
        self.img.alpha_composite(Image.composite(layer, Image.new("RGBA", layer.size, (0, 0, 0, 0)), mask))


def draw_frame(drink, level, head_scale=1.0):
    shape, liquid, family = drink["glass"], drink["liquid"], drink["family"]
    global _S; _S = SCALE.get(shape, 1.0)
    w = WIDTH[shape]; size = (W * SS, H * SS)
    img = Image.new("RGBA", size, (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    seed = sum(map(ord, drink["id"]))
    bowl = poly_px(shape); bmask = mask_of([bowl], size)
    top, bot = BOWL[shape]
    ymin, ymax, xmin, xmax = bowl_extent(shape)
    bowl_h = ymax - ymin
    bowl_px_w = (xmax - xmin) * w * UH * _S
    pen = Pen(d, img, min(3.6, max(2.0, 0.019 * bowl_px_w)))
    rim_ratio = RIM_RATIO.get(shape, RIM)
    base = bowl_h * (BASE_FRAC.get(shape, 0.06 if shape in THICK_BASE else BASE_THIN))
    floor = bot - base
    cavity = floor - top
    rimx = width_at(shape, ymin + 0.002)
    rim_w = (X(rimx[1], w) - X(rimx[0], w)) if rimx else 0
    rim_ry = rim_w * rim_ratio
    is_beer = family == "beer"
    alpha_liquid = 150 if liquid in TRANSLUCENT else 255

    def surface_ellipse(y, inset=1.2 * SS):
        sx = width_at(shape, y)
        if not sx: return None
        x0, x1 = X(sx[0], w), X(sx[1], w)
        return ((x0 + x1) / 2, Y(y), (x1 - x0) / 2 - inset, (x1 - x0) * rim_ratio)
    def disc(e):
        cx, cy, rx, ry = e
        return intersect(ell_mask(cx, cy, rx, ry, size), bmask)
    def wall_x(side):
        def f(y_px):
            yu = Yinv(y_px)
            sx = width_at(shape, yu)
            if not sx: return None
            return X(sx[1], w) if side == "right" else X(sx[0], w)
        return f

    # ---- the drink ----
    head_full = (HEAD.get(shape, HEAD_DEFAULT) if is_beer else 0.0)
    head = head_full * (0.5 + 0.5 * level) * head_scale
    surface = None; se = None
    if level > 0.01:
        surface = floor - cavity * level * (1.0 if is_beer else FILL_MAX.get(shape, FILL_DEFAULT))
        if is_beer:
            surface = min(floor - 0.02, surface + 0.7 * head_full * (0.5 + 0.5 * level))
        col = LIQUID[liquid]
        se = surface_ellipse(surface)
        lmask = band_mask(bmask, Y(surface), Y(floor))
        if se: lmask = union(lmask, disc(se))
        lmask = erode(lmask, 1.0 * SS)
        fill_through(img, col, lmask, alpha_liquid)
        # shade: darker ticks down the right wall of the drink, a few up the left
        shade = (90, 62, 50) if liquid == "stout" else darker(col, 0.30)
        pen.ticks(lmask, wall_x("right"), 0.15 * bowl_px_w * SS, Y(surface) + 2 * SS, Y(floor), alpha=150, seed=seed + 1, colour=shade)
        pen.ticks(lmask, wall_x("left"), 0.05 * bowl_px_w * SS, Y(surface) + 2 * SS, Y(floor), alpha=70, seed=seed + 2, colour=shade,
                  density=lambda u: 0.3, side="left")
        if se and not is_beer:
            cx, cy, rx, ry = se
            fill_through(img, lighter(col, 0.12), disc(se), alpha_liquid)
            pen.line(ellipse_pts(cx, cy, rx, ry, math.pi, 2 * math.pi, 32), 0.55, 150, seed + 2)   # back
            pen.line(ellipse_pts(cx, cy, rx, ry, 0, math.pi, 32), 0.6, 200, seed + 3)              # front
        # ice straddling the surface, as on his whisky
        if drink["id"] in ICE and level > 0.15:
            rnd = random.Random(seed + 30)
            sx = width_at(shape, surface + 0.02) or width_at(shape, floor - 0.05)
            bw = X(sx[1], w) - X(sx[0], w); cube = bw * 0.30
            for k, (fx, dy) in enumerate([(0.34, -0.05), (0.66, 0.02)]):
                cx = X(sx[0], w) + bw * fx + rnd.uniform(-2, 2) * SS
                cy = Y(surface) + cube * dy + cube * 0.18
                cy = min(cy, Y(floor) - cube * 0.55)
                a = math.radians(rnd.uniform(-9, 9)); c, s_ = math.cos(a), math.sin(a)
                sq = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
                pts = [(cx + (px * c - py * s_) * cube, cy + (px * s_ + py * c) * cube) for px, py in sq]
                cm = Image.composite(mask_of([pts], size), Image.new("L", size, 0), bmask)
                fill_through(img, ICE_WHITE, cm, 235)
                pen.line(pts, 0.7, 235, seed + 31 + k, closed=True, wobble=0.3)
                pen.line([(cx - cube * 0.22, cy - cube * 0.15), (cx - cube * 0.08, cy + cube * 0.2)], 0.45, 120, seed + 33 + k)
                pen.line([(cx + cube * 0.1, cy - cube * 0.28), (cx + cube * 0.22, cy - cube * 0.05)], 0.45, 100, seed + 35 + k)
        # bubbles: little rings in a beer or something fizzy
        if is_beer or liquid in ("bubbles", "water", "cola"):
            rnd = random.Random(seed + 3)
            for i in range(9 if is_beer else 6):
                yy = rnd.uniform(surface + 0.03, floor - 0.03)
                xx = width_at(shape, yy)
                if not xx: continue
                x = rnd.uniform(xx[0] + 0.08, xx[1] - 0.10); r = rnd.uniform(1.2, 2.4) * SS
                cx, cy = X(x, w), Y(yy)
                d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=lighter(col, 0.45) + (alpha_liquid,), outline=INK + (140,), width=max(1, int(0.7 * SS)))
        # the head
        if is_beer and head > 0:
            foam_top = surface - head
            if shape == "tulip": foam_top = max(foam_top, ymin + 0.004)   # his Guinness: a flat head to the rim
            cream = STOUT_HEAD if liquid == "stout" else PAPER_FOAM
            inside_top = max(foam_top, ymin)
            fmask = band_mask(bmask, Y(inside_top), Y(surface))
            if se: fmask = union(fmask, disc(se))     # the head's underside bulges forward
            te = surface_ellipse(foam_top) if foam_top >= ymin - 0.002 else None
            if te: fmask = union(fmask, disc(te))
            fmask = erode(fmask, 1.0 * SS)
            fill_through(img, cream, fmask)
            if se:   # the beer line under the head: a small scallop, seen through the glass
                cx, cy, rx, ry = se
                pts = [(x, y + (0.9 * SS) * math.sin(i * 1.9)) for i, (x, y) in enumerate(ellipse_pts(cx, cy, rx, ry, 0, math.pi, 44))]
                pen.line(pts, 0.5, 170, seed + 40, wobble=0.2)
            if foam_top < ymin - 0.002:
                # the crown above the rim: five or six scallops
                rx_ = width_at(shape, ymin + 0.004)
                x0, x1 = X(rx_[0], w) + 1.0 * SS, X(rx_[1], w) - 1.0 * SS; yr = Y(ymin)
                over = Y(ymin) - Y(foam_top)
                n = 5 if bowl_px_w < 0.3 * UH else 6; pts = [(x0, yr)]
                for i in range(n):
                    xa = x0 + (x1 - x0) * i / n; xb = x0 + (x1 - x0) * (i + 1) / n
                    for t in [k / 8 for k in range(1, 9)]:
                        pts.append((xa + (xb - xa) * t, yr - over * (0.5 + 0.5 * math.sin(math.pi * t)) * (0.85 + 0.15 * math.sin(2.1 * i))))
                pts.append((x1, yr))
                crown = pts + [(x1, yr + rim_ry + 2 * SS), (x0, yr + rim_ry + 2 * SS)]
                fill_through(img, cream, mask_of([crown], size))
                pen.line(pts, 0.9, 255, seed + 4, wobble=0.3)
            elif te:
                cx, cy, rx, ry = te
                pts = [(x, y - (1.2 * SS) * abs(math.sin(i * 1.7))) for i, (x, y) in enumerate(ellipse_pts(cx, cy, rx, ry, 0, math.pi, 40))]
                pen.line(pts, 0.6, 200, seed + 4, wobble=0.2)
                pen.line(ellipse_pts(cx, cy, rx, ry, math.pi, 2 * math.pi, 32), 0.5, 120, seed + 5)
            rnd = random.Random(seed + 5)
            for i in range(6):     # a few bubble rings in the head
                yy = rnd.uniform(inside_top + 0.015, surface - 0.01)
                xx = width_at(shape, yy)
                if not xx: continue
                x = rnd.uniform(xx[0] + 0.1, xx[1] - 0.1); r = rnd.uniform(0.9, 1.6) * SS
                cx, cy = X(x, w), Y(yy)
                d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=INK + (80,), width=max(1, int(0.6 * SS)))
        # garnish
        if drink["id"] == "cocktail":
            sx = width_at(shape, surface + 0.01)
            if sx:
                x0, x1 = X(sx[0], w), X(sx[1], w); ys = Y(surface)
                p0 = (x0 + (x1 - x0) * 0.32, ys - 0.10 * UH * _S * SS); p1 = (x0 + (x1 - x0) * 0.80, ys + 0.03 * UH * _S * SS)
                pen.line([p0, p1], 0.5, 230, seed + 50, wobble=0.1)
                ox, oy = p0[0] + (p1[0] - p0[0]) * 0.62, p0[1] + (p1[1] - p0[1]) * 0.62; r = 0.017 * UH * _S * SS
                d.ellipse((ox - r, oy - r, ox + r, oy + r), fill=(126, 140, 60, 255), outline=INK + (230,), width=max(1, int(0.6 * pen.lw * SS)))
                d.ellipse((ox - r * 0.35, oy - r * 0.35, ox + r * 0.35, oy + r * 0.35), fill=(205, 70, 60, 255))
        if drink["id"] == "margarita" and rimx:
            cx = X(rimx[1], w) - 0.01 * UH * _S * SS; cy = Y(ymin); r = 0.03 * UH * _S * SS
            wedge = ellipse_pts(cx, cy, r, r, math.pi * 0.5, math.pi * 1.5, 24) + [(cx, cy + r), (cx, cy - r)]
            fill_through(img, (190, 220, 120), mask_of([wedge], size))
            pen.line(wedge, 0.6, 220, seed + 51, closed=True, wobble=0.2)

    # ---- the glass ----
    # shade down the right wall (dense at the wall, thinning inward) and a few ticks up the left
    pen.ticks(bmask, wall_x("right"), 0.10 * bowl_px_w * SS, Y(ymin) + rim_ry, Y(ymax), alpha=180, seed=seed + 6)
    pen.ticks(bmask, wall_x("left"), 0.04 * bowl_px_w * SS, Y(ymin) + rim_ry + 0.1 * bowl_h * UH * _S * SS, Y(ymax), alpha=70, seed=seed + 8,
              density=lambda u: 0.25, side="left")
    # reflection strokes: two short verticals on the left, one on the right
    for k, (fx, ya_, yb_) in enumerate(((0.21, 0.12, 0.30), (0.24, 0.40, 0.56), (0.76, 0.17, 0.33))):
        ya = ymin + bowl_h * ya_; yb = ymin + bowl_h * yb_
        xa = width_at(shape, ya); xb = width_at(shape, yb)
        if xa and xb:
            pen.line([(X(xa[0] + (xa[1] - xa[0]) * fx, w), Y(ya)), (X(xb[0] + (xb[1] - xb[0]) * fx, w), Y(yb))], 0.5, 170, seed + 60 + k, wobble=0.15)
    # the heavy glass: a floor ellipse and ribs down to the bottom
    if shape in THICK_BASE:
        fe = surface_ellipse(floor, inset=0.8 * SS)
        if fe:
            cx, cy, rx, ry = fe
            pen.line(ellipse_pts(cx, cy, rx, ry, math.pi, 2 * math.pi, 40), 0.75, 210, seed + 9)
            pen.line(ellipse_pts(cx, cy, rx, ry, 0, math.pi, 40), 0.85, 240, seed + 10)
            arr = np.asarray(bmask)
            rnd = random.Random(seed + 11); sp = 0.07 * bowl_px_w * SS
            x = cx - rx + sp * 0.6
            while x < cx + rx - sp * 0.4:
                xi = int(x)
                if rnd.random() > 0.12 and 0 <= xi < arr.shape[1]:
                    col_ = arr[:, xi]; ys = np.where(col_ > 0)[0]
                    if len(ys):
                        y_top = cy + ry * math.sqrt(max(0.0, 1 - ((x - cx) / rx) ** 2)) + 1.5 * SS
                        y_bot = ys.max() - 1.5 * SS
                        if y_bot > y_top + 2 * SS:
                            yt = y_top + rnd.uniform(0, 0.15) * (y_bot - y_top)
                            pen.line([(x, yt), (x + rnd.uniform(-0.6, 0.6) * SS, y_bot)], 0.65, 235, seed + 12 + int(x), wobble=0.1)
                x += sp * rnd.uniform(0.75, 1.25)
    # outline: open at the top, where the rim ellipse closes the glass
    if shape in TRACED:
        pen.line(bowl, 1.0, 255, seed + 13)               # traced: starts top right, ends top left
    else:
        pen.line(bowl[1:] + bowl[:1], 1.0, 255, seed + 13)  # hand-set: starts top left, so skip the rim edge
    # the rim: front arc and back arc, both his pen; hidden under an overflowing head
    overflow = is_beer and surface is not None and (surface - head) < ymin - 0.002
    if rimx and not overflow:
        cx = (X(rimx[0], w) + X(rimx[1], w)) / 2; cy = Y(ymin); rx = rim_w / 2
        pen.line(ellipse_pts(cx, cy, rx, rim_ry, math.pi, 2 * math.pi, 40), 0.8, 220, seed + 70)
        pen.line(ellipse_pts(cx, cy, rx, rim_ry, 0, math.pi, 40), 1.0, 255, seed + 71)
    # stem and foot
    def foot(cx, fyc, frx, fry, seed_):
        pen.line(ellipse_pts(cx, fyc, frx, fry, n=48), 0.9, 255, seed_, closed=True, wobble=0.25)
        rnd = random.Random(seed_ + 1)      # his scribble of ticks on the right of the foot
        for i in range(7):
            x = cx + frx * rnd.uniform(0.15, 0.75); L = fry * rnd.uniform(0.6, 1.1)
            yy = fyc + rnd.uniform(-0.3, 0.3) * fry
            d.line([(x, yy - L / 2), (x + rnd.uniform(-1, 1) * SS, yy + L / 2)], fill=INK + (190,), width=max(1, int(pen.lw * 0.5 * SS)))
    if shape in UNDER:
        prof = UNDER[shape]
        halfs = [p[0] - 0.5 for p in prof]
        stem_half = min(h for h in halfs[: max(3, len(halfs) // 2)])
        k = len(prof) - 1
        for i in range(len(prof) // 3, len(prof)):
            if halfs[i] > 2.2 * max(stem_half, 0.01): k = i; break
        right = [(X(x, w), Y(y)) for x, y in prof[:k + 1]]
        left = [(X(1 - x, w), Y(y)) for x, y in prof[:k + 1]]
        pen.line(right, 0.9, 255, seed + 14, wobble=0.2)
        pen.line(left, 0.9, 255, seed + 15, wobble=0.2)
        frx = max(halfs[k:]) * w * UH * _S * SS
        fy0, fy1 = Y(prof[k][1]), Y(prof[-1][1])
        foot(X(0.5, w), (fy0 + fy1) / 2, frx, max((fy1 - fy0) / 2, 2 * SS), seed + 16)
    elif shape in STEM:
        stop, hw, fw, fy = STEM[shape]
        sx0, sx1 = X(0.5 - hw, w), X(0.5 + hw, w)
        yA, yB = Y(stop), Y(fy - 0.02)
        flare = (sx1 - sx0) * 0.6; yF = yA + 0.05 * UH * _S * SS
        pen.line([(sx0 - flare, yA), (sx0, yF), (sx0 * 0.97 + sx1 * 0.03, yB)], 0.9, 255, seed + 14, wobble=0.2)
        pen.line([(sx1 + flare, yA), (sx1, yF), (sx1 * 0.97 + sx0 * 0.03, yB)], 0.9, 255, seed + 15, wobble=0.2)
        frx = fw / 2 * w * UH * _S * SS
        foot(X(0.5, w), Y(fy - 0.012), frx, frx * 2 * RIM * 0.8, seed + 16)
    if shape == "stein":
        hp = [(0.64, 0.24), (0.86, 0.30), (0.92, 0.38), (0.93, 0.46), (0.90, 0.56), (0.84, 0.62), (0.64, 0.70)]
        pen.line([(X(x, w), Y(y)) for x, y in hp], 1.0, 255, seed + 17)
        inner = [(0.64, 0.30), (0.82, 0.35), (0.87, 0.42), (0.87, 0.50), (0.83, 0.58), (0.64, 0.64)]
        pen.line([(X(x, w), Y(y)) for x, y in inner], 0.7, 200, seed + 18)
    if shape == "bottle":
        c = [(0.21, 0.345), (0.21, 0.264), (0.79, 0.264), (0.79, 0.345)]
        pen.line([(X(x, w), Y(y)) for x, y in c], 0.9, 255, seed + 19)
        rnd = random.Random(seed + 20)
        for i in range(14):
            x = X(0.23 + 0.54 * i / 13, w)
            d.line([(x, Y(0.27)), (x + rnd.uniform(-1, 1) * SS, Y(0.34))], fill=INK + (150,), width=max(1, int(pen.lw * 0.45 * SS)))
        teat = [(0.27, 0.264), (0.30, 0.21), (0.36, 0.18), (0.43, 0.15), (0.44, 0.10), (0.47, 0.07), (0.50, 0.065), (0.53, 0.07), (0.56, 0.10), (0.57, 0.15), (0.64, 0.18), (0.70, 0.21), (0.73, 0.264)]
        tp = [(X(x, w), Y(y)) for x, y in teat]
        fill_through(img, (236, 232, 222), mask_of([tp + [(X(0.73, w), Y(0.266)), (X(0.27, w), Y(0.266))]], size))
        pen.line(tp, 0.9, 255, seed + 21)
        for yy in (0.55, 0.65, 0.75, 0.85):
            pen.line([(X(0.17, w), Y(yy)), (X(0.30, w), Y(yy))], 0.5, 170, seed + 22, wobble=0.1)

    return img.resize((W, H), Image.LANCZOS)

def cavity_table():
    """floor/rim for DrinkGlassImageView.cavity: 0.105 + 0.728 x (FLOOR(1-S) + S x unit y)."""
    rows = []
    for shape in SHAPES:
        top, bot = BOWL[shape]; ymin, ymax, _, _ = bowl_extent(shape)
        base = (ymax - ymin) * (BASE_FRAC.get(shape, 0.06 if shape in THICK_BASE else BASE_THIN))
        S = SCALE.get(shape, 1.0)
        fy = lambda y: round(0.105 + 0.728 * (FLOOR * (1 - S) + S * y), 2)
        rows.append((shape, fy(bot - base), fy(top)))
    return rows

def write_imageset(im, name):
    folder = os.path.join(ROOT, "App/Resources/Glasses.xcassets", name + ".imageset"); os.makedirs(folder, exist_ok=True)
    im.save(os.path.join(folder, name + ".png"), optimize=True)
    json.dump({"images": [{"filename": name + ".png", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}},
              open(os.path.join(folder, "Contents.json"), "w"), indent=2)

if __name__ == "__main__":
    args = sys.argv[1:]
    if "--cavity" in args:
        for shape, fl, rim in cavity_table(): print(f"        case .{shape}: return ({fl:.2f}, {rim:.2f})")
        sys.exit(0)
    outdir = args[0]; os.makedirs(outdir, exist_ok=True)
    def opt(name, default=None):
        return args[args.index(name) + 1] if name in args else default
    ids = opt("--drinks"); install = "--install" in args
    levels = [int(v) for v in opt("--levels", ",".join(map(str, LEVELS))).split(",")]
    cat = catalogue()
    if ids: cat = [d for d in cat if d["id"] in ids.split(",")]
    frames = {}
    for dk in cat:
        for lv in levels:
            im = draw_frame(dk, lv / 100)
            name = f"glass-{dk['id']}-{lv:03d}"
            im.save(os.path.join(outdir, name + ".png")); frames[name] = im
            if install: write_imageset(im, name)
        if dk["family"] == "beer":
            im = draw_frame(dk, 1.0, head_scale=1.6); name = f"glass-{dk['id']}-head"
            im.save(os.path.join(outdir, name + ".png")); frames[name] = im
            if install: write_imageset(im, name)
        print(dk["id"], "ok", flush=True)
    sheet = opt("--sheet")
    if sheet:
        cols = [f"glass-{d['id']}-{max(levels):03d}" for d in cat]
        S = Image.new("RGB", (W * len(cols) // 2, H // 2), (251, 248, 241))
        for i, n in enumerate(cols):
            fr = frames[n].resize((W // 2, H // 2), Image.LANCZOS)
            S.paste(fr, (i * W // 2, 0), fr)
        S.save(sheet)
