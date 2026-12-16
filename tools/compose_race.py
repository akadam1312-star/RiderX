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
    "guitar": (7, 27, 96, 40, 60), "acoustic": (8, 25, 70, 90, 50),
    "lead": (10, 30, 92, 44, 55), "rhythm": (11, 29, 78, 84, 35), "twang": (12, 27, 100, 44, 60),
    "strum": (13, 25, 84, 84, 45),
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
# 17-32: drums take over; piano drops back; violin stays on top.
drum(17, 0, CRASH, 96)
for bar in range(17, 33):
    groove(bar, 3); piano(bar, 58, high=False); bass(bar, 90); musicbox(bar, 36)
    if bar >= 25: strings(bar, 40)
    if bar in (24, 32): fill(bar)
# 33-40: B section, new chords, violin higher.
drum(33, 0, CRASH, 100)
for bar in range(33, 41):
    groove(bar, 3); piano(bar, 60); bass(bar, 92); strings(bar, 46); musicbox(bar, 38)
    if bar == 40: fill(bar)
# 41-48: last A, everything.
drum(41, 0, CRASH, 104)
for bar in range(41, 49):
    groove(bar, 3, 1.05); piano(bar, 62); bass(bar, 94); strings(bar, 48); musicbox(bar, 40)
# 49-52: back to drums (and the held violin) so it loops into the intro.
for bar in range(49, 53): groove(bar, [3, 2, 1, 0][bar - 49], 0.9)


# ---- lead parts (pick with the second argument: classic, riff, soar, dark, guitar, hardrock, rootsrock) ----
def violin_classic():
    violin_phrase(13, PHRASE_A, 0, 70)
    violin_phrase(17, PHRASE_A, 0, 82); violin_phrase(21, PHRASE_A2, 0, 84)
    violin_phrase(25, PHRASE_A, 12, 84); violin_phrase(29, PHRASE_A2, 0, 86)
    violin_phrase(25, PHRASE_A, 0, 64, "violin2")
    violin_phrase(33, PHRASE_B, 0, 88); violin_phrase(37, PHRASE_B, 0, 88)
    violin_phrase(37, PHRASE_B, -12, 66, "violin2")
    violin_phrase(41, PHRASE_A2, 0, 90); violin_phrase(45, PHRASE_A2, 12, 88)
    violin_phrase(41, PHRASE_A, 0, 66, "violin2")
    note("violin", 49, 0, 7.8, 81, 80)

# 1) RIFF: short, punchy, syncopated bowing that locks in with the drums (racy, energetic).
def riff_bar(bar, vel, up=0):
    root, tones = chord(bar)
    t = sorted(x + 12 for x in tones)
    hi = t[-1] + up; mid = t[1] + up; lo = t[0] + up
    pat = [(0, lo), (0.5, mid), (1, hi), (1.75, mid), (2.5, hi), (3, mid), (3.5, hi + (2 if bar % 2 else -1))]
    for b, m in pat: note("violin", bar, b, 0.3, m, vel + (12 if b in (0, 2.5) else 0))
def violin_riff():
    for bar in range(13, 17): riff_bar(bar, 60)
    for bar in range(17, 33): riff_bar(bar, 76, 12 if bar >= 25 else 0)
    for bar in range(25, 33): note("violin2", bar, 0, 3.9, sorted(chord(bar)[1])[1] + 12, 60)
    for bar in range(33, 41): riff_bar(bar, 80, 12)
    for bar in range(41, 49): riff_bar(bar, 84, 12)
    for bar in range(41, 49): note("violin2", bar, 0, 3.9, sorted(chord(bar)[1])[-1] + 12, 62)
    note("violin", 49, 0, 7.8, 88, 76)

# 2) SOAR: high and expressive: big leaps, quick runs leading into each phrase, held peaks.
def run_up(bar, beat, target, vel, steps=4):
    scale = [0, 2, 3, 5, 7, 8, 11]  # A harmonic minor shape, relative to A
    pool = sorted({45 + 12 * o + d for o in range(0, 5) for d in scale})
    below = [m for m in pool if m < target][-steps:]
    for i, m in enumerate(below): note("violin", bar, beat + i * 0.25, 0.24, m, vel - 10 + 3 * i)
