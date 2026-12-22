"""Composes and renders the second edition of the levels 1-10 soundtrack: original, B minor, 134 BPM.

Usage: python3 tools/compose_levels_1_10_v2.py out.mp3 [stems_dir]
Needs: pip install mido numpy scipy numba; apt install fluidsynth ffmpeg musescore-general-soundfont
       and the Salamander Grand Piano v8 samples (see PIANO_DIR below).

adam found the first edition (compose_levels_1_10.py) too basic and game-like: four chords on repeat,
a kick on every beat and running synth notes. This one shares nothing with it except the idea of
strings up front and a little staccato piano:
  - a swung, broken two-step beat with quiet in-between hits instead of a straight kick
  - eight-bar jazz-flavoured chord paths that never sit on one loop
  - bowed strings (simulated players), a fingerpicked guitar, a cello tune, wordless voices
  - it develops: guitar alone, verse, chorus, a dark middle, chopped drums, a bigger last chorus

Strings come from compose_menu.py, guitars/amp/drum kit/mixer from compose_infinite_rock.py and the
drum chopping from compose_infinite_breakcore.py. The piano is the Salamander Grand Piano by
Alexander Holm (CC BY 3.0, https://github.com/sfzinstruments/SalamanderGrandPiano).
"""
import os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy import signal

import compose_infinite_breakcore as br
import compose_infinite_rock as rk
import compose_menu as menu

rk.configure(134, 72)
SR, BEAT, BARS, LOOP, TOTAL = rk.SR, rk.BEAT, rk.BARS, rk.LOOP, rk.TOTAL
br.BEAT, br.LOOP, br.TOTAL, br.EIGHTH = BEAT, LOOP, TOTAL, int(BEAT / 2 * SR)
menu.LOOP = LOOP
eq, pan, space, at_level, unit = rk.eq, rk.pan, rk.space, rk.at_level, br.unit
PIANO_DIR = os.environ.get("PIANO_DIR", "/tmp/dl/sal/Samples")
SWING = 0.58  # where the second 16th of each pair falls (0.5 = straight)


def swung(beat):
    """Delays every second 16th, so the whole band shares one groove."""
    half, inside = np.floor(beat * 2) / 2, (beat * 2) % 1
    return half + 0.5 * (inside * SWING / 0.5 if inside < 0.5 else SWING + (inside - 0.5) * (1 - SWING) / 0.5)


def at(bar, beat=0.0):
    """Sample index of a (swung) beat inside a bar (bars count from 1)."""
    return int(swung((bar - 1) * 4 + beat) * BEAT * SR)


def hz(p):
    return 440 * 2 ** ((p - 69) / 12)


# ====================================================================== form and harmony
# name: (bass root, four string voices, guitar picking as (16th step, pitch))
BM9 = (35, [61, 62, 66, 69], [(0, 59), (2, 66), (3, 69), (5, 73), (6, 74), (8, 69), (10, 66), (11, 73), (13, 69), (14, 66)])
G9 = (31, [59, 62, 66, 69], [(0, 55), (2, 62), (3, 69), (5, 71), (6, 74), (8, 69), (10, 66), (11, 71), (14, 69)])
EM9 = (28, [59, 62, 66, 67], [(0, 52), (2, 62), (3, 66), (5, 67), (6, 71), (8, 66), (10, 62), (11, 74), (13, 71), (14, 67)])
FS7 = (30, [58, 61, 64, 67], [(0, 54), (2, 64), (3, 67), (5, 70), (6, 73), (8, 67), (10, 64), (11, 70), (13, 67), (14, 73)])
D9 = (38, [57, 61, 64, 66], [(0, 50), (2, 61), (3, 66), (5, 69), (6, 73), (8, 69), (10, 64), (11, 73), (13, 69), (14, 66)])
CS7 = (37, [59, 61, 64, 67], [(0, 49), (2, 59), (3, 64), (5, 67), (6, 71), (8, 67), (10, 64), (11, 71), (13, 67), (14, 64)])
A6 = (33, [59, 61, 64, 66], [(0, 57), (2, 64), (3, 66), (5, 71), (6, 73), (8, 66), (10, 64), (11, 71), (14, 69)])
AS0 = (34, [58, 61, 64, 67], [(0, 58), (2, 64), (3, 67), (5, 70), (6, 73), (8, 67), (10, 64), (11, 76), (14, 73)])
C7 = (36, [59, 64, 66, 67], [(0, 48), (2, 64), (3, 66), (5, 67), (6, 71), (8, 66), (10, 64), (11, 71), (14, 67)])
VERSE = [BM9, G9, EM9, FS7, BM9, D9, CS7, FS7]
CHORUS = [G9, A6, AS0, BM9, EM9, CS7, FS7, BM9]
FORM = [("intro", 8, VERSE), ("verse", 16, VERSE), ("rise", 4, [EM9, G9, CS7, FS7]), ("chorus", 16, CHORUS),
        ("dark", 8, [EM9, EM9, C7, C7, CS7, G9, FS7, FS7]), ("break", 8, VERSE), ("last", 8, CHORUS),
        ("outro", 4, VERSE)]
