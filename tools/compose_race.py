# Original race track for PhaseFlipper. Fast (160 BPM) A-minor piano arpeggios with a quiet
# music box on top, drums that start alone and take over, and a violin that enters just after
# the piano and stays. Chords and melody are our own.
#   python3 tools/compose_race.py out.mp3   (needs mido, fluidsynth, fluid-soundfont-gm, ffmpeg)
import mido, subprocess, sys, os, tempfile

BPM = 160
TPB = 480
NBARS = 52
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"

CH = {  # name: (channel, program, volume, pan, reverb)
    "piano": (0, 0, 100, 58, 55), "mbox": (1, 10, 52, 84, 70), "violin": (2, 40, 96, 44, 75),
    "violin2": (3, 40, 70, 80, 75), "bass": (4, 33, 104, 64, 20), "strings": (5, 49, 56, 64, 85),
    "drums": (9, None, 112, 64, 35),
}
events = []
def note(inst, bar, beat, beats, m, vel):
    ch = CH[inst][0]
    t0 = int(((bar - 1) * 4 + beat) * TPB)
    t1 = t0 + max(1, int(beats * TPB))
    v = max(1, min(127, int(vel)))
    events.append((t0, 1, mido.Message("note_on", channel=ch, note=int(m), velocity=v)))
    events.append((t1, 0, mido.Message("note_off", channel=ch, note=int(m), velocity=0)))
def drum(bar, beat, key, vel): note("drums", bar, beat, 0.2, key, vel)
KICK, SNARE, STICK, HAT, OPEN, RIDE, CRASH, SPLASH, TOM_H, TOM_M = 36, 38, 37, 42, 46, 51, 49, 55, 50, 47

# Chords (root, tones). A section: Am  Em/G  Fmaj7  E7sus4->E7. B section: Dm7  G  Cmaj7  E7.
A = [(45, [57, 60, 64]), (43, [55, 59, 64]), (41, [57, 60, 64, 65]), (40, [56, 59, 62, 64])]
B = [(38, [57, 60, 62, 65]), (43, [55, 59, 62]), (36, [55, 59, 60, 64]), (40, [56, 59, 62, 64])]
def section(bar): return "B" if 33 <= bar <= 40 else "A"
def chord(bar):
    return (B if section(bar) == "B" else A)[(bar - 1) % 4]

# ---- piano: running eighths, broken chord rising then turning ----
def piano(bar, vel=70, high=True):
    root, tones = chord(bar)
    t = sorted(tones)
    pat = [root, root + 7, t[0], t[1], t[2], t[1], t[0] + 12 if high else t[0], t[2]]
    for i, m in enumerate(pat):
        note("piano", bar, i * 0.5, 0.6, m, vel + (10 if i == 0 else 4 if i == 4 else 0))
def musicbox(bar, vel=45):
    _, tones = chord(bar)
    t = sorted(tones)
    for i, m in enumerate([t[2] + 12, t[1] + 24, t[0] + 24, t[1] + 24]):
        note("mbox", bar, i, 0.9, m, vel)
def bass(bar, vel=88):
    root, _ = chord(bar)
    r = root - 12 if root >= 40 else root
    for i, b in enumerate([0, 1.5, 2, 3, 3.5]):
        note("bass", bar, b, 0.45 if b % 1 else 0.9, r + (12 if i == 3 else 0), vel + (8 if i == 0 else 0))
def strings(bar, vel=46):
    _, tones = chord(bar)
    for m in tones: note("strings", bar, 0, 3.95, m + 12, vel)

# ---- violin: our own melody, long singing notes (beats from bar start, length, midi) ----
PHRASE_A = [  # 4 bars over A section chords
    [(0, 2, 76), (2, 1, 74), (3, 1, 72)],
    [(0, 3, 71), (3, 1, 72)],
    [(0, 2, 69), (2, 1, 72), (3, 1, 77)],
    [(0, 4, 76)],
]
PHRASE_A2 = [  # answer, climbing
    [(0, 2, 72), (2, 1, 76), (3, 1, 81)],
    [(0, 3, 79), (3, 1, 76)],
    [(0, 2, 77), (2, 2, 81)],
    [(0, 3, 80), (3, 1, 83)],
]
PHRASE_B = [
    [(0, 2, 77), (2, 2, 81)],
    [(0, 3, 79), (3, 1, 83)],
    [(0, 2, 84), (2, 1, 83), (3, 1, 79)],
    [(0, 4, 80)],
]
def violin_phrase(start, phrase, tr=0, vel=78, inst="violin"):
    for i, bar_notes in enumerate(phrase):
        for b, d, m in bar_notes:
            note(inst, start + i, b, d * 0.98, m + tr, vel + (6 if b == 0 else 0))

