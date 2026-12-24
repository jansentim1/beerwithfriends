# Pour sounds

One 2.8 s pour per family in `App/Resources` (the shot 2.4 s: its recording
is 2.9 s and a shot is quick; mono 44.1 kHz, RMS -18 dBFS, 300 ms fade-out),
all cuts of CC0 Freesound recordings (no attribution required), hq previews
kept in `ref/`. Tim picked each one on 2026-12-23 from two candidates sent as
WhatsApp voice notes; on 2026-12-24 the cuts went from 2.4 to 3.4 s to match
a 3.2 s pour ("het glas vult zich nog steeds heel snel, sneller dan het
geluid"), then to 2.8 s for the 2.6 s pour ("nu vind ik 'm weer iets te
langzaam"). The beer and the whisky needed another window of the same
recording for a continuous pour (refine_window.py --window 3.4).

| file | source | cut | title / author |
|---|---|---|---|
| pour-beer.wav | https://freesound.org/people/megashroom/sounds/390157/ | 0.1-2.9 s (was 2.4-4.8) | Beer Pouring Into Glass 170427_1448, megashroom |
| pour-wine.wav | https://freesound.org/people/TRP/sounds/574563/ | 28.8-31.6 s | wine pouring 77mel 190213, TRP |
| pour-spirits.wav | https://freesound.org/people/somatik7/sounds/608703/ | 6.1-8.9 s (was 5.9-8.3) | Pouring whisky, somatik7 |
| pour-cocktails.wav | https://freesound.org/people/aspenholden/sounds/788276/ | 5.2-8.0 s | cocktail, aspenholden |
| pour-shots.wav | https://freesound.org/people/TheRealRPB/sounds/533846/ | 0.4-2.8 s | Get a Drink, TheRealRPB |
| pour-whisky.wav | layered: https://freesound.org/people/Valerie-Vivegnis/sounds/837690/ (ice cube falling in glass, loudest 0.6 s at 0 s, -20 dBFS) + pour-spirits.wav x0.9 + https://freesound.org/people/Rvgerxini/sounds/464451/ (ice moving in glass, loudest 0.9 s at 1.7 s, -26 dBFS) | 2.8 s | Tim, 2026-12-23: "kunnen we ijsklontjes geluid bij de whisky doen?" -> "doe 1" (the layered one over two plain recordings) |

`PourSound.play(drink)` tries `pour-<drink id>.wav` first (only whisky has one),
then `pour-<family>.wav`; a family without a file falls back to the beer.
The whisky layering is `layer_whisky.py` (numpy: loudest-window cuts, RMS
levels as in the table, peak 0.95).

## The recipe (tools in this folder)

1. `freesound_cc0.py "<query>" <dir>`: CC0-filtered search, hq previews,
   licence re-checked per sound page.
2. `clap_rank.py "<prompt>" <dir>`: a local audio-text model
   (laion/clap-htsat-unfused, torch-cpu in /home/tim/espn/.venv) scores every
   2.4 s window against the family prompt minus "someone slurping a drink".
   Prompts used: "beer being poured into a glass, foam rising", "wine being
   poured from a bottle into a wine glass", "whisky poured neat into a tumbler
   glass", "a cocktail poured over ice into a glass", "a quick shot of liquor
   poured into a shot glass".
3. `refine_window.py "<prompt>" <dir>`: inside the top clips, keep only
   windows with no silence (quietest 0.3 s within 18 dB of the loudest) and
   take the best-scoring one. The first cuts without this step had gaps.
4. `cut_pour.py <wav> <start> <out.wav> --ogg <out.ogg>`: fades, band, level,
   44.1 kHz, plus an Opus file for a WhatsApp voice note
   (`send_audio_message`; never `send_file` with .wav/.mp3, that arrives as an
   unnamed document).
5. Two candidates per family to Tim; he decides. Nobody on the tooling side
   hears audio: the model ranks and the person listens.

`pour_sound.py` is the earlier synthesiser (noise + glugs + rising note); its
spectrogram is a flat band with clicks next to a real pour, and Tim rejected
it ("gaat nergens over"). Kept for reference only.