PART, CHORD, START = {}, {}, {}
for name, length, chords in FORM:
    START[name] = len(PART) + 1
    for i in range(length):
        PART[len(PART) + 1], CHORD[len(CHORD) + 1] = name, chords[i % len(chords)]
assert len(PART) == BARS
SILENT = [START[n] - 1 for n in ("chorus", "break", "last")]  # the last beat before these is cut


def bars(*names):
    return [b for b in PART if PART[b] in names]


# ====================================================================== tunes: (beat, length, pitch)
CELLO = [(0, 1.5, 54), (1.5, .5, 57), (2, 2, 59), (4, 2.5, 62), (6.5, .5, 61), (7, 1, 57),
         (8, 2.5, 59), (10.5, .5, 57), (11, 1, 55), (12, 3, 58), (15, 1, 61),
         (16, 1.5, 62), (17.5, .5, 64), (18, 2, 66), (20, 2.5, 69), (22.5, .5, 66), (23, 1, 64),
         (24, 2.5, 67), (26.5, .5, 64), (27, 1, 61), (28, 2, 64), (30, 1, 61), (31, 1, 58)]
HOOK = [(.5, .5, 74), (1, .5, 76), (1.5, 1.5, 78), (3, .5, 76), (3.5, 1, 74),
        (4.5, .5, 73), (5, 1.5, 76), (6.5, .5, 73), (7, 1, 71),
        (8, 1.5, 73), (9.5, .5, 76), (10, 1.5, 79), (11.5, .5, 76), (12, 2.5, 78), (14.5, .5, 76), (15, .5, 74), (15.5, 1, 71)]
FALL = [(16.5, .5, 71), (17, .5, 74), (17.5, 1.5, 79), (19, .5, 78), (19.5, 1, 76),
        (20.5, .5, 78), (21, 1.5, 79), (22.5, .5, 83), (23, 1, 79),
        (24, 1.5, 82), (25.5, .5, 79), (26, 1, 78), (27, 1, 73), (28, 3, 74)]
CLIMB = [(16.5, .5, 79), (17, .5, 81), (17.5, 1.5, 83), (19, .5, 81), (19.5, 1, 79),
         (20.5, .5, 81), (21, 1.5, 83), (22.5, .5, 86), (23, 1, 85),
         (24, 2, 82), (26, .5, 85), (26.5, .5, 82), (27, 1, 78), (28, 3.25, 83)]
SOLO = [(0, 3.5, 71), (3.5, .5, 74), (4, 3, 78), (7, 1, 76), (8, 3.5, 79), (11.5, .5, 78), (12, 2, 76), (14, 2, 71),
        (16, 2, 76), (18, 1, 79), (19, 1, 83), (20, 3, 81), (23, 1, 78), (24, 3, 82), (27, 1, 79), (28, 2.75, 78)]


def placed(notes, bar, up=0):
    return [((bar - 1) * 4 + b, n, p + up) for b, n, p in notes]


# ====================================================================== bowed strings and voices


def phrased(notes, loud=0.9):
    """Beats to swung seconds for menu.player; gaps become silent notes so the line can breathe."""
    line, end = [], None
    for beat, length, p in sorted(notes):
        s, e = swung(beat) * BEAT, swung(beat + length) * BEAT
        if end is not None and s - end > 0.02:
            line.append((end, s - end, line[-1][2], 0.0, None))
        line.append((s, e - s, p, loud * (1.0 if length >= 1 else 0.88), None))
        end = e
    return line


