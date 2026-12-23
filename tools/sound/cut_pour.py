#!/usr/bin/env python3
"""Cut one pour sound out of a recording, the way every pour-<family>.wav was made.

    python3 tools/sound/cut_pour.py <in.wav> <start s> <out.wav> [--seconds 2.4] [--ogg out.ogg]

15 ms fade-in, 300 ms fade-out, 60-14000 Hz, RMS -18 dBFS, peak <= 0.95, mono
44.1 kHz 16-bit. `--ogg` also writes an Opus file for a WhatsApp voice note
(ffmpeg from imageio-ffmpeg).
"""
import subprocess, sys
import numpy as np, soundfile as sf
from scipy.signal import butter, sosfiltfilt, resample_poly

def cut(x, sr, t0, seconds):
    seg = x[int(t0 * sr):int((t0 + seconds) * sr)].astype(np.float64).copy()
    i = int(0.015 * sr); o = int(0.3 * sr)
    seg[:i] *= np.linspace(0, 1, i); seg[-o:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, o))
    seg = sosfiltfilt(butter(2, [60, min(14000, sr / 2 - 100)], btype="band", fs=sr, output="sos"), seg)
    seg *= 10 ** (-18 / 20) / (np.sqrt(np.mean(seg ** 2)) + 1e-9); seg *= min(1, 0.95 / np.max(np.abs(seg)))
    if sr != 44100:
        from math import gcd
        g = gcd(44100, sr); seg = resample_poly(seg, 44100 // g, sr // g)
    return seg

def main():
    a = sys.argv[1:]
    seconds = float(a[a.index("--seconds") + 1]) if "--seconds" in a else 2.4
    ogg = a[a.index("--ogg") + 1] if "--ogg" in a else None
    src, t0, out = a[0], float(a[1]), a[2]
    x, sr = sf.read(src); x = x if x.ndim == 1 else x.mean(1)
    seg = cut(x, sr, t0, seconds)
    sf.write(out, seg, 44100, subtype="PCM_16")
    e = [round(float(20 * np.log10(np.sqrt(np.mean(seg[j:j + 13230] ** 2)) + 1e-9))) for j in range(0, len(seg) - 13230, 13230)]
    print(out, f"{len(seg) / 44100:.2f}s env/0.3s dBFS:", e)
    if ogg:
        import imageio_ffmpeg
        subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-y", "-loglevel", "error", "-i", out, "-c:a", "libopus", "-b:a", "64k", ogg], check=True)

if __name__ == "__main__":
    main()
