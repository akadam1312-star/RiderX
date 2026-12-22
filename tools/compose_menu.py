"""Menu music: a calm, warm remake of the original PhaseFlipper theme (tools/compose_music.py).

Same tempo (90 BPM), length (40 bars), chords and melody as the original. Nothing here is a
sample or a soundfont: the strings are groups of simulated bowed players, the keys are a
simulated electric piano, and the drums are built from tones and noise.
Everything is written into a circular buffer and every effect wraps around, so it loops
without a seam.

The tutorial track is the same recording with stronger drums and a walking bass. Both have the
same length and shape, so the game can fade from one to the other in time.

Usage: python3 tools/compose_menu.py menu.mp3 tutorial.mp3 [stems_dir]      (needs numpy, scipy, numba, ffmpeg)
"""
import os, re, subprocess, sys, wave
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from numba import njit
from scipy import signal

SR, BPM, BARS, LUFS = 44100, 90, 40, -15.0
BEAT = 60 / BPM
LOOP = round(BARS * 4 * BEAT * SR)
SWING = 2 / 3

# ============================================================ score (from the original theme)
QUALITY = {"m7": [0, 3, 7, 10], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m7b5": [0, 3, 6, 10]}
PROG = [(50, "m7"), (55, "7"), (48, "maj7"), (53, "maj7"), (47, "m7b5"), (52, "7"), (57, "m7"), (57, "7")]


def chord(bar):
    root, quality = PROG[(bar - 1) % 8]
    return root, [root + i for i in QUALITY[quality]]


def fit(pitch, low):
    return low + (pitch - low) % 12


def voicing(bar, low=55):
    return sorted(fit(t, low) for t in chord(bar)[1])


def melody(bar):
    """The original tune: the 7th of the chord, then its 5th (odd bars) or 3rd (even bars)."""
    _, (_, third, fifth, seventh) = chord(bar)
    return fit(seventh, 64) + 12, fit(fifth if bar % 2 else third, 64) + 12


def at(bar, beat=0.0):
    return ((bar - 1) * 4 + beat) * BEAT


# The shape: drums alone, strings bloom, tune, fuller, sparse keys, everything, thin out.
PADS = {**dict.fromkeys(range(5, 9), .75), **dict.fromkeys(range(9, 17), .8), **dict.fromkeys(range(17, 25), 1.0),
        **dict.fromkeys(range(29, 37), 1.0), 37: .7, 38: .5}
TUNE = list(range(9, 25)) + list(range(29, 37))
SLIDES = range(29, 37)
SPARSE = range(25, 29)


# ============================================================ tools
def hz(pitch):
    return 440 * 2 ** ((np.asarray(pitch, float) - 69) / 12)


def put(buf, x, seconds, gain=1.0):
    """Adds x to a circular buffer."""
    i = int(round(seconds * SR)) % len(buf)
    while len(x):
        n = min(len(x), len(buf) - i)
        buf[i:i + n] += gain * x[:n]
        x, i = x[n:], 0


def shape(x, curve):
    """Filters a whole loop, wrapping around. curve: gain for each frequency."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) * curve(f), len(x))


def low(f, cut, order=2):
    return 1 / np.sqrt(1 + (f / cut) ** (2 * order))


def high(f, cut, order=2):
    return 1 / np.sqrt(1 + (cut / np.maximum(f, 1e-3)) ** (2 * order))


def bell(f, centre, octaves, db):
    return 10 ** (db / 20 * np.exp(-.5 * (np.log2(np.maximum(f, 1) / centre) / octaves) ** 2))


def drift(n, rate, rng):
    """Slow random wandering, about -1..1, changing `rate` times a second."""
    k = max(4, int(n / SR * rate) + 4)
    return np.interp(np.linspace(0, k - 1, n), np.arange(k), rng.normal(0, .5, k))


def pan(x, where):
    a = (where + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)])


def room(x, seconds, dark, seed, delay=.018):
    """Stereo hall: decaying noise whose highs die first."""
    rng, n = np.random.default_rng(seed), int(seconds * 1.4 * SR)
    t = np.arange(n) / SR
    out = []
    for side in range(2):
        tail = np.zeros(LOOP)
        noise = rng.normal(0, 1, n)
        dull = signal.lfilter(*signal.butter(1, dark / 3, fs=SR), noise)
        bright = signal.lfilter(*signal.butter(2, dark, fs=SR), noise) - dull
        ir = (dull * 10 ** (-3 * t / seconds) + bright * 10 ** (-3 * t / (seconds * .5))) * (1 - np.exp(-t / .012))
        d = int(delay * SR)
        tail[d:d + n] = ir / np.sqrt((ir ** 2).sum())
        source = x[side] * .8 + x[1 - side] * .2
        out.append(np.fft.irfft(np.fft.rfft(source) * np.fft.rfft(tail), LOOP))
    return shape2(np.stack(out), lambda f: high(f, 180))


def shape2(x, curve):
    return np.stack([shape(x[0], curve), shape(x[1], curve)])


# ============================================================ bowed strings
def body(seed, big=1.0):
    """How strongly a wooden body passes each frequency (one entry per Hz)."""
    rng, f = np.random.default_rng(seed), np.arange(9001.0) * big
    g = high(f, 190, 2) * low(f, 4200, 2)
    for centre, width, db in ((275, .12, 5), (460, .13, 6), (560, .1, 4), (800, .25, -3), (1250, .2, 2), (2500, .35, 5)):
        g *= bell(f, centre * rng.uniform(.96, 1.04), width, db)
    for centre in np.geomspace(350, 6000, 34):  # many small resonances: vibrato makes them shimmer
        g *= bell(f, centre * rng.uniform(.96, 1.04), .035, rng.uniform(-5, 5))
    return g


@njit(cache=True, fastmath=True)
def bow(freq, level, wood, edge):
    out, phase, top = np.zeros(len(freq)), 0.0, len(wood) - 2
    for i in range(len(freq)):
        phase += freq[i] / 44100
        phase -= int(phase)
        c = 2 * np.cos(2 * np.pi * phase)
        a, b, total, h = 0.0, np.sin(2 * np.pi * phase), 0.0, 1
        soft = 1.0
        while h * freq[i] < top and h < 40:
            g = h * freq[i]
            k = int(g)
            total += b * soft / h * (wood[k] + (g - k) * (wood[k + 1] - wood[k]))
            a, b = b, c * b - a
            soft *= edge[i]
            h += 1
        out[i] = total * level[i]
    return out


def player(notes, seed, vibrato=16, attack=.22, release=.4, glide=.07, big=1.0, soft=.93, late=.025):
    """One musician playing a legato line. notes: (start s, length s, pitch, loudness, glide s or None)."""
    rng = np.random.default_rng(seed)
    start = notes[0][0]
    n = int((notes[-1][0] + notes[-1][1] - start + release * 3) * SR)
    t = np.arange(n) / SR
    pitch, level, since = np.full(n, float(notes[0][2])), np.zeros(n), np.zeros(n)
    for i, (s, length, p, loud, g) in enumerate(notes):
        s = s - start + (abs(rng.normal(0, late)) if i else 0)
        k = int(s * SR)
        if i:
            old, g = pitch[max(0, k - 1)], g or glide * rng.uniform(.7, 1.3)
            u = np.clip((t[k:] - s) / g, 0, 1)
            pitch[k:] = old + (p - old) * u * u * (3 - 2 * u)
        since[k:] = t[k:] - s
        level[k:] = loud
    ends = notes[-1][0] + notes[-1][1] - start
    level[t > ends] = 0
    # bow pressure follows the level slowly, so notes swell in and fade out
    up = signal.lfilter([1 - np.exp(-1 / (attack * .45 * SR))], [1, -np.exp(-1 / (attack * .45 * SR))], level)
    level = signal.lfilter([1 - np.exp(-1 / (release * .4 * SR))], [1, -np.exp(-1 / (release * .4 * SR))], up) if release > attack else up
    level = level * (1 + .12 * drift(n, 3, rng))
    depth = vibrato * rng.uniform(.75, 1.25) * np.clip((since - .15) / .5, 0, 1) * (1 + .3 * drift(n, 1.5, rng))
    speed = 2 * np.pi * np.cumsum(rng.uniform(5.0, 6.1) + .3 * drift(n, 1, rng)) / SR
    cents = rng.normal(0, 5) + 5 * drift(n, 2, rng) + depth * np.sin(speed + rng.uniform(0, 6))
    edge = soft + .035 * np.clip(level, 0, 1)
    x = bow(hz(pitch + cents / 100), level, body(seed * 7 + 1, big), np.minimum(edge, .995))
    hair = signal.lfilter(*signal.butter(2, [1800, 5000], "band", fs=SR), rng.normal(0, 1, n))
    return x + .010 * hair * level


def section(notes, seed, players, width, centre, **how):
    out = np.zeros((2, LOOP))
    rng = np.random.default_rng(seed)
    for k in range(players):
        x = player(notes, seed * 100 + k, **how) / players ** .5
        where = centre + width * (2 * k / max(1, players - 1) - 1)
        for side, y in enumerate(pan(x, float(np.clip(where, -1, 1)))):
            put(out[side], y, notes[0][0] + rng.uniform(0, .03))
    return out


def runs(bars):
    """Splits a bar list into stretches without gaps."""
    out = []
    for b in sorted(bars):
        if out and out[-1][-1] == b - 1: out[-1].append(b)
        else: out.append([b])
    return out


def pad_stem():
    """Violas and cellos holding the chords, each part moving to the nearest next note."""
    out = np.zeros((2, LOOP))
    for r, bars in enumerate(runs(PADS)):
        for voice in range(4):
            line, last = [], None
            for b in bars:
                tones = voicing(b, 55)
                if last is None: assign = tones
                else:  # smallest total movement that keeps the parts apart
                    options = [sorted(tones[i:] + [t + 12 for t in tones[:i]]) for i in range(4)]
                    options += [[t - 12 for t in o] for o in options]
                    assign = min(options, key=lambda o: sum(abs(x - y) for x, y in zip(o, last)) + 2 * max(0, 52 - o[0]) + 2 * max(0, o[3] - 73))
                last = assign
                swell = min(1, .55 + .15 * (b - bars[0])) if b < 9 else 1
                line.append((at(b), 4 * BEAT, assign[voice], PADS[b] * swell, .09))
            out += section(line, 11 + r * 10 + voice, 5, .35, (-.45, .4, -.1, .25)[voice],
                           attack=.5, release=.7, vibrato=13, big=.85, soft=.90) * (.9, .85, .85, .75)[voice]
        cello = [(at(b), 4 * BEAT, fit(chord(b)[0], 40), PADS[b], .1) for b in bars]
        out += section(cello, 71 + r, 3, .2, .3, attack=.4, release=.6, vibrato=10, big=.62, soft=.88) * .8
    return out


def tune_line(bars, down=0):
    line = []
    for b in bars:
        a, c = melody(b)
        line.append((at(b), 2 * BEAT, a - down, .9, None))
        line.append((at(b, 2), 2 * BEAT, c - down, .82, None))
    return line


def tune_stem():
    """The melody: a violin section, with a second group an octave lower for warmth."""
    out = np.zeros((2, LOOP))
    for r, bars in enumerate(runs(TUNE)):
        out += section(tune_line(bars), 101 + r, 6, .4, -.25, attack=.2, release=.5, vibrato=20, soft=.88)
        out += .8 * section(tune_line(bars, 12), 121 + r, 5, .35, .3, attack=.22, release=.5, vibrato=17, soft=.91)
    out += .35 * section([(at(37), 7.6 * BEAT, melody(37)[0], .8, None)], 141, 5, .4, -.2, attack=.3, release=1.4, vibrato=18, soft=.88)
    return out


def slide_stem():
    """A lone high voice in the last chorus that lets each long note fall to the next."""
    out = np.zeros((2, LOOP))
    for b in SLIDES:
        a, c = melody(b)
        top = a + (12 if a < 79 else 0)
        end = c if c < top else c - 12
        while top - end > 12: end += 12
        notes = [(at(b, 1 + SWING), 1.0 * BEAT, top, .8, None), (at(b, 2 + SWING), 1.3 * BEAT, end, .6, .8)]
        x = player(notes, 160 + b, attack=.12, release=.6, vibrato=24, soft=.72, late=0)
        for side, y in enumerate(pan(x, .2)):
            put(out[side], y, notes[0][0])
    return out


# ============================================================ keys, plucks, bass
def tine(pitch, length, vel, rng):
    """Electric piano: a struck metal rod in front of a pickup. Harder hits bark more."""
    f, n = float(hz(pitch + rng.normal(0, .02))), int((length + 1.2) * SR)
    t = np.arange(n) / SR
    ring = 2.6 * (300 / f) ** .45
    x = np.sin(2 * np.pi * f * t) * (.75 * np.exp(-t / ring) + .25 * np.exp(-t / .25))
    y = x + .55 * vel * x * x + .30 * vel * vel * x ** 3
    y += .16 * vel * np.sin(2 * np.pi * f * 6.27 * t) * np.exp(-t / .07) + .05 * vel * np.sin(2 * np.pi * f * 2.003 * t) * np.exp(-t / .9)
    y *= vel * (1 - np.exp(-t / .0025)) * np.where(t < length, 1, np.exp(-(t - length) / .16))
    fade = int(.05 * SR)
    y[-fade:] *= np.linspace(1, 0, fade)
    # take out the pickup's constant push, easing in with the note so it doesn't click
    return y - (1 - np.exp(-t / .0025)) * .275 * vel * vel * np.exp(-2 * t / ring) * np.where(t < length, 1, np.exp(-(t - length) / .16)) * .56


def keys_stem():
    rng, x = np.random.default_rng(5), np.zeros(LOOP)

    def hit(bar, beat, beats, pitch, vel):
        put(x, tine(pitch, beats * BEAT, vel * rng.uniform(.92, 1.06), rng), at(bar, beat) + abs(rng.normal(0, .007)))

    for b in list(range(5, 25)) + list(range(29, 39)):
        v, k = voicing(b), (.50 if b < 9 else .56) * (1 if b < 37 else .8 - .15 * (b - 37))
        for i, p in enumerate(v): hit(b, .012 * i, 1.9, p, k)
        if b < 38:
            for p in v[1:]: hit(b, 2 + SWING, .6, p, k * .78)
            for p in v[1:]: hit(b, 3 + SWING, .3, p, k * .66)
    for b in SPARSE:  # the keys carry the tune alone, with a few low notes under it
        a, c = melody(b)
        root, tones = chord(b)
        hit(b, 0, 2.2, a, .72); hit(b, 2, 1.9, c, .66)
        hit(b, 0, 3.8, fit(root, 45), .5)
        hit(b, 1, 2.8, fit(tones[1], 57), .42); hit(b, 1 + SWING, 2.2, fit(tones[2], 57), .38)
        if b % 2: hit(b, 3 + SWING, .5, fit(tones[1], 76), .4)
    # slow stereo sway, a whole number of cycles per loop
    sway = np.sin(2 * np.pi * np.arange(LOOP) / LOOP * 400) * .28
    return np.stack([x * (1 + sway), x * (1 - sway)]) * .7


def pluck(pitch, length, vel, rng, spot=.3, damp=.30, ring=1.6, count=14):
    """A plucked string: every overtone dies at its own speed."""
    f, n = float(hz(pitch)), int((length + .5) * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for h in range(1, count + 1):
        g = f * h * np.sqrt(1 + .00008 * h * h)
        if g > 7000: break
        y += np.sin(np.pi * h * spot) / h ** 1.25 * np.exp(-t * (1 + damp * h) / ring) * np.sin(2 * np.pi * g * t + rng.uniform(-.3, .3))
    y *= (1 - np.exp(-t / .003)) * np.where(t < length, 1, np.exp(-(t - length) / .07)) * vel
    y[-900:] *= np.linspace(1, 0, 900)
    return y


def harp_stem():
    rng, out = np.random.default_rng(6), np.zeros((2, LOOP))
    spots = [(b, 0) for b in list(range(7, 25)) + list(range(29, 37))] + [(b, 2) for b in list(range(17, 25)) + list(range(29, 37))]
    for b, beat in spots:
        r, tones = chord(b)
        for i, p in enumerate([r, tones[1], tones[2], tones[3], tones[1] + 12, tones[2] + 12]):
            y = pluck(p, 1.6 * BEAT, (.5 - .035 * i) * rng.uniform(.85, 1.1), rng, ring=1.1 * (260 / hz(p)) ** .4)
            for side, z in enumerate(pan(y, -.5 + .2 * i)):
                put(out[side], z, at(b, beat + i / 3) + abs(rng.normal(0, .008)))
    return out


def bass_stem():
    rng, x = np.random.default_rng(7), np.zeros(LOOP)

    def deep(b):
        r = chord(b)[0]
        return (r - 12 if r >= 52 else r) - 12

    def hit(b, beat, beats, p, vel):
        y = pluck(p, beats * BEAT, vel, rng, spot=.22, damp=.42, ring=1.9, count=16)
        n = 1200
        y[:n] += .05 * vel * signal.lfilter(*signal.butter(2, 900, fs=SR), rng.normal(0, 1, n)) * np.exp(-np.arange(n) / 250)
        put(x, y, at(b, beat) + abs(rng.normal(0, .006)))

    for b in list(range(5, 25)) + list(range(29, 37)):
        r, k = deep(b), .8 if b < 9 else 1.0
        hit(b, 0, 1.6, r, k); hit(b, 1 + SWING, .3, r + 7, .62 * k)
        hit(b, 2, 1.5, r + 7 if b % 2 else r + 12, .85 * k)
        hit(b, 3 + SWING, .33, deep(b + 1) - 1, .6 * k)
    hit(37, 0, 3.6, deep(37), .7)
    return pan(x, 0)


def drive_bass_stem():
    """Tutorial: the bass walks, one note a beat, with swung pick-ups. It plays from the start."""
    rng, x = np.random.default_rng(17), np.zeros(LOOP)

    def deep(b):
        r = chord(b)[0]
        return (r - 12 if r >= 52 else r) - 12

    def hit(b, beat, beats, p, vel):
        put(x, pluck(p, beats * BEAT, vel, rng, spot=.18, damp=.34, ring=1.7, count=20), at(b, beat) + abs(rng.normal(0, .005)))

    for b in range(3, BARS + 1):
        (_, third, fifth, seventh), r = QUALITY[PROG[(b - 1) % 8][1]], deep(b)
        k = .75 if b < 5 or b in SPARSE or b > 38 else 1.0
        walk = [r, r + third, r + fifth, deep(b + 1) - 1] if b % 2 else [r, r + fifth, r + seventh, deep(b + 1) + 1]
        for beat, p in enumerate(walk):
            hit(b, beat, .9, p, k * (1 if beat == 0 else .8))
        hit(b, 0 + SWING, .28, r, .5 * k)
        hit(b, 2 + SWING, .28, walk[2], .45 * k)
    return pan(x, 0)


# ============================================================ drums
def noise(n, lo, hi, rng):
    return signal.lfilter(*signal.butter(2, [lo, hi], "band", fs=SR), rng.normal(0, 1, n))


def drum_stem():
    rng, out = np.random.default_rng(8), np.zeros((2, LOOP))

    def hit(b, beat, x, where, vel):
        for side, y in enumerate(pan(x, where)):
            put(out[side], y, at(b, beat) + rng.normal(.004, .004), vel * rng.uniform(.88, 1.1))

    def t(seconds): return np.arange(int(seconds * SR)) / SR

    def kick():
        s = t(.45)
        return np.sin(2 * np.pi * (60 * s + 1.6 * (1 - np.exp(-s / .03)))) * np.exp(-s / .13) * (1 - np.exp(-s / .002)) * np.linspace(1, 0, len(s))

    def tick():  # the dusty little knock
        s = t(.12)
        return (.7 * np.sin(2 * np.pi * 205 * s) * np.exp(-s / .018) + .5 * noise(len(s), 900, 4500, rng) * np.exp(-s / .010)) * np.linspace(1, 0, len(s))

    def rim():
        s = t(.16)
        return (.5 * np.sin(2 * np.pi * 410 * s) + .35 * np.sin(2 * np.pi * 1130 * s)) * np.exp(-s / .016) + .8 * noise(len(s), 500, 3800, rng) * np.exp(-s / .035) * np.linspace(1, 0, len(s))

    def hat(ring=.028):
        s = t(ring * 7)
        return noise(len(s), 5200, 11000, rng) * np.exp(-s / ring) * np.linspace(1, 0, len(s))

    def brush():
        s = t(.42)
        return noise(len(s), 1500, 6500, rng) * np.sin(np.pi * np.linspace(0, 1, len(s)) ** .6) ** 2

    for b in range(1, BARS + 1):
        thin = b in SPARSE
        level = {1: 0, 2: 0, 3: 1, 4: 1, 37: 2, 38: 1, 39: 0, 40: 0}.get(b, 1 if thin else 2)
        for beat in range(4):  # the dust loop runs through the whole song
            hit(b, beat, tick(), -.25, .30 if beat % 2 else .22)
            hit(b, beat + SWING, tick(), -.2, .19)
            if beat == 2: hit(b, beat + 1 / 3, tick(), -.3, .10)
        if level >= 1:
            hit(b, 0, kick(), 0, .85 if not thin else .6); hit(b, 2, kick(), 0, .75 if not thin else .5)
            if b % 2 == 0 and not thin: hit(b, 1 + SWING, kick(), 0, .38)
            for beat in range(4):
                hit(b, beat, hat(), .3, .20); hit(b, beat + SWING, hat(.02), .3, .13)
            for beat in (1, 3): hit(b, beat, rim(), .1, .30 if not thin else .16)
        if level >= 2:
            for beat in (1, 3): hit(b, beat - .12, brush(), -.15, .11)
            hit(b, 3 + SWING, hat(.09), .35, .11)
    return out


def drive_drum_stem():
    """Tutorial: a swung beat with a real kick and snare, playing from the first bar."""
    rng, out = np.random.default_rng(18), np.zeros((2, LOOP))

    def hit(b, beat, x, where, vel):
        for side, y in enumerate(pan(x, where)):
            put(out[side], y, at(b, beat) + rng.normal(.003, .003), vel * rng.uniform(.9, 1.08))

    def t(seconds): return np.arange(int(seconds * SR)) / SR

    def kick():
        s = t(.4)
        x = np.sin(2 * np.pi * (58 * s + 2.4 * (1 - np.exp(-s / .025)))) * np.exp(-s / .12) * (1 - np.exp(-s / .001))
        return (x + .10 * noise(len(s), 1500, 5000, rng) * np.exp(-s / .006)) * np.linspace(1, 0, len(s))

    def snare():
        s = t(.3)
        x = .6 * np.sin(2 * np.pi * (185 * s + .5 * (1 - np.exp(-s / .02)))) * np.exp(-s / .05)
        return (x + .9 * noise(len(s), 900, 7500, rng) * np.exp(-s / .06)) * (1 - np.exp(-s / .001)) * np.linspace(1, 0, len(s))

    def hat(ring=.024):
        s = t(ring * 7)
        return noise(len(s), 5500, 12000, rng) * np.exp(-s / ring) * np.linspace(1, 0, len(s))

    for b in range(1, BARS + 1):
        thin = b in SPARSE or b > 38
        full = b >= 5 and not thin
        for beat in range(4):
            hit(b, beat, hat(), .3, .30 if beat % 2 else .24); hit(b, beat + SWING, hat(.018), .3, .19)
            if full and beat in (1, 3): hit(b, beat + 1 / 3, hat(.014), .35, .09)
        hit(b, 0, kick(), 0, .9); hit(b, 2, kick(), 0, .7)
        if full: hit(b, 1 + SWING, kick(), 0, .55)
        if full and b % 2 == 0: hit(b, 3 + SWING, kick(), 0, .5)
        for beat in (1, 3): hit(b, beat, snare(), .05, .30 if thin else .42)
        if full: hit(b, 2 + SWING, snare(), -.1, .07)
        if b % 2 == 0 and full: hit(b, 3 + SWING, hat(.11), .35, .17)
        if b in (4, 8, 16, 24, 28, 36):  # a small fill into the next part
            for i in range(4): hit(b, 2 + SWING + i / 3, snare(), -.2 + .12 * i, .14 + .06 * i)
    return out


# ============================================================ mix
#          level (dB RMS while playing), hall send
STEMS = {"pad": (pad_stem, -22, .42), "tune": (tune_stem, -21.5, .50), "slide": (slide_stem, -28.5, .80),
         "keys": (keys_stem, -26.5, .22), "harp": (harp_stem, -31, .40), "bass": (bass_stem, -23.5, .03),
         "drums": (drum_stem, -21, .10),
         "drive_bass": (drive_bass_stem, -21.5, .03), "drive_drums": (drive_drum_stem, -18.5, .08)}
CALM = ("pad", "tune", "slide", "keys", "harp", "bass", "drums")
DRIVE = ("pad", "tune", "slide", "keys", "harp", "drive_bass", "drive_drums")


def render(name):
    return name, STEMS[name][0]()


def loud(x):
    """RMS of the parts where the instrument actually plays."""
    blocks = (x[:, :LOOP // 4410 * 4410].reshape(2, -1, 4410) ** 2).mean((0, 2))
    return np.sqrt(blocks[blocks > blocks.max() * .01].mean())


def tape(x):
    """Slow pitch wobble, gentle saturation and softened highs, like an old recording."""
    t = np.arange(LOOP) / LOOP * 2 * np.pi
    late = SR * (.0011 * np.sin(t * 59) + .00006 * np.sin(t * 640))
    at_ = (np.arange(LOOP) + late) % LOOP
    k = at_.astype(int)
    u = at_ - k
    x = x[:, k % LOOP] * (1 - u) + x[:, (k + 1) % LOOP] * u
    x = np.tanh(1.5 * x + .06) / 1.5
    x -= x.mean(1, keepdims=True)
    return shape2(x, lambda f: high(f, 28) * bell(f, 220, .8, 1.0) * (.6 + .4 * low(f, 3600, 1)) * low(f, 11000, 2))


def save(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes())


def mixdown(stems, names, out, lift):
    dry, send = np.zeros((2, LOOP)), np.zeros((2, LOOP))
    # everything but the drums leans back a little when the kick lands
    duck = np.zeros(LOOP)
    s = np.arange(int(.4 * SR)) / SR
    for b in range(5, 38):
        for beat in (0, 2): put(duck, (1 - np.exp(-s / .008)) * np.exp(-s / .13), at(b, beat))
    for name in names:
        x, wet = stems[name], STEMS[name][2]
        if "drums" not in name: x = x * (1 - (.30 if "bass" in name else .16) * duck)
        dry += x
        send += wet * x
    mix = tape((dry + room(send, 2.6, 4200, 3)) * 1.9)
    raw = out + ".wav"
    save(raw, mix * .5)
    text = subprocess.run(["ffmpeg", "-i", raw, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    got = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", text)[-1])
    gain = min(10 ** ((LUFS + lift - got) / 20) * .5, .89 / np.abs(mix).max())
    save(raw, mix * gain)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
    os.remove(raw)
    print(f"wrote {out}: {LOOP / SR:.2f}s, peak {np.abs(mix * gain).max():.2f}")


def main():
    menu, tutorial, folder = sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None
    with ProcessPoolExecutor(4) as pool:
        stems = dict(pool.map(render, STEMS))
        stems = {name: x * 10 ** (STEMS[name][1] / 20) / loud(x) for name, x in stems.items()}
        for job in [pool.submit(mixdown, stems, CALM, menu, 0), pool.submit(mixdown, stems, DRIVE, tutorial, 1)]:
            job.result()
    if folder:
        os.makedirs(folder, exist_ok=True)
        for name, x in stems.items(): save(os.path.join(folder, name + ".wav"), x * 2)


if __name__ == "__main__":
    main()
