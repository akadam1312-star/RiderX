# Original instrument sound effects for PhaseFlipper, packed into one audio "sprite" so only one
# upload is needed. Each effect sits in its own SLOT-second window; the game plays a window with
# Sound.PlaybackRegion. Rendered with FluidSynth + FluidR3 GM soundfont (MIT licence).
#   python3 tools/compose_sfx.py sfx.mp3   (needs mido, fluidsynth, fluid-soundfont-gm, ffmpeg)
import mido, subprocess, sys, os, tempfile, math

BPM = 120          # 1 beat = 0.5 s
SLOT = 3.0         # seconds per effect window
TPB = 480
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
ORDER = ["flip", "land1", "land2", "land3", "land4", "perfect", "phaseStart", "phaseEnd", "crash", "chime"]

CH = {  # name: (channel, program, volume, pan, reverb)
    "pluck": (0, 46, 110, 64, 60), "bass": (1, 33, 120, 64, 20), "slap": (2, 36, 110, 64, 20),
    "synbass": (3, 38, 100, 64, 20), "muted": (4, 28, 110, 60, 30), "clean": (5, 27, 105, 68, 50),
    "drive": (6, 29, 112, 56, 40), "dist": (7, 30, 115, 72, 45), "strings": (8, 48, 110, 64, 80),
    "drums": (9, None, 120, 64, 40), "harp": (10, 46, 100, 64, 70), "mbox": (11, 10, 100, 70, 70),
}
events = []
def sec(slot, t): return (ORDER.index(slot) * SLOT + t) * BPM / 60  # -> beats
def note(inst, slot, t, dur, m, vel):
    ch = CH[inst][0]
    b0 = sec(slot, t); b1 = sec(slot, t + dur)
    events.append((int(b0 * TPB), 1, mido.Message("note_on", channel=ch, note=m, velocity=max(1, min(127, int(vel))))))
    events.append((int(b1 * TPB), 0, mido.Message("note_off", channel=ch, note=m, velocity=0)))
def drum(slot, t, key, vel): note("drums", slot, t, 0.15, key, vel)
def bendline(inst, slot, t, dur, cents_from, cents_to, steps=16):
    ch = CH[inst][0]
    for i in range(steps + 1):
        c = cents_from + (cents_to - cents_from) * i / steps
        events.append((int(sec(slot, t + dur * i / steps) * TPB), 1,
                       mido.Message("pitchwheel", channel=ch, pitch=max(-8192, min(8191, int(c / 200 * 8192))))))
    events.append((int(sec(slot, t + dur + 0.6) * TPB), 1, mido.Message("pitchwheel", channel=ch, pitch=0)))
KICK, SNARE, CRASH, CHINA, RIDE, TOM_L, TOM_M, TOM_H, SPLASH = 36, 38, 49, 52, 51, 45, 47, 50, 55
A1, A2, E2, A3, E3, A4, C5, E5, A5 = 33, 45, 40, 57, 52, 69, 72, 76, 81

# flip: one bright pluck (the game raises its pitch for each flip in a chain)
note("pluck", "flip", 0, 0.4, A5, 100); note("mbox", "flip", 0, 0.4, A5 + 12, 55)

# single flip: muted guitar chop + a bass note
note("bass", "land1", 0, 0.45, A2, 110)
for m in (A3, E3 + 12, A4): note("muted", "land1", 0, 0.18, m, 105)
drum("land1", 0, KICK, 80)

# double: bass slides up into the root, clean guitar dyad rings
bendline("bass", "land2", 0, 0.12, -300, 0)
note("bass", "land2", 0, 0.7, A2, 115)
for m in (A3, E3 + 12, A4, C5): note("clean", "land2", 0.05, 0.9, m, 100)
drum("land2", 0, KICK, 95); drum("land2", 0.05, SPLASH, 70)

# triple: a rock hit: overdriven power chord, kick + snare + crash
for m in (A2, E3, A3): note("drive", "land3", 0, 1.3, m, 120)
note("bass", "land3", 0, 1.2, A1 + 12, 120)
drum("land3", 0, KICK, 120); drum("land3", 0, SNARE, 110); drum("land3", 0, CRASH, 115)

# quad+: more intense: pick-slide into a doubled distorted chord, two hits, tom burst, octave bass
for i, m in enumerate([E2, E2 + 2, E2 + 3]): note("dist", "land4", i * 0.05, 0.06, m + 24, 90)
for t in (0.16, 0.42):
    for m in (A2, E3, A3, E3 + 12): note("dist", "land4", t, 0.24 if t < 0.4 else 1.6, m, 124)
    note("bass", "land4", t, 0.24 if t < 0.4 else 1.5, A1, 124)
    note("synbass", "land4", t, 0.24 if t < 0.4 else 1.4, A1 + 12, 110)
    drum("land4", t, KICK, 124); drum("land4", t, SNARE, 118)
