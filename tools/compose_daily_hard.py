"""Composes and renders the soundtrack of the harder daily level: original, C minor, 156 BPM in triplets.

Usage: python3 tools/compose_daily_hard.py out.mp3 [stems_dir]
Needs the same packages as compose_infinite_rock.py (no piano samples).

A gallop: every beat is split in three, which no other track in the game does. Palm-muted guitars
and low drums run underneath, cellos and violins duel with a lead guitar on top. Daily levels last
10-20 seconds, so it starts at full speed. The tune opens with the same three rising notes (5th,
7th, root) as the easier level's track, compose_daily_easy.py.
"""
import multiprocessing
import re
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import compose_infinite_breakcore as br
import compose_infinite_rock as rk
import compose_levels_1_10_v2 as ed
import compose_menu as menu

rk.configure(156, 72)
SR, BEAT, BARS, LOOP, TOTAL = rk.SR, rk.BEAT, rk.BARS, rk.LOOP, rk.TOTAL
br.BEAT, br.LOOP, br.TOTAL = BEAT, LOOP, TOTAL
ed.BEAT, ed.LOOP, ed.TOTAL, ed.SWING = BEAT, LOOP, TOTAL, 0.5
menu.LOOP = LOOP
eq, pan, space, at_level, unit, at = rk.eq, rk.pan, rk.space, rk.at_level, br.unit, ed.at
T, LOW_C = 1 / 3, 36

# ====================================================================== form and harmony
# (root above low C, four chord tones)
CM, AB, FM, G7 = (0, [60, 63, 67, 74]), (8, [60, 63, 68, 72]), (5, [60, 65, 68, 72]), (7, [59, 65, 67, 71])
EB, DB = (3, [58, 63, 67, 70]), (1, [61, 65, 68, 72])
RIFFING = [CM, CM, CM, CM]
THEME = [CM, AB, FM, G7, CM, EB, DB, G7]
DARK = [CM, CM, DB, DB, FM, CM, AB, G7]
FORM = [("strike", 4, RIFFING), ("riff", 8, RIFFING), ("theme", 16, THEME), ("duel", 8, THEME), ("dark", 8, DARK),
        ("build", 4, [G7]), ("last", 16, THEME), ("ride", 8, RIFFING)]
PART, CHORD, START = {}, {}, {}
for name, length, chords in FORM:
    START[name] = len(PART) + 1
    for i in range(length):
        PART[len(PART) + 1], CHORD[len(CHORD) + 1] = name, chords[i % len(chords)]
assert len(PART) == BARS
SILENT = [START[n] - 1 for n in ("theme", "last")]  # the last beat before these is cut

# one token per triplet: "0m" palm-muted, "3P" power chord, "7" single note, "-" keep ringing
RIFF = ["0P - 0m 0m 0m 0m 3P - 0m 1P - 0m", "0P - 0m 0m 0m 0m 6P - 5P 3P - 1P",
        "0P - 0m 0m 0m 0m 3P - 0m 1P - 0m", "0P - 0m 8P - 7P 6P - 5P 3P - 1P"]
UNISON = "0 1 4 5 7 8 11 12 13 12 11 8"  # C harmonic minor with a flat second, everyone together


def bars(*names):
    return [b for b in PART if PART[b] in names]


def score():
    """(beat, length, semitones above low C, kind) for guitars, bass and the kick."""
    for bar, part in PART.items():
        r = CHORD[bar][0]
        if part in ("strike", "riff", "ride"):
            text = UNISON if bar in (START["theme"] - 1, BARS) else RIFF[(bar - 1) % 4]
        elif part in ("theme", "last"):
            text = f"{r}P - {r}m {r}m {r}m {r}m {r}P - {r}m {r}m {r}P -" if part == "last" else f"{r}P - {r}m {r}m {r}P - - - {r}m {r}m {r}m {r}m"
        elif part == "duel":
            text = f"{r}P - - {r}m {r}m {r}m {r}P - {r}P {r}m {r}m {r}m"
        elif part == "build":
            text = " ".join(["7m"] * 12) if bar >= START["build"] + 2 else "7m - - 7m - - 7m - - 7m - -"
        else:
            continue
        tokens = text.split()
        assert len(tokens) == 12
        for i, tok in enumerate(tokens):
            if tok == "-":
                continue
            hold = 1
            while i + hold < 12 and tokens[i + hold] == "-":
                hold += 1
            m = re.fullmatch(r"(\d+)([mP]?)", tok)
            yield (bar - 1) * 4 + i * T, hold * T, int(m.group(1)), m.group(2)