SOAR = [  # (bar offset, beat, length, midi) over 8 bars
    (0, 0, 3, 88), (0, 3, 1, 86), (1, 0, 2, 83), (1, 2, 2, 91), (2, 0, 3, 89), (2, 3, 1, 88),
    (3, 0, 4, 88), (4, 0, 2, 84), (4, 2, 2, 93), (5, 0, 3, 91), (5, 3, 1, 88),
    (6, 0, 2, 89), (6, 2, 2, 96), (7, 0, 4, 92)]
def soar(start, vel, tr=0):
    for i, (bo, b, d, m) in enumerate(SOAR):
        if b == 0 and d >= 3 and i > 0: run_up(start + bo - 1, 3, m + tr, vel)
        note("violin", start + bo, b, d * 0.98, m + tr, vel + (8 if d >= 3 else 0))
def violin_soar():
    soar(13, 64, -12)
    soar(17, 80, -12); soar(25, 86)
    for bar in range(25, 33): note("violin2", bar, 0, 3.9, sorted(chord(bar)[1])[-1] + 12, 58)
    soar(33, 88); soar(41, 90)
    note("violin", 49, 0, 7.8, 93, 78)

# 3) DARK: lower, warmer, harmonic-minor colour (the G-sharp and the F-to-G# leap), slides
#    between notes, answering the piano rather than sitting on top of it.
DARK = [
    [(0, 1.5, 69), (1.5, 0.5, 71), (2, 1, 72), (3, 1, 68)],
    [(0, 2, 67), (2, 1, 71), (3, 1, 74)],
    [(0, 1.5, 72), (1.5, 0.5, 71), (2, 2, 65)],
    [(0, 1, 68), (1, 1, 71), (2, 2, 76)],
]
DARK_B = [
    [(0, 1.5, 74), (1.5, 0.5, 72), (2, 2, 77)],
    [(0, 2, 74), (2, 1, 71), (3, 1, 67)],
    [(0, 1.5, 72), (1.5, 0.5, 74), (2, 2, 76)],
    [(0, 1, 80), (1, 1, 77), (2, 2, 76)],
]
def violin_dark():
    violin_phrase(13, DARK, 0, 66)
    violin_phrase(17, DARK, 0, 80); violin_phrase(21, DARK, 12, 80)
    violin_phrase(25, DARK, 0, 84); violin_phrase(29, DARK, 12, 84)
    violin_phrase(29, DARK, 0, 60, "violin2")
    violin_phrase(33, DARK_B, 0, 86); violin_phrase(37, DARK_B, 12, 86)
    violin_phrase(41, DARK, 12, 88); violin_phrase(45, DARK, 12, 88)
    violin_phrase(41, DARK, 0, 64, "violin2"); violin_phrase(45, DARK, 0, 64, "violin2")
    note("violin", 49, 0, 7.8, 76, 76)

# 4) GUITAR: the lead goes to a clean electric guitar, with an acoustic guitar picking under it.
def pick(bar, vel=58):
    root, tones = chord(bar)
    t = sorted(tones)
    for i, m in enumerate([root + 12, t[0], t[1], t[2], t[1], t[0]] * 1 + [t[1], t[2]]):
        note("acoustic", bar, i * 0.5, 0.9, m, vel + (8 if i % 4 == 0 else 0))
def guitar_bend_phrase(start, phrase, tr=0, vel=84):
    for i, bar_notes in enumerate(phrase):
        for b, d, m in bar_notes:
            if d >= 2: note("guitar", start + i, b, 0.25, m + tr - 2, vel - 15)  # grace note slide-in
            note("guitar", start + i, b + (0.25 if d >= 2 else 0), d * 0.95 - (0.25 if d >= 2 else 0), m + tr, vel)
def violin_guitar():
    for bar in range(13, 49): pick(bar, 52 if bar < 17 else 58)
    guitar_bend_phrase(17, PHRASE_A); guitar_bend_phrase(21, PHRASE_A2)
    guitar_bend_phrase(25, PHRASE_A, 12); guitar_bend_phrase(29, PHRASE_A2, 0, 88)
    guitar_bend_phrase(33, PHRASE_B, 0, 90); guitar_bend_phrase(37, PHRASE_B, 0, 90)
    guitar_bend_phrase(41, PHRASE_A2, 0, 92); guitar_bend_phrase(45, PHRASE_A2, 12, 90)
    note("guitar", 49, 0, 6, 81, 84)

