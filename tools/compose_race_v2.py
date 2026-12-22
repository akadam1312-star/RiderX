"""Composes and renders the race music, second edition: A minor, 160 BPM, 52 bars (1:18 loop).

Usage: python3 tools/compose_race_v2.py hardrock|rootsrock out.mp3 [stems_dir]
Needs: pip install mido numpy scipy numba; apt install fluidsynth ffmpeg musescore-general-soundfont
       and the Salamander Grand Piano samples (see PIANO_DIR below).

adam's brief: keep the chords, melody and shape of the first race tracks (compose_race.py), make
both guitars sound better, add a synth, and make the hard rock opening as strong as the roots one.

The two versions play in sync in the game (leader = hardrock, everyone else = rootsrock) and
crossfade on overtakes, so tempo, length, chords, melody, piano and synths must stay the same in
both. Only the guitars, bass touch and drum weight differ.

Guitars and bass are the simulated strings and amp from compose_infinite_rock.py. The piano is the
Salamander Grand Piano by Alexander Holm (CC BY 3.0,
https://github.com/sfzinstruments/SalamanderGrandPiano): set PIANO_DIR to its Samples folder.
"""
import os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy import signal

import compose_infinite_rock as rk

rk.configure(160, 52)
SR, BEAT, BARS, LOOP, TOTAL = rk.SR, rk.BEAT, rk.BARS, rk.LOOP, rk.TOTAL
eq, pan, space, at_level, Voice = rk.eq, rk.pan, rk.space, rk.at_level, rk.Voice
PIANO_DIR = os.environ.get("PIANO_DIR", "/tmp/piano/sal/Samples")
HARD = len(sys.argv) > 1 and sys.argv[1] == "hardrock"


def at(bar, beat=0.0):
    """Sample index of a beat inside a bar (bars count from 1)."""
    return int(((bar - 1) * 4 + beat) * BEAT * SR)


def hz(p):
    return 440 * 2 ** ((p - 69) / 12)


def unit(x):
    return x / (np.percentile(np.abs(x[np.abs(x) > 1e-5]), 99) + 1e-9)


def ride(x, *points):
    """Volume automation on a finished stem: (bar, gain) points joined by straight lines."""
    where = np.arange(LOOP) / (4 * BEAT * SR) + 1
    return x * np.interp(where, [b for b, _ in points], [g for _, g in points])[:, None]


def opening(x, first, last, dark=500):
    """Starts muffled at bar `first` and is fully open by bar `last`."""
    where = np.arange(LOOP) / (4 * BEAT * SR) + 1
    mix = np.interp(where, [first, last], [0, 1])[:, None] ** 2
    return x * mix + 1.5 * eq(x, ("low", dark)) * (1 - mix)


# ====================================================================== harmony and tune
# (bass root, chord tones, guitar voicing from the low string up)
AM = (45, [57, 60, 64], [45, 52, 57, 60, 64])
EM = (43, [55, 59, 64], [43, 52, 55, 59, 64])
F7 = (41, [57, 60, 64, 65], [41, 53, 57, 60, 64])
E7 = (40, [56, 59, 62, 64], [40, 52, 56, 59, 62])
D7 = (38, [57, 60, 62, 65], [50, 57, 60, 62, 65])
GG = (43, [55, 59, 62], [43, 50, 55, 59, 62])
C7 = (48, [55, 59, 60, 64], [48, 52, 55, 59, 64])
CHORD = {b: ([D7, GG, C7, E7] if 33 <= b <= 40 else [AM, EM, F7, E7])[(b - 1) % 4] for b in range(1, BARS + 1)}

PHRASE_A = [(0, 2, 76), (2, 1, 74), (3, 1, 72), (4, 3, 71), (7, 1, 72),
            (8, 2, 69), (10, 1, 72), (11, 1, 77), (12, 4, 76)]  # (beat, length, pitch)
PHRASE_A2 = [(0, 2, 72), (2, 1, 76), (3, 1, 81), (4, 3, 79), (7, 1, 76),
             (8, 2, 77), (10, 2, 81), (12, 3, 80), (15, 1, 83)]
