#!/usr/bin/env python3
"""asc-downloads.py VENDOR START END -> per-day and total first-time downloads (product types 1*) and updates (7*) for PubDates from the App Store Connect Sales and Trends API. VENDOR = the account vendor number (App Store Connect web > Payments and Financial Reports, grey in the header; not available via API, see STATE 25-12-2026). Apple publishes a day about 24 h later."""
import sys, time, urllib.request, urllib.error, gzip, os, csv, io, datetime as dt, jwt
import re
_asc = open(os.path.expanduser("~/bin/asc")).read()  # key id + issuer live there, not in this public repo
KEY_ID = re.search(r'KEY_ID = "([^"]+)"', _asc).group(1); ISSUER = re.search(r'ISSUER = "([^"]+)"', _asc).group(1)
P8 = os.path.expanduser(f"~/private_keys/AuthKey_{KEY_ID}.p8")
APP = "6809410863"
def token():
    now = int(time.time())
    return jwt.encode({"iss": ISSUER, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}, open(P8).read(), algorithm="ES256", headers={"kid": KEY_ID})
def report(vendor, date):
    url = (f"https://api.appstoreconnect.apple.com/v1/salesReports?filter[frequency]=DAILY&filter[reportType]=SALES"
           f"&filter[reportSubType]=SUMMARY&filter[vendorNumber]={vendor}&filter[reportDate]={date}&filter[version]=1_1")
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token()}", "Accept": "application/a-gzip"})
    try:
        with urllib.request.urlopen(req) as r:
            return gzip.decompress(r.read()).decode()
    except urllib.error.HTTPError as e:
        body = e.read().decode()
        if e.code == 404: return ""          # no sales that day
        raise SystemExit(f"HTTP {e.code} {date}: {body[:300]}")
vendor, start, end = sys.argv[1], dt.date.fromisoformat(sys.argv[2]), dt.date.fromisoformat(sys.argv[3])
tot_new = tot_upd = 0; d = start
while d <= end:
    txt = report(vendor, d.isoformat()); new = upd = 0
    for row in csv.DictReader(io.StringIO(txt), delimiter="\t"):
        if row.get("Apple Identifier") != APP: continue
        u = int(float(row.get("Units", "0") or 0)); t = row.get("Product Type Identifier", "")
        if t in ("1", "1F", "1T", "1E", "1EP", "1EU"): new += u
        elif t in ("7", "7F", "7T"): upd += u
    if new or upd: print(f"{d} new={new} updates={upd}")
    tot_new += new; tot_upd += upd; d += dt.timedelta(days=1)
print(f"TOTAL {start}..{end}: downloads={tot_new} updates={tot_upd}")
