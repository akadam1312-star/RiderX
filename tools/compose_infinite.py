"""Composes and renders the original infinite-mode track.

Usage: python3 tools/compose_infinite.py out.mp3 [report]
Needs: pip install mido numpy; apt install fluidsynth fluid-soundfont-gm ffmpeg

Every part is rendered on its own and mixed to a set level, so the balance is
measured instead of guessed. The loop is played twice and the second pass is kept,
so ringing notes at the end carry over into the start.
"""
import os, random, re, subprocess, sys, tempfile, wave
from concurrent.futures import ThreadPoolExecutor

import mido
import numpy as np

SF2 = "/usr/share/sounds/sf3/MuseScore_General.sf3"
BPM, TPB, BARS, RATE = 114, 480, 64, 44100
LUFS = -14.0
random.seed(7)

# ---------- parts: program, level (dB while playing), pan (-1..1), reverb (0..127) ----------
PARTS = {
    "guitar_lead": (29, -17, 0.10, 45),
    "guitar_left": (29, -25, -0.75, 20),
    "guitar_right": (29, -25, 0.75, 20),
    "sax": (66, -17, -0.05, 50),
    "bass": (34, -19, 0.0, 5),
    "piano_high": (0, -23, 0.25, 40),
    "piano_low": (0, -25, -0.20, 35),
    "brass_far": (61, -23, -0.30, 127),
    "brass": (61, -22, -0.40, 50),
    "violin": (40, -21, 0.35, 60),
    "synth": (81, -29, 0.50, 50),
    "roots_strum": (25, -22, 0.55, 30),
    "drums": (None, -17, 0.0, 18),
}
notes = {name: [] for name in PARTS}  # (beat, length, pitch, velocity)


def note(part, bar, beat, length, pitch, vel):
    vel = max(1, min(127, int(vel + random.uniform(-5, 5))))
    notes[part].append(((bar - 1) * 4 + beat, length, pitch, vel))


# ---------- harmony: bass note + chord tones ----------
CHORDS = {
    "D": (38, [62, 66, 69]), "F#m7": (42, [61, 64, 66, 69]), "G": (43, [62, 67, 71]),
    "Gm": (43, [62, 67, 70]), "A": (45, [61, 64, 69]), "Bm7": (47, [62, 66, 69, 71]),
    "Em7": (40, [62, 64, 67, 71]),
}
VERSE = ["D", "F#m7", "G", "Gm"] * 2
CHORUS = ["G", "A", "F#m7", "Bm7", "G", "A", "D", "D"]
BRIDGE = ["Bm7", "G", "Em7", "A"] * 2
SONG = CHORUS + CHORUS + VERSE + VERSE + CHORUS + BRIDGE + CHORUS + CHORUS  # bars 1..64


def chord(bar):
    return CHORDS[SONG[bar - 1]]


# ---------- melodies: one list of (beat, length, pitch) per bar ----------
HOOK = [
    [(0, .5, 74), (.5, .5, 71), (1, 1.5, 74), (2.5, .5, 76), (3, 1, 78)],
    [(0, 1.5, 76), (1.5, .5, 73), (2, 1, 69), (3, .5, 71), (3.5, .5, 73)],
    [(0, 1, 76), (1, .5, 73), (1.5, 1, 69), (2.5, .5, 73), (3, 1, 76)],
    [(0, 1.5, 74), (1.5, .5, 73), (2, 1.5, 71)],
    [(0, .5, 74), (.5, .5, 71), (1, 1.5, 74), (2.5, .5, 76), (3, 1, 78)],
    [(0, 1, 76), (1, .5, 78), (1.5, 1, 81), (2.5, .5, 78), (3, 1, 76)],
    [(0, 1.5, 78), (1.5, .5, 76), (2, 1, 74), (3, .5, 69), (3.5, .5, 71)],
    [(0, 2.5, 74)],
]
# The distant opening: the hook with its quick notes removed and the rhythm pushed.
HOOK_FAR = [
    [(0, 1.5, 74), (1.5, 1, 71), (3, 1, 78)],
    [(0, 2, 76), (2.5, 1.5, 69)],
    [(0, 1.5, 76), (1.5, 1, 73), (3, 1, 69)],
    [(0, 3, 71)],
    [(0, 1.5, 74), (1.5, 1, 71), (3, 1, 78)],
    [(0, 1.5, 76), (1.5, 2, 81)],
    [(0, 1.5, 78), (1.5, .5, 76), (2, 2, 74)],
    [(0, 1.5, 69)],
]
VERSE_TUNE = [
    [(.5, .5, 69), (1, .5, 69), (1.5, 1, 66), (2.5, .5, 69), (3, 1, 71)],
    [(0, 1.5, 69), (1.5, .5, 66), (2, 1.5, 64)],
    [(.5, .5, 71), (1, .5, 71), (1.5, 1, 74), (2.5, .5, 71), (3, 1, 69)],
    [(0, 1.5, 70), (1.5, .5, 69), (2, 1.5, 67)],
    [(.5, .5, 69), (1, .5, 69), (1.5, 1, 74), (2.5, .5, 73), (3, 1, 69)],
    [(0, 1, 73), (1, .5, 69), (1.5, 2, 66)],
    [(.5, .5, 67), (1, .5, 69), (1.5, 1, 71), (2.5, .5, 74), (3, 1, 76)],
    [(0, 1.5, 74), (1.5, .5, 70), (2, 1.5, 74)],
]
BRIDGE_TUNE = [
    [(0, .5, 78), (.5, .5, 74), (1, .5, 71), (2, .5, 74), (2.5, 1, 78)],
    [(0, .5, 79), (.5, .5, 74), (1, .5, 71), (2, .5, 74), (2.5, 1, 79)],
    [(0, .5, 79), (.5, .5, 76), (1, .5, 71), (2, .5, 76), (2.5, 1, 79)],
    [(0, .5, 81), (.5, .5, 76), (1, .5, 73), (2, 1, 76), (3, .5, 73)],
]


