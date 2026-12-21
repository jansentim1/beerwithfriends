"""Trace the six glasses on Gijs's sheet (tools/sketch/ref/gijs_drankglazen_2026-12-21.jpg)
into unit-box silhouettes for shapes.py, so the app's glasses are his glasses,
not an approximation of them (Tim, 2026-12-21: "maak 'm gewoon precies hetzelfde").

For each empty glass: threshold the ink, close the gaps, flood the paper from
the border, and what is left is the glass as a solid. Per row the left and
right edge give a half-width profile, symmetrised about the axis and smoothed.
Stemmed glasses are split where the bowl narrows into the stem; the stem and
foot keep their own profile (UNDER), drawn as traced.

usage: python3 tools/sketch/trace_gijs.py [--overlay out.png]   (writes tools/render/shapes_gijs.py)
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SHEET = os.path.join(HERE, "ref/gijs_drankglazen_2026-12-21.jpg")
# Crops of the EMPTY glasses on the 1400x1000 sheet, and whether they stand on a stem.
GLASSES = {
    "fluitje": ((125, 150, 235, 400), True),    # "Beer": slender bowl on a stem
    "wine":    ((555, 175, 665, 400), True),
    "tulip":   ((975, 150, 1105, 400), False),  # "Stout": the pint
    "shot":    ((140, 680, 210, 780), False),
    "martini": ((535, 570, 665, 780), True),
    "tumbler": ((975, 625, 1105, 780), False),  # "Whiskey"
}
TOP, BOT = 0.03, 0.97      # the silhouette spans this much of the unit box's height
MARGIN = 0.04              # and this much is left either side for the pen's wobble

def solid(crop):
    g = np.asarray(crop.convert("L"), dtype=np.uint8)
    ink = Image.fromarray(((g < 205) * 255).astype(np.uint8))
    closed = ink.filter(ImageFilter.MaxFilter(5))           # close the gaps between strokes
    pad = Image.new("L", (closed.width + 2, closed.height + 2), 0); pad.paste(closed, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)                   # the paper, from outside
    arr = np.asarray(pad)[1:-1, 1:-1]
    inside = Image.fromarray(((arr != 128) * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(5))
    return np.asarray(inside) > 0

def profile(mask):
    rows = []
    for y in range(mask.shape[0]):
        xs = np.where(mask[y])[0]
        rows.append((xs.min(), xs.max()) if len(xs) else None)
    return rows

def smooth(v, k=5):
    v = np.asarray(v, dtype=float); out = v.copy(); n = len(v)
    for i in range(n):
        a, b = max(0, i - k // 2), min(n, i + k // 2 + 1); out[i] = v[a:b].mean()
    return out

def trace(name):
    box, stemmed = GLASSES[name]
    crop = Image.open(SHEET).crop(box)
    mask = solid(crop)
    rows = profile(mask)
    ys = [y for y, r in enumerate(rows) if r]
    y0, y1 = ys[0], ys[-1]
    height = y1 - y0 + 1
    left = np.array([rows[y][0] for y in range(y0, y1 + 1)], dtype=float)
    right = np.array([rows[y][1] for y in range(y0, y1 + 1)], dtype=float)
    # the axis: the mean centre of the widest third of the rows
    widths = right - left
    wide = widths >= np.percentile(widths, 66)
    cx = ((left + right) / 2)[wide].mean()
    half = smooth(np.maximum(right - cx, cx - left))         # symmetric: the fuller side wins
    max_half = half.max()
    # unit box: height TOP..BOT, x centred on 0.5, the widest row at MARGIN..1-MARGIN
    width_ratio = (2 * max_half / height) * (BOT - TOP) / (1 - 2 * MARGIN)
    def ux(h): return 0.5 + (h / max_half) * (0.5 - MARGIN)
    def uy(i): return TOP + (BOT - TOP) * i / (height - 1)
    n = len(half)
    # the rim: the top rows are the upper half of the rim ellipse, where the
    # half-width grows by pixels per row; the bowl's wall grows by a fraction of
    # a pixel. The rim's centre is the first row where the growth settles.
    raw = np.maximum(right - cx, cx - left)
    r = 1
    while r < n - 2 and (raw[r + 1] - raw[r]) > 0.6: r += 1
    rim_rows = max(r, 1)
    rim_half = half[rim_rows]
    rim_ratio = (rim_rows / height) * (BOT - TOP) / (2 * (rim_half / max_half) * (0.5 - MARGIN) * width_ratio)
    if stemmed:
        # the bowl ends where, going down from the widest row, the half-width
        # first drops under 18 % of the maximum
        imax = int(np.argmax(half)); split = imax
        while split < n - 1 and half[split] > 0.18 * max_half: split += 1
        bowl_rows = range(rim_rows, split + 1)
        under_rows = range(split, n)
    else:
        bowl_rows = range(rim_rows, n); under_rows = None
    # The pen's own thickness fattens the bottom rows of a heavy glass into a
    # spur, so the last two rows go and the corner is sampled row by row.
    rows_ = list(bowl_rows)
    if not stemmed: rows_ = rows_[:-2]
    step = max(1, len(rows_) // 40)
    keep = sorted(set(rows_[::step]) | set(rows_[-8:]))
    bowl = [(ux(half[i]), uy(i)) for i in keep]
    out = {"bowl": [(round(x, 4), round(y, 4)) for x, y in bowl], "width": round(width_ratio, 4), "stemmed": stemmed,
           "rim_ratio": round(float(rim_ratio), 4)}
    if under_rows:
        ustep = max(1, len(under_rows) // 30)
        out["under"] = [(round(ux(half[i]), 4), round(uy(i), 4)) for i in under_rows[::ustep]] + [(round(ux(half[n - 1]), 4), round(uy(n - 1), 4))]
    return out, crop, mask, (cx, y0, height, max_half)

if __name__ == "__main__":
    traced = {}; panels = []
    for name in GLASSES:
        t, crop, mask, _ = trace(name); traced[name] = t
        ov = crop.convert("RGBA"); d = ImageDraw.Draw(ov)
        red = Image.new("RGBA", ov.size, (220, 40, 40, 90)); ov.alpha_composite(Image.composite(red, Image.new("RGBA", ov.size, (0, 0, 0, 0)), Image.fromarray((mask * 255).astype(np.uint8))))
        panels.append(ov.resize((ov.width * 3, ov.height * 3), Image.NEAREST))
        print(name, "width", t["width"], "rim_ratio", t["rim_ratio"], "bowl pts", len(t["bowl"]), "under", len(t.get("under", [])))
    with open(os.path.join(HERE, "../render/shapes_gijs.py"), "w") as f:
        f.write('"""Generated by trace_gijs.py from Gijs\'s sheet: do not edit by hand."""\n')
        f.write("TRACED = " + repr(traced).replace("}, '", "},\n '") + "\n")
    if "--overlay" in sys.argv:
        W = sum(p.width for p in panels) + 20 * len(panels); H = max(p.height for p in panels)
        sheet = Image.new("RGB", (W, H), (251, 248, 241)); x = 0
        for p in panels: sheet.paste(p, (x, 0), p); x += p.width + 20
        sheet.save(sys.argv[sys.argv.index("--overlay") + 1])