def bowed(notes, seed, players, width=0.3, centre=0.0, loud=0.9, **how):
    x = menu.section(phrased(notes, loud), seed, players, width, centre, **how).T
    return np.concatenate([x, np.zeros((TOTAL - LOOP, 2))])


def tune():
    """The chorus melody on violins, with violas an octave below; the last one also climbs higher."""
    line = placed(HOOK + FALL, START["chorus"]) + placed(HOOK + CLIMB, START["chorus"] + 8)
    end = placed(HOOK + CLIMB, START["last"])
    how = dict(attack=0.07, release=0.16, glide=0.055, vibrato=20, late=0.012)
    out = np.zeros((TOTAL, 2))
    for k, part in enumerate((line, end)):
        out += bowed(part, 21 + k, 7, 0.45, -0.1, soft=0.955, **how)
        out += 0.75 * bowed([(b, n, p - 12) for b, n, p in part], 31 + k, 4, 0.3, 0.25, soft=0.94, big=0.85, **how)
    out += 0.8 * bowed(placed(CELLO, START["break"], 12), 41, 5, 0.4, -0.15, soft=0.95, **how)
    out = np.tanh(1.6 * out / np.percentile(np.abs(out), 99.7))
    out = eq(out, ("high", 190), ("peak", 420, 0.8, -2), ("peak", 1800, 0.8, 3), ("peak", 3200, 0.9, 3), ("low", 9000))
    wet = rk.echo(out.mean(1), 0.75, 0.25)
    return at_level(out + 0.3 * wet + 0.42 * space(out, 2.0, 6000, 15), -18.5)


def cello():
    """Low solo tune in the second half of the verse and again under the chopped drums."""
    notes = placed(CELLO, START["verse"] + 8) + placed(CELLO, START["break"])
    out = bowed(notes, 51, 2, 0.08, 0.1, attack=0.1, release=0.25, glide=0.08, vibrato=22, big=0.62, soft=0.945)
    out = eq(np.tanh(1.5 * unit(out)), ("high", 80), ("peak", 1500, 0.8, 4), ("low", 6500))
    return at_level(out + 0.4 * space(out, 2.2, 4500, 16), -17)


def solo_violin():
    out = bowed(placed(SOLO, START["dark"]), 61, 1, 0, -0.2, attack=0.16, release=0.35, glide=0.12, vibrato=26, soft=0.95)
    out = eq(unit(out), ("high", 200), ("peak", 2600, 0.8, 3))
    return at_level(out + 0.8 * space(out, 3.0, 5000, 17), -21)


def pads():
    """The string section holding the chords; each player keeps to one of the four voices."""
    out = np.zeros((TOTAL, 2))
    loud = {"intro": 0.45, "verse": 0.6, "rise": 0.9, "chorus": 1, "dark": 0.75, "break": 0.7, "last": 1, "outro": 0.5}
    for voice in range(4):
        line = [(swung((b - 1) * 4) * BEAT, 4 * BEAT, CHORD[b][1][voice] + (12 if PART[b] in ("chorus", "last") and voice < 2 else 0),
                 loud[PART[b]] * (0.55 + 0.15 * (b - START["rise"]) if PART[b] == "rise" else 1), 0.09) for b in range(5, BARS + 1)]
        x = menu.section(line, 71 + voice, 4, 0.35, (-0.5, 0.4, -0.15, 0.25)[voice], attack=0.35, release=0.5,
                         vibrato=13, big=0.85, soft=0.92).T
        out[:LOOP] += x
    out = eq(out, ("high", 170), ("peak", 350, 0.8, -2), ("low", 5200))
    return at_level(out + 0.6 * space(out, 2.6, 4500, 7), -23)


def stabs():
    """Short bowed chords that answer the kick in the choruses, off the beat."""
    out, cache = np.zeros((TOTAL, 2)), {}
    rng = np.random.default_rng(81)
    for bar in bars("chorus", "last", "break"):
        steps = (3, 6, 10, 13) if bar % 2 else (3, 6, 7, 11, 14)
        if PART[bar] == "break":
            steps = (6, 14)
        for step in steps:
            for p in [q + 12 for q in CHORD[bar][1][1:]]:
                key = p, int(rng.integers(2))
                if key not in cache:
                    x = menu.section([(0, 0.13, p, 1.0, None)], 83 + key[1], 3, 0.5, 0.1, attack=0.012, release=0.10,
                                     vibrato=0, soft=0.955, late=0).T
                    cache[key] = x[:int(0.5 * SR)]
                s = at(bar, step / 4)
                out[s:s + len(cache[key])] += cache[key] * (1.0 if step in (6, 14) else 0.75)
    out = eq(np.tanh(1.5 * unit(out)), ("high", 250), ("peak", 2800, 0.8, 3), ("low", 8000))
    return at_level(out + 0.35 * space(out, 1.3, 5500, 18), -23.5)


