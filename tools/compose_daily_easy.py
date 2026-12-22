"""Composes and renders the soundtrack of the easier daily level: original, F# minor, 112 BPM.

Usage: python3 tools/compose_daily_easy.py out.mp3 [stems_dir]
Needs the same packages as compose_infinite_rock.py (no piano samples).

Late-night funk: a slap bass line, wah guitar, electric piano, a muted trumpet, and a chorus for
trumpets and strings. Daily levels last 10-20 seconds, so the groove is there from the first beat
instead of after a long intro. The tune opens with the same three rising notes (5th, 7th, root)
as the harder level's track, compose_daily_hard.py, so the two belong together.
"""
import multiprocessing
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from numba import njit

import compose_infinite_breakcore as br
import compose_infinite_rock as rk
import compose_levels_1_10_v2 as ed
import compose_menu as menu

rk.configure(112, 48)
SR, BEAT, BARS, LOOP, TOTAL = rk.SR, rk.BEAT, rk.BARS, rk.LOOP, rk.TOTAL
br.BEAT, br.LOOP, br.TOTAL = BEAT, LOOP, TOTAL
ed.BEAT, ed.LOOP, ed.TOTAL, ed.SWING = BEAT, LOOP, TOTAL, 0.57
menu.LOOP = LOOP
eq, pan, space, at_level, unit, swung, at, hz = rk.eq, rk.pan, rk.space, rk.at_level, br.unit, ed.swung, ed.at, ed.hz

# ====================================================================== form and harmony
# (bass root, four chord tones)
FSM, B13 = (30, [57, 61, 64, 68]), (35, [57, 61, 63, 68])
DMA, CS7 = (38, [57, 61, 64, 66]), (37, [53, 59, 64, 68])
E13, CSM = (28, [56, 61, 62, 66]), (37, [56, 59, 63, 64])
BM9, GMA, EM9 = (35, [57, 61, 62, 66]), (31, [54, 59, 61, 66]), (28, [55, 59, 62, 66])
VERSE = [FSM, FSM, B13, B13, DMA, CS7, FSM, CS7]
CHORUS = [DMA, E13, CSM, FSM, BM9, CS7, FSM, FSM]
DARK = [GMA, GMA, FSM, FSM, EM9, GMA, BM9, CS7]
FORM = [("groove", 4, [FSM, FSM, B13, CS7]), ("verse", 8, VERSE), ("chorus", 8, CHORUS), ("riff", 4, [FSM, FSM, B13, CS7]),
        ("dark", 8, DARK), ("solo", 8, VERSE), ("last", 8, CHORUS)]
PART, CHORD, START = {}, {}, {}
for name, length, chords in FORM:
    START[name] = len(PART) + 1
    for i in range(length):
        PART[len(PART) + 1], CHORD[len(CHORD) + 1] = name, chords[i]
assert len(PART) == BARS
SILENT = [START[n] - 1 for n in ("chorus", "solo", "last")]  # the last beat before these is cut


def bars(*names):
    return [b for b in PART if PART[b] in names]


# ====================================================================== tunes: (beat, length, pitch)
MUTED = [(1.5, .5, 73), (2, .5, 76), (2.5, 1.5, 78), (4.5, .5, 76), (5, .5, 73), (5.5, .75, 71), (6.5, 1.25, 69),
         (9.5, .5, 73), (10, .5, 76), (10.5, 1.5, 80), (12.5, .5, 78), (13, .5, 76), (13.5, 2, 75),
         (17, .5, 73), (17.5, .5, 76), (18, 1.75, 78), (20, 1, 77), (21, .5, 76), (21.5, 1.25, 71), (23.5, .5, 71), (24, 3, 73)]
