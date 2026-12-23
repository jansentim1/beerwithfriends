#!/usr/bin/env python3
"""Pick a continuous pour window inside the top-ranked clips.

    python3 tools/sound/refine_window.py "<positive prompt>" <dir with clap_rank.json> [--top 3] [--window 2.4]

clap_rank.py finds the window that *sounds* most like the prompt, but a pour
sound for the app must also be continuous: no silence in the middle. This
re-scans the top clips in 0.1 s steps, keeps only windows whose quietest 0.3 s
frame is within 18 dB of their loudest, and takes the one with the best CLAP
score. Prints `file start score` per clip, best first.
"""
import json, os, sys
import numpy as np, soundfile as sf, torch
from scipy.signal import resample_poly
from transformers import ClapModel, ClapProcessor

def main():
    a = sys.argv[1:]
    top = int(a[a.index("--top") + 1]) if "--top" in a else 3
    win = float(a[a.index("--window") + 1]) if "--window" in a else 2.4
    pos, d = a[0], a[1]
    rank = json.load(open(os.path.join(d, "clap_rank.json")))[:top]
    torch.set_num_threads(8)
    model = ClapModel.from_pretrained("laion/clap-htsat-unfused").eval(); proc = ClapProcessor.from_pretrained("laion/clap-htsat-unfused")
    feat = lambda o: o.pooler_output if hasattr(o, "pooler_output") else o
    with torch.no_grad():
        te = feat(model.get_text_features(**proc(text=[pos, "someone slurping a drink"], return_tensors="pt", padding=True))); te = te / te.norm(dim=-1, keepdim=True)
    def score(x, sr):
        if sr != 48000: x = resample_poly(x, 48000, sr)
        with torch.no_grad():
            ae = feat(model.get_audio_features(**proc(audio=[x.astype(np.float32)], sampling_rate=48000, return_tensors="pt"))); ae = ae / ae.norm(dim=-1, keepdim=True)
        s = (ae @ te.T).squeeze(0).numpy(); return float(s[0] - 0.5 * s[1])
    out = []
    for r in rank:
        x, sr = sf.read(r["file"]); x = x if x.ndim == 1 else x.mean(1)
        w = int(win * sr); fr = int(0.3 * sr); best = None
        for s0 in range(0, max(1, len(x) - w), int(0.1 * sr)):
            seg = x[s0:s0 + w]
            frames = [np.sqrt(np.mean(seg[j:j + fr] ** 2)) for j in range(0, w - fr + 1, fr)]
            lo, hi = 20 * np.log10(min(frames) + 1e-9), 20 * np.log10(max(frames) + 1e-9)
            if hi - lo > 18 or hi < -40: continue
            sc = score(seg, sr)
            if best is None or sc > best[1]: best = (s0 / sr, sc, round(hi - lo, 1))
        if best: out.append((os.path.basename(r["file"]), round(best[0], 1), round(best[1], 3), best[2]))
        print(os.path.basename(r["file"]), "continuous best:", best, flush=True)
    out.sort(key=lambda t: -t[2]); print("REFINED:", out)

if __name__ == "__main__":
    main()