def tune(part, start, bars, shift=0, vel=95, hold=0.94):
    for i, bar_notes in enumerate(bars):
        for beat, length, pitch in bar_notes:
            note(part, start + i, beat, length * hold, pitch + shift, vel + (6 if beat in (0, 2.5) else 0))


def harmony(part, start, bars, shift=0, vel=85):
    """Follows a melody on the nearest chord tone at least a third below it."""
    for i, bar_notes in enumerate(bars):
        classes = {t % 12 for t in chord(start + i)[1]}
        for beat, length, pitch in bar_notes:
            below = next(p for p in range(pitch - 3, pitch - 13, -1) if p % 12 in classes)
            note(part, start + i, beat, length * 0.94, below + shift, vel)


# ---------- backing patterns ----------
def piano(bar, style, vel=72):
    root, tones = chord(bar)
    if style == "broken":  # rolling eighths, left hand holds
        order = [tones[0], tones[1], tones[-1], tones[1]] * 2
        for i, p in enumerate(order):
            note("piano_high", bar, i / 2, 0.9, p + (12 if i % 4 == 2 else 0), vel + (8 if i % 4 == 0 else 0))
        note("piano_low", bar, 0, 3.8, root, vel)
        note("piano_low", bar, 2, 1.8, root + 12, vel - 8)
    else:  # syncopated chords
        for beat, length in ((0, 1.3), (1.5, .9), (2.5, .5), (3, .9)):
            for p in tones:
                note("piano_high", bar, beat, length, p, vel + (8 if beat == 0 else 0))
        for beat in (0, 2.5):
            note("piano_low", bar, beat, 1.4, root, vel)
            note("piano_low", bar, beat, 1.4, root + 12, vel - 6)


def bass(bar, style, vel=92):
    root, _ = chord(bar)
    low = root if root < 45 else root - 12
    if style == "drive":
        for i in range(8):
            note("bass", bar, i / 2, 0.45, low + (12 if i in (3, 7) else 0), vel + (8 if i % 4 == 0 else 0))
    else:
        for beat, length, up in ((0, 1.4, 0), (1.5, .9, 0), (2.5, .5, 12), (3, .9, 7)):
            # the fifth is in every chord used here
            note("bass", bar, beat, length, low + up, vel)


def guitars(bar, style, vel=84):
    root, _ = chord(bar)
    low = root if root >= 40 else root + 12
    if style == "ring":
        hits = ((0, 1.4), (1.5, .9), (2.5, 1.4))
    else:  # short muted eighths
        hits = tuple((i / 2, .2) for i in range(8))
    for part in ("guitar_left", "guitar_right"):
        for beat, length in hits:
            for p in (low, low + 7, low + 12) if style == "ring" else (low, low + 7):
                note(part, bar, beat, length, p, vel)


def synth(bar, vel=70):
    _, tones = chord(bar)
    up = [tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[1] + 12]
    for i in range(16):
        note("synth", bar, i / 4, 0.2, up[i % 4], vel + (10 if i % 4 == 0 else 0))


KICK, SNARE, HAT, OPEN, CRASH, RIDE = 36, 38, 42, 46, 49, 51
TOMS = (50, 47, 45, 43)


def drum(bar, beat, which, vel):
    note("drums", bar, beat, 0.2, which, vel)


def samba(bar, vel=84):
    """Surdo-style bass on 1 and the off-beats, shaker-like hats on every 16th."""
    for b in (0, 1.5, 2.5, 3.5):
        drum(bar, b, KICK, vel + 6 if b == 0 else vel)
    for i in range(16):
        drum(bar, i / 4, HAT, 58 if i % 4 else 76)
    for b in (0.5, 2, 3):
        drum(bar, b, SNARE, 66)  # rim-style accents


