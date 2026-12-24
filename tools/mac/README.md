# Rented Mac mini (Scaleway)

Why: tim-server is Linux. Every build and every look at the app went through
GitHub's macOS runners, which on 23-12-2026 gave nothing for five hours and
on 24-12 queued a TestFlight build for five hours. Tim (2026-12-24): "kan je
niet lokaal developen? ... huur maar een mac mini maar zet uit na sessies".

What: `macmini.sh up` rents an Apple silicon Mac mini at Scaleway (fr-par-1),
uploads this server's key, waits, and prints the ssh line. On it: `xcodebuild`,
the iOS Simulator, `xcrun simctl io <udid> recordVideo` for frame-by-frame
checks of animations, and `tools/rig` against local emulators. `down` deletes it.

Costs and rules (checked 2026-12-24, ex VAT): M4-S EUR 0.22/h, M2-M 0.17,
M4-M 0.29. Apple licensing forces a 24 h minimum, so one session costs at
least a day (about EUR 5.30 for an M4-S); after 24 h it bills hourly until
deleted, and deletion takes about 30 minutes. Default user `m1`; the latest
Xcode for the installed macOS is preinstalled; no SIP changes, no recovery.
Headless `recordVideo` over SSH is untested: if it fails, open the VNC session
once (password on the console's Overview page) and retry. Do not set
`FramebufferServerRendererPolicy none`: that disables screenshots and video.

Setup once: an API key from the Scaleway console (IAM > API keys, with a
project id), then `scw init` on tim-server. The CLI lives in `~/bin/scw`.

Sources: Scaleway product catalog API and docs-content repo
(pages/apple-silicon/quickstart.mdx, faq.mdx), scaleway-cli
docs/commands/apple-silicon.md.

## Tims MacBook (sinds 24-12-2026)

- Tailscale `tims-macbook-pro` (100.79.20.64), ssh-alias `macbook` (gebruiker `claude`, standaardaccount, alleen sleutel). Tim zet Tailscale aan op verzoek via WhatsApp (botst met zijn Cloudflare-client) en weer uit als ik klaar meld.
- Xcode 27.3 in /Applications (door Tim geïnstalleerd); user-space tooling in ~/bin (xcodegen), ~/.local/node, ~/.local/jdk; repo in ~/src/beerwithme; DerivedData in ~/dd.
- `tools/mac/rig.sh [Walkthrough|Populated|CaptionStrip] [outdir]`: emulators, seed, iPhone 17-simulator, build-for-testing, één UI-test gefilmd met `simctl recordVideo` (default display; de "iPhone Duo" heeft er twee en wordt overgeslagen).
- `App/Resources/GoogleService-Info.plist` staat niet in git (CI haalt hem uit een secret): één keer met scp vanaf tim-server neerzetten, anders crasht de app bij `FirebaseApp.configure()` en meldt de test "emulator sign-in button missing".
- Video analyseren op tim-server: scp `~/rig-out/<test>.mp4` en `~/rig-out/screens/03p-pour-*` op, dan `tools/mac/pouranalyse.py video.mp4 screens/ outprefix` (60 fps frames, verschil per frame in het glas, contactvel).