def vowel(formants):
    f = np.arange(9001.0)
    g = 0.03 * menu.low(f, 3000)
    for centre, width, level in formants:
        g = g + level * np.exp(-0.5 * ((f - centre) / width) ** 2)
    return g * menu.high(f, 120)


AH = vowel(((740, 110, 1), (1180, 130, .6), (2700, 220, .2), (3500, 300, .1)))
OOH = vowel(((360, 80, 1), (820, 110, .35), (2500, 250, .05)))


def sung(notes, wood, seed, attack, release, scoop=0.0):
    """One wordless singer. notes: (start s, length s, pitch, loudness)."""
    rng, out = np.random.default_rng(seed), np.zeros(TOTAL)
    for s, length, p, loud in notes:
        n = int((length + release) * SR)
        t = np.arange(n) / SR
        c = p + rng.normal(0, 0.06) + 0.05 * menu.drift(n, 3, rng) - scoop * np.exp(-t / 0.045)
        c += 0.22 * np.clip((t - 0.3) / 0.4, 0, 1) * np.sin(2 * np.pi * rng.uniform(4.9, 5.7) * t + rng.uniform(0, 6))
        env = (1 - np.exp(-t / attack)) * np.clip((length + release - t) / release, 0, 1) ** 1.5
        x = menu.bow(hz(c), loud * env, wood, np.full(n, 0.965))
        x += 0.05 * loud * env * eq(rng.normal(size=n), ("high", 1500), ("low", 6000)) * 0.3  # breath
        i = max(0, int((s + rng.normal(0, 0.012)) * SR))
        m = min(n, TOTAL - i)
        out[i:i + m] += x[:m]
    return out


def choir():
    """Soft held 'ooh' under the intro, the build and the dark part."""
    out = np.zeros((TOTAL, 2))
    for voice in range(4):
        notes = [((b - 1) * 4 * BEAT, 4 * BEAT, CHORD[b][1][voice], 1.0) for b in bars("intro", "rise", "dark", "outro")]
        for k in range(3):
            out += pan(sung(notes, OOH, 90 + voice * 5 + k, 0.35, 0.5), -0.8 + 0.8 * k + 0.05 * voice)
    out = eq(out, ("high", 160), ("low", 3800))
    return at_level(out + 0.9 * space(out, 3.2, 4000, 19), -25)


def chops():
    """Cut-up 'ah' voices in the gaps of the tune, the way a sampled singer would be played."""
    notes = []
    for bar in bars("verse", "chorus", "break", "last"):
        i = (bar - START[PART[bar]]) % 4
        t = [p + 12 for p in CHORD[bar][1]]
        pattern = {0: [(14, 1.5, 2)], 1: [(3, 1, 1), (6, 2, 2)], 2: [], 3: [(8, .8, 3), (10, .8, 2), (11, 2, 1), (14, 1.5, 2)]}[i]
        if PART[bar] == "verse" and i != 3:
            pattern = []
        notes += [(at(bar, s / 4) / SR, n * BEAT / 4, t[k], 1.0) for s, n, k in pattern if bar not in SILENT or s < 12]
    for bar in SILENT:  # a lone voice in the silence before each drop
        notes += [(at(bar, 3) / SR, 0.3 * BEAT, 78, 1.1), (at(bar, 3.5) / SR, 0.4 * BEAT, 73, 1.1)]
    x = sung(notes, AH, 120, 0.008, 0.05, 2.5) + 0.7 * sung(notes, AH, 121, 0.010, 0.05, 1.5)
    x = np.tanh(2 * eq(unit(x), ("high", 300), ("low", 6000)))
    return at_level(rk.echo(x, 0.75, 0.38) + 0.5 * space(x, 2.4, 5000, 20), -23)


