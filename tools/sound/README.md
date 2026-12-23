# Pour sound

`App/Resources/pour.wav` (2.4 s, mono 44.1 kHz, RMS -18 dBFS) is cut from two
public-domain field recordings on Wikimedia Commons, kept in `ref/`:

- `ref/water_bottles.ogg`: "Pouring water bottles" by stephan, public domain,
  https://commons.wikimedia.org/wiki/File:Pouring_water_bottles.ogg
- `ref/iced_tea.ogg`: "Pouring iced tea" by chocoholic, public domain,
  https://commons.wikimedia.org/wiki/File:Pouring_iced_tea.ogg

Candidate C ("fles, dan glas"): the loud pour bursts of the bottle recording
(0.15-0.95 s, 2.6-3.25 s), then the glass bursts of the iced-tea recording
(0.4-0.95, 1.25-1.75, 2.55-3.1 s), stitched with 60 ms crossfades, 60-12000 Hz,
300 ms fade-out. Candidate B is the bottle recording alone. The stitching code
is in the 2026-12-23 session transcript; `pour_sound.py` is the earlier
synthesiser (stream + glugs + rising note + fizz) that Tim rejected as "gaat
nergens over": a flat noise band with clicks next to a real pour's spectrogram.

Send audio to WhatsApp as .mp3 (lameenc), never .wav: a .wav arrives as a
document WhatsApp cannot play.
