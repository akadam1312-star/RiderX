"""Levels 21-30 music: a breakcore remix of the tutorial track (tools/compose_menu.py).

The tutorial's strings and 40-bar shape, with its chords and tune remixed in places (see
"the remix" below), played straight instead of swung, over chopped drum breaks at double time (180 BPM against the strings' 90). The break is
performed here from synthesised drums, cut into eighth-note slices, then reordered,
stuttered, reversed and re-pitched; how wild it gets follows the song's shape:

  bars  1-4   the break alone, muffled and far off
  bars  5-8   strings bloom, the break opens up
  bars  9-24  tune, full break, then wilder with guitars
  bars 25-28  dark: keys and a sub drone only, then a snare build
  bars 29-36  the drop: everything, wildest break, reese bass, guitars
  bars 37-40  falls apart and sinks back to the muffled start, so it loops

No samples or soundfonts. Usage: python3 tools/compose_levels_21_30.py out.mp3 [stems_dir]
(needs numpy, scipy, numba, ffmpeg; run from anywhere)
"""
import os, re, subprocess, sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from numba import njit
from scipy import signal

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compose_menu as m  # noqa: E402

m.SWING = .5  # straight: swung keys would fight the break
SR, BEAT, LOOP, BARS, LUFS = m.SR, m.BEAT, m.LOOP, m.BARS, -13.5
STEP = BEAT / 8  # a 16th at 180 BPM

# ============================================================ the remix
# The tutorial's chords (Dm7 G7 Cmaj7 Fmaj7 Bm7b5 E7 Am7 A7) stay as they are in the intro and
# first tune (bars 1-16) so the song is recognisable, then get remixed:
#   17-24  a few swapped for darker neighbours (tritone and flat-six substitutes)
#   25-28  a minor pedal for the dark part
#   29-36  the drop turns into a driving A-minor loop
# The tune is built from the chords (their 7th, then 5th or 3rd), so it follows the new chords,
# and its rhythm is remixed too: pick-ups in 17-24, chopped syncopation in the drop.
ORIGINAL = m.chord
REMIX = {}
for first, prog in ((17, [(50, "m7"), (49, "7"), (48, "maj7"), (53, "maj7"), (47, "m7b5"), (58, "maj7"), (57, "m7"), (52, "7")]),
                    (25, [(57, "m7"), (57, "m7"), (53, "maj7"), (52, "7")]),
                    (29, [(57, "m7"), (53, "maj7"), (50, "m7"), (52, "7"), (57, "m7"), (53, "maj7"), (47, "m7b5"), (52, "7")])):
    for i, (r, q) in enumerate(prog):
        REMIX[first + i] = (r, [r + k for k in m.QUALITY[q]])


def remixed_chord(bar):
    return REMIX.get((bar - 1) % BARS + 1) or ORIGINAL(bar)


def remixed_tune_line(bars, down=0):
    line = []
    for b in bars:
        a, c = m.melody(b)
        tones = sorted(m.fit(t, 64) + 12 for t in m.chord(b)[1])
        near = min((t for t in tones if t != a and t != c), key=lambda t: abs(t - (a + c) / 2))
        if 29 <= b <= 36:  # chopped: hits on the 180-bar's offbeats, an octave leap, a fall back
            hi = a + 12 if a + 12 <= 91 else a
            notes = [(0, 1.25, a), (1.5, .5, a), (2, .75, c), (2.75, .5, near), (3.25, .75, hi)] if b % 2 else \
                    [(0, .75, a), (.75, .75, near), (1.5, 1.5, c), (3, .5, near), (3.5, .5, c)]
        elif 17 <= b <= 24:  # the original two notes with a pick-up between them
            notes = [(0, 1.5, a), (1.5, .5, near), (2, 2, c)]
        else:
            notes = [(0, 2, a), (2, 2, c)]
        line += [(m.at(b, beat), n * BEAT, p - down, .9 if i == 0 else .82, .05 if n < 1 else None) for i, (beat, n, p) in enumerate(notes)]
    return line


m.chord, m.tune_line = remixed_chord, remixed_tune_line
at, put, pan, chord, hz = m.at, m.put, m.pan, m.chord, m.hz


def secs(n):
    return np.arange(int(n * SR)) / SR