# ====================================================================== guitars


def picked():
    """Fingerpicked clean guitar; every string rings until it is played again."""
    voices = [rk.Voice(700 + k, 0.004) for k in range(4)]
    for bar in PART:
        if PART[bar] == "dark" and bar % 2 == 0:
            continue
        for k, (step, p) in enumerate(CHORD[bar][2]):
            string = 0 if step == 0 else 1 + k % 3
            voices[string].add((bar - 1) * 4 + swung(step / 4), 3.6 if step == 0 else 1.6, p,
                               0.95 if step in (0, 6, 11) else 0.7, vib=False, leg=step == 6)
    x = unit(sum(v.render() for v in voices))
    x = eq(np.tanh(1.5 * x), ("high", 120), ("peak", 260, 0.8, 2), ("peak", 3200, 0.7, 4), ("low", 7000))
    t = np.arange(TOTAL)
    sides = [np.interp(t - (0.012 + 0.0022 * np.sin(2 * np.pi * 0.5 * t / SR + ph)) * SR, t, x) for ph in (0, 2.2)]
    wide = np.stack(sides, 1) * 0.7 + 0.8 * x[:, None]
    return at_level(wide + 0.3 * rk.echo(x, 0.75, 0.3) + 0.35 * space(wide, 2.0, 5000, 5), -20.5)


_straight_tokens = rk.tokens


def _swung_tokens():
    for beat, length, off, kind in _straight_tokens():
        yield swung(beat), length, off, kind


def heavy():
    """Overdriven guitars behind the strings: long chords in the chorus, chugging once the drums get chopped."""
    song = {}
    for bar in bars("chorus", "break", "last"):
        root = (CHORD[bar][0] - 26) % 12
        c = f"{root}" + ("" if CHORD[bar] in (AS0, CS7) else "P")  # no plain fifth in these chords
        m = f"{root}m"
        song[bar] = (f"{c} - - - - - - - - - {c} - - - - -" if PART[bar] == "chorus" else
                     f"{c} - - {m} . . {c} - . {m} {c} - - {m} {c} -")
    rk.SONG, rk.tokens = song, _swung_tokens
    left, right = rk.amp(rk.rhythm_guitar(300), 14), rk.amp(rk.rhythm_guitar(400), 11, mids=2, dark=4600)
    return at_level(pan(left, -0.9) + pan(right, 0.9), -23)


def answers():
    """Overdriven lead guitar: fills where the last chorus holds a note, and a run into it."""
    v = rk.Voice(500, 0.003)

    def run(bar, beat, pitches):
        for i, p in enumerate(pitches):
            v.add((bar - 1) * 4 + swung(beat + i / 4), 0.25, p, 1.0, leg=i % 4 != 0)

    b = START["break"]
    run(b + 3, 1, [78, 76, 73, 70, 73, 76, 79, 82, 79, 76, 73, 76])
    v.add((b + 4 - 1) * 4, 3, 83, 1.0, bend=2)
    run(b + 7, 0, [66, 67, 70, 73, 76, 79, 82, 85, 88, 85, 82, 79])
    for beat, length, p in placed(HOOK + CLIMB, START["last"], -12):  # shadows the tune an octave down
        v.add(swung(beat), length * 0.98, p, 1.0, bend=1 if length >= 1.5 else 0)
    x = rk.amp(v.render(), 20, mids=4, dark=5600)
    x = rk.echo(x, 0.75, 0.28)
    return at_level(x + 0.25 * space(x, 1.8, 5000, 11), -22)


# ====================================================================== bass
LINES = [[(0, 5, 0), (6, 1, 0), (7, 2, 12), (10, 3, 0), (14, 1.5, 7)],
         [(0, 2.5, 0), (3, 5, 0), (10, 2, 12), (13, 1, 10), (14, 1.5, 0)]]  # (16th step, length, semitones up)


def bass_notes():
    for bar in range(1, BARS + 1):
        part, root = PART[bar], CHORD[bar][0]
        if part in ("verse", "chorus", "break", "last"):
            for step, n, up in LINES[(bar - 1) % 2]:
                if up in (7, 10) and CHORD[bar] in (AS0, CS7):
                    up = 6 if up == 7 else 12
                yield bar, step, n, root + up
        elif part in ("rise", "dark"):
            yield bar, 0, 15, root