for i, k in enumerate([TOM_H, TOM_H, TOM_M, TOM_L]): drum("land4", 0.0 + i * 0.04, k, 100)
drum("land4", 0.42, CRASH, 127); drum("land4", 0.42, CHINA, 110)
bendline("dist", "land4", 0.9, 0.9, 0, 60)  # the held chord leans sharp as it rings

# perfect landing: a deep bass drop (played on top of the landing sound)
bendline("synbass", "perfect", 0, 0.5, 0, -400)
note("synbass", "perfect", 0, 0.9, A1, 120)
note("slap", "perfect", 0, 0.5, A1 + 12, 120)
note("bass", "perfect", 0, 1.0, A1, 124)
drum("perfect", 0, KICK, 127)

# phase start: strings sweep up, harp glissando, ride swells
bendline("strings", "phaseStart", 0, 0.6, -700, 0)
for m in (A3, E3 + 12, A4): note("strings", "phaseStart", 0, 0.9, m, 110)
for i, m in enumerate([57, 60, 64, 67, 69, 72, 76, 79, 81, 84]): note("harp", "phaseStart", 0.03 * i, 0.6, m, 70 + 4 * i)
for i in range(8): drum("phaseStart", i * 0.06, RIDE, 40 + 10 * i)

# phase end: harp falls softly
for i, m in enumerate([84, 81, 76, 72, 69, 64]): note("harp", "phaseEnd", 0.04 * i, 0.5, m, 90 - 8 * i)

# crash: distorted, out-of-key chord sliding down, low thud
for m in (A2, A2 + 1, E3 + 1): note("dist", "crash", 0, 1.0, m, 120)
bendline("dist", "crash", 0.1, 0.8, 0, -1200)
note("bass", "crash", 0, 0.8, A1, 120); drum("crash", 0, KICK, 120); drum("crash", 0, CHINA, 110)

# chime: shard pickup / phase ready
note("mbox", "chime", 0, 0.4, E5 + 12, 100); note("mbox", "chime", 0.09, 0.6, A5 + 12, 105)
note("harp", "chime", 0.09, 0.6, A5, 70)

mid = mido.MidiFile(ticks_per_beat=TPB)
tr = mido.MidiTrack(); mid.tracks.append(tr)
tr.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM)))
for name, (ch, prog, vol, pan, rev) in CH.items():
    if prog is not None: tr.append(mido.Message("program_change", channel=ch, program=prog))
    tr.append(mido.Message("control_change", channel=ch, control=7, value=vol))
    tr.append(mido.Message("control_change", channel=ch, control=10, value=pan))
    tr.append(mido.Message("control_change", channel=ch, control=91, value=rev))
    tr.append(mido.Message("control_change", channel=ch, control=101, value=0))  # pitch-bend range: +-2 semitones
    tr.append(mido.Message("control_change", channel=ch, control=100, value=0))
    tr.append(mido.Message("control_change", channel=ch, control=6, value=12 if name in ("dist", "synbass", "strings") else 2))
events.sort(key=lambda e: (e[0], e[1]))
last = 0
for t, _, msg in events:
    tr.append(msg.copy(time=t - last)); last = t
total = len(ORDER) * SLOT
tr.append(mido.MetaMessage("end_of_track", time=int(total * BPM / 60 * TPB) - last))

out = sys.argv[1]
with tempfile.TemporaryDirectory() as d:
    mp = os.path.join(d, "sfx.mid"); wav = os.path.join(d, "sfx.wav")
    mid.save(mp)
    subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.7", "-r", "44100", "-F", wav, SF2, mp], check=True)
    # Level each effect on its own so quiet ones (flip, chime) aren't lost next to the rock hits.
    import numpy as np
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", wav, "-t", f"{total}", "-f", "s16le", "-ac", "2",
                          "-ar", "44100", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.int16).reshape(-1, 2).astype(np.float32) / 32768
    TARGET = {"flip": 0.55, "chime": 0.55, "phaseEnd": 0.5, "phaseStart": 0.75, "land1": 0.7, "land2": 0.75}
    n = int(SLOT * 44100)
    for i, name in enumerate(ORDER):
        seg = x[i * n:(i + 1) * n]
        peak = float(np.abs(seg).max()) or 1.0
        seg *= TARGET.get(name, 0.89) / peak
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", "44100", "-ac", "2", "-i", "-",
                    "-c:a", "libmp3lame", "-b:a", "192k", out], input=pcm, check=True)
print("wrote", out, "slots:", ", ".join(f"{n}@{i * SLOT:.0f}s" for i, n in enumerate(ORDER)))
