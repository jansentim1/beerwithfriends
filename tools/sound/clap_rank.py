#!/usr/bin/env python3
"""Rank pour-sound candidates with a local audio-text model (CLAP).

    python3 tools/sound/clap_rank.py "<positive prompt>" <wav-or-dir> [...] [--window 2.4] [--neg "prompt"]

Nobody on the tooling side can hear audio, so this is the ear: for every
`--window` seconds of every clip it computes the cosine similarity of the audio
embedding to the positive prompt minus half the similarity to the negative one
(default "someone slurping a drink") and prints the best window per file, best
first, plus clap_rank.json next to the clips. Model laion/clap-htsat-unfused via
transformers, torch-cpu in /home/tim/espn/.venv. Sanity check 2026-12-23: it
ranked the clips Tim had rejected by ear (bottle water, a synthesised hiss)
last. It ranks; Tim decides.
"""
import glob, json, os, sys
import numpy as np, soundfile as sf, torch
from scipy.signal import resample_poly
from transformers import ClapModel, ClapProcessor

def main():
    args = sys.argv[1:]
    win = 2.4; neg = "someone slurping a drink"
    if "--window" in args: i = args.index("--window"); win = float(args[i + 1]); del args[i:i + 2]
    if "--neg" in args: i = args.index("--neg"); neg = args[i + 1]; del args[i:i + 2]
    pos, paths = args[0], []
    for a in args[1:]:
        paths += sorted(glob.glob(os.path.join(a, "*.wav"))) if os.path.isdir(a) else [a]
    torch.set_num_threads(8)
    model = ClapModel.from_pretrained("laion/clap-htsat-unfused").eval()
    proc = ClapProcessor.from_pretrained("laion/clap-htsat-unfused")
    feat = lambda o: o.pooler_output if hasattr(o, "pooler_output") else o
    with torch.no_grad():
        te = feat(model.get_text_features(**proc(text=[pos, neg], return_tensors="pt", padding=True)))
        te = te / te.norm(dim=-1, keepdim=True)
    def sims(x, sr):
        if sr != 48000: x = resample_poly(x, 48000, sr)
        with torch.no_grad():
            ae = feat(model.get_audio_features(**proc(audio=[x.astype(np.float32)], sampling_rate=48000, return_tensors="pt")))
            ae = ae / ae.norm(dim=-1, keepdim=True)
        return (ae @ te.T).squeeze(0).numpy()
    rows = []
    for f in paths:
        x, sr = sf.read(f); x = x if x.ndim == 1 else x.mean(1)
        w = int(win * sr); dur = len(x) / sr
        wins = [(s0 / sr, x[s0:s0 + w]) for s0 in range(0, max(1, len(x) - w), int(0.3 * sr))]
        mx = max(np.sqrt(np.mean(seg ** 2)) for _, seg in wins) + 1e-9
        cands = [(0.0, x[:w])] if dur <= win + 0.4 else [(t, seg) for t, seg in wins if np.sqrt(np.mean(seg ** 2)) > 0.25 * mx]
        t, s = max(((t, sims(seg, sr)) for t, seg in cands), key=lambda r: r[1][0] - 0.5 * r[1][1])
        rows.append({"file": f, "dur": round(dur, 1), "start": round(t, 1), "pos": float(s[0]), "neg": float(s[1]), "score": float(s[0] - 0.5 * s[1])})
        print(f"{os.path.basename(f)} {dur:.1f}s best@{t:.1f}s pos={s[0]:.3f} neg={s[1]:.3f}", flush=True)
    rows.sort(key=lambda r: -r["score"])
    print("RANK:", [(os.path.basename(r["file"]), r["start"], round(r["score"], 3)) for r in rows])
    json.dump(rows, open(os.path.join(os.path.dirname(paths[0]) or ".", "clap_rank.json"), "w"), indent=1)

if __name__ == "__main__":
    main()
