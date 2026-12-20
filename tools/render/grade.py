"""Colour grade for the rendered frames: the liquid region (what differs from
the empty frame, minus the white foam) gets the drink's target hue and
saturation. Cycles kept washing beer out to straw or tan whatever the studio
did; a photo of a pils is simply golden, so the grade says so.

usage: ~/.venvs/blender/bin/python tools/render/grade.py <frame.png> <empty.png> <drinkId> <out.png>
Also importable: grade(frame_img, empty_img, drinkId) -> RGBA image.
"""
import sys
from PIL import Image, ImageChops, ImageFilter

# Target liquid colours per drink (sRGB 0..1), plus how cloudy the drink is
# (0 = clear, shading from the render shows through; 1 = opaque, flat colour).
# Beers: BJCP SRM for the style -> sRGB through the olfarve spectral model at a
# 5 cm path (pils 3.5, helles 4, witbier 3, blond 6, tripel 7, IPA 9, bitter 10,
# dubbel 17, stout 40). Wine: red is the ISCC-NBS "wine" #722F37 brightened a
# step towards ruby; white pale straw, rosé salmon, orange wine amber. Spirits
# and the rest from common swatches.
TARGET = {
 "pils":      ((0.92, 0.70, 0.26), 0.15), "stein":    ((0.91, 0.67, 0.19), 0.15),
 "witbier":   ((0.99, 0.90, 0.58), 0.85), "blond":    ((0.86, 0.56, 0.08), 0.20),
 "tripel":    ((0.83, 0.50, 0.05), 0.25), "ipa":      ((0.77, 0.41, 0.04), 0.25),
 "pint":      ((0.74, 0.37, 0.03), 0.20), "special":  ((0.56, 0.17, 0.03), 0.35),
 "stout":     ((0.06, 0.02, 0.012), 0.92),
 "red":       ((0.70, 0.13, 0.21), 0.50), "wine":     ((0.70, 0.13, 0.21), 0.50),
 "white":     ((0.99, 0.93, 0.72), 0.10), "rose":     ((0.95, 0.62, 0.66), 0.20),
 "orange":    ((0.86, 0.55, 0.24), 0.30), "bubbles":  ((0.96, 0.90, 0.60), 0.10),
 "whisky":    ((0.76, 0.46, 0.14), 0.25), "rum":      ((0.34, 0.13, 0.035), 0.15),
 "gin":       ((0.74, 0.85, 0.88), 0.12), "jenever":  ((0.82, 0.78, 0.56), 0.12), "cognac":   ((0.62, 0.31, 0.09), 0.15),
 "cocktail":  ((0.74, 0.90, 0.58), 0.25), "spritz":   ((1.00, 0.46, 0.12), 0.35),
 "gintonic":  ((0.76, 0.86, 0.90), 0.12), "mojito":   ((0.80, 0.92, 0.74), 0.30), "margarita": ((0.88, 0.93, 0.62), 0.25),
 "tequila":   ((0.90, 0.80, 0.46), 0.12), "sambuca":  ((0.84, 0.84, 0.78), 0.12), "vodka": ((0.78, 0.83, 0.90), 0.12),
 "jagermeister": ((0.16, 0.06, 0.02), 0.60), "salmari": ((0.08, 0.05, 0.045), 0.60),
 "limoncello": ((0.96, 0.88, 0.22), 0.60),
 "babymilk":  ((0.97, 0.95, 0.90), 0.95), "water":    ((0.68, 0.82, 0.92), 0.12), "cola":     ((0.15, 0.05, 0.015), 0.60),
}
HEADS = {"pils", "stein", "witbier", "blond", "tripel", "ipa", "pint", "special", "stout"}
# Head colour and how much of the render's bubble texture to keep: lagers and
# witbier have a white, coarse, bubbly head; a stout's is cream, dense and
# smooth (Guinness: nitrogen head, flat top, off-white).
HEAD_STYLE = {"stout": ((0.95, 0.89, 0.78), 0.30), "special": ((0.97, 0.94, 0.88), 0.45)}
DEFAULT_HEAD = ((0.99, 0.98, 0.96), 0.65)

