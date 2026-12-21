"""Composes and renders the heavy infinite-mode track: original drop-D rock, 148 BPM.

Usage: python3 tools/compose_infinite_rock.py out.mp3 [stems_dir]
Needs: pip install mido numpy scipy numba; apt install fluidsynth ffmpeg musescore-general-soundfont

The guitars and bass are not samples. Each string is a simulated vibrating string, so it
can be palm-muted, bent, slid and shaken, and it then runs through a simulated amp and
speaker cabinet. Only the drum kit comes from a soundfont.
"""
import os, re, subprocess, sys, tempfile, wave
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

import mido
import numpy as np
from numba import njit
from scipy import signal

SF = "/usr/share/sounds/sf3/MuseScore_General.sf3"
SR, BPM, BARS, LUFS = 44100, 148, 84, -13.0
BEAT = 60 / BPM
LOOP = round(BARS * 4 * BEAT * SR)
TOTAL = LOOP + 4 * SR  # the last seconds are folded back onto the start, so it loops
LOW_D = 38


def configure(bpm, bars):
    """Lets another track (compose_infinite_breakcore.py) reuse these instruments."""
    global BPM, BARS, BEAT, LOOP, TOTAL
    BPM, BARS, BEAT = bpm, bars, 60 / bpm
    LOOP = round(BARS * 4 * BEAT * SR)
    TOTAL = LOOP + 4 * SR


# ====================================================================== score: riffs
# One token per 16th: "0m" palm-muted note, "12" open note, "3P" power chord,
# "-" keep ringing, "." silence. Numbers are semitones above the low D string.
RIFF_A = [
    "0m 0m 12 0m 0m 10 0m 0m 8 0m 7 0m 5 6 5 3",
    "0m 0m 12 0m 0m 13 0m 0m 12 0m 10 0m 8 7 5 3",
    "0m 0m 12 0m 0m 10 0m 0m 8 0m 7 0m 5 6 5 3",
    "0m 0m 3P - 0m 0m 5P - 6P - 5P - 3P - 1P -",
]
RIFF_B = [
    "0P - 0m 0m 0m 0m 3P - 0m 0m 0m 0m 1P - 0m 0m",
    "0P - 0m 0m 0m 0m 6P - 5P - 3P - 0m 0m 1 0m",
    "0P - 0m 0m 0m 0m 3P - 0m 0m 0m 0m 1P - 0m 0m",
    "0P - 0m 0m 8P - 7P - 6P - 5P - 3 1 0m 0m",
]
RIFF_C = [
    "0P - - - 0m 0m . . 1P - - - 0m 0m 0m 0m",
    "0P - - - 0m 0m . . 6P - 5P - 3P - 1P -",
]
CHORUS_ROOTS = [0, 8, 3, 10, 0, 8, 5, 7]  # D Bb F C | D Bb G A
RUN = "12 11 8 7 5 4 2 1 0m 0m 1 2 4 5 7 8"  # D harmonic minor, everyone in unison


def chorus_bar(root):
    r, m = f"{root}P", f"{root}m"
    return " ".join([r, "-", "-", m, m, m, r, "-", m, m, r, "-", r, "-", m, m])


SONG = {}  # bar -> riff text
def lay(start, riff, bars):
    for i in range(bars):
        SONG[start + i] = riff[i % len(riff)]


chorus = [chorus_bar(r) for r in CHORUS_ROOTS]
lay(1, RIFF_A, 8)
lay(9, RIFF_B, 8)
lay(17, chorus, 8)
lay(25, RIFF_A, 8)
lay(33, RIFF_B, 8)
lay(41, chorus, 8)
lay(53, RIFF_C, 4)
lay(57, RIFF_B, 8)
lay(65, chorus, 8)
lay(73, chorus, 8)
lay(81, RIFF_A, 3)
SONG[32] = SONG[56] = RUN
SONG[84] = "0m 0m 3P - 0m 0m 5P - 6P - 5P - 0P - . ."

