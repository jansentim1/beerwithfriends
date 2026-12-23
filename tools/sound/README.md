# Pour sounds

One 2.4 s pour per family in `App/Resources` (mono 44.1 kHz, RMS -18 dBFS,
300 ms fade-out), all cuts of CC0 Freesound recordings (no attribution
required), hq previews kept in `ref/`. Tim picked each one on 2026-12-23 from
two candidates sent as WhatsApp voice notes.

| file | source | cut | title / author |
|---|---|---|---|
| pour-beer.wav | https://freesound.org/people/megashroom/sounds/390157/ | 2.4-4.8 s | Beer Pouring Into Glass 170427_1448, megashroom |
| pour-wine.wav | https://freesound.org/people/TRP/sounds/574563/ | 28.8-31.2 s | wine pouring 77mel 190213, TRP |
| pour-spirits.wav | https://freesound.org/people/somatik7/sounds/608703/ | 5.9-8.3 s | Pouring whisky, somatik7 |
| pour-cocktails.wav | https://freesound.org/people/aspenholden/sounds/788276/ | 5.2-7.6 s | cocktail, aspenholden |
| pour-shots.wav | https://freesound.org/people/TheRealRPB/sounds/533846/ | 0.4-2.8 s | Get a Drink, TheRealRPB |

`PourSound.play(family)` picks the file by `DrinkFamily.rawValue`; a family
without a file falls back to the beer.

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
