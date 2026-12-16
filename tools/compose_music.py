# Original instrumental for PhaseFlipper, played on real recorded instruments.
# Writes a MIDI score, then renders it with FluidSynth and the FluidR3 GM soundfont (MIT licence).
#   python3 tools/compose_music.py out.mp3   (needs mido, fluidsynth, fluid-soundfont-gm, ffmpeg)
import mido, subprocess, sys, os, tempfile

BPM = 90
TPB = 480  # ticks per beat
NBARS = 40
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"

# channel: (program, volume, pan 0..127, reverb send). Soft and airy: high violin, cymbal-led
# drums with no low drums, a fingered bass guitar underneath, flute as a quiet background colour.
CH = {
    "violin": (0, 40, 92, 54, 85), "violin2": (1, 40, 62, 74, 85), "flute": (2, 73, 58, 84, 90),
    "piano": (3, 0, 80, 70, 70), "strings": (4, 49, 62, 44, 95), "bass": (5, 33, 118, 64, 25),
    "pizz": (6, 45, 55, 40, 60), "drums": (9, None, 85, 64, 45),
}
events = []  # (tick, order, msg)
KEY_SHIFT = -5  # score is written in D minor; played in A minor like the reference
def note(inst, bar, beat, beats, m, vel):
    ch = CH[inst][0]
    if inst != "drums": m += KEY_SHIFT
    t0 = int(((bar - 1) * 4 + beat) * TPB)
    t1 = t0 + max(1, int(beats * TPB))
    v = max(1, min(127, int(vel)))
    events.append((t0, 1, mido.Message("note_on", channel=ch, note=int(m), velocity=v)))
    events.append((t1, 0, mido.Message("note_off", channel=ch, note=int(m), velocity=0)))
def drum(bar, beat, key, vel): note("drums", bar, beat, 0.25, key, vel)
HAT, PEDAL, OPEN, RIDE, BELL, CRASH, SPLASH = 42, 44, 46, 51, 53, 49, 55
SHAKER, TAMB, STICK, CLAP = 70, 54, 37, 39

CYCLE = [(38, [62, 65, 69]), (46, [58, 62, 65]), (41, [60, 65, 69]), (36, [60, 64, 67]),
         (38, [62, 65, 69]), (46, [58, 62, 65]), (36, [60, 64, 67]), (45, [61, 64, 69])]
def chord(bar): return CYCLE[(bar - 1) % 8]
THEME = [
    (1, 0, 1.5, 69), (1, 1.5, .5, 74), (1, 2, 1, 77), (1, 3, .5, 76), (1, 3.5, .5, 74),
    (2, 0, 1.5, 77), (2, 1.5, .5, 74), (2, 2, 2, 70),
    (3, 0, 1, 72), (3, 1, 1, 77), (3, 2, 1.5, 81), (3, 3.5, .5, 79),
    (4, 0, 1.5, 79), (4, 1.5, .5, 76), (4, 2, 2, 72),
    (5, 0, 1, 69), (5, 1, .5, 74), (5, 1.5, .5, 76), (5, 2, 1, 77), (5, 3, 1, 81),
    (6, 0, 1.5, 82), (6, 1.5, .5, 81), (6, 2, 1, 77), (6, 3, 1, 74),
    (7, 0, 1, 76), (7, 1, 1, 79), (7, 2, 1, 84), (7, 3, .5, 82), (7, 3.5, .5, 81),
    (8, 0, 2, 81), (8, 2, 1, 76), (8, 3, 1, 73)]
def theme(start, inst, tr=0, vel=70, only_bars=8):
    for b, beat, beats, m in THEME:
        if b <= only_bars:
            note(inst, start + b - 1, beat, beats * 1.0, m + tr, vel + (6 if beat == 0 else 0))

# Cymbal-led groove: 16th hats with a lilt, open hat on the off-beats, shaker, a soft
# side-stick backbeat. `level` 0..3 adds layers so the drums intensify without any low drum.
def groove(bar, level, k=1.0):
    for i in range(16):
        b = i * 0.25
        if level >= 1 or i % 2 == 0:
            drum(bar, b, HAT, (78 if i % 4 == 0 else 62 if i % 2 == 0 else 48) * k)
    if level >= 1:
        for b in (0.5, 1.5, 2.5, 3.5): drum(bar, b, OPEN, 58 * k)
    if level >= 2:
        for i in range(8): drum(bar, i * 0.5 + 0.25, SHAKER, 55 * k)
        for b in (1, 3): drum(bar, b, STICK, 70 * k)
    if level >= 3:
        for b in (1, 3): drum(bar, b, CLAP, 52 * k)
        for b in (0, 1, 2, 3): drum(bar, b, RIDE, 50 * k)
        drum(bar, 3.75, TAMB, 50 * k)
def swell(bar):  # soft cymbal roll building into the next bar
    for i in range(16): drum(bar, i * 0.25, RIDE, 25 + 60 * i / 16)
def bassline(bar, vel=80):
    root, tri = chord(bar)
    r = root + 0 if root >= 40 else root + 12  # keep it in the bass guitar's sweet spot
    pat = [(0, 1.4, r), (1.5, 0.45, r), (2, 0.9, r + 7), (3, 0.45, r + 12), (3.5, 0.45, r + 10 if (bar % 8) in (1, 5) else r + 7)]
    for beat, beats, m in pat: note("bass", bar, beat, beats, m, vel + (10 if beat == 0 else 0))