HOOK = [(.5, .5, 73), (1, .5, 76), (1.5, 1, 78), (2.5, .5, 81), (3, 1, 78),
        (4.5, .5, 80), (5, 1.5, 78), (6.5, .5, 76), (7, 1, 71),
        (8.5, .5, 71), (9, .5, 73), (9.5, 1, 76), (10.5, .5, 80), (11, 1, 76), (12, 2.5, 73), (14.5, .5, 71), (15, .5, 69), (15.5, 1, 71),
        (16.5, .5, 73), (17, .5, 74), (17.5, 1.5, 78), (19, .5, 76), (19.5, .5, 74),
        (20, 1, 77), (21, .5, 80), (21.5, 1.5, 83), (23, .5, 80), (23.5, .5, 77), (24, 3.5, 78)]
NIGHT = [(0, 3, 78), (3, 1, 76), (4, 2.5, 73), (6.5, .5, 71), (7, 1, 73), (8, 3, 76), (11, 1, 73), (12, 3.5, 69),
         (16, 2, 71), (18, 1, 74), (19, 1, 78), (20, 3, 83), (23, 1, 81), (24, 2.5, 78), (26.5, .5, 76), (27, 1, 74), (28, 2.75, 77)]


def placed(notes, bar, up=0):
    return [((bar - 1) * 4 + b, n, p + up) for b, n, p in notes]


def swing(notes):
    return [(swung(b), swung(b + n) - swung(b), p) for b, n, p in notes]


# ====================================================================== rhythm section
SLAP = [[(0, 2, 0), (3, 1, 12), (4, 1, -99), (6, 1.5, 10), (8, 1, 0), (10, 1, 7), (11, 1, 10), (14, 1.5, 12)],
        [(0, 2, 0), (3, 1, 12), (6, 1, 0), (7, 1, 12), (9, 1, -99), (10, 2, 7), (13, 1, 10), (14, 1, 7), (15, 1, 5)]]


def bass():
    """Slapped and popped electric bass; -99 is a dead, percussive note."""
    v = rk.Voice(900, 0.002)
    for bar, part in PART.items():
        root = CHORD[bar][0]
        if part == "dark":
            v.add((bar - 1) * 4, 3.4, root, 0.8, vib=False)
            if bar % 2 == 0:
                v.add((bar - 1) * 4 + 3.5, 0.45, root + 12, 0.7, vib=False)
            continue
        third_bar = CHORD[bar] in (CS7, B13)
        for step, n, up in SLAP[(bar - 1) % 2]:
            if up == -99:
                v.add((bar - 1) * 4 + swung(step / 4), 0.1, root + 12, 0.8, True)
                continue
            if up == 5 and third_bar:
                up = 4
            if CHORD[bar] == DMA and up == 10:
                up = 9
            v.add((bar - 1) * 4 + swung(step / 4), n / 4 * 0.85, root + up, 1.0 if step == 0 or up >= 10 else 0.8, vib=False)
    x = unit(v.render())
    body = eq(np.tanh(2.4 * x), ("high", 38), ("low", 900))
    snap = eq(np.tanh(5 * eq(x, ("high", 700))), ("peak", 2200, 0.8, 4), ("low", 5200))
    return at_level(pan(rk.squash((body + 0.3 * snap)[:, None], 0.3, 3, 0.01, 0.0003)[:, 0], 0), -17.5)


@njit(cache=True)
def sweep(x, centre, q):
    """A resonant band-pass whose centre moves: the wah pedal."""
    out, lo, band = np.empty(len(x)), 0.0, 0.0
    for i in range(len(x)):
        g = np.tan(np.pi * centre[i] / 44100)
        h = (x[i] - (1 / q + g) * band - lo) / (1 + g / q + g * g)
        b = g * h + band
        l = g * b + lo
        band, lo = g * h + b, g * b + l
        out[i] = b
    return out


