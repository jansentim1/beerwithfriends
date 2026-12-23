#!/usr/bin/env python3
"""Fetch CC0 candidates from Freesound without an API key.

    python3 tools/sound/freesound_cc0.py "<query>" <outdir> [--max 8]

Parses the public search page filtered on licence "Creative Commons 0",
downloads the hq preview (128 kbps mp3, free to fetch from cdn.freesound.org)
of each hit, and re-checks the licence on the sound's own page. Writes
<outdir>/<id>.mp3 and <outdir>/index.txt (id, user, title, licence, url).
Previews are plenty for a 2.4 s UI sound; the originals need a login.
"""
import html, os, re, sys, time, urllib.parse, urllib.request
UA = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120 Safari/537.36"}
def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()
def main():
    q, out = sys.argv[1], sys.argv[2]; mx = int(sys.argv[sys.argv.index("--max") + 1]) if "--max" in sys.argv else 8
    os.makedirs(out, exist_ok=True)
    url = "https://freesound.org/search/?q=%s&f=%s&s=num_downloads+desc" % (urllib.parse.quote_plus(q), urllib.parse.quote('license:"Creative Commons 0"'))
    s = get(url).decode("utf-8", "ignore")
    ids = {}
    for m in re.finditer(r'href="/people/([^/]+)/sounds/(\d+)/"[^>]*>([^<]{2,80})<', s):
        ids.setdefault(m.group(2), (m.group(1), html.unescape(m.group(3)).strip()))
    prev = dict((i, u) for u, i in re.findall(r'(https://cdn\.freesound\.org/previews/\d+/(\d+)_\d+-lq\.mp3)', s))
    rows = []
    for sid, (user, title) in list(ids.items()):
        if sid not in prev or len(rows) >= mx: continue
        page = get(f"https://freesound.org/people/{user}/sounds/{sid}/").decode("utf-8", "ignore")
        lic = "CC0" if re.search(r"Creative Commons 0", page) else "OTHER"
        if lic != "CC0": continue
        data = get(prev[sid].replace("-lq.mp3", "-hq.mp3"))
        open(os.path.join(out, f"{sid}.mp3"), "wb").write(data)
        rows.append(f"{sid}\t{user}\t{title}\t{lic}\thttps://freesound.org/people/{user}/sounds/{sid}/")
        print(rows[-1], len(data), "bytes"); time.sleep(0.5)
    open(os.path.join(out, "index.txt"), "a").write("\n".join(rows) + "\n")
if __name__ == "__main__":
    main()