def noise(n, lo, hi, rng):
    return m.noise(n, lo, hi, rng)


def bars_curve(points):
    """Piecewise-linear curve over the loop from (bar, value) points (bar 1.0 = start)."""
    xs = [(b - 1) * 4 * BEAT * SR for b, _ in points]
    return np.interp(np.arange(LOOP), xs, [v for _, v in points])


# ============================================================ drum kit
def kick(rng):
    s = secs(.45)
    x = np.sin(2 * np.pi * (52 * s + 4.0 * (1 - np.exp(-s / .02)))) * np.exp(-s / .16)
    return (x + .25 * noise(len(s), 1500, 7000, rng) * np.exp(-s / .004)) * (1 - np.exp(-s / .0008)) * np.linspace(1, 0, len(s))


def snare(rng, tone=195):
    s = secs(.32)
    body = .7 * np.sin(2 * np.pi * (tone * s + .8 * (1 - np.exp(-s / .015)))) * np.exp(-s / .045)
    rattle = noise(len(s), 1200, 9000, rng) * (np.exp(-s / .07) + .3 * np.exp(-s / .012))
    return (body + rattle) * (1 - np.exp(-s / .0006)) * np.linspace(1, 0, len(s))


def hat(rng, ring=.03):
    s = secs(ring * 7)
    metal = sum(np.sign(np.sin(2 * np.pi * f * s)) for f in (3140, 4280, 5370, 6910)) * .08
    return (noise(len(s), 6000, 14000, rng) + metal) * np.exp(-s / ring) * np.linspace(1, 0, len(s))


def crash(rng, ring=1.1):
    s = secs(ring * 3)
    metal = sum(np.sin(2 * np.pi * f * s + rng.uniform(0, 6)) for f in rng.uniform(2500, 9000, 24)) * .05
    x = noise(len(s), 3000, 15000, rng) + metal
    return x * np.exp(-s / ring) * (1 - np.exp(-s / .002)) * np.linspace(1, 0, len(s))


# ============================================================ the break
# one 180-BPM bar each; upper case loud, lower case ghost
BREAKS = [("K.K.......KK....", "....S..s.s..S..s", "h.h.h.h.h.h.h.h."),
          ("K.K.......K.....", "....S..s.s....S.", "h.h.h.h.h.h.o.h."),
          ("K.K...K...KK....", "....S..s.s..S.ss", "h.h.h.h.o.h.h.h."),
          ("..K.......K..K..", ".s..S..s.s....S.", "o.h.h.h.h.h.o.h.")]
ORDER = [0, 1, 0, 2, 0, 1, 3, 2]  # eight 180-bars = four of our bars
SLICE = 2 * STEP  # an eighth at 180
SL = int(round(SLICE * SR))