def wah():
    """Scratched chords on the 16ths through a wah pedal that opens on the accents."""
    voices = [rk.Voice(600 + k, 0.003) for k in range(3)]
    foot = np.zeros(TOTAL)
    pattern = ["x.xOx.xxO.x.Oxx.", "x.xOx.O.x.xOx.Ox"]
    for bar in bars("groove", "verse", "chorus", "riff", "solo", "last"):
        for step, c in enumerate(pattern[(bar - 1) % 2]):
            if c == ".":
                continue
            beat = (bar - 1) * 4 + swung(step / 4)
            for k, p in enumerate(CHORD[bar][1][1:]):
                voices[k].add(beat + k * 0.012, 0.2 if c == "O" else 0.06, p, 1.0 if c == "O" else 0.55, c == "x", vib=False)
            s = int(beat * BEAT * SR)
            n = int(0.3 * SR)
            t = np.arange(n) / SR
            foot[s:s + n] = np.maximum(foot[s:s + n], (1.0 if c == "O" else 0.3) * np.minimum(1, t / 0.04) * np.exp(-t / 0.11))
    x = np.tanh(2.5 * unit(sum(v.render() for v in voices)))
    x = 0.25 * x + sweep(x, 480 * 2 ** (2.1 * foot), 3.2)
    x = eq(x, ("high", 300), ("low", 5500))
    return at_level(pan(x, -0.55) + 0.15 * space(x, 0.8, 5000, 3), -24.5)


def keys():
    """Electric piano: syncopated chords, and slow rolled ones in the quiet part."""
    rng, x = np.random.default_rng(5), np.zeros(LOOP)

    def strike(bar, step, sixteenths, pitches, vel, roll=0.0):
        for i, p in enumerate(pitches):
            tone = menu.tine(p, sixteenths * BEAT / 4, vel * rng.uniform(.92, 1.06), rng)
            menu.put(x, tone, at(bar, step / 4) / SR + roll * i + abs(rng.normal(0, .004)))

    for bar, part in PART.items():
        t = CHORD[bar][1]
        if part == "dark":
            strike(bar, 0, 14, [CHORD[bar][0] + 12] + t, .55, 0.05)
            strike(bar, 10, 5, [t[3] + 12, t[2] + 12], .4, 0.09)
        else:
            for step, n, vel in ((0, 3, .62), (6, 1.2, .5), (11, 3, .56)) if bar % 2 else ((3, 1.2, .55), (6, 4, .6), (14, 1.5, .5)):
                strike(bar, step, n, t, vel)
    sway = np.sin(2 * np.pi * np.arange(LOOP) / LOOP * 420) * .35
    wide = np.stack([x * (1 + sway), x * (1 - sway)], 1)
    wide = np.concatenate([wide, np.zeros((TOTAL - LOOP, 2))])
    return at_level(wide + 0.25 * space(wide, 1.8, 5000, 4), -22.5)


KICKS = ["K..k..K...K..k..", "K.....K..kK....."]
SNARES = ["....S..s.s..S..s", ".s..S..s..s.S.s."]
HATS = ["h.hhh.ohh.hhh.hh", "h.hhh.hhh.ohh.ho"]