# ====================================================================== score: lead
# (bar, beat, length, pitch, options). bend: semitones the note is pushed up from.
# fall: slides down at the end. sq: pinch-harmonic squeal. leg: no pick, hammered on.
lead, harm = [], []


def play(bar, beat, length, pitch, part=None, **opts):
    (lead if part is None else part).append(((bar - 1) * 4 + beat, length, pitch, opts))


def run(bar, beat, pitches, per_beat=4, legato=True):
    for i, p in enumerate(pitches):
        play(bar, beat + i / per_beat, 1 / per_beat, p, leg=legato and i % per_beat != 0)


HOOK = [
    [(0, 1.5, 81, 2), (1.5, .5, 79, 0), (2, 1, 77, 0), (3, 1, 76, 0)],
    [(0, 1.5, 77, 1), (1.5, .5, 76, 0), (2, 2, 74, 0)],
    [(0, 1, 72, 0), (1, .5, 74, 0), (1.5, 1, 77, 0), (2.5, 1.5, 81, 2)],
    [(0, 1.5, 79, 2), (1.5, .5, 77, 0), (2, 2, 76, 0)],
    [(0, 1.5, 81, 2), (1.5, .5, 82, 0), (2, 1, 81, 0), (3, 1, 77, 0)],
    [(0, 1.5, 86, 2), (1.5, .5, 84, 0), (2, 2, 82, 1)],
    [(0, 1, 82, 0), (1, .5, 81, 0), (1.5, 1, 79, 0), (2.5, .5, 77, 0), (3, 1, 79, 2)],
    [(0, 2, 76, 0), (2, 2, 73, 1)],
]
MINOR = [0, 2, 3, 5, 7, 8, 10]
HARMONIC = [0, 2, 3, 5, 7, 8, 11]


def step(pitch, steps, scale):
    ladder = [o * 12 + 2 + s for o in range(10) for s in scale]
    at = min(range(len(ladder)), key=lambda i: abs(ladder[i] - pitch))
    return ladder[at + steps]


def hook(start, harmony_from=9):
    for i, bar in enumerate(HOOK):
        for beat, length, pitch, bend in bar:
            play(start + i, beat, length, pitch, bend=bend)
            if i + 1 >= harmony_from:
                play(start + i, beat, length, step(pitch, -2, HARMONIC if i == 7 else MINOR), harm, bend=bend)


