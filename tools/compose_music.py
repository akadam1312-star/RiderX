# Original instrumental for PhaseFlipper: lo-fi jazz feel. Swung hi-hat drums build up alone,
# then electric piano, harp, bass guitar, soft high violins and a low background flute.
# Writes a MIDI score, renders it with FluidSynth + FluidR3 GM soundfont (MIT licence).
#   python3 tools/compose_music.py out.mp3   (needs mido, fluidsynth, fluid-soundfont-gm, ffmpeg)
import mido, subprocess, sys, os, tempfile

BPM = 90
TPB = 480
NBARS = 40
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"

# name: (channel, program, volume, pan, reverb)
CH = {
    "violin": (0, 40, 82, 50, 90), "violin2": (1, 40, 64, 78, 90), "flute": (2, 73, 52, 88, 90),
    "epiano": (3, 4, 92, 60, 60), "harp": (4, 46, 78, 74, 75), "bass": (5, 33, 112, 64, 25),
    "strings": (6, 49, 50, 64, 95), "drums": (9, None, 112, 64, 40),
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
HAT, PEDAL, OPEN, RIDE, BELL, SPLASH = 42, 44, 46, 51, 53, 55
SHAKER, STICK, BRUSH, KICK = 70, 37, 40, 36

# 7th chords, one per bar: a ii-V chain through C major into A minor (written by us; this kind
# of circle-of-fifths movement is the shared language of jazz, not any one song).
Q = {"m7": [0, 3, 7, 10], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m7b5": [0, 3, 6, 10]}
PROG = [(50, "m7"), (55, "7"), (48, "maj7"), (53, "maj7"), (47, "m7b5"), (52, "7"), (57, "m7"), (57, "7")]
#        Dm7         G7         Cmaj7        Fmaj7        Bm7b5          E7         Am7        A7
def chord(bar):
    r, q = PROG[(bar - 1) % 8]
    return r, [r + i for i in Q[q]]
def voicing(bar, low=55):
    # close voicing of the chord tones above `low` (keeps the piano smooth and mid-range)
    _, tones = chord(bar)
    out = []
    for t in tones:
        while t < low: t += 12
        while t >= low + 12: t -= 12
        out.append(t)
    return sorted(out)

# Guide-tone melody: the 7th of each chord falls to the 3rd of the next. Long, soft notes.
def guide(bar, octave=12, base=64):
    _, tones = chord(bar)
    third, seventh = tones[1], tones[3]
    def place(t):
        while t < base: t += 12
        while t >= base + 12: t -= 12
        return t + octave
    return place(third), place(seventh), place(tones[2])

# ---- drums: swung, cymbal-led; `level` 0..3 adds layers ----
SW = 2 / 3  # swing: the off-beat lands on the last triplet
def groove(bar, level, k=1.0, kick=True):
    for beat in range(4):
        drum(bar, beat, HAT, (90 if beat % 2 == 0 else 80) * k)
        if level >= 1: drum(bar, beat + SW, HAT, 64 * k)
        if level >= 2 and beat in (1, 3): drum(bar, beat + 1 / 3, HAT, 34 * k)  # triplet ghost
        if level >= 3 and beat == 3: drum(bar, beat + SW, OPEN, 52 * k)
    if level >= 1:
        for b in (1, 3): drum(bar, b, STICK, 58 * k)
    if level >= 2:
        if kick: drum(bar, 0, KICK, 40 * k); drum(bar, 2 + SW, KICK, 30 * k)  # very soft, just a thump
        for beat in range(4): drum(bar, beat + SW, SHAKER, 40 * k)
    if level >= 3:
        for b in (1, 3): drum(bar, b, BRUSH, 44 * k)
def triplet_fill(bar, k=1.0):
    for i in range(6): drum(bar, 2 + i / 3, HAT, (40 + 8 * i) * k)
    drum(bar, 3 + SW, OPEN, 60 * k)

# ---- instruments ----
def epiano(bar, vel=62):
    v = voicing(bar)
    for m in v: note("epiano", bar, 0, 1.9, m, vel)
    for m in v[1:]: note("epiano", bar, 2 + SW, 0.6, m, vel - 12)  # swung push into beat 3
    for m in v[1:]: note("epiano", bar, 3 + SW, 0.3, m, vel - 18)
def bass(bar, vel=86):
    r, tones = chord(bar)
    r = r - 12 if r >= 52 else r
    r -= 12
    nxt = chord(bar + 1)[0]
    approach = (nxt - 12 if nxt >= 52 else nxt) - 12 - 1  # chromatic step into the next root
    note("bass", bar, 0, 1.4, r, vel + 8)
    note("bass", bar, 1 + SW, 0.3, r + 7, vel - 10)
    note("bass", bar, 2, 1.2, r + 7 if (bar % 2) else r + 12, vel)
    note("bass", bar, 3 + SW, 0.3, approach, vel - 8)
def harp(bar, vel=58, beat=0):
    r, tones = chord(bar)
    seq = [r - 12, tones[1], tones[2], tones[3], tones[1] + 12, tones[2] + 12]
    for i, m in enumerate(seq): note("harp", bar, beat + i / 3, 1.6, m, vel - 4 * i)
def strings(bar, vel=40):
    for m in voicing(bar, 60): note("strings", bar, 0, 3.95, m, vel)
def violins(bar, vel=62, second=True):
    a, b, c = guide(bar)
    note("violin", bar, 0, 1.95, b, vel)           # the 7th...
    note("violin", bar, 2, 1.95, c if bar % 2 else a, vel - 4)
    if second: note("violin2", bar, 0, 3.9, a - 12 if a - 12 >= 67 else a, vel - 14)
def flute(bar, vel=42):  # background: low, long, soft
    a, _, _ = guide(bar, 0, 62)
    note("flute", bar, 0, 3.8, a, vel)

# ---- arrangement ----
# 1-4: drums alone, building. 5-8: electric piano, harp and bass come in.
for bar in range(1, 5): groove(bar, [0, 0, 1, 2][bar - 1], 0.8 + 0.07 * bar, kick=False)
triplet_fill(4, 0.9)
for bar in range(5, 9):
    groove(bar, 2); epiano(bar, 56); bass(bar, 80)
    if bar >= 7: harp(bar, 50)
drum(9, 0, SPLASH, 60)
# 9-16: soft high violins enter with guide tones; flute in the background.
for bar in range(9, 17):
    groove(bar, 3, 0.95); epiano(bar, 58); bass(bar, 86); harp(bar, 52); violins(bar, 64, second=bar >= 13)
    if bar >= 13: flute(bar, 40)
triplet_fill(16)
# 17-24: fuller: strings pad, harp twice a bar, violins a little brighter.
for bar in range(17, 25):
    groove(bar, 3); epiano(bar, 60); bass(bar, 88); harp(bar, 54); harp(bar, 46, 2); strings(bar, 38)
    violins(bar, 68); flute(bar, 44)
# 25-28: breakdown: piano, harp, light hats.
for bar in range(25, 29):
    groove(bar, 1, 0.75); epiano(bar, 54); harp(bar, 50); bass(bar, 66)
triplet_fill(28)
drum(29, 0, SPLASH, 64)
# 29-36: everything, still soft.
for bar in range(29, 37):
    groove(bar, 3); epiano(bar, 62); bass(bar, 90); harp(bar, 56); harp(bar, 46, 2); strings(bar, 42)
    violins(bar, 70); flute(bar, 46)
# 37-40: band drops out, drums thin back down so it loops into the intro.
for bar in range(37, 41):
    groove(bar, [2, 2, 1, 0][bar - 37], 0.9)
    if bar <= 38: epiano(bar, 50 - 6 * (bar - 37)); strings(bar, 34)
note("violin", 37, 0, 7.6, guide(37)[1], 54)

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
    if len(sys.argv) > 2: mid.save(sys.argv[2])  # optional: also keep the MIDI
    subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.6", "-r", "44100", "-F", wav, SF2, mp], check=True)
    seconds = NBARS * 4 * 60 / BPM
    det = subprocess.run(["ffmpeg", "-i", wav, "-t", f"{seconds}", "-af", "volumedetect", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    peak = float(det.split("max_volume:")[1].split("dB")[0])
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-t", f"{seconds}",
                    "-af", f"volume={-1.0 - peak}dB", "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "192k", out],
                   check=True)
print("wrote", out)
