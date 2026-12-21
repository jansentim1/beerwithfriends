"""Pen-and-hatching glasses, Gijs's art direction (2026-12-21): every drink
drawn as if with a fine pen, hatching for shade, a flat colour for the drink,
a cream head on beers, the rim and the drink's surface as ellipses so the
glass has an opening, two reflection strokes, ice in the spirits and long
drinks, an olive in the cocktail. Twenty-one fill frames (every 5 %) plus a
thick-head pour frame per drink, in the same framing as the Cycles renders
(DrinkGlassImageView.cavity maps unit y to 0.105 + 0.728 y of the frame
height), so the app needs no change.

usage: python3 tools/sketch/sketch_glasses.py <outdir> [--drinks a,b] [--install] [--sheet sheet.png] [--levels 0,50,100]
  --install  also writes App/Resources/Glasses.xcassets/glass-<id>-<fill>.imageset
Geometry comes from tools/render/shapes.py (shared with the renders).
"""
import json, math, os, random, re, sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools/render"))
from shapes import SHAPES, WIDTH, BOWL, STEM, THICK_BASE, flatten  # noqa: E402

W, H, SS = 360, 590, 3              # frame, supersampling
UH = 0.728 * H                      # one unit of glass height in px (see cavity())
Y0 = 0.105 * H
LEVELS = list(range(0, 101, 5))     # every 5 %: sketches are cheap, so the drain is smooth
RIM = 0.115                         # the rim ellipse's half height as a fraction of its width: seen a little from above

INK = (43, 30, 21)                  # the pen, a warm near-black
PAPER_FOAM = (251, 248, 241)
STOUT_HEAD = (242, 228, 202)
# Flat drink colours, keyed by the catalogue's Liquid token. Sampled from
# Gijs's sheet where it had one (beer, wine, stout, cocktail, whisky).
LIQUID = {
    "amber": (245, 212, 143), "copper": (224, 168, 90), "hazy": (243, 223, 160), "blond": (242, 205, 120),
    "special": (184, 116, 47), "stout": (40, 22, 20), "red": (202, 86, 107), "white": (243, 230, 176),
    "rose": (240, 183, 189), "orange": (232, 150, 74), "bubbles": (243, 227, 166), "whisky": (229, 163, 89),
    "clear": (232, 236, 234), "gold": (236, 210, 122), "green": (207, 227, 168), "cola": (74, 42, 28),
    "water": (219, 232, 238), "milk": (246, 241, 228),
}
TRANSLUCENT = {"clear", "water"}
# Head size as a fraction of the glass height, as in the renders.
HEAD = {"vaasje": 0.15, "fluitje": 0.15, "tulip": 0.13}
HEAD_DEFAULT = 0.12
ICE = {"whisky", "rum", "gin", "cognac", "gintonic", "mojito", "cola"}
# How high a "full" glass is poured, as a fraction of the cavity: a whisky is
# two fingers, a wine a third of the bowl, a shot and a cocktail nearly to the
# rim. Beers are always poured to the rim, with the head above it (Gijs's sheet).
FILL_MAX = {"tumbler": 0.42, "wine": 0.48, "martini": 0.85, "shot": 0.62, "flute": 0.80}
FILL_DEFAULT = 0.92

def catalogue():
    s = open(os.path.join(ROOT, "BeerKit/Sources/BeerKit/Drinks.swift")).read()
    rows = re.findall(r'Drink\(id: "(\w+)", family: \.(\w+), label: "[^"]+", pushPhrase: "[^"]+", glass: \.(\w+), liquid: \.(\w+)', s)
    return [{"id": i, "family": f, "glass": g, "liquid": l} for i, f, g, l in rows]

# ---- unit box -> supersampled pixels ----
def X(x, w): return (W / 2 + (x - 0.5) * w * UH) * SS
def Y(y): return (Y0 + y * UH) * SS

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