# ====================================================================== tunes: (beat, length, pitch)
A, B = 2 * T, T
TUNE = [(0, A, 79), (A, B, 82), (1, 2, 84), (3, A, 87), (3 + A, B, 86),
        (4, 1, 84), (5, 1, 80), (6, 2, 79),
        (8, A, 80), (8 + A, B, 82), (9, 2, 84), (11, A, 89), (11 + A, B, 87),
        (12, 2, 86), (14, 1, 83), (15, 1, 79),
        (16, A, 79), (16 + A, B, 82), (17, 2, 87), (19, A, 86), (19 + A, B, 84),
        (20, 2, 82), (22, 1, 79), (23, 1, 75),
        (24, A, 77), (24 + A, B, 80), (25, 2, 85), (27, A, 84), (27 + A, B, 80)]
HALF, FULL = [(28, 2.75, 83), (31, 1, 79)], [(28, 1, 83), (29, 1, 86), (30, 2, 91)]
NIGHT = [(0, 3, 72), (3, 1, 75), (4, 2, 74), (6, 2, 67), (8, 3, 73), (11, 1, 77), (12, 2, 80), (14, 2, 77),
         (16, 3, 77), (19, 1, 80), (20, 2, 79), (22, 2, 75), (24, 3, 84), (27, 1, 80), (28, 3, 83)]


def placed(notes, bar, up=0):
    return [((bar - 1) * 4 + b, n, p + up) for b, n, p in notes]


def theme(name, up=0):
    return placed(TUNE + HALF, START[name], up) + placed(TUNE + FULL, START[name] + 8, up)


# ====================================================================== guitars and bass


def rhythm(seed):
    voices = [rk.Voice(seed + k, 0.003) for k in range(3)]
    for beat, length, off, kind in score():
        chord = (0, 6, 12) if kind == "P" and off == 6 else (0, 7, 12) if kind == "P" else (0,)
        for k, up in enumerate(chord):
            voices[k].add(beat + k * 0.006, length * (0.6 if kind == "m" else 0.95), LOW_C + off + up,
                          0.9 if kind == "m" else 1.0, kind == "m", vib=False)
        for k in range(len(chord), 3):  # the other strings are stopped by the hand
            voices[k].add(beat, 0.02, LOW_C + 7 * k, 0.0, True)
    return sum(v.render() for v in voices)


def rhythm_left():
    return at_level(pan(rk.amp(rhythm(100), 18), -0.88), -20.5)


def rhythm_right():
    return at_level(pan(rk.amp(rhythm(200), 15, mids=1.5, dark=4700), 0.88), -20.5)


def bass():
    v = rk.Voice(900, 0.002)
    for beat, length, off, kind in score():
        v.add(beat, length * 0.95, LOW_C - 12 + (off if off < 12 else off - 12), 1.0 if kind == "P" else 0.85, vib=False)
    for bar in bars("dark"):
        v.add((bar - 1) * 4, 3.9, LOW_C - 12 + CHORD[bar][0], 0.8, vib=False)
    x = v.render()
    x /= np.percentile(np.abs(x), 99)
    grit = eq(np.tanh(8 * eq(x, ("high", 250))), ("high", 280), ("peak", 900, 0.8, 3), ("low", 3000))
    return at_level(rk.squash(pan(eq(np.tanh(1.8 * x), ("high", 30), ("low", 300)) + 0.28 * grit, 0), 0.25, 4, 0.01, 0.0002), -18.5)


