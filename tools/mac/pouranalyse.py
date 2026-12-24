"""Pour smoothness from a simulator recording.
usage: pouranalyse.py video.mp4 shotsdir outprefix
Finds the camera opening (largest full-frame change after the home screen), takes the
2.6 s before it as the pour, locates the glass from the 03p-pour burst shots, and
reports per-frame change inside the glass at 60 fps plus a contact sheet."""
import sys, os, glob, subprocess, json, re
import numpy as np
from PIL import Image, ImageDraw
import imageio_ffmpeg
FF = imageio_ffmpeg.get_ffmpeg_exe()
video, shots, out = sys.argv[1:4]
fr = os.path.join(os.path.dirname(out), "frames"); os.makedirs(fr, exist_ok=True)
for f in glob.glob(fr + "/*.png"): os.remove(f)
info = subprocess.run([FF.replace("ffmpeg", "ffprobe") if os.path.exists(FF.replace("ffmpeg", "ffprobe")) else FF, "-i", video], capture_output=True, text=True).stderr
m = re.search(r"(\d+(?:\.\d+)?) fps", info); print("source:", m.group(0) if m else "?", re.search(r"Duration: ([\d:.]+)", info).group(1))
W = 390
# Pass 1: the whole recording at 10 fps, small, to find the tap (the frame most like the
# burst's 0 ms shot). Pass 2: 60 fps from 1 s before it to 4 s after.
burst = sorted(glob.glob(os.path.join(shots, "03p-pour-*light*.png")) or glob.glob(os.path.join(shots, "03p-pour-*.png")),
               key=lambda p: int(re.search(r"03p-pour-(\d+)", os.path.basename(p)).group(1)))
def load(path, w, h): return np.asarray(Image.open(path).convert("L").resize((w, h)), dtype=np.float32)
subprocess.run([FF, "-loglevel", "error", "-i", video, "-vf", f"fps=10,scale={W // 3}:-1", f"{fr}/s%05d.png"], check=True)
small = sorted(glob.glob(fr + "/s*.png")); h0 = Image.open(small[0]).size[1]
sm = np.stack([np.asarray(Image.open(f).convert("L"), dtype=np.float32) for f in small])
b0 = load(burst[0], W // 3, h0)
dist = np.abs(sm - b0[None]).mean(axis=(1, 2)); t_tap = int(np.argmin(dist)) / 10.0
print("tap at %.1fs in the recording (match %.1f)" % (t_tap, dist.min()))
start = max(0, t_tap - 1.0)
# Output-side seek: input-side -ss lands minutes off in a simctl recording (sparse keyframes, 600 tbn).
subprocess.run([FF, "-loglevel", "error", "-i", video, "-ss", "%.3f" % start, "-t", "5", "-vf", f"fps=60,scale={W}:-1", f"{fr}/f%05d.png"], check=True)
files = sorted(glob.glob(fr + "/f*.png")); print("frames at 60 fps:", len(files))
arr = np.stack([np.asarray(Image.open(f).convert("L"), dtype=np.float32) for f in files])  # N,H,W
H = arr.shape[1]
full = np.abs(np.diff(arr, axis=0)).mean(axis=(1, 2))  # per frame change
# glass region from the burst shots: where 0 ms and the last shot differ
pre = [b for b in burst if int(re.search(r"03p-pour-(\d+)", os.path.basename(b)).group(1)) < 2200] or burst[:1]
a0 = load(burst[0], W, H); a1 = load(pre[-1], W, H); print("glass from", os.path.basename(pre[-1]))
d = np.abs(a1 - a0) > 25
ys, xs = np.where(d); y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max(); print("glass box (px @%d wide):" % W, x0, y0, x1, y1)
# tap frame: the frame most like the 0 ms shot, searched where the home screen is on
sim = np.abs(arr - a0[None]).mean(axis=(1, 2)); tap = int(np.argmin(sim)); print("tap frame ~", tap, "t=%.2fs" % (tap / 60), "dist", sim[tap])
seg = slice(tap, min(tap + 60 * 3, len(arr) - 1))
g = np.abs(np.diff(arr[:, y0:y1 + 1, x0:x1 + 1], axis=0)).mean(axis=(1, 2))
gs = g[seg]
print("glass change per frame (x100), 20 ms per column, from the tap:")
for row in range(0, len(gs), 25):
    print("%5.2fs " % (row / 60) + " ".join("%3d" % round(v * 10) for v in gs[row:row + 25]))
moving = gs > 0.2
first, last = (int(np.argmax(moving)), int(len(moving) - np.argmax(moving[::-1]) - 1)) if moving.any() else (0, 0)
holds = int((gs[first:last] < 0.1).sum())
print("pour from +%.2fs to +%.2fs; still frames inside: %d of %d" % (first / 60, last / 60, holds, last - first))
# camera opening: first frame after the tap where the full frame changes a lot
cam = next((i for i in range(tap + 30, len(full)) if full[i] > 25), None); print("camera opens at +%.2fs" % ((cam - tap) / 60) if cam else "camera not seen")
# sheet: every 100 ms from the tap, glass crop
cols = 10; step = 6; n = int((last + 12) / step) + 1
cw, ch = x1 - x0 + 1, y1 - y0 + 1; rows = (n + cols - 1) // cols
sheet = Image.new("RGB", (cols * (cw + 6), rows * (ch + 18)), "white"); dr = ImageDraw.Draw(sheet)
for k in range(n):
    i = tap + k * step
    if i >= len(files): break
    im = Image.open(files[i]).crop((x0, y0, x1 + 1, y1 + 1)); X, Y = (k % cols) * (cw + 6), (k // cols) * (ch + 18)
    sheet.paste(im, (X, Y + 14)); dr.text((X + 2, Y), "+%dms" % (k * step * 1000 // 60), fill="black")
sheet.save(out + "_sheet.png"); print("sheet:", out + "_sheet.png")