# ---- rock guitars: long legato lead notes with bends and vibrato ----
def bend(inst, bar, beat, cents_from, beats, steps=6):
    ch = CH[inst][0]
    for i in range(steps + 1):
        t = int(((bar - 1) * 4 + beat + beats * i / steps) * TPB)
        val = int(cents_from * (1 - i / steps) / 100 * 4096)
        events.append((t, 1, mido.Message("pitchwheel", channel=ch, pitch=max(-8192, min(8191, val)))))
def vibrato(inst, bar, beat, beats, depth=450, rate=5.5):
    ch = CH[inst][0]
    import math
    n = int(beats * 60 / BPM * rate * 8)
    for i in range(n):
        t0 = ((bar - 1) * 4 + beat + beats * i / n)
        amt = min(1, i / (n * 0.3))  # vibrato grows into the note
        val = int(depth * amt * math.sin(2 * math.pi * rate * (beats * i / n) * 60 / BPM))
        events.append((int(t0 * TPB), 1, mido.Message("pitchwheel", channel=ch, pitch=val)))
    events.append((int(((bar - 1) * 4 + beat + beats) * TPB), 0, mido.Message("pitchwheel", channel=ch, pitch=0)))
def legato_lead(inst, start, phrases, tr=0, vel=90, bend_in=True):
    flat = []
    for pi, phrase in enumerate(phrases):
        for i, bar_notes in enumerate(phrase):
            for b, d, m in bar_notes:
                flat.append(((start + pi * len(phrase) + i - 1) * 4 + b, d, m + tr))
    # drop the quickest passing notes so the line breathes, then hold each note to the next
    flat = [n for n in flat if n[1] >= 1] or flat
    for k, (t, d, m) in enumerate(flat):
        nxt = flat[k + 1][0] if k + 1 < len(flat) else t + 4
        length = max(d, nxt - t) * 0.98
        bar, beat = int(t // 4) + 1, t % 4
        if bend_in and length >= 2:
            bend(inst, bar, beat, -200 if k % 3 == 0 else -100, 0.35)
        note(inst, bar, beat, length, m, vel + (6 if length >= 2 else 0))
        if length >= 1.5:
            vibrato(inst, bar, beat + 0.5, length - 0.6)
def power(bar, vel=80, chug=True):
    root, _ = chord(bar)
    r = root if root >= 40 else root + 12
    shape = [r, r + 7, r + 12]
    hits = [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5] if chug else [0, 1.5, 2.5]
    for b in hits:
        for m in shape: note("rhythm", bar, b, 0.45 if chug else 1.0, m, vel + (12 if b in (0, 2) else 0))
def strum(bar, vel=70):
    root, tones = chord(bar)
    shape = sorted([root + 12] + [t for t in tones])
    for b, down in [(0, True), (1, False), (1.5, True), (2.5, False), (3, True), (3.5, False)]:
        order = shape if down else shape[::-1]
        for i, m in enumerate(order): note("strum", bar, b + i * 0.03, 0.6, m, vel - (10 if not down else 0))
LEAD_SECTIONS = [(17, [PHRASE_A, PHRASE_A2], 0), (25, [PHRASE_A, PHRASE_A2], 12),
                 (33, [PHRASE_B, PHRASE_B], 0), (41, [PHRASE_A2, PHRASE_A2], 0)]
def lead_hardrock():
    for bar in range(13, 17): power(bar, 62, chug=False)
    for bar in range(17, 49): power(bar, 74)
    for start, ph, tr in LEAD_SECTIONS: legato_lead("lead", start, ph, tr - 12, 92)
    note("lead", 49, 0, 7, 69, 90); vibrato("lead", 49, 0.5, 6)
def lead_rootsrock():
    for bar in range(13, 49): strum(bar, 60 if bar < 17 else 70)
    for bar in range(17, 49): power(bar, 56, chug=False)
    for start, ph, tr in LEAD_SECTIONS: legato_lead("twang", start, ph, tr - 12, 94)
    note("twang", 49, 0, 7, 69, 90); vibrato("twang", 49, 0.5, 6, 300)

VARIANT = sys.argv[2] if len(sys.argv) > 2 else "classic"
{"classic": violin_classic, "riff": violin_riff, "soar": violin_soar, "dark": violin_dark, "guitar": violin_guitar, "hardrock": lead_hardrock, "rootsrock": lead_rootsrock}[VARIANT]()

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