def arpeggio(tones, count, start=0):
    """Climbs and falls through a chord over two octaves."""
    ladder = [p + o for o in (12, 24) for p in sorted({t % 12 + 60 for t in tones})]
    path = ladder + ladder[-2:0:-1]
    return [path[(start + i) % len(path)] for i in range(count)]


HARMONIC = [0, 2, 3, 5, 7, 8, 11]


def scale(start, count, way):
    """Groups of three that keep stepping on: 123 234 345 ..."""
    ladder = [o * 12 + s for o in range(11) for s in HARMONIC]
    k = min(range(len(ladder)), key=lambda i: abs(ladder[i] - start))
    return [ladder[k + way * (i // 3 + i % 3)] for i in range(count)]


def lead():
    """Fast answers at the end of each phrase, half of the duel, and a harmony under the last theme."""
    v = rk.Voice(500, 0.0025)

    def run(bar, beat, pitches, per_beat=6):
        for i, p in enumerate(pitches):
            v.add((bar - 1) * 4 + beat + i / per_beat, 1 / per_beat, p, 1.0, leg=i % 3 != 0)

    def hold(bar, beat, length, p, bend=2, **o):
        v.add((bar - 1) * 4 + beat, length, p, 1.0, bend=bend, **o)

    s = START["strike"]
    hold(s + 1, 2, 2, 79, 1); hold(s + 3, 0, 1.9, 84, 2, fall=5)
    r = START["riff"]
    run(r + 1, 2, scale(84, 12, -1)); hold(r + 3, 2, 2, 79, 1)
    run(r + 5, 2, scale(72, 12, 1)); hold(r + 6, 0, 3, 91, 1, fall=7)
    for name in ("theme", "last"):
        for bar in (START[name] + 3, START[name] + 11):
            run(bar, 1, arpeggio(G7[1], 12))
    d = START["duel"]  # the guitar takes bars 1, 3, 5 and 7; the violins answer in between
    run(d, 0, arpeggio(CM[1][:3], 24))
    run(d + 2, 0, scale(77, 18, 1)); hold(d + 2, 3, 1, 92, 1)
    run(d + 4, 0, [84, 87, 91, 87, 84, 79] * 4)
    run(d + 6, 0, scale(97, 12, -1) + arpeggio(DB[1], 12))
    run(d + 7, 0, [83, 86, 89, 86, 83, 79] * 2); hold(d + 7, 2, 1.9, 91, 1, fall=12)
    for beat, length, p in placed(TUNE + FULL, START["last"] + 8, -12):  # shadows the tune an octave down
        v.add(beat, length * 0.98, p, 0.9, bend=1 if length >= 2 else 0)
    e = START["ride"]
    hold(e, 0, 3, 84, 2); run(e + 1, 2, scale(84, 12, -1)); hold(e + 3, 2, 2, 79, 1)
    run(e + 5, 0, arpeggio(CM[1][:3], 24)); hold(e + 6, 0, 3, 91, 1, fall=7)
    x = rk.amp(v.render(), 22, mids=4, dark=5600)
    return at_level(rk.echo(x, A, 0.26) + 0.22 * space(x, 1.6, 5000, 11), -19.5)


# ====================================================================== strings, brass and voices


def violins():
    """The tune in octaves, and the other half of the duel."""
    how = dict(attack=0.045, release=0.12, glide=0.035, vibrato=22, late=0.008)
    out = np.zeros((TOTAL, 2))
    out += ed.bowed(theme("theme"), 21, 7, 0.45, -0.1, soft=0.955, **how) + ed.bowed(theme("last"), 22, 8, 0.5, -0.1, soft=0.965, **how)
    for k, name in enumerate(("theme", "last")):
        out += 0.85 * ed.bowed(theme(name, -12), 31 + k, 5, 0.35, 0.25, soft=0.95, big=0.8, **how)
    d, quick = START["duel"], []
    for bar, line in ((d + 1, arpeggio(AB[1], 12)), (d + 3, scale(95, 12, -1)), (d + 5, arpeggio(EB[1], 12))):
        quick += [((bar - 1) * 4 + i * T, T, p) for i, p in enumerate(line)]
    out += 1.1 * ed.bowed(quick, 41, 5, 0.4, -0.2, attack=0.02, release=0.05, glide=0.012, vibrato=8, late=0.003, soft=0.965)
    out = np.tanh(1.6 * out / np.percentile(np.abs(out), 99.7))
    out = eq(out, ("high", 190), ("peak", 420, 0.8, -2), ("peak", 2000, 0.8, 3.5), ("peak", 3300, 0.9, 3), ("low", 9000))
    return at_level(out + 0.38 * space(out, 1.9, 6000, 15), -17.5)


def solo_violin():
    how = dict(attack=0.14, release=0.3, glide=0.11, vibrato=26, soft=0.955)
    out = ed.bowed(placed(NIGHT, START["dark"]), 61, 1, 0, -0.15, **how) + 0.6 * ed.bowed(placed(NIGHT, START["dark"], -12), 62, 2, 0.1, 0.25, big=0.65, **how)
    out = eq(unit(out), ("high", 120), ("peak", 2400, 0.8, 3))
    return at_level(out + 0.75 * space(out, 3.0, 5000, 17), -19)


def cellos():
    """Short bowed triplets that never stop: the engine of the track."""
    out, cache = np.zeros((TOTAL, 2)), {}
    rng = np.random.default_rng(81)
    pattern = [0, 0, 7, 0, 3, 2, 0, 0, 7, 8, 7, 5]
    for bar, part in PART.items():
        r, tones = CHORD[bar]
        base = 48 + (r if r < 6 else r - 12)
        for i in range(12):
            if part in ("strike", "riff", "ride"):
                p = 48 + pattern[i] + (12 if bar % 4 == 0 and i > 5 else 0)
            elif part in ("dark", "build") and bar < START["dark"] + 4:
                if i % 3: continue
                p = base
            else:  # root, then the chord tones above it, in groups of three
                fit = sorted({(t - base) % 12 for t in tones})
                p = base + (0 if i % 3 == 0 else fit[-1] if i % 3 == 1 else fit[1])
            loud = (1.0 if i % 3 == 0 else 0.68) * rng.uniform(.9, 1.08)
            for octave, seed, weight in ((0, 83, 1.0), (12, 85, 0.55)):
                key = p + octave, seed + int(rng.integers(2))
                if key not in cache:
                    x = menu.section([(0, 0.075, key[0], 1.0, None)], key[1], 3, 0.3, 0.3 if octave == 0 else -0.35, attack=0.010,
                                     release=0.09, vibrato=0, soft=0.955, late=0, big=0.65 if octave == 0 else 0.85).T
                    cache[key] = x[:int(0.4 * SR)]
                s = at(bar, i * T)
                out[s:s + len(cache[key])] += cache[key] * loud * weight
    out = eq(np.tanh(1.6 * unit(out)), ("high", 90), ("peak", 1700, 0.8, 4), ("low", 7000))
    return at_level(out + 0.25 * space(out, 1.2, 5000, 18), -21)


def pads():
    out = np.zeros((TOTAL, 2))
    loud = {"strike": 0, "riff": 0, "theme": 0.8, "duel": 0.7, "dark": 0.8, "build": 0.8, "last": 1, "ride": 0.35}
    for voice in range(4):
        line = [((b - 1) * 4 * BEAT, 4 * BEAT, CHORD[b][1][voice], loud[PART[b]], 0.07) for b in range(START["theme"], BARS + 1)]
        out[:LOOP] += menu.section(line, 71 + voice, 4, 0.4, (-0.5, 0.4, -0.15, 0.25)[voice], attack=0.25, release=0.4,
                                   vibrato=13, big=0.85, soft=0.93).T
    out = eq(out, ("high", 190), ("low", 5000))
    return at_level(out + 0.5 * space(out, 2.4, 4500, 7), -24.5)


def brass():
    """Trumpets and an octave below: hits with the guitars, and a counter-line in the second half of each theme."""
    notes = []
    for bar in bars("strike", "riff", "ride"):
        if bar % 4 == 0 and bar not in (START["theme"] - 1, BARS):
            notes += placed([(1, .6, 80), (5 * T, .3, 79), (2, .6, 78), (8 * T, .3, 77), (3, .6, 75), (11 * T, .3, 73)], bar)
    counter = [(1 + T, T, 67), (1 + A, T, 72), (2, 1, 75), (6, .6, 72), (6 + A, T, 75), (7, .9, 72), (9 + T, T, 72), (9 + A, T, 77), (10, 1, 80),
               (13, .6, 79), (13 + A, T, 77), (14, 1.8, 74), (17 + T, T, 75), (17 + A, T, 79), (18, 1, 84), (21, .6, 79), (21 + A, T, 82), (22, 1.8, 87),
               (25 + T, T, 77), (25 + A, T, 80), (26, 1, 85), (28, 1, 79), (29, 1, 83), (30, 1.8, 86)]
    notes += placed(counter, START["theme"] + 8) + placed(counter, START["last"]) + placed(counter, START["last"] + 8)
    x = unit(br.section(notes, 40)) + 0.6 * unit(br.section([(b, n, p - 12) for b, n, p in notes], 60, 2))
    x = np.tanh(1.7 * eq(x, ("high", 150), ("peak", 2400, 0.8, 2), ("low", 8000)))
    return at_level(x + 0.4 * space(x, 1.8, 4800, 31), -21)


def choir():
    """Low held voices in the dark part and the build, open ones behind the last theme."""
    out = np.zeros((TOTAL, 2))
    for voice in range(3):
        for wood, parts, up, loud in ((ed.OOH, ("dark", "build"), -12 if voice < 2 else 0, 1.0), (ed.AH, ("last",), 0, 0.8)):
            notes = [((b - 1) * 4 * BEAT, 4 * BEAT, CHORD[b][1][voice] + up, loud) for b in bars(*parts)]
            for k in range(3):
                out += pan(ed.sung(notes, wood, 90 + voice * 5 + k + up, 0.2, 0.4), -0.8 + 0.8 * k + 0.05 * voice)
    out = eq(out, ("high", 130), ("low", 4500))
    return at_level(out + 0.8 * space(out, 2.8, 4000, 19), -23)


# ====================================================================== drums


def drums():
    """Double-kick gallop, a half-time version of it in the themes, and big low drums."""
    K, S, H, O, C, C2, R = rk.KICK, rk.SNARE, rk.HAT, rk.OPEN, rk.CRASH, rk.CRASH2, rk.RIDE
    rk.hits.clear()

    def hit(bar, i, which, vel=110):
        rk.hits.append(((bar - 1) * 4 + i * T, which, vel))

    low = []  # the big drums: (bar, triplet, loudness)
    gallop, half = "K.kK.kK.kK.k", "K.kK....kK.k"
    for bar, part in PART.items():
        last_bar = bar + 1 in START.values() or bar == BARS
        for i in range(12):
            if part in ("strike", "riff", "ride", "duel", "last", "theme"):
                kicks = half if part == "theme" and bar < START["theme"] + 8 else gallop
                if part == "duel": kicks = "K.kkk.K.kkkk" if bar % 2 else "K.kK.kK.kkkk"
                if kicks[i] != ".": hit(bar, i, K, 120 if kicks[i] == "K" else 96)
                backbeat = (6,) if kicks == half else (3, 9)
                if i in backbeat and not (last_bar and i == 9): hit(bar, i, S, 120)
                if i in (5, 11) and part != "strike": hit(bar, i, S, 44)
                if i % 3 != 1:
                    hit(bar, i, (R if part in ("last", "duel") else O if part in ("strike", "theme") and i % 6 == 0 else H), 96 if i % 3 == 0 else 66)
                if part in ("strike", "ride") and i in (0, 6, 9): low.append((bar, i, .9))
            elif part == "dark":
                if i in (0, 2): hit(bar, i, K, 100 if i == 0 else 70)
                if i in (0, 2, 6) or bar % 2 == 0 and i in (9, 10, 11): low.append((bar, i, .8 if i in (0, 6) else .5))
                if i % 3 == 2: hit(bar, i, H, 46)
        if part == "build":
            step = bar - START["build"]
            for i in range(12):
                if i % (3 if step == 0 else 1) == 0: hit(bar, i, S, 52 + 14 * step + (12 if i % 3 == 0 else 0))
                if i % 3 == 0: hit(bar, i, K, 100); low.append((bar, i, .6 + .1 * step))
        if last_bar and bar != START["dark"] - 1:
            stop = 9 if bar in SILENT else 12
            for k, i in enumerate(range(stop - 6, stop)):
                hit(bar, i, (S, S, *rk.TOMS)[k], 96 + 4 * k); low.append((bar, i, .4 + .08 * k))
    for name in START: hit(START[name], 0, C, 118)
    for bar in (START["theme"] + 8, START["last"] + 8, START["riff"] + 4, START["duel"] + 4): hit(bar, 0, C2, 112)
    rng = np.random.default_rng(8)
    thump = lambda t: (np.sin(2 * np.pi * (56 * t + 2.2 * (1 - np.exp(-t * 60)))) * np.exp(-t * 24) * np.clip((t[-1] - t) / 0.03, 0, 1)
                       + 0.45 * eq(rng.normal(size=len(t)), ("high", 2800)) * np.exp(-t * 280))
    crack = lambda t: (0.5 * np.sin(2 * np.pi * (185 * t + 0.5 * (1 - np.exp(-t * 60)))) * np.exp(-t * 26)
                       + 0.42 * eq(rng.normal(size=len(t)), ("high", 900), ("low", 9000)) * np.exp(-t * 20))
    big = np.zeros(TOTAL)
    t = np.arange(int(0.9 * SR)) / SR
    for bar, i, loud in low:
        skin = np.sin(2 * np.pi * (71 * t + 1.1 * (1 - np.exp(-t * 30)))) * np.exp(-t * 7) + 0.4 * np.sin(2 * np.pi * 113 * t) * np.exp(-t * 13)
        skin += 0.35 * eq(rng.normal(size=len(t)), ("high", 200), ("low", 1600)) * np.exp(-t * 45)
        s = at(bar, i * T)
        big[s:s + len(t)] += (skin * loud * np.clip((t[-1] - t) / 0.05, 0, 1))[:TOTAL - s]
    big = np.tanh(1.3 * big)
    dry = (0.5 * rk.kit({K}) + 0.6 * rk.layer(K, thump) + 0.72 * rk.kit({S}) + 0.5 * rk.layer(S, crack) + 0.7 * rk.kit(set(rk.TOMS))
           + 0.34 * eq(rk.kit({H, O, C, C2, R}), ("high", 400)) + 0.42 * (pan(big, 0) + 0.8 * space(big, 1.8, 3000, 22)))
    d, e = at(START["duel"] + 3), at(START["dark"])
    dry[d:e] = 0.35 * dry[d:e] + 0.75 * chopped(dry[d:e])
    room = space(eq(dry, ("high", 200)), 0.8, 6500, 21)
    return at_level(np.tanh(1.15 * (dry + 0.25 * room + 0.5 * rk.squash(dry, 0.12, 7, 0.02, 0.0006))), -14.5)


def chopped(x):
    """Cuts a stretch of drums into triplets and reorders, repeats and re-pitches them."""
    rng, out = np.random.default_rng(1700), np.zeros_like(x)
    grid = (np.arange(int(round(len(x) / (BEAT * SR) * 3)) + 1) * BEAT * T * SR).astype(int).clip(0, len(x))
    for k in range(len(grid) - 1):
        s, n = grid[k], grid[k + 1] - grid[k]
        beat, place = k // 12 * 12, k % 12
        if place in (3, 9): src = beat + int(rng.choice([3, 9]))
        elif place == 0: src = beat
        else: src = beat + (int(rng.integers(12)) if rng.random() < 0.5 else place)
        pieces = int(rng.choice([2, 3, 4])) if rng.random() < 0.2 and place else 1
        speed = 2 ** (float(rng.choice([0, 0, 0, 3, 5, -4])) / 12)
        for j in range(pieces):
            m = n // pieces
            pos = np.arange(m) * speed + grid[min(src, len(grid) - 2)]
            pos = pos[pos < len(x) - 1]
            seg = np.stack([np.interp(pos, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
            seg[:60] *= np.linspace(0, 1, 60)[:, None]
            seg[-90:] *= np.linspace(1, 0, 90)[:, None]
            out[s + j * m:s + j * m + len(seg)] += seg * (0.75 + 0.25 * (j + 1) / pieces)
    return out


def air():
    """Noise that climbs into the drops and reversed cymbals into the riff, the dark part and the loop point."""
    rng, out = np.random.default_rng(61), np.zeros((TOTAL, 2))
    for bar, length in ((START["theme"] - 1, 1), (START["last"] - 1, 3)):
        s, e = at(bar - length + 1), at(bar, 3)
        t = np.linspace(0, 1, e - s)[:, None]
        noise = rng.normal(size=(e - s, 2))
        out[s:e] += (eq(noise, ("high", 500), ("low", 1800)) * (1 - t) + eq(noise, ("high", 3500)) * t) * t ** 2
    for bar in (START["riff"], START["dark"], START["ride"], BARS + 1):
        n = int(2 * BEAT * SR)
        e = int((bar - 1) * 4 * BEAT * SR)
        back = np.arange(n)[::-1]
        out[e - n:e] += 0.6 * eq(rng.normal(size=(n, 2)), ("high", 3000), ("low", 9000)) * (np.exp(-back / SR / 0.3) * np.clip(back / 400, 0, 1))[:, None]
    return at_level(out, -29)


# ====================================================================== mix
PARTS = (violins, cellos, rhythm_left, rhythm_right, lead, drums, choir, pads, brass, bass, solo_violin, air)


def main():
    with ProcessPoolExecutor(4, multiprocessing.get_context("fork")) as pool:
        jobs = {p.__name__: pool.submit(p) for p in PARTS}
        done = {name: j.result() for name, j in jobs.items()}
    where = np.arange(LOOP) / (4 * BEAT * SR) + 1
    low = np.convolve(np.abs(eq(done["drums"], ("low", 150))).max(1), np.ones(900) / 900, "same")
    duck = 1 - np.clip(low / np.percentile(low, 97), 0, 1)[:, None]
    for name, amount in (("pads", .4), ("bass", .35), ("choir", .3), ("rhythm_left", .15), ("rhythm_right", .15)):
        done[name] = done[name] * (1 - amount + amount * duck)

    def ride(name, *points):
        """Volume by bar: (bar, gain) points joined by straight lines."""
        done[name] = done[name] * np.interp(where, *zip(*points))[:, None]

    th, du, da, bu, la, ri = (START[n] for n in ("theme", "duel", "dark", "build", "last", "ride"))
    for side in ("rhythm_left", "rhythm_right"):
        ride(side, (th - .01, 1.15), (th, .85), (du - .01, .85), (du, .95), (bu, .6), (la - .01, .9), (la, .9), (ri - .01, .9), (ri, 1.15))
    ride("cellos", (th - .01, 1.1), (th, .85), (da - .01, .8), (da, 1.05), (la - .01, 1.2), (la, .8), (ri, .8), (ri + .01, 1.1))
    ride("drums", (da - .01, 1), (da, .8), (bu, .75), (la - .01, .95), (la, 1.03))
    gate = np.ones(LOOP)
    for bar in SILENT:
        gate[at(bar, 3):at(bar + 1)] = 0.015
    gate = np.convolve(gate, np.ones(300) / 300, "same")[:, None]
    rk.master({name: x * gate for name, x in done.items()}, *sys.argv[1:3])


if __name__ == "__main__":
    main()