def perform():
    """Plays the break once (four of our bars) and returns 64 eighth-note slices plus labels."""
    rng = np.random.default_rng(2130)
    n = int((16 * BEAT + 1) * SR)
    x = np.zeros((2, n))
    kinds = {}

    def hit(step, sound, where, vel):
        i = int((step * STEP + rng.normal(.002, .002)) * SR)
        for side, y in enumerate(pan(sound, where)):
            seg = y[: n - i] * vel * rng.uniform(.9, 1.08)
            x[side, i:i + len(seg)] += seg

    for half, which in enumerate(ORDER):
        k, s, h = BREAKS[which]
        for i in range(16):
            step = half * 16 + i
            if k[i] == "K": hit(step, kick(rng), 0, 1.0); kinds.setdefault(step // 2, "k")
            if s[i] == "S": hit(step, snare(rng), .05, 1.0); kinds[step // 2] = "s"
            if s[i] == "s": hit(step, snare(rng, 205), .1, .35)
            if h[i] == "h": hit(step, hat(rng), .35, .40 if i % 4 == 0 else .28)
            if h[i] == "o": hit(step, hat(rng, .11), .35, .38)
    x = m.shape2(x, lambda f: m.bell(f, 120, .5, 3) * m.bell(f, 4500, 1, 2))
    x = np.tanh(2.6 * x / np.abs(x).max())
    held = x[:, np.arange(x.shape[1]) // 2 * 2]  # half rate, 9 bits: old-sampler grit
    x = .6 * x + .4 * np.round(held * 256) / 256
    slices = [x[:, i * SL:(i + 2) * SL] for i in range(64)]
    return slices, kinds


WILD = {**dict.fromkeys(range(1, 5), .3), **dict.fromkeys(range(5, 9), .6), **dict.fromkeys(range(9, 17), 1.2),
        **dict.fromkeys(range(17, 25), 2.0), **dict.fromkeys(range(25, 29), 0), **dict.fromkeys(range(29, 37), 3.0),
        37: 1.5, 38: 1.0, 39: .4, 40: .3}
FILLS = (4, 8, 16, 24, 28, 36)
SILENT = range(25, 28)  # bar 28 keeps only its build


def break_stem():
    slices, kinds = perform()
    snares = [i for i, k in kinds.items() if k == "s"]
    kicks = [i for i, k in kinds.items() if k == "k"]
    rng = np.random.default_rng(2131)
    out = np.zeros((2, LOOP))

    def play(seconds, length, idx, semis=0.0, back=False, gain=1.0):
        src = slices[idx]
        if back: src = src[:, :SL][:, ::-1]
        pos = np.arange(int(length * SR)) * 2 ** (semis / 12)
        pos = pos[pos < src.shape[1] - 1]
        seg = np.stack([np.interp(pos, np.arange(src.shape[1]), c) for c in src])
        edge = max(4, min(120, seg.shape[1] // 4))
        seg[:, :edge // 3] *= np.linspace(0, 1, edge // 3)
        seg[:, -edge:] *= np.linspace(1, 0, edge)
        for side in range(2): put(out[side], seg[side], seconds, gain)

    for b in range(1, BARS + 1):
        if b in SILENT: continue
        w = WILD[b]
        for slot in range(16):
            if b == 28 and slot < 8: continue
            t0 = at(b) + slot * SLICE
            back_beat = slot % 8 in (2, 6)
            idx = ((b - 1) % 4) * 16 + slot
            if back_beat and rng.random() < .7: idx = int(rng.choice(snares))
            elif slot % 8 == 0: idx = int(rng.choice(kicks))
            elif rng.random() < .15 * w: idx = int(rng.integers(64))
            pitch = rng.choice([-5, -3, 2, 5, 7]) if rng.random() < .08 * w else 0
            roll = rng.random()
            if roll < .09 * w and slot % 8:  # stutter
                parts = int(rng.choice([2, 3, 4, 6, 8] if w > 2 else [2, 3, 4]))
                rise = rng.choice([0, 0, 1, 2, -2])
                for k in range(parts):
                    play(t0 + k * SLICE / parts, SLICE / parts, idx, pitch + rise * k, gain=.7 + .3 * k / parts)
            elif roll < .12 * w and not back_beat and slot % 8:
                play(t0, SLICE, idx, pitch, back=True)
            else:
                play(t0, SLICE, idx, pitch)
    for b in FILLS:  # machine-gun snare into the next part, faster and higher
        t0, length = at(b, 2) if b != 28 else at(b, 0), (2 if b != 28 else 4) * BEAT
        i0 = int(t0 * SR) % LOOP
        out[:, i0:i0 + int(length * SR)] = 0
        t, k = 0.0, 0
        while t < length - .02:
            u = t / length
            gap = SLICE * (1 - .78 * u)
            play(t0 + t, gap, snares[k % len(snares)], 2 + 9 * u, gain=.55 + .5 * u)
            t, k = t + gap, k + 1
    return out


def thump_stem():
    """A clean low kick under the chopped one, on the 180-bar's 1 and the and-of-3."""
    rng, x = np.random.default_rng(2132), np.zeros(LOOP)
    s = secs(.5)
    boom = np.sin(2 * np.pi * (44 * s + 3 * (1 - np.exp(-s / .025)))) * np.exp(-s / .2) * (1 - np.exp(-s / .001))
    for b in list(range(9, 25)) + list(range(29, 38)):
        for half in (0, 1):
            put(x, boom, at(b, 2 * half), 1.0)
            if b >= 29 or half: put(x, boom, at(b, 2 * half + 1.25), .7)
    for b in (9, 17, 29):
        put(x, boom * 1.4, at(b))
    return pan(x, 0)


# ============================================================ bass, guitars, fx
def root(b, low=33):
    return m.fit(chord(b)[0], low)


def saw(freq, n, rng):
    ph = (np.cumsum(np.broadcast_to(freq, n)) / SR + rng.random()) % 1
    return 2 * ph - 1


@njit(cache=True)
def sweep(x, cut):
    """Two one-pole lowpasses in a row whose cutoff moves every sample."""
    y, a1, a2 = np.zeros(len(x)), 0.0, 0.0
    for i in range(len(x)):
        g = 1 - np.exp(-2 * np.pi * cut[i] / 44100)
        a1 += g * (x[i] - a1)
        a2 += g * (a1 - a2)
        y[i] = a2
    return y


def reese_stem():
    """Two detuned saws through a growling filter, with a clean sine sub an octave down."""
    rng, out = np.random.default_rng(2133), np.zeros((2, LOOP))
    drop = [(0, 3), (3, 3), (6, 4), (10, 2), (12, 4)]

    def note(b, step, steps, pitch, vel, growl):
        n = int(steps * STEP * SR)
        t = np.arange(n) / SR
        f = float(hz(pitch))
        env = np.minimum(1, t / .006) * np.clip((n / SR - t) / .02, 0, 1) * vel
        sub = np.sin(2 * np.pi * f / 2 * t) * env
        for side, det in enumerate((-.13, .13)):
            r = saw(f * 2 ** (det / 12), n, rng) + saw(f * 2 ** (-det / 24), n, rng)
            cut = 220 + growl * 1400 * (.5 + .5 * np.sin(2 * np.pi * (2 + 4 * growl) * t + side))
            y = np.tanh(2.5 * sweep(r, cut)) * env
            put(out[side], .55 * y + sub, at(b) + step * STEP)

    for b in list(range(9, 25)) + list(range(29, 38)):
        r = root(b)
        if b >= 29:
            for i, (step, steps) in enumerate(drop * 2):
                note(b, step + 16 * (i // 5), steps, r + (12 if i % 5 == 3 else 0), .9, 1.0)
        else:
            note(b, 0, 14, r, .8, .35 if b < 17 else .6)
            note(b, 14, 2, r + 12, .6, .6)
    for b in range(25, 29):  # the dark part: a long low drone that swells
        n = int(4 * BEAT * SR)
        t = np.arange(n) / SR
        f = float(hz(root(b, 28)))
        y = (np.sin(2 * np.pi * f * t) + .12 * np.sin(2 * np.pi * 2 * f * t)) * (.5 + .1 * (b - 25)) * np.minimum(1, t / .3) * np.clip((n / SR - t) / .05, 0, 1)
        for side in range(2): put(out[side], y, at(b))
    return out


def guitar_stem():
    """Palm-muted power-chord chugs through a hot amp, doubled left and right."""
    out = np.zeros((2, LOOP))
    groove = "x.x.xx.x..x.xx.x"
    for side, where in enumerate((-.8, .8)):
        rng, x = np.random.default_rng(2134 + side), np.zeros(LOOP)
        for b in list(range(17, 25)) + list(range(29, 37)):
            r = m.fit(chord(b)[0], 40)
            for half in (0, 1):
                for i, c in enumerate(groove):
                    if c != "x": continue
                    held = i in (13, 15) and b >= 29 and half
                    steps = 2 if held else .8
                    for p in (r, r + 7, r + 12):
                        y = m.pluck(p, steps * STEP, .5 * rng.uniform(.9, 1.05), rng, spot=.12, damp=.6 if not held else .2, ring=.5, count=24)
                        put(x, y, at(b) + (half * 16 + i) * STEP + abs(rng.normal(0, .004)) + .002 * (p - r))
        x = np.tanh(14 * x / np.abs(x).max())
        x = m.shape(x, lambda f: m.high(f, 90) * m.bell(f, 120, .6, 3) * m.bell(f, 1600, .8, 4) * m.low(f, 4800, 3))
        out += pan(x, where)
    return out


def fx_stem():
    """Noise risers into each big entry, a crash on it, and a sub hit."""
    rng, out = np.random.default_rng(2135), np.zeros((2, LOOP))
    for target, beats in ((9, 8), (17, 4), (29, 8)):
        n = int(beats * BEAT * SR)
        u = np.linspace(0, 1, n)
        x = rng.normal(0, 1, n)
        y = np.zeros(n); state = 0.0
        for i in range(0, n, 256):
            cut = 300 * 40 ** u[i]
            bb, aa = signal.butter(1, min(cut, SR / 2.2), fs=SR)
            seg, z = signal.lfilter(bb, aa, x[i:i + 256], zi=[state])
            y[i:i + 256], state = seg, z[0]
        y *= u ** 2
        for side, z in enumerate(pan(y, 0)): put(out[side], z, at(target) - beats * BEAT)
        c = crash(rng)
        for side, z in enumerate(pan(c, (-.4, .4)[target % 2])): put(out[side], z, at(target), 1.2)
    for b in (1, 5, 37):
        c = crash(rng, .8)
        for side, z in enumerate(pan(c, .3)): put(out[side], z, at(b), .5)
    return out


# ============================================================ mix
#   level (dB RMS while playing), hall send
STEMS = {"pad": (m.pad_stem, -22.5, .42), "tune": (m.tune_stem, -21, .45), "slide": (m.slide_stem, -27, .75),
         "keys": (m.keys_stem, -25.5, .30), "harp": (m.harp_stem, -32, .40),
         "break": (break_stem, -16.5, .06), "thump": (thump_stem, -20, 0), "reese": (reese_stem, -20, .02),
         "guitar": (guitar_stem, -24, .05), "fx": (fx_stem, -27, .3)}


def render(name):
    return name, STEMS[name][0]()


def main():
    out, folder = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None
    with ProcessPoolExecutor(4) as pool:
        stems = dict(pool.map(render, STEMS))
    stems = {k: x * 10 ** (STEMS[k][1] / 20) / m.loud(x) for k, x in stems.items()}

    # the break is muffled and far off at the start and end, open in the middle
    opened = bars_curve([(1, .1), (4.5, .25), (5, .4), (8.9, .75), (9, 1), (28, .35), (28.95, 1), (37, 1), (39, .35), (41, .1)])
    muffled = m.shape2(stems["break"], lambda f: m.low(f, 550, 2) * m.high(f, 60))
    stems["break"] = stems["break"] * opened ** 2 + muffled * (1 - opened) * .75

    # melodic parts lean back on every 180-bar downbeat and backbeat
    duck = np.zeros(LOOP)
    s = secs(.3)
    for b in list(range(9, 25)) + list(range(29, 38)):
        for beat in (0, 1, 2, 3): put(duck, (1 - np.exp(-s / .006)) * np.exp(-s / .11), at(b, beat))
    dry, send = np.zeros((2, LOOP)), np.zeros((2, LOOP))
    for name, x in stems.items():
        if name in ("pad", "tune", "slide", "keys", "harp", "guitar"): x = x * (1 - .3 * duck)
        if name == "reese": x = x * (1 - .45 * duck)
        dry += x
        send += STEMS[name][2] * x
    # the verses sit a step below the drop
    lift = bars_curve([(1, 1), (8.9, 1), (9, .8), (16.9, .8), (17, .9), (24.9, .9), (25, 1), (41, 1)])
    mix = (dry + m.room(send, 2.4, 5000, 3)) * 1.8 * lift
    mix = np.tanh(1.3 * mix) / 1.3
    mix = m.shape2(mix, lambda f: m.high(f, 30) * m.low(f, 15000, 2))

    raw = out + ".wav"
    m.save(raw, mix * .5)
    text = subprocess.run(["ffmpeg", "-i", raw, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    got = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", text)[-1])
    gain = min(10 ** ((LUFS - got) / 20) * .5, .89 / np.abs(mix).max())
    m.save(raw, mix * gain)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-c:a", "libmp3lame", "-b:a", "192k", out], check=True)
    os.remove(raw)
    print(f"wrote {out}: {LOOP / SR:.2f}s, peak {np.abs(mix * gain).max():.2f}, gain {gain:.2f}")
    if folder:
        os.makedirs(folder, exist_ok=True)
        for name, x in stems.items(): m.save(os.path.join(folder, name + ".wav"), x * 2)


if __name__ == "__main__":
    main()