def scale_run(start, count, direction, scale=HARMONIC):
    """Groups of four that keep stepping on: 1234 2345 3456 ..."""
    return [step(start, direction * (i // 4 + i % 4), scale) for i in range(count)]


# answers in the verses
play(12, 2, .5, 77, bend=2); run(12, 2.5, [74, 72, 74, 69, 67, 69], 4)
run(16, 0, scale_run(86, 12, -1)); play(16, 3, 1, 74, bend=2)
hook(17, harmony_from=5)
play(28, 2, 2, 69, sq=True, bend=1, fall=5)
play(30, 0, 1.5, 74, sq=True); play(30, 2, 2, 81, bend=2, fall=3)
for b in (34, 38):
    play(b, 0, .75, 81, bend=2); run(b, .75, [77, 74, 72, 74, 77], 4); play(b, 2, 2, 79, bend=2)
run(36, 0, [81, 77, 74, 77] * 2 + [82, 79, 74, 79] * 2)
run(40, 0, scale_run(69, 16, 1))
hook(41, harmony_from=1)
play(54, 2, 2, 74, sq=True, bend=2, fall=7)
play(55, 0, 2, 69, sq=True, bend=1)

# solo, first half: bends, a repeating lick, runs, tapping
play(57, 0, 2, 81, bend=2); run(57, 2, [84, 81, 79, 77], 2, False)
play(58, 0, .5, 79, bend=2); run(58, .5, [77, 74], 2); play(58, 1.5, 2, 74, bend=1); play(58, 3.5, .5, 72)
run(59, 0, [79, 81, 77, 74] * 4)
play(60, 0, 3, 86, bend=2); play(60, 3, 1, 86, fall=12, leg=True)
run(61, 0, scale_run(88, 16, -1))
run(62, 0, scale_run(69, 16, 1))
run(63, 0, [86, 81, 77, 74, 77, 81] * 2 + [88, 82, 79, 76, 79, 82] * 2, 6)
run(64, 0, [p for p in (81, 82, 85, 86) for _ in range(4)], 4, False)
# second half: sweep arpeggios, then twin guitars
SWEEPS = {
    65: [69, 74, 77, 81, 86, 81, 77, 74], 66: [70, 74, 77, 82, 86, 82, 77, 74],
    67: [69, 72, 77, 81, 84, 81, 77, 72], 68: [67, 72, 76, 79, 84, 79, 76, 72],
}
for b, notes_ in SWEEPS.items():
    run(b, 0, notes_ * 2)
for b, notes_ in ((69, scale_run(86, 16, -1, MINOR)), (70, scale_run(74, 16, 1, MINOR))):
    run(b, 0, notes_)
    for i, p in enumerate(notes_):
        play(b, i / 4, .25, step(p, -2, MINOR), harm, leg=i % 4 != 0)
run(71, 0, [70, 74, 79, 82, 86, 82, 79, 74] * 2)
run(72, 0, [73, 76, 79, 82, 85, 82, 79, 76]); play(72, 2, 2, 85, bend=1)
hook(73, harmony_from=1)
play(82, 2, 2, 74, sq=True, bend=2)
play(83, 2, 2, 81, bend=2, fall=12)

# ====================================================================== the string


@njit(cache=True, fastmath=True)
def string(freq, t60, damp, pluck, choke, seed):
    """A plucked string: a delay one wave long that feeds back through a soft filter.

    freq/t60/damp per sample; pluck = strength on the sample a pick hits; choke = the
    pick or palm stopping what was ringing (multiplies the loop)."""
    np.random.seed(seed)
    size = 4096
    line = np.zeros(size)
    n = len(freq)
    out = np.zeros(n)
    prev = burst = lp = 0.0
    left = 0
    comb = np.zeros(1024)
    for i in range(n):
        period = SR / freq[i]
        d = damp[i]
        delay = period - d
        whole = int(delay) - 1
        x = delay - whole  # 1..2, middle of a 4-point curve
        a, b = line[(i - whole) % size], line[(i - whole - 1) % size]
        c, e = line[(i - whole - 2) % size], line[(i - whole - 3) % size]
        y = (-a * (x - 1) * (x - 2) * (x - 3) / 6 + b * x * (x - 2) * (x - 3) / 2
             - c * x * (x - 1) * (x - 3) / 2 + e * x * (x - 1) * (x - 2) / 6)
        loss = 10 ** (-3 / (freq[i] * t60[i]))
        v = loss * ((1 - d) * y + d * prev) * choke[i]
        prev = y
        if pluck[i] > 0:
            left, burst = int(period), pluck[i]
        ex = 0.0
        if left > 0:
            bright = 0.25 + 0.45 * min(1.0, burst)
            lp += bright * ((np.random.random() * 2 - 1) * burst - lp)
            ex = lp
            left -= 1
        comb[i % 1024] = ex  # picking near the bridge removes some overtones
        v += ex - 0.8 * comb[(i - max(1, int(period * 0.13))) % 1024]
        line[i % size] = v
        out[i] = v - 0.6 * line[(i - max(1, int(period * 0.22))) % size]  # pickup position
    return out


class Voice:
    """Collects notes for one string and turns them into its control curves."""

    def __init__(self, seed, drift):
        self.rng = np.random.default_rng(seed)
        self.seed, self.drift, self.items = seed, drift, []

    def add(self, beat, length, pitch, vel=1.0, mute=False, **o):
        self.items.append((beat, length, pitch, vel, mute, o))

    def render(self):
        items = sorted(self.items, key=lambda x: x[0])
        semis = np.full(TOTAL, float(items[0][2]) if items else 50.0)
        t60, damp = np.full(TOTAL, 0.03), np.full(TOTAL, 0.3)
        pluck, choke = np.zeros(TOTAL), np.ones(TOTAL)
        starts = [max(0, int((b * BEAT + self.rng.normal(0, self.drift)) * SR)) for b, *_ in items]
        for k, (beat, length, pitch, vel, mute, o) in enumerate(items):
            s = starts[k]
            nxt = starts[k + 1] if k + 1 < len(items) else TOTAL
            e = min(s + int(length * BEAT * SR), nxt)
            if e - s < 32:
                continue
            t = np.arange(e - s) / SR
            curve = np.full(e - s, pitch + self.rng.normal(0, 0.025))
            if o.get("bend"):
                rise = min(0.13, t[-1] * 0.45)
                curve -= o["bend"] * (1 - np.clip(t / rise, 0, 1) ** 2 * (3 - 2 * np.clip(t / rise, 0, 1)))
            if length * BEAT > 0.35 and o.get("vib", True) and not mute:
                depth = 0.32 * np.clip((t - 0.2) / 0.25, 0, 1)
                curve += depth * np.sin(2 * np.pi * 5.8 * (t - 0.2))
            if o.get("fall"):
                tail = np.clip((t - t[-1] * 0.55) / (t[-1] * 0.45), 0, 1)
                curve -= o["fall"] * tail ** 2
            if o.get("sq"):
                curve += 19  # the overtone the thumb leaves ringing
            semis[s:nxt] = curve[-1]
            semis[s:e] = curve
            t60[s:e] = 0.11 if mute else 7.0
            damp[s:e] = 0.42 if mute else 0.10
            t60[e:nxt] = 0.018
            hit = vel * (1 + self.rng.normal(0, 0.05))
            pluck[s] = hit * (0.22 if o.get("leg") else 1.0)
            if not o.get("leg"):
                choke[s:s + 60] = 0.0 if mute else 0.5
        return string(440 * 2 ** ((semis - 69) / 12), t60, damp, pluck, choke, self.seed)


# ====================================================================== amp and effects


def biquad(kind, f, q=0.707, db=0.0, sr=SR):
    a, w = 10 ** (db / 40), 2 * np.pi * f / sr
    al, c = np.sin(w) / (2 * q), np.cos(w)
    if kind == "peak":
        b_, a_ = [1 + al * a, -2 * c, 1 - al * a], [1 + al / a, -2 * c, 1 - al / a]
    elif kind == "high":
        b_, a_ = [(1 + c) / 2, -(1 + c), (1 + c) / 2], [1 + al, -2 * c, 1 - al]
    else:
        b_, a_ = [(1 - c) / 2, 1 - c, (1 - c) / 2], [1 + al, -2 * c, 1 - al]
    return np.array(b_ + a_) / a_[0]


def eq(x, *bands, sr=SR):
    return signal.sosfilt(np.array([biquad(*b, sr=sr) for b in bands]), x, axis=0)


def amp(x, gain, mids=0.0, dark=5000):
    """Tightened input, two overdriven stages at 4x rate, tone controls, 4x12 cabinet."""
    x = x / (np.percentile(np.abs(x[np.abs(x) > 1e-4]), 95) + 1e-9)
    env = signal.sosfilt(biquad("low", 25)[None], np.abs(x))
    x = x * np.clip(env / 0.03, 0, 1) ** 2  # noise gate: silence between chugs
    x = eq(x, ("high", 95), ("peak", 700, 0.6, 5), ("low", 3000))
    x = signal.resample_poly(x, 4, 1)
    fast = SR * 4
    x = np.tanh(gain * x + 0.18) - np.tanh(0.18)
    x = eq(x, ("high", 90), ("low", 7500), sr=fast)
    x = np.tanh(gain * 0.45 * x)
    x = eq(x, ("low", 9000), sr=fast)
    x = signal.resample_poly(x, 1, 4)
    x = eq(x, ("high", 75), ("peak", 110, 0.9, 8), ("peak", 230, 0.8, 6), ("peak", 550, 0.7, 2 + mids), ("peak", 1500, 0.8, -3),
           ("peak", 3000, 1.0, 2.5), ("low", dark, 0.8), ("low", dark * 1.15, 0.6))
    return x


def space(x, seconds, dark, seed):
    """Stereo room: decaying filtered noise."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    ir = rng.normal(size=(n, 2)) * np.exp(-6.9 * np.arange(n) / n)[:, None]
    ir = eq(ir, ("low", dark), ("high", 250))
    ir[: int(0.012 * SR)] = 0
    ir /= np.sqrt((ir ** 2).sum(axis=0))
    if x.ndim == 1:
        x = np.stack([x, x], 1)
    return signal.oaconvolve(x, ir, axes=0)[: len(x)]


def pan(x, where):
    angle = (where + 1) * np.pi / 4
    return np.stack([x * np.cos(angle), x * np.sin(angle)], 1)


def echo(x, beats, amount):
    """Echo that bounces left and right."""
    out = np.stack([x, x], 1) * 0.707
    d = int(beats * BEAT * SR)
    for k in range(1, 4):
        out[d * k:, k % 2] += eq(x, ("low", 3500), ("high", 300))[:-d * k] * amount ** k
    return out


@njit(cache=True)
def squash(x, threshold, ratio, attack, release):
    env, out = 0.0, np.empty_like(x)
    for i in range(len(x)):
        level = np.abs(x[i]).max()
        env += (level - env) * (attack if level > env else release)
        g = (env / threshold) ** (1 / ratio - 1) if env > threshold else 1.0
        out[i] = x[i] * g
    return out


# ====================================================================== performances


def tokens():
    """(beat, length in beats, offset, kind) for the whole song."""
    for bar, text in sorted(SONG.items()):
        t = text.split()
        assert len(t) == 16, (bar, len(t))
        for i, tok in enumerate(t):
            if tok in "-.":
                continue
            hold = 1
            while i + hold < 16 and t[i + hold] == "-":
                hold += 1
            m = re.fullmatch(r"(\d+)([mP]?)", tok)
            yield (bar - 1) * 4 + i / 4, hold / 4, int(m.group(1)), m.group(2)


def rhythm_guitar(seed, skip_until=0):
    voices = [Voice(seed + k, 0.0035) for k in range(3)]
    for beat, length, off, kind in tokens():
        if beat < skip_until:
            continue
        shape = (0, 7, 12) if kind == "P" else (0,)
        accent = 1.0 if beat % 1 == 0 else 0.85
        for k, up in enumerate(shape):
            voices[k].add(beat + k * 0.006, length * (0.62 if kind == "m" else 0.95), LOW_D + off + up, accent * (0.9 if kind == "m" else 1),
                          kind == "m", vib=False)
        if kind != "P":  # the other strings are stopped by the hand
            for k in (1, 2):
                voices[k].add(beat, 0.02, LOW_D + 7 * k, 0.0, True)
    return sum(v.render() for v in voices)


def bass_guitar():
    v = Voice(900, 0.002)
    for beat, length, off, kind in tokens():
        if beat >= 16:
            v.add(beat, length * 0.95, LOW_D - 12 + (off if off < 12 else off - 12), 1.0 if kind else 0.85, vib=False)
    for bar, root in zip(range(49, 53), (0, 8, 5, 7)):
        v.add((bar - 1) * 4, 3.9, LOW_D - 12 + root, 0.9, vib=False)
    x = v.render()
    x /= np.percentile(np.abs(x), 99)
    low = eq(np.tanh(1.5 * x), ("low", 260), ("high", 32))
    grit = eq(np.tanh(9 * eq(x, ("high", 250))), ("low", 3200), ("high", 300), ("peak", 900, 0.8, 3))
    return squash(pan(low + 0.22 * grit, 0), 0.25, 4, 0.01, 0.0002)


def solo_guitar(part, seed):
    v = Voice(seed, 0.003)
    for beat, length, pitch, o in part:
        v.add(beat, length * 0.99, pitch, 1.0, **o)
    return amp(v.render(), 26, mids=4, dark=5600)


def clean_guitar():
    voices = [Voice(700 + k, 0.004) for k in range(3)]
    shapes = [[50, 57, 62, 64, 65, 64, 62, 57], [46, 53, 58, 62, 65, 62, 58, 53],
              [43, 50, 58, 62, 67, 62, 58, 50], [45, 52, 57, 61, 67, 64, 61, 57]]
    for i, shape in enumerate(shapes):
        for k, p in enumerate(shape):
            voices[k % 3].add((48 + i) * 4 + k / 2, 1.4, p + 12, 0.6, vib=False)
    x = sum(v.render() for v in voices)
    x = np.tanh(1.2 * x / np.abs(x).max())
    t = np.arange(TOTAL)
    sides = [np.interp(t - (0.012 + 0.003 * np.sin(2 * np.pi * 0.7 * t / SR + ph)) * SR, t, x) for ph in (0, 2)]
    wide = eq(np.stack(sides, 1) + 0.7 * x[:, None], ("high", 120), ("peak", 260, 0.7, 9), ("low", 1500, 0.6))
    return wide + 0.5 * space(wide, 2.4, 4500, 5)


# ====================================================================== drums
KICK, SNARE, HAT, OPEN, CRASH, CRASH2, RIDE, CHINA = 36, 38, 42, 46, 49, 57, 51, 52
TOMS = (50, 48, 45, 41)
hits = []


def hit(bar, step16, which, vel=110):
    hits.append(((bar - 1) * 4 + step16 / 4, which, vel))


def groove(bar, style):
    riff = SONG.get(bar, "").split()
    if style == "half":
        for s in (0, 4, 5, 8, 12, 13):
            hit(bar, s, KICK, 118)
        hit(bar, 8, SNARE, 127)
        for s in range(0, 16, 4):
            hit(bar, s, CHINA, 100)
        return
    if style == "double":  # double kick under everything
        for s in range(16):
            hit(bar, s, KICK, 116 if s % 4 == 0 else 98)
    else:  # the kick locks to the accents of the riff
        for s, tok in enumerate(riff):
            if s not in (4, 12) and (tok.endswith("P") or tok.isdigit() and s < 12 or s in (0, 10)):
                hit(bar, s, KICK, 114)
    for s in (4, 12):
        hit(bar, s, SNARE, 124)
    for s in (7, 9):
        hit(bar, s, SNARE, 34)
    top = {"hat": HAT, "open": OPEN, "ride": RIDE, "double": RIDE}[style]
    for s in range(0, 16, 2):
        hit(bar, s, top, 104 if s % 4 == 0 else 78)


def fill(bar, start=8):
    for h in [h for h in hits if h[0] >= (bar - 1) * 4 + start / 4 and h[0] < bar * 4]:
        hits.remove(h)
    for s in range(start, 16):
        part = (s - start) * 5 // (16 - start)
        hit(bar, s, SNARE if part == 0 else TOMS[part - 1], 104 + (s - start) * 2)
        if s % 2 == 0:
            hit(bar, s, KICK, 100)


for s in range(0, 16, 4):
    hit(4, s, HAT, 90)
hit(3, 0, HAT, 80); hit(3, 8, HAT, 80)
for first, last, style in ((5, 8, "open"), (9, 16, "hat"), (17, 24, "open"), (25, 32, "double"), (33, 40, "hat"),
                           (41, 48, "open"), (53, 56, "half"), (57, 64, "ride"), (65, 72, "double"),
                           (73, 80, "double"), (81, 83, "open")):
    for b in range(first, last + 1):
        groove(b, style)
    hit(first, 0, CRASH, 120)
    if last - first >= 7:
        hit(first + 4, 0, CRASH2, 112)
for b in (4, 8, 16, 24, 40, 48, 64, 72, 80):
    fill(b, 8 if b % 16 else 4)
fill(32, 12)
for i in range(32):  # toms swell under the clean guitar
    hit(51 + i // 16, i % 16, TOMS[3] if i % 4 else TOMS[2], 45 + 2 * i)
for s, tok in enumerate(SONG[84].split()):
    if tok.endswith("P"):
        hit(84, s, KICK, 120); hit(84, s, CRASH if s % 4 else CRASH2, 108); hit(84, s, SNARE, 115)


def play_midi(ev, program, channel=0):
    """Renders (tick, order, message) events, 960 ticks a beat, with the soundfont."""
    tr = mido.MidiTrack([mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM)),
                         mido.Message("program_change", channel=channel, program=program)])
    last = 0
    for at, _, m in ev:
        tr.append(m.copy(time=at - last)); last = at
    mid = mido.MidiFile(ticks_per_beat=960); mid.tracks.append(tr)
    with tempfile.TemporaryDirectory() as d:
        mid.save(d + "/k.mid")
        subprocess.run(["fluidsynth", "-ni", "-q", "-R", "0", "-C", "0", "-g", "0.5", "-r", str(SR),
                        "-F", d + "/k.wav", SF, d + "/k.mid"], check=True)
        with wave.open(d + "/k.wav") as w:
            x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, 2) / 32768.0
    x = np.pad(x, ((0, max(0, TOTAL - len(x))), (0, 0)))[:TOTAL]
    return x / np.abs(x).max()


def kit(only):
    rng = np.random.default_rng(3)
    ev = []
    for beat, which, vel in hits:
        if which in only:
            at = max(0, int((beat + rng.normal(0, 0.004)) * 960))
            v = int(np.clip(vel + rng.normal(0, 4), 1, 127))
            ev += [(at, 1, mido.Message("note_on", channel=9, note=which, velocity=v)),
                   (at + 200, 0, mido.Message("note_off", channel=9, note=which))]
    ev.sort(key=lambda e: e[:2])
    return play_midi(ev, 16, channel=9)  # power kit


def layer(which, make):
    """Adds a synthesised hit on top of every kick or snare for weight."""
    out = np.zeros(TOTAL)
    shot = make(np.arange(int(0.28 * SR)) / SR)
    for beat, w, vel in hits:
        if w == which and vel > 60:
            s = int(beat * BEAT * SR)
            out[s:s + len(shot)] += shot * (vel / 127) ** 1.5
    return np.stack([out, out], 1)


def drums():
    rng = np.random.default_rng(8)
    thump = lambda t: (np.sin(2 * np.pi * (52 * t + 2.6 * (1 - np.exp(-t * 45)))) * np.exp(-t * 17)
                       + 0.35 * eq(rng.normal(size=len(t)), ("high", 2500)) * np.exp(-t * 260))
    crack = lambda t: (0.5 * np.sin(2 * np.pi * (190 * t + 0.5 * (1 - np.exp(-t * 60)))) * np.exp(-t * 26)
                       + 0.4 * eq(rng.normal(size=len(t)), ("high", 900), ("low", 9000)) * np.exp(-t * 20))
    groups = ({KICK}, {SNARE}, set(TOMS), {HAT, OPEN, CRASH, CRASH2, RIDE, CHINA})
    with ThreadPoolExecutor(2) as pool:
        kick_, snare_, toms_, metal_ = pool.map(kit, groups)
    kick = 0.55 * kick_ + 0.65 * layer(KICK, thump)
    snare = 0.75 * snare_ + 0.5 * layer(SNARE, crack)
    toms = 0.75 * toms_
    metal = 0.36 * eq(metal_, ("high", 350))
    dry = kick + snare + toms + metal
    room = space(snare + 0.7 * toms + 0.3 * metal + 0.1 * kick, 0.9, 6500, 21)
    smashed = squash(dry + room, 0.12, 8, 0.02, 0.0006)
    return np.tanh(1.1 * (dry + 0.35 * room + 0.7 * smashed))


# ====================================================================== mix


def fold(x):
    out = x[:LOOP].copy()
    out[:TOTAL - LOOP] += x[LOOP:]
    return out


def at_level(x, db):
    """Sets how loud a part is while it is playing."""
    x = fold(x)
    blocks = np.sqrt((x[: LOOP // 4410 * 4410].reshape(-1, 8820) ** 2).mean(1))
    return x * 10 ** (db / 20) / np.sqrt((blocks[blocks > blocks.max() * 0.15] ** 2).mean())


def rhythm_left():
    return amp(rhythm_guitar(100), 20)


def rhythm_right():
    return amp(rhythm_guitar(200, skip_until=8), 16, mids=1.5, dark=4700)


def lead_stem():
    x = echo(solo_guitar(lead, 300), 0.75, 0.3)
    return at_level(x + 0.22 * space(x, 1.8, 5000, 11), -17.5)


def harmony_stem():
    x = echo(solo_guitar(harm, 400), 0.75, 0.3)
    return at_level(x * np.array([0.6, 1.0]) + 0.22 * space(x, 1.8, 5000, 12), -21)


def clean_stem():
    return at_level(clean_guitar(), -22)


def bass_stem():
    return at_level(bass_guitar(), -19)


def drum_stem():
    return at_level(drums(), -16)


def main():
    with ProcessPoolExecutor(4) as pool:
        jobs = {f.__name__: pool.submit(f) for f in (rhythm_left, rhythm_right, lead_stem, harmony_stem,
                                                     drum_stem, clean_stem, bass_stem)}
        done = {k: j.result() for k, j in jobs.items()}
    stems = {"rhythm": at_level(pan(done["rhythm_left"], -0.85) + pan(done["rhythm_right"], 0.85), -18),
             "lead": done["lead_stem"], "harmony": done["harmony_stem"], "clean": done["clean_stem"],
             "bass": done["bass_stem"], "drums": done["drum_stem"]}
    master(stems, *sys.argv[1:3])


def master(stems, out, dump=None):
    mix = sum(stems.values())
    mix = squash(np.concatenate([mix, mix]), 0.3, 2, 0.003, 0.0001)[LOOP:]  # second lap, so the loop point matches
    mix = eq(np.concatenate([mix, mix]), ("high", 32))[LOOP:]
    if dump:
        os.makedirs(dump, exist_ok=True)
        np.savez(os.path.join(dump, "stems.npz"), mix=mix.astype("f4"),
                 **{k: v.astype("f4") for k, v in stems.items()})
    with tempfile.TemporaryDirectory() as d:
        wav = d + "/mix.wav"
        with wave.open(wav, "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
            w.writeframes((mix / np.abs(mix).max() * 0.98 * 32767).astype("<i2").tobytes())
        log = subprocess.run(["ffmpeg", "-i", wav, "-af", "ebur128", "-f", "null", "-"],
                             capture_output=True, text=True).stderr
        gain = LUFS - float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-af",
                        f"volume={gain}dB,alimiter=limit=0.84:level=false:latency=true:attack=3:release=60",
                        "-ar", str(SR), "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
    print(f"wrote {out}: {LOOP / SR:.1f}s, gain {gain:+.1f} dB")


if __name__ == "__main__":
    main()