def strum(bar, vel=80):
    """Roots rock: a steel-string strum on the chord, down-up eighths."""
    root, tones = chord(bar)
    low = root + 12
    shape = [low, low + 7, low + 12, low + 16]
    for i in range(8):
        for p in (shape if i % 2 == 0 else shape[::-1]):
            note("roots_strum", bar, i / 2, 0.4, p, vel - (6 if i % 2 else 0))


def beat(bar, style):
    if style == "samba":
        samba(bar)
        return
    if style == "hats":
        for i in range(8):
            drum(bar, i / 2, HAT, 62 if i % 2 == 0 else 45)
        return
    kicks = {"light": (0, 2.5), "groove": (0, 1.5, 2.5), "full": (0, .75, 1.5, 2.5, 3.5)}[style]
    loud = {"light": -16, "groove": -4, "full": 6}[style]
    for b in kicks:
        drum(bar, b, KICK, 104 + loud)
    for b in (1, 3):
        drum(bar, b, SNARE, 104 + loud)
    if style != "light":
        for b in (1.75, 2.25):
            drum(bar, b, SNARE, 38)
    if style == "full":
        for i in range(8):
            drum(bar, i / 2, OPEN if i == 7 else RIDE if i % 2 == 0 else HAT, 82 if i % 2 == 0 else 62)
    else:
        for i in range(8):
            drum(bar, i / 2, HAT, (74 if i % 2 == 0 else 54) + loud // 2)


def roll(bar, start=2.0, top=108):
    steps = int((4 - start) * 4)
    for i in range(steps):
        drum(bar, start + i / 4, SNARE, 45 + (top - 45) * i / max(1, steps - 1))


def fill(bar):
    for i in range(8):
        drum(bar, 2 + i / 4, TOMS[i // 2], 88 + i * 3)


# ---------- arrangement ----------
# 1-8: distant brass and piano, hats sneak in, small roll
tune("brass_far", 1, HOOK_FAR, vel=80)
for b in range(1, 9):
    piano(b, "broken", 66)
    if b >= 5:
        beat(b, "hats")
roll(8, 2, 92)

# 9-16: the guitar brings the main melody, rhythm section joins
tune("guitar_lead", 9, HOOK, vel=100)
drum(9, 0, CRASH, 96)
for b in range(9, 17):
    piano(b, "chords", 70)
    bass(b, "groove")
    beat(b, "groove")
    strum(b, 74)
fill(16)

# 17-32: sax sings the verse; second time adds violin answers and synth
tune("sax", 17, VERSE_TUNE, vel=94)
tune("sax", 25, VERSE_TUNE, vel=98)
for b in range(17, 33):
    piano(b, "broken" if b < 25 else "chords", 66)
    bass(b, "groove", 86)
    beat(b, "light" if b < 25 else "groove")
    if b >= 25:
        guitars(b, "mute", 70)
        synth(b, 62)
        if b % 2 == 0:  # short answers in the gaps the sax leaves
            t = chord(b)[1]
            for beat_, p in ((2.5, t[0] + 12), (3, t[1] + 12), (3.5, t[2] + 12)):
                note("violin", b, beat_, .45, p, 88)
roll(32, 1, 112)


def big_chorus(start, bars=8, groove="full"):
    drum(start, 0, CRASH, 112)
    tune("guitar_lead", start, HOOK[:bars], vel=106)
    harmony("brass", start, HOOK[:bars], vel=94)
    for b in range(start, start + bars):
        piano(b, "chords", 78)
        bass(b, "drive", 98)
        guitars(b, "ring", 90)
        strum(b, 76)
        beat(b, groove)


# 33-40: full chorus, brass harmonises with the guitar
big_chorus(33, 8, "samba")
fill(40)

# 41-48: breakdown, two violin lines and piano, drums build back up
tune("violin", 41, BRIDGE_TUNE * 2, vel=92, hold=0.8)
harmony("violin", 45, BRIDGE_TUNE, vel=80)
drum(41, 0, CRASH, 90)
for b in range(41, 49):
    piano(b, "broken", 74)
    bass(b, "groove", 84)
    beat(b, "hats" if b < 45 else "light")
    if b >= 45:
        synth(b, 66)
roll(48, 0, 116)

# 49-60: biggest chorus, sax doubles the guitar an octave down, then violin on top
big_chorus(49)
tune("sax", 49, HOOK, shift=-12, vel=98)
for b in range(49, 57):
    synth(b, 72)
fill(56)
big_chorus(57, 4, "samba")
for b in range(57, 61):
    synth(b, 72)
    for i, p in enumerate([chord(b)[1][k % 3] + 12 for k in (0, 1, 2, 1)]):
        note("violin", b, i, .7, p, 92)

# 61-64: everything steps back so the loop returns to the distant brass
drum(61, 0, CRASH, 96)
tune("sax", 61, HOOK[4:], shift=-12, vel=86)
for b in range(61, 65):
    piano(b, "broken", 70)
    if b < 64:
        bass(b, "groove", 80)
        beat(b, "light" if b < 63 else "hats")


# ---------- render ----------
def write_midi(part, path):
    program, _, _, reverb = PARTS[part]
    channel = 9 if program is None else 0
    jitter = 0.004 if part in ("drums", "bass") else 0.010  # beats, so it isn't machine-tight
    events = []
    for lap in (0, 1):
        for start, length, pitch, vel in notes[part]:
            at = max(0, start + random.gauss(0, jitter)) + lap * BARS * 4
            events.append((int(at * TPB), 1, mido.Message("note_on", channel=channel, note=pitch, velocity=vel)))
            events.append((int((at + length) * TPB), 0, mido.Message("note_off", channel=channel, note=pitch)))
    events.sort(key=lambda e: (e[0], e[1]))
    track = mido.MidiTrack([mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM))])
    if program is not None:
        track.append(mido.Message("program_change", channel=channel, program=program))
    track.append(mido.Message("control_change", channel=channel, control=91, value=reverb))
    last = 0
    for tick, _, msg in events:
        track.append(msg.copy(time=tick - last))
        last = tick
    track.append(mido.MetaMessage("end_of_track", time=TPB * 8))
    mid = mido.MidiFile(ticks_per_beat=TPB)
    mid.tracks.append(track)
    mid.save(path)


LOOP = round(BARS * 4 * 60 / BPM * RATE)


def render(part, folder):
    midi, wav = os.path.join(folder, part + ".mid"), os.path.join(folder, part + ".wav")
    write_midi(part, midi)
    subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.4", "-r", str(RATE), "-F", wav, SF2, midi], check=True)
    with wave.open(wav) as w:
        audio = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").reshape(-1, 2).astype(np.float32) / 32768
    audio = audio[LOOP:2 * LOOP]
    if len(audio) < LOOP:
        audio = np.pad(audio, ((0, LOOP - len(audio)), (0, 0)))
    if part == "brass_far":  # old-radio tone: keep only the middle of the sound
        spectrum = np.fft.rfft(audio, axis=0)
        f = np.fft.rfftfreq(LOOP, 1 / RATE)
        gain = 1 / np.sqrt(1 + (350 / np.maximum(f, 1)) ** 4) / np.sqrt(1 + (f / 2600) ** 4)
        audio = np.fft.irfft(spectrum * gain[:, None], LOOP, axis=0).astype(np.float32)
    # level is measured only while the part is actually playing
    blocks = audio[: LOOP // 4410 * 4410].reshape(-1, 4410 * 2)
    rms = np.sqrt((blocks ** 2).mean(axis=1))
    level = np.sqrt((rms[rms > rms.max() * 0.1] ** 2).mean())
    _, db, pan, _ = PARTS[part]
    audio = audio * (10 ** (db / 20) / level)
    return audio * np.array([min(1, 1 - pan), min(1, 1 + pan)], dtype=np.float32)


def main():
    out = sys.argv[1]
    with tempfile.TemporaryDirectory() as folder:
        with ThreadPoolExecutor(4) as pool:
            stems = dict(zip(PARTS, pool.map(lambda p: render(p, folder), PARTS)))
        mix = sum(stems.values())
        mix *= 0.7 / np.abs(mix).max()
        wav = os.path.join(folder, "mix.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
            w.writeframes((mix * 32767).astype("<i2").tobytes())
        log = subprocess.run(["ffmpeg", "-i", wav, "-af", "ebur128", "-f", "null", "-"],
                             capture_output=True, text=True).stderr
        loudness = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
        gain = LUFS - loudness
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-af",
                        f"volume={gain}dB,alimiter=limit=0.84:level=false:latency=true",
                        "-ar", str(RATE), "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
    print(f"wrote {out}: {LOOP / RATE:.1f}s, gain {gain:+.1f} dB")
    if "report" in sys.argv:
        bar = LOOP / BARS
        for s in range(0, BARS, 8):
            cut = slice(int(s * bar), int((s + 8) * bar))
            db = lambda a: 20 * np.log10(np.sqrt((a[cut] ** 2).mean()) + 1e-6)
            print(f"bars {s + 1:2}-{s + 8:2} mix {db(mix):6.1f} |",
                  " ".join(f"{n}:{db(a):.0f}" for n, a in stems.items() if db(a) > -60))


if __name__ == "__main__":
    main()