def bass():
    """A finger-played electric bass and a gliding sine under it; it growls once the drums get chopped."""
    v = rk.Voice(900, 0.002)
    curve, level, now = np.full(TOTAL, 35.0), np.zeros(TOTAL), 35.0
    for bar, step, n, p in bass_notes():
        s, e = at(bar, step / 4), at(bar, (step + n) / 4)
        v.add(s / SR / BEAT, (e - s) / SR / BEAT * 0.95, p, 1.0 if step == 0 else 0.8, vib=False)
        t = np.arange(e - s) / SR
        curve[s:e], curve[e:] = p + (now - p) * np.exp(-t / 0.028), p
        level[s:e] = np.minimum(1, t / 0.006) * np.exp(-t / 2.5) * np.clip((t[-1] - t) / 0.02, 0, 1)
        now = p
    sine = np.sin(2 * np.pi * np.cumsum(hz(curve)) / SR) * level
    sine = np.tanh(1.7 * sine)
    x = v.render()
    x /= np.percentile(np.abs(x), 99)
    finger = eq(np.tanh(2.2 * x), ("high", 70), ("peak", 800, 0.8, 4), ("low", 3000))
    growl = np.zeros(TOTAL)
    for det in (-0.13, 0.11):
        ph = (np.cumsum(hz(curve + 12 + det)) / SR) % 1
        growl += (2 * ph - 1) * level
    growl = eq(np.tanh(2 * growl), ("high", 140), ("low", 1100), ("low", 1600))
    on = np.interp(np.arange(TOTAL), [at(START["break"]) - 1, at(START["break"]), at(START["outro"]), at(START["outro"]) + 1], [0, 1, 1, 0])
    return at_level(pan(sine + 0.5 * finger + 0.3 * growl * on, 0), -17)


# ====================================================================== piano


