#!/usr/bin/env python3
"""Whisky over ice: the spirits pour with an ice cube dropping in at the start and ice moving later.

    python3 tools/sound/layer_whisky.py <pour-spirits.wav> <ice_drop.wav> <ice_moving.wav> <out.wav> [--seconds 3.4] [--move-at 2.2]

Drop: loudest 0.6 s of its recording at 0 s, -20 dBFS. Spirits x0.9. Moving:
loudest 0.9 s at --move-at, -26 dBFS. 300 ms fade-out, peak 0.95 (Tim,
2026-12-23: "kunnen we ijsklontjes geluid bij de whisky doen?" -> "doe 1").
"""
import sys
import numpy as np, soundfile as sf
from scipy.signal import resample_poly

SR = 44100

def load(p):
    x, sr = sf.read(p); x = x if x.ndim == 1 else x.mean(1)
    if sr != SR:
        from math import gcd
        g = gcd(SR, sr); x = resample_poly(x, SR // g, sr // g)
    return x.astype(np.float64)

def loudest(x, sec):
    w = int(sec * SR); e = np.convolve(x ** 2, np.ones(w) / w, "valid"); i = int(np.argmax(e)); return x[i:i + w].copy()

def level(x, db):
    return x * (10 ** (db / 20) / (np.sqrt(np.mean(x ** 2)) + 1e-9))

def main():
    a = sys.argv[1:]
    seconds = float(a[a.index("--seconds") + 1]) if "--seconds" in a else 3.4
    move_at = float(a[a.index("--move-at") + 1]) if "--move-at" in a else 2.2
    spirits_p, drop_p, move_p, out = a[:4]
    n = int(seconds * SR); mix = np.zeros(n); f = int(0.01 * SR)
    spirits = load(spirits_p)[:n]; mix[:len(spirits)] += spirits * 0.9
    drop = level(loudest(load(drop_p), 0.6), -20); drop[:f] *= np.linspace(0, 1, f); drop[-f * 5:] *= np.linspace(1, 0, f * 5); mix[:len(drop)] += drop
    mv = level(loudest(load(move_p), 0.9), -26); mv[:f * 3] *= np.linspace(0, 1, f * 3); mv[-f * 8:] *= np.linspace(1, 0, f * 8)
    s0 = int(move_at * SR); mv = mv[:max(0, n - s0)]; mix[s0:s0 + len(mv)] += mv
    o = int(0.3 * SR); mix[-o:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, o)); mix *= min(1, 0.95 / np.max(np.abs(mix)))
    sf.write(out, mix, SR, subtype="PCM_16")
    print(out, f"{len(mix) / SR:.2f}s env/0.3s dBFS:", [round(float(20 * np.log10(np.sqrt(np.mean(mix[j:j + 13230] ** 2)) + 1e-9))) for j in range(0, len(mix) - 13230, 13230)])

if __name__ == "__main__":
    main()