def grade(frame, empty, drink, thick=False):
    t = TARGET.get(drink)
    if t is None: return frame
    (tr, tg, tb), cloud = t
    f = frame.convert("RGBA"); e = empty.convert("RGBA").resize(f.size)
    W, H = f.size
    rgb = f.convert("RGB")
    alpha = f.split()[3].point(lambda v: 255 if v > 120 else 0)
    diff = ImageChops.difference(rgb, e.convert("RGB")).convert("L")
    changed = ImageChops.multiply(diff.point(lambda v: 255 if v > 14 else 0), alpha)
    # Close the holes a cloudy liquid leaves in the diff (where it happens to
    # match the empty glass), so the whole body gets the colour.
    changed = changed.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.MinFilter(13))
    changed = ImageChops.multiply(changed, alpha)
    box = changed.getbbox()
    if not box: return frame
    x0, y0, x1, y1 = box
    # The liquid starts at the first row that is mostly changed; the sparse
    # rows above it are rim reflections that differ a little from the empty
    # glass and must not be tinted.
    from PIL import ImageStat
    for yy in range(y0, y1):
        if ImageStat.Stat(changed.crop((x0, yy, x1, yy + 1))).mean[0] > 255 * 0.40:
            y0 = yy; break
    above = Image.new("L", (W, H), 0); above.paste(255, (0, y0, W, H))
    changed = ImageChops.multiply(changed, above)
    luma = rgb.convert("L")
    sat = rgb.convert("HSV").split()[1]
    head = Image.new("L", (W, H), 0)
    if drink in HEADS:
        # The head is the top band of the changed region, as tall as the render's
        # head: 7% of the glass for lagers, 10% for the stout, twice that on the
        # thick-head pour frame. Geometry, not brightness: a thin head on a half
        # glass is tinted by the beer behind it and a brightness test misses it.
        glass_h = H * 0.74
        frac = {"stout": 0.10, "witbier": 0.07}.get(drink, 0.07) * (2.0 if thick else 1.0)
        band = int(glass_h * frac) + 4
        top = Image.new("L", (W, H), 0); top.paste(255, (x0, y0, x1, min(y1, y0 + band)))
        head = ImageChops.multiply(changed, top)
    body = ImageChops.subtract(changed, head)
    if cloud > 0.7:
        # A cloudy drink is opaque: the whole glass below the head is liquid,
        # whatever the diff found. Use the silhouette between the head and the foot.
        rows = Image.new("L", (W, H), 0)
        hb = head.getbbox()
        rows.paste(255, (x0, (hb[3] - 2) if hb else y0, x1, y1))
        solid = f.split()[3].point(lambda v: 255 if v > 215 else 0)   # the glass, not its soft shadow
        body = ImageChops.subtract(ImageChops.multiply(solid, rows), head)
    grad = Image.linear_gradient("L").resize((W, H))      # 0 top -> 255 bottom
    def channel(c):
        base = luma.point(lambda L: min(255, int(255 * c * ((1 - cloud) * (0.45 + 0.95 * L / 255) + cloud * (0.82 + 0.25 * L / 255)))))
        top_ = base.point(lambda x: min(255, int(x * 1.10)))
        bot = base.point(lambda x: int(x * 0.88))
        return Image.composite(bot, top_, grad)
    graded = Image.merge("RGB", (channel(tr), channel(tg), channel(tb)))
    # The brightest highlights keep half their white, so glass still glints.
    shine = luma.point(lambda x: 128 if x > 248 else 255)
    body_mask = ImageChops.multiply(body, shine).filter(ImageFilter.GaussianBlur(1.0))
    out = Image.composite(graded, rgb, body_mask)
    if drink in HEADS:
        (hr, hg, hb), texture = HEAD_STYLE.get(drink, DEFAULT_HEAD)
        # Keep the render's bubble shading as texture, lifted to the head colour.
        def hchan(c):
            return luma.point(lambda L: min(255, int(255 * c * ((1 - texture) + texture * (0.55 + 0.6 * L / 255)))))
        headcol = Image.merge("RGB", (hchan(hr), hchan(hg), hchan(hb)))
        out = Image.composite(headcol, out, head.filter(ImageFilter.GaussianBlur(0.6)))
    return Image.merge("RGBA", (*out.split(), f.split()[3]))

if __name__ == "__main__":
    frame, empty, drink, out = sys.argv[1:5]
    grade(Image.open(frame), Image.open(empty), drink, thick=frame.endswith("h.png")).save(out)
    print("graded", out)