def piano():
    """Staccato octaves in the dark part, and small answers in the choruses."""
    rng = np.random.default_rng(31)
    out, samples = np.zeros((TOTAL, 2)), {}

    def strike(bar, step, pitch, sixteenths, vel):
        base = min(range(21, 109, 3), key=lambda p: abs(p - pitch))  # sampled every minor third
        if pitch not in samples:
            f = f"{PIANO_DIR}/{ {9: 'A', 0: 'C', 3: 'D#', 6: 'F#'}[base % 12]}{base // 12 - 1}v8.flac"
            raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", f, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                                 capture_output=True, check=True).stdout
            x = np.frombuffer(raw, "<f4").reshape(-1, 2)[:3 * SR].astype(float)
            pos = np.arange(0, len(x) - 1, 2 ** ((pitch - base) / 12))
            samples[pitch] = np.stack([np.interp(pos, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
        x = samples[pitch]
        hold = int(sixteenths * BEAT / 4 * SR)
        n = min(len(x), hold + int(0.35 * SR))
        env = np.ones(n)
        env[hold:] = np.exp(-np.arange(max(0, n - hold)) / (0.07 * SR))
        s = max(0, at(bar, step / 4) + int(rng.normal(0, 0.004) * SR))
        out[s:s + n] += x[:n] * env[:, None] * vel * rng.uniform(0.9, 1.1)

    for bar in bars("dark"):
        t = CHORD[bar][1]
        line = ((0, 0), (3, 2), (6, 3), (10, 2), (13, 1)) if bar % 2 else ((0, 3), (3, 2), (5, 1), (6, 2), (11, 0), (14, 1))
        for step, k in line:
            for up, vel in ((0, 1.0), (12, 0.8)):
                strike(bar, step, t[k] + up, 0.9, vel)
        strike(bar, 0, CHORD[bar][0] + 12, 7, 0.9)
    for start in (START["chorus"], START["chorus"] + 8, START["last"]):
        for bar in (start + 3, start + 7):  # where the tune holds its long note
            for step, p in ((6, 78), (7, 81), (10, 85), (11, 83), (14, 78)):
                strike(bar, step, p, 1.2, 0.9)
                strike(bar, step, p - 12, 1.2, 0.7)
    out = eq(out, ("high", 60), ("peak", 3000, 0.8, 2))
    return at_level(out + 0.35 * space(out, 2.2, 6000, 41), -23)


# ====================================================================== drums
# two bars of 16ths; lower case = quiet
KICKS = ["K.........K.....", "K..k......K..K.."]
SNARES = ["....S..s.s..S..s", "....S..s....S.s."]
HATS = ["h.oh..oh.ho.h.oh", "h.oh.ho.h.oh.ho."]


def beat():
    """The two-step: sampled kit for the bite, synthesised kick and clap for the weight."""
    K, S, H, O, C = rk.KICK, rk.SNARE, rk.HAT, rk.OPEN, rk.CRASH
    rk.hits.clear()

    def hit(bar, step, which, vel):
        rk.hit(bar, swung(step / 4) * 4, which, vel)

    for bar, part in PART.items():
        i = (bar - 1) % 2
        full = part in ("verse", "chorus", "break", "last")
        for s in range(16):
            if full:
                if KICKS[i][s] != ".": hit(bar, s, K, 120 if KICKS[i][s] == "K" else 84)
                if SNARES[i][s] == "S": hit(bar, s, S, 120)
                if SNARES[i][s] == "s": hit(bar, s, S, 42 + 8 * (s % 3))
            if full or part == "intro" and bar >= 5:
                if HATS[i][s] == "h": hit(bar, s, H, (88 if s % 4 == 0 else 62) - (18 if part == "intro" else 0))
                if HATS[i][s] == "o": hit(bar, s, O if part != "intro" and s % 8 == 2 else H, 82 if full else 62)
        if part == "dark":
            hit(bar, 0, K, 100)
            if bar % 2 == 0:
                hit(bar, 8, S, 78); hit(bar, 15, S, 34)
        if part == "rise":
            hit(bar, 0, K, 105)
            for s in range(0, 16, 2 if bar < START["rise"] + 2 else 1):
                hit(bar, s, H, 56 + 6 * (bar - START["rise"]) + (14 if s % 4 == 0 else 0))
        if part == "chorus" and bar % 8 == (START["chorus"] + 7) % 8 or bar in SILENT:
            for k, s in enumerate((8, 9, 10, 11) if bar in SILENT else (10, 11, 13, 14, 15)):
                hit(bar, s, (S, *rk.TOMS)[min(k, 4)], 84 + 7 * k)
    for name in ("verse", "chorus", "break", "last"): hit(START[name], 0, C, 112)
    hit(START["chorus"] + 8, 0, C, 108); hit(START["outro"], 0, C, 96)
    rng = np.random.default_rng(8)
    thump = lambda t: (np.sin(2 * np.pi * (50 * t + 2.3 * (1 - np.exp(-t * 48)))) * np.exp(-t * 15) * np.clip((t[-1] - t) / 0.03, 0, 1)
                       + 0.3 * eq(rng.normal(size=len(t)), ("high", 2400)) * np.exp(-t * 300))

    def clap(t):
        noise = eq(rng.normal(size=len(t)), ("high", 800), ("peak", 1500, 1, 5), ("low", 9000))
        env = sum(np.exp(-np.clip(t - d, 0, None) / 0.005) * (t >= d) for d in (0, 0.010, 0.019)) + 0.8 * np.exp(-t * 19)
        return 0.32 * noise * env + 0.45 * np.sin(2 * np.pi * (195 * t + 0.5 * (1 - np.exp(-t * 60)))) * np.exp(-t * 28)

    dry = (0.35 * rk.kit({K}) + 0.8 * rk.layer(K, thump) + 0.6 * rk.kit({S}) + 0.65 * rk.layer(S, clap)
           + 0.5 * rk.kit(set(rk.TOMS)) + 0.42 * eq(rk.kit({H, O, C}), ("high", 450)))
    room = space(eq(dry, ("high", 200)), 0.6, 7000, 21)
    return at_level(np.tanh(1.2 * (dry + 0.2 * room + 0.35 * rk.squash(dry, 0.12, 6, 0.02, 0.0006))), -13.5)


def breaks():
    """A performed, swung break cut into pieces: a hint of it in the chorus, all of it after the dark part."""
    straight = rk.hit
    rk.hit = lambda bar, step, which, vel=110: straight(bar, swung(step / 4) * 4, which, vel)
    b, l, c = START["break"], START["last"], START["chorus"]
    x = br.chopped([(c + 8, c + 15, 0.6), (b, b + 7, 2.0), (l, l + 7, 1.4)], [b + 3], seed=110)
    rk.hit = straight
    x = eq(x, ("high", 170), ("peak", 4500, 0.8, 2))
    where = np.arange(TOTAL) / (4 * BEAT * SR) + 1
    x = x * np.interp(where, [b - 0.01, b, l - 0.01, l], [0.5, 1, 1, 0.75])[:, None]
    return at_level(x, -19)


def air():
    """Noise that climbs into the drops, and a reversed cymbal into the verse and over the loop point."""
    rng, out = np.random.default_rng(61), np.zeros((TOTAL, 2))
    for bar in SILENT:
        s, e = at(bar - 1), at(bar, 3)
        t = np.linspace(0, 1, e - s)[:, None]
        noise = rng.normal(size=(e - s, 2))
        out[s:e] += (eq(noise, ("high", 500), ("low", 1800)) * (1 - t) + eq(noise, ("high", 3500)) * t) * t ** 2
    for bar in (START["verse"], START["dark"], BARS + 1):
        n = int(3 * BEAT * SR)
        e = int((bar - 1) * 4 * BEAT * SR)
        swell = eq(rng.normal(size=(n, 2)), ("high", 3000), ("low", 9000)) * np.exp(-np.arange(n)[::-1] / SR / 0.35)[:, None]
        out[e - n:e] += 0.6 * swell * np.clip(np.arange(n)[::-1] / 400, 0, 1)[:, None]
    return at_level(out, -29)


# ====================================================================== mix
PARTS = (tune, cello, solo_violin, pads, stabs, choir, chops, picked, heavy, answers, bass, piano, beat, breaks, air)


def main():
    with ProcessPoolExecutor(4) as pool:
        done = {p.__name__: j for p, j in [(p, pool.submit(p)) for p in PARTS]}
        done = {name: j.result() for name, j in done.items()}
    mix(done, *sys.argv[1:3])


def mix(done, *out):
    where = np.arange(LOOP) / (4 * BEAT * SR) + 1

    def ride(name, *points):
        """Volume by bar: (bar, gain) points joined by straight lines."""
        done[name] = done[name] * np.interp(where, *zip(*points))[:, None]

    # everything soft breathes with the kick
    low = np.convolve(np.abs(eq(done["beat"], ("low", 150))).max(1), np.ones(900) / 900, "same")
    duck = 1 - np.clip(low / np.percentile(low, 97), 0, 1)[:, None]
    for name, amount in (("pads", .45), ("bass", .4), ("heavy", .3), ("choir", .4), ("picked", .2), ("stabs", .2), ("tune", .08)):
        done[name] = done[name] * (1 - amount + amount * duck)
    # the guitar starts far away and comes closer; it steps back when the strings lead
    v, r, c, d, b, l, o = (START[n] for n in ("verse", "rise", "chorus", "dark", "break", "last", "outro"))
    opened = np.interp(where, [1, 4, v - 0.2, v, o, o + 1, BARS + 1], [0, .15, .8, 1, 1, .4, 0])[:, None]
    x = done["picked"]
    done["picked"] = x * opened + 1.3 * eq(x, ("low", 850)) * (1 - opened)
    ride("picked", (1, 1.6), (v - 0.1, 1.5), (v, 1.1), (v + 7.9, 1.1), (v + 8, 0.9), (c - 0.01, 0.9), (c, 0.6), (d, 0.6), (d + 0.01, 0.9), (b, 0.75), (o, 0.75), (o + 0.1, 1.5), (BARS + 1, 1.6))
    ride("tune", (d, 1), (b, 0.75), (l - 0.01, 0.75), (l, 1.08))
    ride("beat", (1, 0.6), (v - 0.01, 0.8), (v, 1), (b - 0.01, 1), (b, 0.85), (l - 0.01, 0.85), (l, 1))
    ride("bass", (r, 1), (r + 0.01, 0.6), (c - 0.01, 0.6), (c, 1), (d - 0.01, 1), (d, 0.7), (b - 0.01, 0.7), (b, 1))
    gate = np.ones(LOOP)
    for bar in SILENT:
        gate[at(bar, 3):at(bar + 1)] = 0.015
    gate = np.convolve(gate, np.ones(300) / 300, "same")[:, None]
    done = {name: x if name == "chops" else x * gate for name, x in done.items()}
    rk.master(done, *out)


if __name__ == "__main__":
    main()