def drums():
    """A dry, close funk kit with quiet in-between snare hits, congas and a shaker."""
    K, S, H, O, C = rk.KICK, rk.SNARE, rk.HAT, rk.OPEN, rk.CRASH
    CONGA, SHAKER, TAMB = (62, 63, 64), 70, 54
    rk.hits.clear()

    def hit(bar, step, which, vel):
        rk.hit(bar, swung(step / 4) * 4, which, vel)

    for bar, part in PART.items():
        i, quiet = (bar - 1) % 2, part == "dark"
        for s in range(16):
            if not quiet:
                if KICKS[i][s] != ".": hit(bar, s, K, 118 if KICKS[i][s] == "K" else 88)
                if SNARES[i][s] != ".": hit(bar, s, S, 116 if SNARES[i][s] == "S" else 38 + 7 * (s % 3))
                if HATS[i][s] != ".": hit(bar, s, O if HATS[i][s] == "o" else H, 90 if s % 4 == 0 else 64)
                if part in ("chorus", "last") and s % 4 == 2: hit(bar, s, TAMB, 74)
            hit(bar, s, SHAKER, (74, 38, 58, 42)[s % 4])
        for s, k, vel in ((2, 0, 70), (3, 0, 52), (6, 1, 88), (10, 0, 66), (11, 2, 86), (14, 1, 82), (15, 1, 64)):
            if part in ("riff", "dark", "solo", "last") and not (quiet and s in (3, 15)):
                hit(bar, s, CONGA[k], vel)
        if quiet:
            hit(bar, 0, K, 92); hit(bar, 12, 37, 78)  # rim click
            if bar >= START["dark"] + 6:
                for s in range(0, 12, 2 if bar < START["dark"] + 7 else 1): hit(bar, s, S, 40 + 5 * s)
        if bar in (START["riff"] - 1, START["riff"] + 3, START["chorus"] - 1, START["last"] - 1, BARS):
            for k, s in enumerate((8, 9, 11) if bar in SILENT else (10, 11, 13, 14, 15)):
                hit(bar, s, (S, S, *rk.TOMS)[k], 88 + 7 * k)
    for name in START: hit(START[name], 0, C, 90 if name in ("groove", "dark") else 110)
    rng = np.random.default_rng(8)
    thump = lambda t: (np.sin(2 * np.pi * (54 * t + 1.7 * (1 - np.exp(-t * 55)))) * np.exp(-t * 19) * np.clip((t[-1] - t) / 0.03, 0, 1)
                       + 0.3 * eq(rng.normal(size=len(t)), ("high", 2400)) * np.exp(-t * 300))
    crack = lambda t: (0.5 * np.sin(2 * np.pi * (205 * t + 0.4 * (1 - np.exp(-t * 60)))) * np.exp(-t * 32)
                       + 0.42 * eq(rng.normal(size=len(t)), ("high", 1100), ("low", 9500)) * np.exp(-t * 26))
    dry = (0.45 * rk.kit({K}) + 0.65 * rk.layer(K, thump) + 0.7 * rk.kit({S, 37}) + 0.5 * rk.layer(S, crack) + 0.5 * rk.kit(set(rk.TOMS))
           + 0.36 * eq(rk.kit({H, O, C}), ("high", 450)) + 0.34 * pan(rk.kit(set(CONGA)).mean(1), 0.45)
           + 0.16 * pan(rk.kit({SHAKER, TAMB}).mean(1), -0.4))
    return at_level(np.tanh(1.2 * (dry + 0.14 * space(eq(dry, ("high", 250)), 0.45, 7000, 21) + 0.3 * rk.squash(dry, 0.12, 6, 0.02, 0.0006))), -14)


# ====================================================================== tunes


def muted():
    """One trumpet with a mute, playing the verse close to the microphone."""
    x = br.trumpet(swing(placed(MUTED, START["verse"])), 40)
    lone = [(b, .5, p) for b, p in ((2.5, 85), (3, 83), (3.5, 80), (6.5, 81), (7, 80), (7.5, 76), (10.5, 80), (11, 83), (11.5, 87))]
    x = x + 0.8 * br.trumpet(swing(placed(lone, START["riff"])), 41)
    x = np.tanh(2 * eq(unit(x), ("high", 480), ("peak", 1700, 1.4, 8), ("peak", 900, 1.2, -5), ("low", 6500)))
    return at_level(rk.echo(x, 0.75, 0.25) + 0.35 * space(x, 1.8, 5000, 30), -18.5)


