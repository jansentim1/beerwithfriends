"""Put the Cycles renders into App/Resources/Glasses.xcassets as imagesets
named glass-<drinkId>-<fill> (fill 000, 020 ... 100), universal, single scale,
cropped to the glass, lossless, downscaled to <width> px wide.

usage: ~/.venvs/blender/bin/python tools/render/export_assets.py <renders dir> [--width 360]
Only drinks with all six frames are exported; a partial set would make the app
fall back to the drawn glass anyway.
"""
import json, os, re, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CATALOG = os.path.join(ROOT, "App/Resources/Glasses.xcassets")
LEVELS = ["000", "020", "040", "060", "080", "100"]

def main():
    src = sys.argv[1]; width = int(sys.argv[sys.argv.index("--width") + 1]) if "--width" in sys.argv else 360
    ids = sorted({m.group(1) for f in os.listdir(src) for m in [re.match(r"(\w+)_(\d{3})\.png$", f)] if m})
    os.makedirs(CATALOG, exist_ok=True)
    root = os.path.join(CATALOG, "Contents.json")
    if not os.path.exists(root):
        json.dump({"info": {"author": "xcode", "version": 1}}, open(root, "w"), indent=2)
    done = 0
    for d in ids:
        frames = [os.path.join(src, f"{d}_{lv}.png") for lv in LEVELS]
        if not all(os.path.exists(f) for f in frames):
            print("skip (incomplete):", d); continue
        for lv, f in zip(LEVELS, frames):
            name = f"glass-{d}-{lv}"; folder = os.path.join(CATALOG, name + ".imageset"); os.makedirs(folder, exist_ok=True)
            out = os.path.join(folder, name + ".png")
            # Pillow lives in the render venv (~/.venvs/blender); run this script with it.
            from PIL import Image
            im = Image.open(f).convert("RGBA")
            # Crop to the glass: the camera frames the whole unit box with air
            # around it; the glass lives in x 20..80 %, y 10..85 % of the frame.
            W, H = im.size
            im = im.crop((round(W * 0.20), round(H * 0.10), round(W * 0.80), round(H * 0.85)))
            h = round(im.height * width / im.width)
            im.resize((width, h), Image.LANCZOS).save(out, optimize=True)
            json.dump({"images": [{"filename": name + ".png", "idiom": "universal"}],
                       # Lossless: the lossy catalogue compression turned the
                       # transparent glass into a white silhouette on device.
                       "info": {"author": "xcode", "version": 1}}, open(os.path.join(folder, "Contents.json"), "w"), indent=2)
        done += 1
    print("exported", done, "drinks x 6 frames into", CATALOG)

if __name__ == "__main__":
    main()