def stroke(draw, pts, width, alpha=255, seed=0, closed=False, colour=INK, ghost=True):
    """A pen line: a wobbling main pass and two thinner offset passes, so the
    line has the scratchy weight of Gijs's sheet."""
    if closed: pts = pts + pts[:1]
    main = jitter(pts, 0.9 * SS, seed)
    draw.line(main, fill=colour + (alpha,), width=max(1, int(width * SS)), joint="curve")
    if ghost:
        g = [(x + 1.3 * SS, y + 0.6 * SS) for x, y in jitter(pts, 1.6 * SS, seed + 7)]
        draw.line(g, fill=colour + (int(alpha * 0.7),), width=max(1, int(width * SS * 0.65)), joint="curve")
        g2 = [(x - 0.9 * SS, y - 0.4 * SS) for x, y in jitter(pts, 1.2 * SS, seed + 13)]
        draw.line(g2, fill=colour + (int(alpha * 0.4),), width=max(1, int(width * SS * 0.5)), joint="curve")
    for (x, y) in (main[0], main[-1]):
        r = width * SS / 2
        draw.ellipse((x - r, y - r, x + r, y + r), fill=colour + (alpha,))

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

def hatch(box, spacing, angle_deg, width, alpha, seed, lengths=(0.55, 1.0), colour=INK):
    """Parallel pen strokes over `box` (x0,y0,x1,y1): a layer and its offset."""
    x0, y0, x1, y1 = [int(v) for v in box]
    if x1 <= x0 or y1 <= y0: return None, (0, 0)
    layer = Image.new("RGBA", (x1 - x0 + 1, y1 - y0 + 1), (0, 0, 0, 0)); d = ImageDraw.Draw(layer)
    rnd = random.Random(seed)
    a = math.radians(angle_deg); dx, dy = math.sin(a), math.cos(a)
    if abs(dy) < 0.2:   # horizontal hatching: rows
        n = int((y1 - y0) / spacing) + 2
        for i in range(n):
            y = i * spacing + rnd.uniform(-0.25, 0.25) * spacing
            L = (x1 - x0) * rnd.uniform(*lengths); xs = rnd.uniform(0, (x1 - x0) - L)
            d.line([(xs, y), (xs + L, y + L * dy / max(abs(dx), 1e-6) * 0)], fill=colour + (alpha,), width=max(1, int(width * SS)))
    else:
        n = int((x1 - x0) / spacing) + 2
        for i in range(n):
            x = i * spacing + rnd.uniform(-0.25, 0.25) * spacing
            L = (y1 - y0) * rnd.uniform(*lengths); ys = rnd.uniform(0, (y1 - y0) - L)
            d.line([(x, ys), (x + dx * L, ys + dy * L)], fill=colour + (alpha,), width=max(1, int(width * SS)))
    return layer, (x0, y0)

def paste_through(canvas, layer, offset, mask):
    if layer is None: return
    ox, oy = offset
    region = mask.crop((ox, oy, ox + layer.width, oy + layer.height))
    cut = Image.composite(layer, Image.new("RGBA", layer.size, (0, 0, 0, 0)), region)
    canvas.alpha_composite(cut, (ox, oy))

def fill_through(canvas, colour, mask, alpha=255):
    bb = mask.getbbox()
    if not bb: return
    layer = Image.new("RGBA", (bb[2] - bb[0], bb[3] - bb[1]), colour + (alpha,))
    paste_through(canvas, layer, (bb[0], bb[1]), mask)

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

