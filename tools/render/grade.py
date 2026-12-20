"""Colour grade for the rendered frames: the liquid region (what differs from
the empty frame, minus the white foam) gets the drink's target hue and
saturation. Cycles kept washing beer out to straw or tan whatever the studio
did; a photo of a pils is simply golden, so the grade says so.

usage: ~/.venvs/blender/bin/python tools/render/grade.py <frame.png> <empty.png> <liquid> <out.png>
Also importable: grade(frame_img, empty_img, liquid) -> RGBA image.
"""
import sys
from PIL import Image, ImageChops, ImageFilter

# liquid token -> (hue 0..360, min saturation 0..1, value multiplier, strength 0..1)
TINT = {
 "amber":   (46, 0.85, 1.15, 0.92), "copper":  (30, 0.85, 0.85, 0.9), "blond": (45, 0.72, 1.05, 0.9),
 "special": (24, 0.90, 0.70, 0.9), "stout":   (20, 0.70, 0.22, 0.95), "hazy": (48, 0.55, 1.05, 0.85),
 "red":     (352, 0.92, 0.48, 0.95), "rose":   (345, 0.45, 1.00, 0.7), "orange": (28, 0.85, 0.95, 0.9),
 "whisky":  (32, 0.85, 0.80, 0.9), "cola":    (22, 0.75, 0.25, 0.95), "milk":  (45, 0.08, 1.05, 0.5),
 "green":   (95, 0.45, 1.00, 0.7), "gold":    (48, 0.55, 1.05, 0.7), "bubbles": (50, 0.40, 1.05, 0.6),
 "white":   (55, 0.30, 1.05, 0.5), "clear": None, "water": None,
}

def grade(frame, empty, liquid):
    t = TINT.get(liquid)
    if t is None: return frame
    hue, sat, vmul, strength = t
    f = frame.convert("RGBA"); e = empty.convert("RGBA").resize(f.size)
    W, H = f.size
    rgb = f.convert("RGB")
    alpha = f.split()[3].point(lambda v: 255 if v > 120 else 0)
    # The changed region against the empty glass is liquid plus head.
    diff = ImageChops.difference(rgb, e.convert("RGB")).convert("L")
    changed = ImageChops.multiply(diff.point(lambda v: 255 if v > 14 else 0), alpha)
    box = changed.getbbox()
    if not box: return frame
    x0, y0, x1, y1 = box
    # The head is the top band of that region (beers only, by the TINT table
    # having a head: amber, copper, blond, special, stout, hazy).
    has_head = liquid in ("amber", "copper", "blond", "special", "stout", "hazy")
    band = int((y1 - y0) * 0.13) + 6 if has_head else 0
    head_rect = Image.new("L", (W, H), 0)
    if band:
        head_rect.paste(255, (x0, y0, x1, min(y1, y0 + band)))
    head = ImageChops.multiply(changed, head_rect)
    body = ImageChops.multiply(changed, ImageChops.invert(head_rect))
    # Liquid: the drink's hue and saturation, a touch lighter at the top and
    # deeper at the foot like a backlit glass (the Beer With Me look).
    hsv = rgb.convert("HSV"); h, sch, v = hsv.split()
    h = h.point(lambda _: int(hue / 360 * 255))
    sch = sch.point(lambda x: max(x, int(sat * 255)))
    grad = Image.linear_gradient("L").resize((W, H))          # 0 at top -> 255 at bottom
    top_v = v.point(lambda x: min(255, int(x * vmul * 1.12)))
    bot_v = v.point(lambda x: min(255, int(x * vmul * 0.86)))
    v2 = Image.composite(bot_v, top_v, grad)
    graded = Image.merge("HSV", (h, sch, v2)).convert("RGB")
    # Specular highlights stay: they are what makes it read as glass.
    shine = v.point(lambda x: 0 if x > 240 else 255)
    body_mask = ImageChops.multiply(body, shine).filter(ImageFilter.GaussianBlur(1.0)).point(lambda x: int(x * strength))
    out = Image.composite(graded, rgb, body_mask)
    # The head: white, lit from above, with its own shading kept as light grey.
    if band:
        white = Image.merge("RGB", (v.point(lambda x: min(255, int(150 + x * 0.42))),) * 3)
        out = Image.composite(white, out, head.filter(ImageFilter.GaussianBlur(0.8)))
    return Image.merge("RGBA", (*out.split(), f.split()[3]))

if __name__ == "__main__":
    frame, empty, liquid, out = sys.argv[1:5]
    grade(Image.open(frame), Image.open(empty), liquid).save(out)
    print("graded", out)
