#!/usr/bin/env python3
"""Synthesise the pour you hear when the disc pours (App/Resources/pour.wav).

    python3 tools/sound/pour_sound.py [--seconds 2.4] [--out App/Resources/pour.wav]

Four layers, all from noise and sines (no samples, no licence):
  * the stream: brown noise band-passed 150-2500 Hz, in fast, out over the last
    third, with a slow 6 Hz flutter so it is not a flat hiss;
  * the glugs: eight short pitch-dropping sine thumps (170 -> 90 Hz) at
    irregular gaps, loudest at the start, the "glug glug" of a bottle;
  * the rising note: a narrow band of the same noise swept 280 -> 1100 Hz over
    the pour, louder towards the end, the pitch of a glass filling up;
  * the fizz: sparse high clicks from 40 % on, a beer's head settling.
Mono 44.1 kHz 16-bit, peak -3 dBFS. Needs numpy + scipy (the espn venv has them).
"""
import argparse, wave
import numpy as np
from scipy.signal import butter, sosfiltfilt

SR = 44100

def noise(n, rng, colour=1.0):
    """1/f^colour noise, unit RMS."""
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR); f[0] = f[1]
    spec /= f ** (colour / 2)
    x = np.fft.irfft(spec, n)
    return x / (np.std(x) + 1e-9)

def band(x, lo, hi, order=4):
    sos = butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    return sosfiltfilt(sos, x)

def env(t, a, d_start, d_len):
    """Attack over `a` s, hold, then a cosine fade starting at d_start lasting d_len."""
    e = np.clip(t / a, 0, 1) ** 1.5
    fade = np.clip((t - d_start) / d_len, 0, 1)
    return e * (0.5 + 0.5 * np.cos(np.pi * fade))

def synth(seconds, seed=7):
    rng = np.random.default_rng(seed)
    n = int(seconds * SR); t = np.arange(n) / SR
    # stream
    stream = band(noise(n, rng, 1.0), 150, 2500)
    flutter = 1 + 0.18 * np.sin(2 * np.pi * 6.0 * t + 1.0) + 0.08 * np.sin(2 * np.pi * 13.0 * t)
    stream *= env(t, 0.08, seconds * 0.66, seconds * 0.34) * flutter * 0.55
    # glugs
    glug = np.zeros(n)
    times = [0.06, 0.22, 0.41, 0.57, 0.80, 1.02, 1.30, 1.62]
    for i, t0 in enumerate(times):
        if t0 > seconds - 0.2: break
        dur = 0.11 + 0.03 * rng.random(); m = int(dur * SR); s0 = int(t0 * SR)
        tt = np.arange(m) / SR
        f = 170 * np.exp(-tt / dur * 0.8) + 40          # 170 -> ~90 Hz
        ph = 2 * np.pi * np.cumsum(f) / SR
        g = np.sin(ph) * np.exp(-tt / (dur * 0.35)) * (1.0 - 0.07 * i)
        glug[s0:s0 + m] += g[: n - s0]
    glug = band(glug, 60, 600, 2) * 0.9
    # rising note: sweep a narrow band by filtering short overlapping blocks
    base = noise(n, rng, 0.5)
    rise = np.zeros(n); hop = int(0.04 * SR); win = np.hanning(2 * hop)
    for s0 in range(0, n - 2 * hop, hop):
        u = s0 / n
        fc = 280 * (1100 / 280) ** u
        seg = band(base[s0:s0 + 2 * hop], fc / 1.12, fc * 1.12, 2) * win
        rise[s0:s0 + 2 * hop] += seg
    rise *= env(t, 0.3, seconds * 0.78, seconds * 0.22) * (0.25 + 0.75 * (t / seconds) ** 1.5) * 0.7
    # fizz
    fizz = np.zeros(n)
    for s0 in rng.integers(int(0.4 * seconds * SR), n - 400, 260):
        m = int(rng.integers(40, 160)); tt = np.arange(m) / SR
        fizz[s0:s0 + m] += np.sin(2 * np.pi * rng.uniform(3000, 7000) * tt) * np.exp(-tt / 0.004) * rng.uniform(0.3, 1.0)
    fizz *= 0.12
    mix = stream + glug + rise + fizz
    mix = band(mix, 40, 9000, 2)
    mix *= 10 ** (-3 / 20) / (np.max(np.abs(mix)) + 1e-9)
    return mix

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seconds", type=float, default=2.4)
    ap.add_argument("--out", default="App/Resources/pour.wav")
    a = ap.parse_args()
    x = synth(a.seconds)
    with wave.open(a.out, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-9)
    print(f"{a.out}: {a.seconds:.1f} s, peak -3 dBFS, rms {rms:.1f} dBFS")

if __name__ == "__main__":
    main()