def draw_frame(drink, level, head_scale=1.0):
    shape, liquid, family = drink["glass"], drink["liquid"], drink["family"]
    w = WIDTH[shape]; size = (W * SS, H * SS)
    img = Image.new("RGBA", size, (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    seed = sum(map(ord, drink["id"]))
    upts = unit_pts(shape); bowl = poly_px(shape); bmask = mask_of([bowl], size)
    top, bot = BOWL[shape]
    ymin, ymax, xmin, xmax = bowl_extent(shape)
    base = (0.06 if shape in THICK_BASE else 0.03)      # the glass floor, as in the renders
    floor = bot - base
    cavity = floor - top
    rimx = width_at(shape, ymin + 0.004)
    rim_w = (X(rimx[1], w) - X(rimx[0], w)) if rimx else 0
    rim_ry = rim_w * RIM
    is_beer = family == "beer"
    alpha_liquid = 150 if liquid in TRANSLUCENT else 255

    def surface_ellipse(y, inset=1.5 * SS):
        sx = width_at(shape, y)
        if not sx: return None
        x0, x1 = X(sx[0], w), X(sx[1], w)
        return ((x0 + x1) / 2, Y(y), (x1 - x0) / 2 - inset, (x1 - x0) * RIM)
    def disc(e):
        """The ellipse's area, clipped to the bowl."""
        cx, cy, rx, ry = e
        return intersect(ell_mask(cx, cy, rx, ry, size), bmask)

    # ---- the drink ----
    head_full = (HEAD.get(shape, HEAD_DEFAULT) if is_beer else 0.0)
    head = head_full * (0.5 + 0.5 * level) * head_scale
    surface = None
    if level > 0.01:
        surface = floor - cavity * level * (1.0 if is_beer else FILL_MAX.get(shape, FILL_DEFAULT))
        if is_beer:
            surface = min(floor - 0.02, surface + 0.7 * head_full * (0.5 + 0.5 * level))
        col = LIQUID[liquid]
        se = surface_ellipse(surface)
        lmask = band_mask(bmask, Y(surface), Y(floor))
        if se: lmask = union(lmask, disc(se))       # the surface, seen a little from above
        lmask = erode(lmask, 1.2 * SS)
        fill_through(img, col, lmask, alpha_liquid)
        # shade: hatching down the right third of the drink
        lx = width_at(shape, min(floor - 0.01, surface + 0.5 * (floor - surface)))
        if lx:
            xr = X(lx[1], w); xl = X(lx[0], w)
            layer, off = hatch((xl + (xr - xl) * 0.55, Y(surface), xr, Y(floor)), 4.2 * SS, -6, 1.1, 80, seed + 1)
            paste_through(img, layer, off, lmask)
        if se and not is_beer:
            cx, cy, rx, ry = se
            fill_through(img, lighter(col, 0.22), disc(se), alpha_liquid)
            stroke(d, ellipse_pts(cx, cy, rx, ry, math.pi, 2 * math.pi, 32), 1.3, 120, seed + 2, ghost=False)   # back
            stroke(d, ellipse_pts(cx, cy, rx, ry, 0, math.pi, 32), 1.6, 200, seed + 2, ghost=False)            # front
        # ice in the spirits and the long drinks
        if drink["id"] in ICE and level > 0.15:
            rnd = random.Random(seed + 30)
            sx = width_at(shape, surface + 0.02) or width_at(shape, floor - 0.05)
            bw = X(sx[1], w) - X(sx[0], w); cube = bw * 0.30
            for k, (fx, dy) in enumerate([(0.30, -0.35), (0.64, 0.05)]):
                cx = X(sx[0], w) + bw * fx + rnd.uniform(-2, 2) * SS
                cy = Y(surface) + cube * dy + cube * 0.3
                cy = min(cy, Y(floor) - cube * 0.55)
                pts = [(cx - cube / 2, cy - cube / 2 + cube * 0.12), (cx + cube / 2, cy - cube / 2 - cube * 0.08),
                       (cx + cube / 2 - cube * 0.04, cy + cube / 2), (cx - cube / 2 + cube * 0.06, cy + cube / 2 + cube * 0.06)]
                cm = Image.composite(mask_of([pts], size), Image.new("L", size, 0), bmask)
                fill_through(img, (250, 250, 247), cm, 190)
                layer, off = hatch((cx - cube / 2, cy - cube / 2, cx + cube / 2, cy + cube / 2), 3.2 * SS, -35, 0.9, 80, seed + 35 + k, (0.5, 1.0))
                paste_through(img, layer, off, cm)
                stroke(d, pts, 1.8, 235, seed + 31 + k, closed=True)
                stroke(d, [(cx - cube * 0.25, cy - cube * 0.2), (cx - cube * 0.05, cy + cube * 0.25)], 1.1, 120, seed + 33 + k, ghost=False)
        # bubbles in a beer or something fizzy
        if is_beer or liquid in ("bubbles", "water", "cola"):
            rnd = random.Random(seed + 3)
            for i in range(14 if is_beer else 9):
                yy = rnd.uniform(surface + 0.03, floor - 0.03)
                xx = width_at(shape, yy)
                if not xx: continue
                x = rnd.uniform(xx[0] + 0.06, xx[1] - 0.06); r = rnd.uniform(1.4, 3.0) * SS
                cx, cy = X(x, w), Y(yy)
                d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=INK + (110,), width=max(1, int(0.9 * SS)))
        # the head
        if is_beer and head > 0:
            foam_top = surface - head
            cream = STOUT_HEAD if liquid == "stout" else PAPER_FOAM
            inside_top = max(foam_top, ymin)
            fmask = band_mask(bmask, Y(inside_top), Y(surface))
            if se: fmask = union(fmask, disc(se))     # the head's underside, bulging forward
            te = surface_ellipse(foam_top) if foam_top >= ymin - 0.002 else None
            if te: fmask = union(fmask, disc(te))     # its top face
            fmask = erode(fmask, 1.0 * SS)
            fill_through(img, cream, fmask)
            if se:   # the beer line under the head, seen through the glass
                cx, cy, rx, ry = se
                stroke(d, ellipse_pts(cx, cy, rx, ry, 0, math.pi, 32), 1.3, 150, seed + 40, ghost=False)
            if foam_top < ymin - 0.002:
                # the crown above the rim: scallops
                rx_ = width_at(shape, ymin + 0.005)
                x0, x1 = X(rx_[0], w) + 1.5 * SS, X(rx_[1], w) - 1.5 * SS; yr = Y(ymin + 0.004)
                over = Y(ymin) - Y(foam_top)
                n = 6; pts = [(x0, yr)]
                for i in range(n):
                    xa = x0 + (x1 - x0) * i / n; xb = x0 + (x1 - x0) * (i + 1) / n
                    for t in [k / 8 for k in range(1, 9)]:
                        pts.append((xa + (xb - xa) * t, yr - over * (0.55 + 0.45 * math.sin(math.pi * t)) * (0.85 + 0.15 * math.sin(2.1 * i))))
                pts.append((x1, yr))
                crown = pts + [(x1, yr + rim_ry + 2 * SS), (x0, yr + rim_ry + 2 * SS)]
                fill_through(img, cream, mask_of([crown], size))
                stroke(d, pts, 1.6, 230, seed + 4)
            else:
                # the head's top inside the glass: a scalloped ellipse
                if te:
                    cx, cy, rx, ry = te
                    pts = [(x, y - (1.5 * SS) * abs(math.sin(i * 1.7))) for i, (x, y) in enumerate(ellipse_pts(cx, cy, rx, ry, 0, math.pi, 40))]
                    stroke(d, pts, 1.5, 200, seed + 4, ghost=False)
                    stroke(d, ellipse_pts(cx, cy, rx, ry, math.pi, 2 * math.pi, 32), 1.2, 110, seed + 5, ghost=False)
            rnd = random.Random(seed + 5)
            for i in range(10):
                yy = rnd.uniform(inside_top + 0.01, surface - 0.01)
                xx = width_at(shape, yy)
                if not xx: continue
                x = rnd.uniform(xx[0] + 0.08, xx[1] - 0.08); r = rnd.uniform(0.9, 1.8) * SS
                cx, cy = X(x, w), Y(yy)
                d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=INK + (90,), width=max(1, int(0.8 * SS)))
        # garnish
        if drink["id"] == "cocktail":
            sx = width_at(shape, surface + 0.01)
            if sx:
                x0, x1 = X(sx[0], w), X(sx[1], w); ys = Y(surface)
                p0 = (x0 + (x1 - x0) * 0.30, ys - 0.11 * UH * SS); p1 = (x0 + (x1 - x0) * 0.78, ys + 0.03 * UH * SS)
                stroke(d, [p0, p1], 1.4, 230, seed + 50, ghost=False)
                ox, oy = p0[0] + (p1[0] - p0[0]) * 0.62, p0[1] + (p1[1] - p0[1]) * 0.62; r = 0.016 * UH * SS
                d.ellipse((ox - r, oy - r, ox + r, oy + r), fill=(126, 140, 60, 255), outline=INK + (230,), width=max(1, int(1.2 * SS)))
                d.ellipse((ox - r * 0.35, oy - r * 0.35, ox + r * 0.35, oy + r * 0.35), fill=(205, 70, 60, 255))
        if drink["id"] == "margarita" and rimx:
            # a lime wedge on the rim
            cx = X(rimx[1], w) - 0.01 * UH * SS; cy = Y(ymin); r = 0.03 * UH * SS
            wedge = ellipse_pts(cx, cy, r, r, math.pi * 0.5, math.pi * 1.5, 24) + [(cx, cy + r), (cx, cy - r)]
            fill_through(img, (190, 220, 120), mask_of([wedge], size))
            stroke(d, wedge, 1.3, 220, seed + 51, closed=True, ghost=False)

    # ---- the glass ----
    # the walls: dense pen hatching down the right fifth and a lighter strip on the left
    wall = bmask
    layer, off = hatch((X(xmin + (xmax - xmin) * 0.78, w), Y(ymin), X(xmax, w), Y(ymax)), 3.6 * SS, -4, 1.0, 190, seed + 6, (0.4, 0.95))
    paste_through(img, layer, off, wall)
    layer, off = hatch((X(xmin, w), Y(ymin), X(xmin + (xmax - xmin) * 0.10, w), Y(ymax)), 4.0 * SS, -4, 0.9, 120, seed + 8, (0.35, 0.8))
    paste_through(img, layer, off, wall)
    # two reflection strokes down the left of the bowl
    for k, fx in enumerate((0.20, 0.27)):
        ya = ymin + (ymax - ymin) * (0.14 + 0.04 * k); yb = ymin + (ymax - ymin) * (0.52 - 0.10 * k)
        xa = width_at(shape, ya); xb = width_at(shape, yb)
        if xa and xb:
            stroke(d, [(X(xa[0] + (xa[1] - xa[0]) * fx, w), Y(ya)), (X(xb[0] + (xb[1] - xb[0]) * fx, w), Y(yb))], 1.1, 75, seed + 60 + k, ghost=False)
    # the thick floor of a heavy glass: the floor as an ellipse, vertical ribs under it
    if shape in THICK_BASE:
        fe = surface_ellipse(floor, inset=1.0 * SS)
        if fe:
            cx, cy, rx, ry = fe
            stroke(d, ellipse_pts(cx, cy, rx, ry, math.pi, 2 * math.pi, 40), 1.3, 110, seed + 9, ghost=False)
            stroke(d, ellipse_pts(cx, cy, rx, ry, 0, math.pi, 40), 1.8, 220, seed + 9)
            layer, off = hatch((X(xmin, w), cy + ry * 0.6, X(xmax, w), Y(bot)), 3.0 * SS, 0, 1.1, 170, seed + 10, (0.75, 1.0))
            paste_through(img, layer, off, bmask)
    # outline: from the right end of the rim round the bottom to the left end, open at
    # the top, where the rim ellipse closes the glass
    stroke(d, bowl[1:] + bowl[:1], 3.2, 255, seed + 11)
    # the rim: the back arc light, the front arc dark; hidden under an overflowing head
    overflow = is_beer and surface is not None and (surface - head) < ymin - 0.002
    if rimx and not overflow:
        cx = (X(rimx[0], w) + X(rimx[1], w)) / 2; cy = Y(ymin + 0.004); rx = rim_w / 2
        stroke(d, ellipse_pts(cx, cy, rx, rim_ry, math.pi, 2 * math.pi, 40), 1.8, 170, seed + 70, ghost=False)
        stroke(d, ellipse_pts(cx, cy, rx, rim_ry, 0, math.pi, 40), 2.6, 255, seed + 71)
    # stem and foot
    if shape in STEM:
        stop, hw, fw, fy = STEM[shape]
        sx0, sx1 = X(0.5 - hw, w), X(0.5 + hw, w)
        yA, yB = Y(stop), Y(fy - 0.02)
        flare = (sx1 - sx0) * 0.6; yF = yA + 0.05 * UH * SS
        stroke(d, [(sx0 - flare, yA), (sx0, yF), (sx0 * 0.97 + sx1 * 0.03, yB)], 2.4, 255, seed + 12)
        stroke(d, [(sx1 + flare, yA), (sx1, yF), (sx1 * 0.97 + sx0 * 0.03, yB)], 2.4, 255, seed + 13)
        fx0, fx1 = X(0.5 - fw / 2, w), X(0.5 + fw / 2, w); fyc = Y(fy - 0.012); fh = (fx1 - fx0) * RIM * 0.8
        foot = ellipse_pts((fx0 + fx1) / 2, fyc, (fx1 - fx0) / 2, fh, n=40)
        fm = mask_of([foot], size)
        layer, off = hatch((fx0, fyc, fx1, fyc + fh), 3.0 * SS, 0, 1.0, 150, seed + 14, (0.6, 1.0))
        paste_through(img, layer, off, fm)
        stroke(d, foot, 2.4, 255, seed + 15, closed=True)
    if shape == "stein":
        hp = [(0.64, 0.24), (0.86, 0.30), (0.92, 0.38), (0.93, 0.46), (0.90, 0.56), (0.84, 0.62), (0.64, 0.70)]
        stroke(d, [(X(x, w), Y(y)) for x, y in hp], 3.0, 255, seed + 16)
        inner = [(0.64, 0.30), (0.82, 0.35), (0.87, 0.42), (0.87, 0.50), (0.83, 0.58), (0.64, 0.64)]
        stroke(d, [(X(x, w), Y(y)) for x, y in inner], 2.0, 200, seed + 17)
    if shape == "bottle":
        c = [(0.21, 0.345), (0.21, 0.264), (0.79, 0.264), (0.79, 0.345)]
        stroke(d, [(X(x, w), Y(y)) for x, y in c], 2.6, 255, seed + 18)
        layer, off = hatch((X(0.22, w), Y(0.268), X(0.78, w), Y(0.34)), 5.0 * SS, 0, 1.0, 120, seed + 19, (0.9, 1.0))
        rm = mask_of([[(X(0.215, w), Y(0.266)), (X(0.785, w), Y(0.266)), (X(0.785, w), Y(0.343)), (X(0.215, w), Y(0.343))]], size)
        paste_through(img, layer, off, rm)
        teat = [(0.27, 0.264), (0.30, 0.21), (0.36, 0.18), (0.43, 0.15), (0.44, 0.10), (0.47, 0.07), (0.50, 0.065), (0.53, 0.07), (0.56, 0.10), (0.57, 0.15), (0.64, 0.18), (0.70, 0.21), (0.73, 0.264)]
        tp = [(X(x, w), Y(y)) for x, y in teat]
        fill_through(img, (236, 232, 222), mask_of([tp + [(X(0.73, w), Y(0.266)), (X(0.27, w), Y(0.266))]], size))
        stroke(d, tp, 2.4, 255, seed + 20)
        for yy in (0.55, 0.65, 0.75, 0.85):
            stroke(d, [(X(0.17, w), Y(yy)), (X(0.30, w), Y(yy))], 1.6, 170, seed + 21, ghost=False)

    return img.resize((W, H), Image.LANCZOS)

def write_imageset(im, name):
    folder = os.path.join(ROOT, "App/Resources/Glasses.xcassets", name + ".imageset"); os.makedirs(folder, exist_ok=True)
    im.save(os.path.join(folder, name + ".png"), optimize=True)
    json.dump({"images": [{"filename": name + ".png", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}},
              open(os.path.join(folder, "Contents.json"), "w"), indent=2)

if __name__ == "__main__":
    args = sys.argv[1:]; outdir = args[0]; os.makedirs(outdir, exist_ok=True)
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