PHRASE_B = [(0, 2, 77), (2, 2, 81), (4, 3, 79), (7, 1, 83), (8, 2, 84), (10, 1, 83), (11, 1, 79), (12, 4, 80)]
TUNE = []  # (beat in the song, length, pitch)
for start, phrase, up in ((17, PHRASE_A, -12), (21, PHRASE_A2, -12), (25, PHRASE_A, 0), (29, PHRASE_A2, 0),
                          (33, PHRASE_B, -12), (37, PHRASE_B, 0), (41, PHRASE_A2, -12), (45, PHRASE_A2, 0)):
    TUNE += [((start - 1) * 4 + b, n, p + up) for b, n, p in phrase]
TUNE.append((48 * 4, 7, 81))
# quick runs where a long note would only hang: they replace its second half
RUNS = {(16, 0): [57, 59, 60, 62, 64, 62, 60, 59, 60, 62, 64, 65, 68, 69, 71, 74],
        (20, 2): [71, 68, 64, 62, 64, 68, 71, 74],
        (28, 2): [83, 80, 76, 74, 76, 80, 83, 86],
        (40, 2): [68, 71, 74, 76, 74, 71, 68, 65]}


def under(beat, pitch):
    """The nearest chord note at least a third below: the second guitar."""
    tones = [t % 12 for t in CHORD[int(beat // 4) + 1][1]]
    return next(p for p in range(pitch - 3, 0, -1) if p % 12 in tones)


# ====================================================================== guitars


def riff_for(bar):
    r = (CHORD[bar][0] - rk.LOW_D) % 12
    m, p = f"{r}m", f"{r}P"
    if bar < 9:     # opening: a low gallop on A under the drums
        text = f"{p} - {m} {m} {m} - {m} {m} {m} - {m} {m} {m} - {m} {m}"
    elif bar < 13:  # with the piano: accents start to push
        text = f"{p} - {m} {m} {m} - {p} - {m} - {m} {m} {p} - {m} {m}"
    elif bar == 16:  # stops for the run up into the tune
        text = f"{p} - - - {p} - - - {p} - {p} - {p} {p} {p} -"
    elif bar < 17:
        text = f"{p} - {m} {m} {p} - {m} {m} {p} - {m} {m} {p} - {p} -"
    elif 33 <= bar <= 40:  # middle part: chords ring
        text = f"{p} - - - - - {p} - - - {p} - {p} - {m} {m}"
    elif bar % 4 == 0:
        text = f"{p} - {m} {m} {p} - {m} {m} {p} - {p} - {p} - {p} -"
    else:
        text = f"{p} - {m} {m} {m} - {p} - {m} {m} {m} - {p} - {m} {m}"
    return text


def chugs(seed):
    rk.SONG = {b: riff_for(b) for b in range(5, 49)}
    rk.SONG[49] = "7P" + " -" * 15
    return rk.rhythm_guitar(seed)


def wall():
    """Hard rock rhythm: two takes of the same part on two different amps, hard left and right."""
    left, right = rk.amp(chugs(100), 15), rk.amp(chugs(200), 12, mids=2, dark=4600)
    x = at_level(pan(left, -0.9) + pan(right, 0.9), -17.5)
    x = opening(x, 5, 9)
    return ride(x, (5, 0.55), (9, 0.9), (13, 1), (17, 1), (49, 1), (51, 0))


STRUMS = [(0, 1, 1), (1, .5, .6), (1.5, 1, .9), (2.5, .5, .65), (3, .5, .9), (3.5, .5, .65)]  # (beat, length, strength)


def strummed(seed, first, last, chop=False):
    """One player strumming; strength under 0.7 is an upstroke that only catches the high strings."""
    voices = [Voice(seed + k, 0.004) for k in range(5)]
    for bar in range(first, last + 1):
        shape = CHORD[bar][2]
        for beat, length, vel in STRUMS:
            up = vel < 0.7
            for i, k in enumerate(range(4, 1, -1) if up else range(5)):
                voices[k].add((bar - 1) * 4 + beat + i * 0.022, length * 0.96, shape[k], vel,
                              chop and beat not in (0, 1.5), vib=False)
    if last == 48:
        for k, p in enumerate(AM[2]):
            voices[k].add(48 * 4 + k * 0.03, 7, p, 1, vib=False)
    return sum(v.render() for v in voices)


def crunch():
    """Roots rhythm: an amp just breaking up on the left, an acoustic on the right, ringing chords in the middle."""
    amped = rk.amp(strummed(100, 13, 48), 3.2, mids=2, dark=5600)
    intro = rk.amp(strummed(140, 5, 12, chop=True), 3.0, mids=2, dark=5000)
    x = unit(strummed(200, 9, 48))
    wood = eq(x, ("high", 110), ("peak", 210, 0.9, 4), ("peak", 700, 0.8, -3), ("peak", 4500, 0.8, 7), ("low", 11000))
    electric = at_level(pan(amped, -0.7), -20) + ride(at_level(pan(intro, -0.5), -23), (5, .4), (9, 1), (13, 1))
    x = electric + at_level(pan(wood, 0.65) + 0.2 * space(wood, 1.0, 6500, 3), -21)
    rk.SONG = {b: (lambda p: f"{p} - - - - - {p} - - - {p} - - - - -")(f"{(CHORD[b][0] - rk.LOW_D) % 12}P")
               for b in range(17, 49)}
    low = at_level(pan(rk.amp(rk.rhythm_guitar(300), 7, dark=4200), 0.25), -25)
    return ride(x + low, (1, 1), (49, 1), (51, 0))


def sing(notes, seed, runs=True):
    v = Voice(seed, 0.003)
    for k, (beat, length, pitch) in enumerate(notes):
        bar, inside = int(beat // 4) + 1, beat % 4
        if runs and (bar, 2) in RUNS and inside == 0 and length > 2:
            length = 2  # the run takes over from here
        elif runs and (bar, 2) in RUNS and inside >= 2:
            continue
        v.add(beat, length * 0.99, pitch, 1.0, bend=(2 if k % 3 == 0 else 1) if length >= 2 else 0,
              leg=length == 1 and inside == 3)
    if runs:
        for (bar, beat), pitches in RUNS.items():
            for i, p in enumerate(pitches):
                v.add((bar - 1) * 4 + beat + i / 4, 0.25, p, 1.0, leg=i % 4 != 0)
    return v.render()


def lead():
    dry = sing(TUNE, 300)
    level = (17, 0.9), (24.9, 0.9), (25, 1.3), (32.9, 1.3), (33, 1.2), (44.9, 1.05), (45, 1.3)
    if HARD:
        x = rk.amp(dry, 22, mids=5, dark=5600)
        x = rk.echo(x, 0.75, 0.28)
        return ride(at_level(x + 0.25 * space(x, 1.9, 5000, 11), -16.5), *level)
    x = rk.amp(dry, 6, mids=4, dark=6800)  # an amp on the edge, short slapback, bright room
    slap = np.roll(x, int(0.115 * SR)) * 0.35
    x = pan(x, 0.05) + pan(slap, -0.4)
    return ride(at_level(x + 0.3 * space(x, 1.6, 6000, 12), -16.5), *level)


def harmony():
    """Second guitar under the tune, only where the song lifts."""
    notes = [(b, n, under(b, p)) for b, n, p in TUNE if 24 * 4 <= b < 32 * 4 or 36 * 4 <= b < 48 * 4]
    dry = sing(notes, 400, runs=False)
    x = rk.amp(dry, 18 if HARD else 5, mids=3, dark=5000)
    x = pan(x, 0.45)
    return at_level(x + 0.25 * space(x, 1.9, 5000, 13), -22)


def bass():
    v = Voice(900, 0.002)
    for bar in range(9, 49):
        r = CHORD[bar][0] - 12
        r += 12 if r < 28 else 0
        if HARD:
            line = [(i / 2, .5, r + (12 if i == 6 and bar % 2 == 0 else 0)) for i in range(8)]
        else:  # the first edition's line, with a walk into the next chord
            line = [(0, 1.4, r), (1.5, .5, r), (2, 1, r), (3, .5, r + 12), (3.5, .5, r + 7)]
        for beat, length, p in line:
            v.add((bar - 1) * 4 + beat, length * 0.93, p, 1.0 if beat % 2 == 0 else 0.8, vib=False)
    v.add(48 * 4, 7, 33, 1.0, vib=False)
    x = unit(v.render())
    low = eq(np.tanh(1.5 * x), ("low", 280), ("high", 34))
    grit = eq(np.tanh((8 if HARD else 3) * eq(x, ("high", 240))), ("low", 3200), ("high", 300), ("peak", 900, 0.8, 3))
    x = rk.squash(pan(low + (0.25 if HARD else 0.3) * grit, 0), 0.25, 4, 0.01, 0.0002)
    return ride(at_level(x, -18.5), (9, 0.7), (13, 1), (49, 1), (51, 0))


# ====================================================================== synths


def saw(freq, phase):
    """Saw smoothed at the jump so it doesn't alias. freq in Hz, phase in cycles."""
    ph = phase % 1
    dt = np.broadcast_to(np.asarray(freq) / SR, ph.shape)
    w = 2 * ph - 1
    a, b = ph < dt, ph > 1 - dt
    w[a] -= 2 * ph[a] / dt[a] - (ph[a] / dt[a]) ** 2 - 1
    w[b] -= ((ph[b] - 1) / dt[b]) ** 2 + 2 * (ph[b] - 1) / dt[b] + 1
    return w


def arp():
    """The synth's running 16ths: plucked saws over the piano's chords, opening up as the race builds."""
    rng = np.random.default_rng(9)
    out, cache = np.zeros((TOTAL, 2)), {}
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    for bar in range(1, 53):
        tones = sorted(CHORD[bar][1])[:3]
        ladder = tones + [p + 12 for p in tones]
        for i, k in enumerate((0, 2, 3, 1, 4, 2, 3, 5, 0, 2, 3, 1, 5, 4, 3, 2)):
            p = ladder[k]
            if p not in cache:
                tone = sum(saw(hz(p) * d, hz(p) * d * t + rng.random()) for d in (0.996, 1, 1.004))
                dull, bright = eq(tone, ("low", 900), ("low", 1400)), eq(tone, ("low", 6000), ("high", 200))
                cache[p] = (dull * np.exp(-t / 0.09) + 0.8 * bright * np.exp(-t / 0.028)) * np.minimum(1, t / 0.002) \
                    * np.minimum(1, (t[-1] - t) / 0.03)
            s = at(bar, i / 4)
            out[s:s + n] += pan(cache[p], 0.55 if i % 2 else -0.55) * (1.0 if i % 4 == 0 else 0.7)
    x = out + 0.35 * np.roll(out[:, ::-1], int(0.75 * BEAT * SR), axis=0)
    x = at_level(x + 0.3 * space(x, 1.6, 5000, 17), -23)
    return ride(opening(x, 1, 13, 450), (1, 0.35), (5, 0.6), (9, 0.9), (16.9, 1.1), (17, 0.75), (33, 0.75), (33.1, 0.95),
                (49, 0.85), (53, 0.35))


def pad():
    """Wide detuned saws holding the chords, replacing the old soundfont strings."""
    rng = np.random.default_rng(5)
    out = np.zeros((TOTAL, 2))
    n = int(4.35 * BEAT * SR)
    t = np.arange(n) / SR
    env = np.minimum(1, t / 0.08) * np.minimum(1, (t[-1] - t) / 0.18)
    for bar in range(9, 51):
        for p in CHORD[bar][1]:
            for k in range(7):
                f = hz(p + (12 if bar >= 25 else 0)) * 2 ** (0.15 * (k - 3) / 3 / 12)
                out[at(bar):at(bar) + n] += pan(saw(f, f * t + rng.random()) * env, 0.9 * (k - 3) / 3)
    out = eq(out, ("high", 220), ("low", 3000), ("low", 4200))
    x = at_level(out + 0.5 * space(out, 2.6, 4500, 7), -24)
    return ride(x, (9, 0.5), (16.9, 1.1), (17, 0.7), (25, 0.9), (33, 1.15), (49, 1), (51, 0))


def synth_lead():
    """Shadows the tune an octave up in the middle part and the finale."""
    curve, level, now = np.full(TOTAL, 81.0), np.zeros(TOTAL), 81.0
    for beat, length, p in TUNE:
        bar = beat // 4 + 1
        if not 33 <= bar < 49:
            continue
        p += 12 if p < 76 else 0
        s, n = int(beat * BEAT * SR), int(length * BEAT * SR)
        t = np.arange(n) / SR
        curve[s:s + n], curve[s + n:] = p + (now - p) * np.exp(-t / 0.03), p
        if length > 1:
            curve[s:s + n] += 0.2 * np.clip((t - 0.2) / 0.3, 0, 1) * np.sin(2 * np.pi * 5.5 * t)
        level[s:s + n] = np.clip((t[-1] - t) / 0.03 + 0.2, 0, 1)
        now = p
    level = signal.sosfiltfilt(rk.biquad("low", 18)[None], level).clip(0)
    out = np.zeros((TOTAL, 2))
    for k, det in enumerate((-0.12, 0, 0.12)):
        f = hz(curve + det)
        out += pan(saw(f, np.cumsum(f) / SR + 0.3 * k) * level, (-0.6, 0, 0.6)[k])
    out = eq(out, ("high", 300), ("low", 4500))
    return at_level(out + 0.5 * space(out, 2.2, 5000, 15), -24.5)


# ====================================================================== piano


def piano():
    """The first edition's running eighths, on a sampled grand."""
    rng = np.random.default_rng(31)
    out, samples = np.zeros((TOTAL, 2)), {}

    def sample(pitch, layer):
        base = min(range(21, 109, 3), key=lambda p: abs(p - pitch))  # sampled every minor third
        if (pitch, layer) not in samples:
            f = f"{PIANO_DIR}/{ {9: 'A', 0: 'C', 3: 'D#', 6: 'F#'}[base % 12]}{base // 12 - 1}v{layer}.flac"
            raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", f, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                                 capture_output=True, check=True).stdout
            x = np.frombuffer(raw, "<f4").reshape(-1, 2)[:2 * SR].astype(float)
            pos = np.arange(0, len(x) - 1, 2 ** ((pitch - base) / 12))
            samples[pitch, layer] = np.stack([np.interp(pos, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
        return samples[pitch, layer]

    for bar in range(9, 50):
        root, tones = CHORD[bar][0], sorted(CHORD[bar][1])
        root -= 12 if root == 48 else 0
        line = [root, root + 7, tones[0], tones[1], tones[2], tones[1], tones[0] + 12, tones[2]]
        for i, p in enumerate(line if bar < 49 else [45]):
            for q, g in ((p, 1.0), (p + 12, 0.45)):
                x = sample(q, 12)
                hold = int((0.6 if bar < 49 else 6) * BEAT * SR)
                n = min(len(x), hold + int(0.3 * SR))
                env = np.ones(n)
                env[hold:] = np.exp(-np.arange(max(0, n - hold)) / (0.08 * SR))
                s = max(0, at(bar, i / 2) + int(rng.normal(0, 0.003) * SR))
                out[s:s + n] += x[:n] * env[:, None] * g * (1.15 if i == 0 else 1.05 if i == 4 else 0.9)
    out = eq(out, ("high", 90), ("peak", 350, 0.8, -2), ("peak", 3200, 0.8, 4))
    x = at_level(out + 0.2 * space(out, 1.8, 6000, 41), -19.5)
    return ride(x, (9, 1), (16.9, 1), (17, 0.45), (33, 0.45), (33.1, 0.6), (41, 0.5), (53, 0.5))


# ====================================================================== drums


def score_drums():
    rk.hits.clear()
    hit = rk.hit

    def beat(bar, level, k=1.0):
        # 0 hats, 1 + soft backbeat, 2 + kick and snare, 3 full race beat
        for s in range(0, 16, 2):
            hit(bar, s, rk.HAT, (96 if s % 4 == 0 else 72) * k)
        if level >= 2:
            for s in range(1, 16, 2):
                hit(bar, s, rk.HAT, 44 * k)
        if level == 1:
            hit(bar, 0, rk.KICK, 84 * k); hit(bar, 8, rk.KICK, 74 * k)
            hit(bar, 4, rk.SNARE, 50 * k); hit(bar, 12, rk.SNARE, 54 * k)
        if level >= 2:
            for s in ((0, 6, 10) if not (HARD and level >= 3) else (0, 3, 6, 8, 10, 14)):
                hit(bar, s, rk.KICK, (118 if s in (0, 6, 10) else 98) * k)
            for s in (4, 12):
                hit(bar, s, rk.SNARE, 120 * k)
            for s in (7, 9):
                hit(bar, s, rk.SNARE, 32 * k)
        if level >= 3:
            hit(bar, 14, rk.OPEN, 88 * k)
            for s in range(0, 16, 4):
                hit(bar, s, rk.CRASH2 if HARD and 33 <= bar <= 40 and s % 8 == 0 else rk.RIDE, 78 * k)

    for bar, level in enumerate((0, 0, 1, 1, 2, 2, 3, 3), 1):
        beat(bar, level, 0.8 + 0.025 * bar)
    for bar in range(9, 17):  # hard rock keeps its foot down here; roots eases in
        beat(bar, 2 if HARD or bar >= 13 else 1, 0.92 if bar < 13 else 0.98)
    for bar in range(17, 49):
        beat(bar, 3)
    for bar, level in zip(range(49, 53), (3, 2, 1, 0)):
        beat(bar, level, 0.88)
    for bar in (8, 24, 32, 40, 48):
        rk.fill(bar)
    rk.fill(16, 4 if HARD else 8)
    for bar in (9, 17, 25, 33, 41, 49):
        hit(bar, 0, rk.CRASH, 118 if bar > 9 else 96)
    for bar in (21, 29, 37, 45) + ((13,) if HARD else ()):
        hit(bar, 0, rk.CRASH2, 104)


def drums():
    score_drums()
    return at_level(rk.drums(), -15.5 if HARD else -16)


def riser():
    """Noise sweeping up through bars 15-16 and 39-40, into the tune and the finale."""
    rng = np.random.default_rng(23)
    out = np.zeros((TOTAL, 2))
    for first in (15, 39):
        n = at(first + 2) - at(first)
        t = np.arange(n) / n
        noise = rng.normal(size=(n, 2))
        low, mid, top = (eq(noise, ("peak", f, 1.5, 14), ("high", f * 0.6), ("low", f * 1.6)) for f in (700, 2000, 5200))
        w = [np.clip(1 - np.abs(t * 2 - c), 0, 1)[:, None] for c in (0, 1, 2)]
        out[at(first):at(first) + n] += (low * w[0] + mid * w[1] + top * w[2]) * t[:, None] ** 2
    return at_level(out, -27)


# ====================================================================== mix


def main():
    parts = [wall if HARD else crunch, lead, harmony, bass, arp, pad, synth_lead, piano, drums, riser]
    with ProcessPoolExecutor(4) as pool:
        jobs = {p.__name__: pool.submit(p) for p in parts}
        stems = {k: j.result() for k, j in jobs.items()}
    # synths and bass make room for each kick
    score_drums()
    duck = np.ones(TOTAL)
    dip = 1 - 0.4 * np.exp(-np.arange(int(0.2 * SR)) / (0.06 * SR))
    for beat, which, vel in rk.hits:
        if which == rk.KICK and vel > 60:
            s = int(beat * BEAT * SR)
            duck[s:s + len(dip)] = np.minimum(duck[s:s + len(dip)], dip)
    for name in ("arp", "pad", "bass"):
        stems[name] = stems[name] * duck[:LOOP, None]
    # the opening stays a step below, so bar 17 still lands when the tune comes in
    stems = {k: ride(v, (1, 0.85), (9, 0.72), (13, 0.76), (16.95, 0.82), (17, 1), (49, 1), (53, 0.85)) for k, v in stems.items()}
    rk.master(stems, *sys.argv[2:4])


if __name__ == "__main__":
    main()