# ---- drums ----
def groove(bar, level, k=1.0):
    # level 0: hats only; 1: + stick; 2: + kick/snare; 3: full race beat with open hats and ride
    for i in range(8):
        drum(bar, i * 0.5, HAT, (88 if i % 2 == 0 else 66) * k)
        if level >= 3 and i % 2 == 1: drum(bar, i * 0.5 + 0.25, HAT, 48 * k)
    if level == 1:
        for b in (1, 3): drum(bar, b, STICK, 66 * k)
    if level >= 2:
        for b in (0, 1.5, 2.5): drum(bar, b, KICK, (78 if b == 0 else 64) * k)
        for b in (1, 3): drum(bar, b, SNARE, 84 * k)
    if level >= 3:
        drum(bar, 3.5, OPEN, 64 * k)
        for b in (0, 2): drum(bar, b, RIDE, 50 * k)
def fill(bar, k=1.0):
    for i in range(8): drum(bar, 2 + i * 0.25, [TOM_H, TOM_H, TOM_M, TOM_M, SNARE, SNARE, SNARE, SNARE][i], (60 + 5 * i) * k)

# ---- arrangement ----
# 1-8: drums alone, building.
for bar in range(1, 9): groove(bar, [0, 0, 1, 1, 2, 2, 3, 3][bar - 1], 0.85 + 0.02 * bar)
fill(8)
# 9-16: piano comes in; drums step back so the two play together.
drum(9, 0, SPLASH, 70)
for bar in range(9, 17):
    piano(bar, 78); groove(bar, 1, 0.8)
    if bar >= 13: bass(bar, 76)
violin_phrase(13, PHRASE_A, 0, 70)  # violin enters a little after the piano...
# 17-32: drums take over; piano drops back; violin stays on top.
drum(17, 0, CRASH, 96)
for bar in range(17, 33):
    groove(bar, 3); piano(bar, 58, high=False); bass(bar, 90); musicbox(bar, 36)
    if bar >= 25: strings(bar, 40)
    if bar in (24, 32): fill(bar)
violin_phrase(17, PHRASE_A, 0, 82); violin_phrase(21, PHRASE_A2, 0, 84)
violin_phrase(25, PHRASE_A, 12, 84); violin_phrase(29, PHRASE_A2, 0, 86)
violin_phrase(25, PHRASE_A, 0, 64, "violin2")
# 33-40: B section, new chords, violin higher.
drum(33, 0, CRASH, 100)
for bar in range(33, 41):
    groove(bar, 3); piano(bar, 60); bass(bar, 92); strings(bar, 46); musicbox(bar, 38)
    if bar == 40: fill(bar)
violin_phrase(33, PHRASE_B, 0, 88); violin_phrase(37, PHRASE_B, 0, 88)
violin_phrase(37, PHRASE_B, -12, 66, "violin2")
# 41-48: last A, everything.
drum(41, 0, CRASH, 104)
for bar in range(41, 49):
    groove(bar, 3, 1.05); piano(bar, 62); bass(bar, 94); strings(bar, 48); musicbox(bar, 40)
violin_phrase(41, PHRASE_A2, 0, 90); violin_phrase(45, PHRASE_A2, 12, 88)
violin_phrase(41, PHRASE_A, 0, 66, "violin2")
note("violin", 49, 0, 7.8, 81, 80)
# 49-52: back to drums (and the held violin) so it loops into the intro.
for bar in range(49, 53): groove(bar, [3, 2, 1, 0][bar - 49], 0.9)

# ---------- write MIDI & render ----------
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
    det = subprocess.run(["ffmpeg", "-i", wav, "-t", f"{seconds}", "-af", "volumedetect", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    peak = float(det.split("max_volume:")[1].split("dB")[0])
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-t", f"{seconds}",
                    "-af", f"volume={-1.0 - peak}dB", "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "192k", out],
                   check=True)
print("wrote", out)
