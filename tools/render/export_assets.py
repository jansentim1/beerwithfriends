"""Put the Cycles renders into App/Resources/Glasses.xcassets as imagesets
named glass-<drinkId>-<fill> (fill 000, 020 ... 100), universal, single scale,
cropped to the glass, lossless, downscaled to <width> px wide.

usage: ~/.venvs/blender/bin/python tools/render/export_assets.py <renders dir> [--width 360] [--no-grade]
Only drinks with all six frames are exported; a partial set would make the app
fall back to the drawn glass anyway.
"""
import json, os, re, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CATALOG = os.path.join(ROOT, "App/Resources/Glasses.xcassets")
LEVELS = ["000", "020", "040", "060", "080", "100"]

def catalogue_liquids():
    s = open(os.path.join(ROOT, "BeerKit/Sources/BeerKit/Drinks.swift")).read()
    return dict(re.findall(r'Drink\(id: "(\w+)", family: \.\w+, label: "[^"]+", pushPhrase: "[^"]+", glass: \.\w+, liquid: \.(\w+)', s))
LIQUID_OF = catalogue_liquids()

GRADE = "--no-grade" not in sys.argv

def main():
    src = sys.argv[1]; width = int(sys.argv[sys.argv.index("--width") + 1]) if "--width" in sys.argv else 360
    ids = sorted({m.group(1) for f in os.listdir(src) for m in [re.match(r"(\w+)_(\d{3})\.png$", f)] if m})
    os.makedirs(CATALOG, exist_ok=True)
    root = os.path.join(CATALOG, "Contents.json")
    if not os.path.exists(root):
        json.dump({"info": {"author": "xcode", "version": 1}}, open(root, "w"), indent=2)
    done = 0
    # The thick-head pour frames: <id>_100h.png -> glass-<id>-head.
    for f in sorted(os.listdir(src)):
        m = re.match(r"(\w+)_100h\.png$", f)
        if m:
            write_imageset(os.path.join(src, f), f"glass-{m.group(1)}-head", width)
    for d in ids:
        frames = [os.path.join(src, f"{d}_{lv}.png") for lv in LEVELS]
        if not all(os.path.exists(f) for f in frames):
            print("skip (incomplete):", d); continue
        for lv, f in zip(LEVELS, frames):
            write_imageset(f, f"glass-{d}-{lv}", width)
        done += 1
    print("exported", done, "drinks x 6 frames into", CATALOG)

def write_imageset(f, name, width):
            folder = os.path.join(CATALOG, name + ".imageset"); os.makedirs(folder, exist_ok=True)
            out = os.path.join(folder, name + ".png")
            # Pillow lives in the render venv (~/.venvs/blender); run this script with it.
            from PIL import Image
            import sys as _sys; _sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
            from grade import grade
            im = Image.open(f).convert("RGBA")
            # Colour grade the liquid against the drink's empty frame (see grade.py).
            drink_id = name.split("-")[1]
            empty = os.path.join(os.path.dirname(f), f"{drink_id}_000.png")
            if GRADE and os.path.exists(empty) and not name.endswith("-000"):
                im = grade(im, Image.open(empty), drink_id, thick=name.endswith("-head"))
            # Crop to the glass: the camera frames the whole unit box with air
            # around it; the glass lives in x 20..80 %, y 2..85 % of the frame
            # (the thick heads of the photo-real set reach up to 2.5 %).
            W, H = im.size
            im = im.crop((round(W * 0.20), round(H * 0.02), round(W * 0.80), round(H * 0.85)))
            # The transparent-glass film leaves speckle in the alpha of an empty
            # glass; a light blur of the alpha alone smooths it without softening
            # the colour. The baked shadow runs past the crop, so its alpha fades
            # out towards the left, right and bottom edges instead of ending hard.
            from PIL import ImageFilter
            r, g, b, a = im.split()
            a = a.filter(ImageFilter.GaussianBlur(0.9))
            cw, ch = im.size
            fade = Image.new("L", (cw, ch), 255)
            fp = fade.load()
            fx, fy = int(cw * 0.12), int(ch * 0.10)
            for y in range(ch):
                for x in range(cw):
                    k = 1.0
                    if x < fx: k = min(k, x / fx)
                    if x >= cw - fx: k = min(k, (cw - 1 - x) / fx)
                    if y >= ch - fy: k = min(k, (ch - 1 - y) / fy)
                    if k < 1.0: fp[x, y] = int(255 * k)
            from PIL import ImageChops
            a = ImageChops.multiply(a, fade)
            im = Image.merge("RGBA", (r, g, b, a))
            h = round(im.height * width / im.width)
            im.resize((width, h), Image.LANCZOS).save(out, optimize=True)
            json.dump({"images": [{"filename": name + ".png", "idiom": "universal"}],
                       # Lossless: the lossy catalogue compression turned the
                       # transparent glass into a white silhouette on device.
                       "info": {"author": "xcode", "version": 1}}, open(os.path.join(folder, "Contents.json"), "w"), indent=2)

if __name__ == "__main__":
    main()
