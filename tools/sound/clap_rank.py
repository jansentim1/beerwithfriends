import soundfile as sf, numpy as np, torch, glob, os, json
from transformers import ClapModel, ClapProcessor
from scipy.signal import resample_poly
torch.set_num_threads(8)
S="/tmp/claude-1000/-home-tim-espn/4c71a462-b33c-4b49-b113-d89234dfbdab/scratchpad/pour_src/"
model=ClapModel.from_pretrained("laion/clap-htsat-unfused").eval(); proc=ClapProcessor.from_pretrained("laion/clap-htsat-unfused")
P=["beer being poured into a glass, foam rising","someone slurping a drink","white noise hiss","a drink poured from a bottle, glugging"]
def feat(o): return o.pooler_output if hasattr(o,"pooler_output") else o
with torch.no_grad():
    te=feat(model.get_text_features(**proc(text=P,return_tensors="pt",padding=True))); te=te/te.norm(dim=-1,keepdim=True)
def sims(x,sr):
    if sr!=48000: x=resample_poly(x,48000,sr)
    with torch.no_grad():
        ae=feat(model.get_audio_features(**proc(audio=[x.astype(np.float32)],sampling_rate=48000,return_tensors="pt"))); ae=ae/ae.norm(dim=-1,keepdim=True)
    return (ae@te.T).squeeze(0).numpy()
import sys
files=sys.argv[1:] or sorted(glob.glob(S+"fs/*.wav"))+[S+"pour_B_fles.wav",S+"pour_C_fles_dan_glas.wav","/home/tim/beerwithme/App/Resources/pour.wav"]
print("sims to:", P); rows=[]
for f in files:
    x,sr=sf.read(f); x=x if x.ndim==1 else x.mean(1); dur=len(x)/sr; w=int(2.4*sr)
    wins=[(s0/sr,x[s0:s0+w]) for s0 in range(0,max(1,len(x)-w),int(0.3*sr))]; mx=max(np.sqrt(np.mean(seg**2)) for _,seg in wins)+1e-9
    cands=[(0.0,x[:w])] if dur<=2.8 else [(t,seg) for t,seg in wins if np.sqrt(np.mean(seg**2))>0.25*mx]
    scored=[(t,sims(seg,sr)) for t,seg in cands]
    t,s=max(scored,key=lambda r:r[1][0]-0.5*r[1][1])
    rows.append((os.path.basename(f),dur,t,s)); print(os.path.basename(f), f"{dur:.1f}s best@{t:.1f}s beer={s[0]:.3f} slurp={s[1]:.3f} noise={s[2]:.3f} bottle={s[3]:.3f}", flush=True)
rows.sort(key=lambda r:-(r[3][0]-0.5*r[3][1])); print("RANK:", [(r[0],round(r[2],1),round(float(r[3][0]),3)) for r in rows])
json.dump([(r[0],r[1],r[2],r[3].tolist()) for r in rows],open(S+"clap_rank2.json","w"))
