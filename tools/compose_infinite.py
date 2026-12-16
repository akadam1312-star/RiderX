# Original infinite-mode track for PhaseFlipper (no bass guitar).
# Order (adam's plan, intro measured from the reference):
#   drums alone -> drums + violin with the same layer the reference has in its first 30 s
#   (sustained high strings/flute around D5-B5 over plucked harp and electric piano) ->
#   piano + drums -> a normal guitar harmonising with the piano -> a short drum-led part where
#   piano and guitar hit the accents -> piano solo -> back to the drums for the loop.
# Rendered with FluidSynth + FluidR3 GM soundfont (MIT).
#   python3 tools/compose_infinite.py out.mp3   (needs mido, fluidsynth, fluid-soundfont-gm, ffmpeg)
import mido, subprocess, sys, os, tempfile

BPM = 94
TPB = 480
NBARS = 52
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
CH = {  # name: (channel, program, volume, pan, reverb)
    "violin": (0, 40, 108, 50, 85), "violin2": (1, 40, 84, 78, 85), "flute": (2, 73, 70, 88, 90),
    "epiano": (3, 4, 96, 60, 60), "harp": (4, 46, 92, 74, 75), "piano": (5, 0, 112, 58, 55),
    "guitar": (6, 25, 104, 82, 50), "strings": (7, 49, 60, 64, 95), "drums": (9, None, 112, 64, 40),
}
events = []
def note(inst, bar, beat, beats, m, vel):
    ch = CH[inst][0]
    t0 = int(((bar - 1) * 4 + beat) * TPB); t1 = t0 + max(1, int(beats * TPB))
    events.append((t0, 1, mido.Message("note_on", channel=ch, note=int(m), velocity=max(1, min(127, int(vel))))))
    events.append((t1, 0, mido.Message("note_off", channel=ch, note=int(m), velocity=0)))
def drum(bar, beat, key, vel): note("drums", bar, beat, 0.2, key, vel)
HAT, OPEN, RIDE, SPLASH, CRASH, SHAKER, STICK, BRUSH, KICK, SNARE = 42, 46, 51, 55, 49, 70, 37, 40, 36, 38

