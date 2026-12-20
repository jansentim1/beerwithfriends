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
 "amber":   (42, 0.72, 1.08, 0.88), "copper":  (30, 0.85, 0.85, 0.9), "blond": (45, 0.72, 1.05, 0.9),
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
    # liquid = what changed against the empty glass, minus the foam (near white)
    diff = ImageChops.difference(f.convert("RGB"), e.convert("RGB")).convert("L")
    mask = diff.point(lambda v: 255 if v > 16 else 0)
    rgb = f.convert("RGB")
    r, g, b = rgb.split()
    low = ImageChops.darker(ImageChops.darker(r, g), b)      # min channel
    foam = low.point(lambda v: 0 if v > 205 else 255)
    alpha = f.split()[3].point(lambda v: 255 if v > 120 else 0)
    # specular highlights stay white: they are what makes it read as glass
    hv = rgb.convert("HSV").split()[2]
    shine = hv.point(lambda v: 0 if v > 238 else 255)
    mask = ImageChops.multiply(ImageChops.multiply(ImageChops.multiply(mask, foam), alpha), shine).filter(ImageFilter.GaussianBlur(1.2))
    hsv = rgb.convert("HSV"); h, s, v = hsv.split()
    h = h.point(lambda _: int(hue / 360 * 255))
    s = s.point(lambda x: max(x, int(sat * 255)))
    v = v.point(lambda x: min(255, int(x * vmul)))
    graded = Image.merge("HSV", (h, s, v)).convert("RGB")
    blended = Image.composite(graded, rgb, mask.point(lambda x: int(x * strength)))
    return Image.merge("RGBA", (*blended.split(), f.split()[3]))

if __name__ == "__main__":
    frame, empty, liquid, out = sys.argv[1:5]
    grade(Image.open(frame), Image.open(empty), liquid).save(out)
    print("graded", out)