def pad(bar, vel=45, up=12):
    root, tri = chord(bar)
    for m in [x + up for x in tri]: note("strings", bar, 0, 3.95, m, vel)
def pizz(bar, vel=50):
    _, tri = chord(bar)
    for j, p in enumerate([0, 2, 1, 2, 0, 2, 1, 2]): note("pizz", bar, j * 0.5, 0.3, tri[p] + 12, vel)
def piano_arp(bar, vel=55):
    root, tri = chord(bar)
    ns = [root + 24, tri[0], tri[1], tri[2], tri[0] + 12, tri[2], tri[1], tri[0]]
    for e, m in enumerate(ns): note("piano", bar, e * 0.5, 0.9, m + 12, vel + (10 if e == 0 else 0))
def flute_bg(bar, vel=45):  # long, low-ish chord tones under the violin
    _, tri = chord(bar)
    note("flute", bar, 0, 1.9, tri[1] + 12 if tri[1] + 12 <= 77 else tri[1], vel)
    note("flute", bar, 2, 1.9, tri[0] + 12, vel - 5)

# Bars 1-8: hats build from sparse eighths to a full cymbal groove; piano and strings fade in.
for bar in range(1, 9):
    lvl = 0 if bar <= 2 else 1 if bar <= 4 else 2
    groove(bar, lvl, 0.95 + 0.25 * (bar - 1) / 7)
    piano_arp(bar, 50 + 3 * bar)
    if bar <= 4: pad(bar, 30 + 3 * bar)
    if bar >= 5: pad(bar, 30 + 5 * (bar - 5)); bassline(bar, 60 + 4 * (bar - 5))
swell(8)

# Bars 9-16: soft high violin theme.
drum(9, 0, SPLASH, 70)
for bar in range(9, 17):
    groove(bar, 2); bassline(bar, 82); pad(bar, 42); piano_arp(bar, 48)
theme(9, "violin", 12, 70)

# Bars 17-24: violin carries on with a harmony a third below; flute and pizzicato underneath.
drum(17, 0, CRASH, 65)
for bar in range(17, 25):
    groove(bar, 3, 0.95); bassline(bar, 85); pad(bar, 45); pizz(bar, 48); flute_bg(bar, 48)
theme(17, "violin", 12, 74)
theme(17, "violin2", 8, 55)
swell(24)

# Bars 25-28: breakdown. Just hats, piano, strings and bass.
for bar in range(25, 29):
    groove(bar, 0, 0.7); piano_arp(bar, 58); pad(bar, 48); bassline(bar, 65)
theme(25, "violin", 12, 58, only_bars=4)
swell(28)

# Bars 29-38: everything, still soft: violin theme with its octave, flute colour, full cymbals.
drum(29, 0, CRASH, 75); drum(37, 0, SPLASH, 70)
for bar in range(29, 39):
    groove(bar, 3); bassline(bar, 90); pad(bar, 50); piano_arp(bar, 52); pizz(bar, 50); flute_bg(bar, 50)
theme(29, "violin", 12, 78)
theme(29, "violin2", 0, 58)
note("violin", 37, 0, 7.8, 86, 70); note("violin2", 37, 0, 7.8, 81, 55)

# Bars 39-40: settle back to the opening hats so the track loops into itself.
for bar in (39, 40):
    groove(bar, 1 if bar == 39 else 0, 0.8); pad(bar, 38); piano_arp(bar, 45 - 5 * (bar - 39)); bassline(bar, 60)

# ---------- write MIDI ----------
mid = mido.MidiFile(ticks_per_beat=TPB)
tr = mido.MidiTrack(); mid.tracks.append(tr)
tr.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM)))
for name, (ch, prog, vol, pan, rev) in CH.items():
    if prog is not None: tr.append(mido.Message("program_change", channel=ch, program=prog))
    tr.append(mido.Message("control_change", channel=ch, control=7, value=vol))
    tr.append(mido.Message("control_change", channel=ch, control=10, value=pan))
    tr.append(mido.Message("control_change", channel=ch, control=91, value=rev))
events.sort(key=lambda e: (e[0], e[1]))
end_tick = NBARS * 4 * TPB
last = 0
for t, _, msg in events:
    t = min(t, end_tick)
    tr.append(msg.copy(time=t - last)); last = t
tr.append(mido.MetaMessage("end_of_track", time=end_tick - last))

out = sys.argv[1]
with tempfile.TemporaryDirectory() as d:
    mp = os.path.join(d, "score.mid"); wav = os.path.join(d, "score.wav")
    mid.save(mp)
    subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.6", "-r", "44100", "-F", wav, SF2, mp], check=True)
    seconds = NBARS * 4 * 60 / BPM
    # Trim to exactly 40 bars so it loops cleanly; one fixed gain (keeps the build-up's dynamics).
    det = subprocess.run(["ffmpeg", "-i", wav, "-t", f"{seconds}", "-af", "volumedetect", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    peak = float(det.split("max_volume:")[1].split("dB")[0])
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-t", f"{seconds}",
                    "-af", f"volume={-1.0 - peak}dB",
                    "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
print("wrote", out)