def brass():
    """The chorus tune on three trumpets, with a second line below it the last time."""
    first, last = placed(HOOK, START["chorus"]), placed(HOOK, START["last"])

    def under(beat, p):
        """The nearest chord note at least a third below."""
        tones = {t % 12 for t in CHORD[int(beat // 4) + 1][1]}
        return next(q for q in range(p - 3, p - 12, -1) if q % 12 in tones)

    x = unit(br.section(swing(first + last), 50)) + 0.55 * unit(br.section(swing([(b, n, under(b, p)) for b, n, p in last]), 60, 2))
    hits = []
    for name in ("riff", "solo"):
        for bar in range(START[name] + 1, START[name] + (4 if name == "riff" else 8), 2):
            for step in (3, 6):
                hits += [((bar - 1) * 4 + step / 4, 0.22, p + 12) for p in CHORD[bar][1][1:]]
    stab = sum(br.trumpet(swing(hits[k::3]), 70 + k) for k in range(3))
    x = x + 1.1 * pan(unit(stab), 0.3)
    x = np.tanh(1.5 * eq(x, ("high", 170), ("peak", 2600, 0.8, 2), ("low", 8500)))
    return at_level(x + 0.3 * space(x, 1.5, 5000, 31), -18.5)


def strings():
    """Violins with the chorus tune an octave apart, long falls behind it, and the quiet part's own tune."""
    how = dict(attack=0.07, release=0.16, glide=0.05, vibrato=20, late=0.012)
    out = np.zeros((TOTAL, 2))
    for k, name in enumerate(("chorus", "last")):
        up = 12 if name == "last" else 0
        out += (0.75 if up else 0.6) * ed.bowed(placed(HOOK, START[name], up), 21 + k, 7, 0.45, -0.1, soft=0.95, **how)
        out += 0.8 * ed.bowed(placed(HOOK, START[name], up - 12), 31 + k, 5, 0.35, 0.25, soft=0.94, big=0.85, **how)
    out += ed.bowed(placed(NIGHT, START["dark"]), 41, 6, 0.4, -0.15, attack=0.16, release=0.35, glide=0.1, vibrato=22, soft=0.94)
    out += 0.7 * ed.bowed(placed(NIGHT, START["dark"], -12), 42, 3, 0.2, 0.3, attack=0.16, release=0.35, glide=0.1, vibrato=20, big=0.7, soft=0.93)
    out = np.tanh(1.5 * out / np.percentile(np.abs(out), 99.7))
    out = eq(out, ("high", 180), ("peak", 420, 0.8, -2), ("peak", 2200, 0.8, 3), ("low", 8000))
    return at_level(out + 0.45 * space(out, 2.2, 5500, 15), -19)


def pads():
    out = np.zeros((TOTAL, 2))
    loud = {"groove": 0, "verse": 0.45, "chorus": 1, "riff": 0.3, "dark": 0.9, "solo": 0.7, "last": 1}
    for voice in range(4):
        line = [((b - 1) * 4 * BEAT, 4 * BEAT, CHORD[b][1][voice], loud[PART[b]], 0.09) for b in range(5, BARS + 1)]
        out[:LOOP] += menu.section(line, 71 + voice, 4, 0.35, (-0.5, 0.4, -0.15, 0.25)[voice], attack=0.35, release=0.5,
                                   vibrato=13, big=0.85, soft=0.92).T
    out = eq(out, ("high", 190), ("low", 5000))
    return at_level(out + 0.5 * space(out, 2.4, 4500, 7), -25)


SOLO = [
    [(0, .5, 73, 0), (.5, .25, 76, 0), (.75, .25, 78, 0), (1, 1.4, 81, 2), (2.5, .5, 78, 0), (3, .5, 76, 0), (3.5, .5, 73, 0)],
    [(0, .25, 71, 0), (.25, .25, 73, 0), (.5, 1.25, 76, 2), (2, .25, 73, 0), (2.25, .25, 71, 0), (2.5, 1.25, 69, 0)],
    [(.5, .25, 73, 0), (.75, .25, 75, 0), (1, .25, 78, 0), (1.25, .25, 80, 0), (1.5, 1.5, 83, 2), (3, .5, 80, 0), (3.5, .5, 78, 0)],
    [(i / 4, .25, p, 0) for i, p in enumerate([75, 78, 80, 83, 85, 83, 80, 78, 75, 78, 75, 73])] + [(3, 1, 71, 0)],
    [(0, 1.5, 85, 2), (1.5, .5, 81, 0), (2, .5, 78, 0), (2.5, 1.5, 76, 0)],
    [(i / 4, .25, p, 0) for i, p in enumerate([77, 80, 83, 86, 83, 80, 77, 76, 77, 80, 83, 85])] + [(3, 1, 88, 1)],
    [(0, 2, 90, 2), (2, .5, 88, 0), (2.5, .5, 85, 0), (3, 1, 81, 2)],
    [(i / 4, .25, p, 0) for i, p in enumerate([73, 76, 78, 80, 83, 80, 78, 80, 83, 85, 86, 89])]]


def solo():
    """A singing, lightly overdriven guitar; it also answers the tune where the choruses hold a note."""
    v = rk.Voice(500, 0.003)
    for i, bar in enumerate(SOLO):
        for beat, length, p, bend in bar:
            v.add((START["solo"] + i - 1) * 4 + swung(beat), length * 0.98, p, 1.0 if beat % 1 == 0 else 0.85, bend=bend, leg=length == .25 and beat % .5 != 0)
    for name in ("chorus", "last"):
        for bar, line in ((3, [78, 80, 81, 80, 78, 76, 73]), (7, [73, 76, 78, 81, 80, 78, 76])):
            for k, p in enumerate(line):
                v.add((START[name] + bar - 1) * 4 + swung(1 + k / 4 if k < 6 else 2.5), 0.25 if k < 6 else 1.2, p, 0.9, leg=k % 2 == 1)
    x = rk.amp(v.render(), 7, mids=4, dark=5200)
    return at_level(rk.echo(x, 0.75, 0.28) + 0.25 * space(x, 1.8, 5000, 11), -20)


def air():
    """A breath of noise into each drop and a reversed cymbal over the loop point."""
    rng, out = np.random.default_rng(61), np.zeros((TOTAL, 2))
    for bar in SILENT:
        s, e = at(bar), at(bar, 3)
        t = np.linspace(0, 1, e - s)[:, None]
        noise = rng.normal(size=(e - s, 2))
        out[s:e] += (eq(noise, ("high", 500), ("low", 1800)) * (1 - t) + eq(noise, ("high", 3500)) * t) * t ** 2
    for bar in (START["riff"], START["dark"], BARS + 1):
        n = int(2 * BEAT * SR)
        e = int((bar - 1) * 4 * BEAT * SR)
        back = np.arange(n)[::-1]
        out[e - n:e] += 0.6 * eq(rng.normal(size=(n, 2)), ("high", 3000), ("low", 9000)) * (np.exp(-back / SR / 0.3) * np.clip(back / 400, 0, 1))[:, None]
    return at_level(out, -31)


# ====================================================================== mix
PARTS = (bass, wah, keys, drums, muted, brass, strings, pads, solo, air)


def main():
    with ProcessPoolExecutor(4, multiprocessing.get_context("fork")) as pool:
        jobs = {p.__name__: pool.submit(p) for p in PARTS}
        done = {name: j.result() for name, j in jobs.items()}
    where = np.arange(LOOP) / (4 * BEAT * SR) + 1
    low = np.convolve(np.abs(eq(done["drums"], ("low", 150))).max(1), np.ones(900) / 900, "same")
    duck = 1 - np.clip(low / np.percentile(low, 97), 0, 1)[:, None]
    for name, amount in (("pads", .4), ("bass", .3), ("keys", .2), ("strings", .08)):
        done[name] = done[name] * (1 - amount + amount * duck)

    def ride(name, *points):
        """Volume by bar: (bar, gain) points joined by straight lines."""
        done[name] = done[name] * np.interp(where, *zip(*points))[:, None]

    c, r, d, s, l = (START[n] for n in ("chorus", "riff", "dark", "solo", "last"))
    ride("drums", (d - .01, 1), (d, .75), (s - .01, .85), (s, 1), (l - .01, 1), (l, 1.06))
    ride("keys", (c - .01, 1), (c, .8), (r - .01, .8), (r, 1), (d, 1.25), (s - .01, 1.25), (s, .85))
    ride("strings", (d - .01, 1), (d, .9), (s, .9), (l, 1.05))
    ride("wah", (c - .01, 1), (c, .8), (r - .01, .8), (r, 1.15), (d, 1.15), (s, .85))
    gate = np.ones(LOOP)
    for bar in SILENT:
        gate[at(bar, 3):at(bar + 1)] = 0.015
    gate = np.convolve(gate, np.ones(300) / 300, "same")[:, None]
    rk.master({name: x * gate for name, x in done.items()}, *sys.argv[1:3])


if __name__ == "__main__":
    main()