Q = {"m7": [0, 3, 7, 10], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m6": [0, 3, 7, 9]}
PROG = [(48, "maj7"), (47, "m7"), (52, "m7"), (52, "m7"), (57, "m7"), (50, "7"), (55, "maj7"), (48, "m6")]
#        Cmaj7         Bm7         Em7         Em7         Am7         D7         Gmaj7         Cm6
def chord(bar):
    r, q = PROG[(bar - 1) % 8]
    return r, [r + i for i in Q[q]]
def tone(bar, deg, base=72):
    """Chord tone by degree (1,3,5,7,9) placed in the octave at/above base."""
    r, t = chord(bar)
    m = {1: t[0], 3: t[1], 5: t[2], 7: t[3], 9: t[0] + 2}[deg]
    while m < base: m += 12
    while m >= base + 12: m -= 12
    return m
def voicing(bar, low=55):
    out = []
    for t in chord(bar)[1]:
        while t < low: t += 12
        while t >= low + 12: t -= 12
        out.append(t)
    return sorted(out)

# ---- drums (swung, cymbal-led) ----
SW = 2 / 3
def groove(bar, level, k=1.0, kick=0):
    for beat in range(4):
        drum(bar, beat, HAT, (90 if beat % 2 == 0 else 80) * k)
        if level >= 1: drum(bar, beat + SW, HAT, 64 * k)
        if level >= 2 and beat in (1, 3): drum(bar, beat + 1 / 3, HAT, 36 * k)
        if level >= 3 and beat == 3: drum(bar, beat + SW, OPEN, 54 * k)
    if level >= 1:
        for b in (1, 3): drum(bar, b, STICK, 60 * k)
    if level >= 2:
        for beat in range(4): drum(bar, beat + SW, SHAKER, 42 * k)
    if level >= 3:
        for b in (1, 3): drum(bar, b, BRUSH, 46 * k)
    if kick:  # the reference's deep percussive thump (a drum, not a bass instrument)
        for b, v in ((0, 92), (1 + SW, 58), (2, 82), (2 + SW, 56), (3 + SW, 64)): drum(bar, b, KICK, v * kick * k)
def fill(bar, k=1.0):
    for i in range(6): drum(bar, 2 + i / 3, SNARE if i % 2 else HAT, (44 + 9 * i) * k)
    drum(bar, 3 + SW, OPEN, 64 * k)

# ---- the reference's first-30-s layer: sustained high strings/flute + plucked harp + e-piano ----
def harp(bar, vel=56, beat=0):
    r, t = chord(bar)
    for i, m in enumerate([r - 12, t[1], t[2], t[3], t[1] + 12, t[2] + 12]): note("harp", bar, beat + i / 3, 1.6, m, vel - 4 * i)
def epiano(bar, vel=60):
    v = voicing(bar)
    for m in v: note("epiano", bar, 0, 1.9, m, vel)
    for m in v[1:]: note("epiano", bar, 2 + SW, 0.6, m, vel - 12)
def violin_line(bar, vel=76):  # long notes, D5-B5 range like the reference
    a, b = tone(bar, 7, 74), tone(bar, 3, 74)
    note("violin", bar, 0, 1.95, a, vel); note("violin", bar, 2, 1.95, b if bar % 2 else tone(bar, 9, 74), vel - 4)
def high_pad(bar, vel=50):
    note("violin2", bar, 0, 3.9, tone(bar, 5, 74), vel); note("flute", bar, 0, 3.9, tone(bar, 3, 79), vel - 6)

# ---- piano + guitar ----
MOTIFS = [  # (beat, length, degree, octave shift)
    [(0, 1.5, 3, 0), (1.5, 0.5, 5, 0), (2, 1, 7, 0), (3, 0.5, 9, 0), (3.5, 0.5, 7, 0)],
    [(0, 1, 5, 0), (1, 0.5, 3, 0), (1.5, 0.5, 1, 0), (2, 2, 3, 0)],
    [(0, 0.5, 1, 0), (0.5, 0.5, 3, 0), (1, 0.5, 5, 0), (1.5, 1.5, 9, 0), (3, 1, 7, 0)],
    [(0, 2, 5, 0), (2, 1, 3, 0), (3, 1, 1, 12)],
]
BELOW = {3: 1, 5: 3, 7: 5, 9: 7, 1: 5}  # harmony a chord-tone below
def piano_melody(bar, vel=84, base=72):
    for b, l, d, o in MOTIFS[(bar - 1) % 4]: note("piano", bar, b, l * 0.95, tone(bar, d, base) + o, vel + (6 if b == 0 else 0))
def piano_left(bar, vel=62):
    r, _ = chord(bar)
    note("piano", bar, 0, 1.8, r - 12 if r >= 52 else r, vel)
    for m in voicing(bar, 52): note("piano", bar, 2 + SW, 1.2, m, vel - 10)
def guitar_harmony(bar, vel=76, base=64):
    for b, l, d, o in MOTIFS[(bar - 1) % 4]:
        m = tone(bar, BELOW[d], base) + o
        note("guitar", bar, b + 0.02, l * 0.95, m, vel)
def guitar_pick(bar, vel=60):
    r, t = chord(bar)
    for i, m in enumerate([r, t[2], t[1] + 12, t[3], t[2] + 12, t[1] + 12, t[3], t[2]]):
        note("guitar", bar, i * 0.5, 0.9, m if m >= 40 else m + 12, vel + (8 if i == 0 else 0))
def stabs(bar, vel=92):  # piano and guitar answer the drum accents
    for b in (0, 1 + SW, 3):
        for m in voicing(bar, 60): note("piano", bar, b, 0.3, m, vel)
        r, t = chord(bar)
        for i, m in enumerate(sorted(x + 12 for x in t)): note("guitar", bar, b + 0.02 * i, 0.3, m - 12, vel - 6)
def piano_solo(bar, vel=88):
    """Runs over the chord: arpeggio up, scale-ish turn down, triplet push into the next bar."""
    r, t = chord(bar)
    ups = [tone(bar, d, 67) for d in (1, 3, 5, 7)] + [tone(bar, d, 79) for d in (1, 3)]
    kind = (bar - 1) % 4
    if kind == 0:
        for i, m in enumerate(ups + [ups[-2]]): note("piano", bar, i * 0.5, 0.45, m, vel - 8 + 3 * i)
    elif kind == 1:
        line = ups[::-1] + [ups[1] - 1, ups[0]]
        for i, m in enumerate(line): note("piano", bar, i * 0.5, 0.45, m, vel - 2 * i)
    elif kind == 2:
        for i in range(9):
            note("piano", bar, i / 3 * 1.0 + (1 if i >= 6 else 0), 0.3, ups[i % 4] + (12 if i >= 6 else 0), vel - 6 + i)
    else:
        note("piano", bar, 0, 1.5, tone(bar, 9, 79), vel + 6)
        for i, m in enumerate([tone(bar, 7, 79), tone(bar, 5, 72), tone(bar, 3, 72), tone(bar, 1, 72)]):
            note("piano", bar, 1.5 + i * 0.5, 0.45, m, vel - 4 * i)
    note("piano", bar, 0, 1.9, r - 12 if r >= 52 else r, 60)  # left hand
    for m in voicing(bar, 52): note("piano", bar, 2, 1.8, m, 50)

# ---- arrangement ----
for bar in range(1, 5): groove(bar, [1, 1, 1, 2][bar - 1], 1.15 + 0.04 * bar)        # 1-4 drums alone
for bar in range(5, 9): groove(bar, 3, 1.1, kick=0.95)                             # 5-8 drums intensify
fill(8)
drum(9, 0, SPLASH, 66)
for bar in range(9, 17):                                                            # 9-16 drums + violin layer
    groove(bar, 3, 1.0, kick=0.85); violin_line(bar); high_pad(bar); harp(bar, 54); epiano(bar, 56)
fill(16)
for bar in range(17, 25):                                                           # 17-24 piano + drums
    groove(bar, 2, 0.95, kick=0.6); piano_melody(bar, 104); piano_left(bar, 76)
for bar in range(25, 33):                                                           # 25-32 + guitar harmony
    groove(bar, 3, 1.0, kick=0.7); piano_melody(bar, 86); piano_left(bar, 58)
    guitar_harmony(bar, 74) if bar % 2 else guitar_pick(bar, 58)
    if bar >= 29: guitar_harmony(bar, 70)
fill(32, 1.1)
drum(33, 0, CRASH, 96)
for bar in range(33, 37):                                                           # 33-36 drums lead, stabs answer
    groove(bar, 3, 1.1, kick=0.85); stabs(bar, 84)
    fill(bar, 1.2) if bar in (34, 36) else None
for bar in range(37, 45):                                                           # 37-44 piano solo
    piano_solo(bar, 98)
    if bar >= 41: groove(bar, 0, 0.6)
for bar in range(45, 53):                                                           # 45-52 drums take it home
    groove(bar, [1, 1, 2, 2, 2, 1, 1, 1][bar - 45], 1.0 + 0.02 * (bar - 45))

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
    t = min(t, end_tick); tr.append(msg.copy(time=t - last)); last = t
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
                    "-af", f"volume={-1.0 - peak}dB", "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
print("wrote", out)
