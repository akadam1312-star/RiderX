# Original instrumental for PhaseFlipper, played on real recorded instruments.
# Writes a MIDI score, then renders it with FluidSynth and the FluidR3 GM soundfont (MIT licence).
#   python3 tools/compose_music.py out.mp3   (needs mido, fluidsynth, fluid-soundfont-gm, ffmpeg)
import mido, subprocess, sys, os, tempfile

BPM = 120
TPB = 480  # ticks per beat
NBARS = 40
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"

# channel: (program, volume, pan 0..127, reverb send)
CH = {
    "violin": (0, 40, 100, 52, 70), "violin2": (1, 40, 70, 40, 70), "flute": (2, 73, 95, 84, 75),
    "piano": (3, 0, 85, 72, 60), "strings": (4, 48, 70, 44, 80), "stacc": (5, 45, 75, 50, 50),
    "cello": (6, 42, 95, 64, 40), "timp": (7, 47, 110, 64, 70), "drums": (9, None, 100, 64, 40),
}
events = []  # (tick, order, msg)
def note(inst, bar, beat, beats, m, vel):
    ch = CH[inst][0]
    t0 = int(((bar - 1) * 4 + beat) * TPB)
    t1 = t0 + max(1, int(beats * TPB))
    v = max(1, min(127, int(vel)))
    events.append((t0, 1, mido.Message("note_on", channel=ch, note=int(m), velocity=v)))
    events.append((t1, 0, mido.Message("note_off", channel=ch, note=int(m), velocity=0)))
def drum(bar, beat, key, vel): note("drums", bar, beat, 0.25, key, vel)
KICK, SNARE, HAT, CRASH, TOMS = 36, 38, 42, 49, [41, 45, 48]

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
def theme(start, inst, tr=0, vel=90, only_bars=8):
    for b, beat, beats, m in THEME:
        if b <= only_bars:
            accent = 8 if beat == 0 else 0
            note(inst, start + b - 1, beat, beats * 0.97, m + tr, vel + accent)

def drums_main(bar, k=1.0, fill=False):
    for b in (0, 2.5, 3): drum(bar, b, KICK, 105 * k)
    for b in (1, 3): drum(bar, b, SNARE, 95 * k)
    for e in range(8): drum(bar, e * 0.5, HAT, (70 if e % 2 else 90) * k)
    if fill:
        for i, b in enumerate([2, 2.25, 2.5, 2.75, 3, 3.25, 3.5, 3.75]):
            drum(bar, b, TOMS[2 - (i // 3) % 3], (80 + 4 * i) * k)
def timp(bar, beat, vel, beats=1.5):
    root = chord(bar)[0]
    note("timp", bar, beat, beats, root + (12 if root < 41 else 0), vel)
def stacc(bar, vel=70):
    _, tri = chord(bar)
    for e in range(8):
        acc = e in (0, 3, 6)
        for m in tri: note("stacc", bar, e * 0.5, 0.3, m, vel + (15 if acc else 0))
def cello(bar, vel=80):
    root = chord(bar)[0]
    for e in range(8): note("cello", bar, e * 0.5, 0.4, root + (12 if e in (3, 7) else 0), vel + (12 if e % 2 == 0 else 0))
def pad(bar, vel=55, up=0):
    root, tri = chord(bar)
    for m in [root + 12] + [x + up for x in tri]: note("strings", bar, 0, 3.95, m, vel)
def piano_arp(bar, vel=60):
    root, tri = chord(bar)
    ns = [root + 24, tri[0], tri[1], tri[2], tri[0] + 12, tri[2], tri[1], tri[0]]
    for e, m in enumerate(ns): note("piano", bar, e * 0.5, 0.9, m + 12, vel + (12 if e == 0 else 0))
def piano_chord(bar, beat, vel=60):
    root, tri = chord(bar)
    for m in [root + 24] + [x + 12 for x in tri]: note("piano", bar, beat, 1.9, m, vel)
def flute_arp(bar, vel=70):
    _, tri = chord(bar)
    tones = [tri[0] + 12, tri[1] + 12, tri[2] + 12, tri[0] + 24]
    for j, p in enumerate([0, 1, 2, 3, 2, 1, 2, 3]): note("flute", bar, j * 0.5, 0.45, tones[p], vel + (8 if j % 2 == 0 else 0))

# Bars 1-8: drums build from a lone timpani to a full roll; strings and piano fade in.
for bar in range(1, 9):
    g = (bar - 1) / 7
    timp(bar, 0, 60 + 50 * g)
    if bar >= 2: timp(bar, 2, 50 + 50 * g)
    if bar >= 3:
        step = 0.5 if bar < 7 else 0.25
        b = 0.0; i = 0
        while b < 4:
            drum(bar, b, TOMS[(i // 2) % 3], (55 + 55 * g) * (1.0 if b % 1 == 0 else 0.75)); b += step; i += 1
    if bar >= 5:
        for e in range(8): drum(bar, e * 0.5, HAT, 45 + 30 * g)
        pad(bar, 40 + 6 * (bar - 5)); piano_arp(bar, 45 + 6 * (bar - 5))
    if bar >= 7: cello(bar, 60)
for i in range(32): drum(8, i * 0.125, SNARE, 30 + 85 * i / 32)

# Bars 9-16: violin theme over full drums.
drum(9, 0, CRASH, 110)
for bar in range(9, 17):
    drums_main(bar, 0.95, bar == 16); stacc(bar, 62); cello(bar, 80); pad(bar, 50); timp(bar, 0, 95, 1)
theme(9, "violin", 0, 100)

# Bars 17-24: flute takes the theme up an octave, violins harmonise, piano chords.
drum(17, 0, CRASH, 105)
for bar in range(17, 25):
    drums_main(bar, 1.0, bar == 24); stacc(bar, 66); cello(bar, 82); pad(bar, 52); timp(bar, 0, 95, 1)
    piano_chord(bar, 0, 60)
theme(17, "flute", 12, 95)
theme(17, "violin2", -5, 72)

# Bars 25-28: breakdown. Timpani, high strings, piano arpeggios, lone flute.
for bar in range(25, 29):
    timp(bar, 0, 90, 3); pad(bar, 55, 12); piano_arp(bar, 70)
for i in range(16): drum(28, i * 0.25, TOMS[i % 3], 40 + 70 * i / 16)
theme(25, "flute", 12, 75, only_bars=4)

# Bars 29-38: climax. Violin theme in octaves, flute counter-melody, piano, everything.
drum(29, 0, CRASH, 120); drum(37, 0, CRASH, 115)
for bar in range(29, 39):
    drums_main(bar, 1.05, bar in (32, 36)); stacc(bar, 72); cello(bar, 88); pad(bar, 58, 12); timp(bar, 0, 105, 1)
    if bar < 37: piano_chord(bar, 0, 70); piano_chord(bar, 2, 58)
theme(29, "violin", 0, 110)
theme(29, "violin2", -12, 90)
for bar in range(29, 37): flute_arp(bar, 70)
note("violin", 37, 0, 7.8, 74, 105); note("flute", 37, 0, 7.8, 81, 85); note("violin2", 37, 0, 7.8, 69, 85)

# Bars 39-40: settle back to the opening so the track loops into itself.
for bar in (39, 40):
    timp(bar, 0, 85 - 15 * (bar - 39)); timp(bar, 2, 70 - 15 * (bar - 39))
    pad(bar, 45 - 8 * (bar - 39)); piano_arp(bar, 55 - 10 * (bar - 39))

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
