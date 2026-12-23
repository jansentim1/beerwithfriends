# Pour sound

`App/Resources/pour.wav` (2.4 s, mono 44.1 kHz, RMS -18 dBFS, 300 ms fade-out)
is seconds 2.4-4.8 of "Beer Pouring Into Glass 170427_1448.wav" by megashroom,
Freesound 390157, licence CC0 (no attribution required):
https://freesound.org/people/megashroom/sounds/390157/ — the hq preview is kept
in `ref/`. Tim picked it on 2026-12-23 out of three CC0 candidates ("doe 3").

## How it was chosen

Nobody on the tooling side can hear audio, so candidates are ranked by a local
audio-text model and the person decides:

1. Candidates: Freesound search with the "Creative Commons 0" licence filter
   (parse the search HTML for `/people/<user>/sounds/<id>/` and the
   `cdn.freesound.org/previews/.../<id>_<n>-hq.mp3` links; check the licence on
   each sound page), or Wikimedia Commons public-domain files.
2. `clap_rank.py` (torch-cpu + transformers in /home/tim/espn/.venv, model
   `laion/clap-htsat-unfused`): for every 2.4 s window of every clip, the
   cosine similarity to "beer being poured into a glass, foam rising" minus
   half the similarity to "someone slurping a drink". The model ranked the
   clips Tim had already rejected (a bottle of water, my synthesis) last.
3. Cut the best window, 15 ms fade-in, 300 ms fade-out, 60-14000 Hz band,
   RMS -18 dBFS, peak <= 0.95, resample to 44.1 kHz.
4. Send 2-3 cuts to Tim as WhatsApp voice notes: encode to .ogg Opus with the
   ffmpeg from `imageio-ffmpeg` and use the MCP `send_audio_message`. Never
   send .wav or .mp3 with `send_file`.

`pour_sound.py` is the earlier synthesiser (noise + glugs + rising note); its
spectrogram is a flat band with clicks next to a real pour, and Tim rejected
it ("gaat nergens over"). Kept for reference only.
