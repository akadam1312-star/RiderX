"""Instruments for the daily level soundtracks (compose_daily_levels.py): everything is synthesised.

The set follows what was measured in adam's references: kicks that fall from a high click to a deep
tail, a nearly pure sub bass, hazy detuned chords, a whistle that slides into its notes, and a
sung lead. The voice is built like a real one (a buzzing source through moving throat resonances)
with its pitch snapped to the notes, so it behaves as an instrument that sounds like tuned vocals.
"""
import numpy as np
from numba import njit
from scipy import signal

import compose_infinite_rock as rk

SR = rk.SR
eq, pan = rk.eq, rk.pan


def hz(p):
    return 440 * 2 ** ((np.asarray(p, float) - 69) / 12)


class Song:
    """Tempo, length and swing of a track, and the buffers its parts are written into."""

    def __init__(self, bpm, bars, swing=0.5):
        rk.configure(bpm, bars)
        self.bpm, self.bars, self.swing = bpm, bars, swing
        self.loop, self.total, self.step = rk.LOOP, rk.TOTAL, 15 / bpm

    def at(self, bar, step=0.0):
        """Sample index of a 16th in a bar (bars count from 1); swing delays every second 16th."""
        whole = np.floor(step / 2) * 2
        late = step - whole
        late = late * self.swing * 2 if late < 1 else 2 * self.swing + (late - 1) * 2 * (1 - self.swing)
        return int(((bar - 1) * 16 + whole + late) * self.step * SR)

    def empty(self, stereo=True):
        return np.zeros((self.total, 2) if stereo else self.total)

    def put(self, out, x, s, gain=1.0):
        s = max(0, int(s))
        n = min(len(x), len(out) - s)
        if n > 0:
            out[s:s + n] += x[:n] * gain


def fades(n, attack, release):
    t = np.arange(n) / SR
    return np.clip(t / attack, 0, 1) * np.clip((n / SR - t) / release, 0, 1)


# ====================================================================== drums and bass


def kick(kind="round", tail=37.0):
    """Falls from a click to a deep tail. tail: frequency in Hz it settles on."""
    long = {"round": 0.24, "hard": 0.20, "slide": 0.30}[kind]
    t = np.arange(int(long * SR)) / SR
    if kind == "slide":  # slow audible fall, driven hard: this one doubles as the bass
        f = tail + 55 * np.exp(-t / 0.040) + 260 * np.exp(-t / 0.0075)
        body = np.sin(2 * np.pi * np.cumsum(f) / SR)
        x = np.tanh(3.2 * body * np.exp(-t / 0.22)) * 0.95
    else:
        f = tail + 45 * np.exp(-t / 0.013) + 330 * np.exp(-t / 0.0062)
        body = np.sin(2 * np.pi * np.cumsum(f) / SR)
        x = np.tanh((2.6 if kind == "hard" else 1.5) * body * np.exp(-t / (0.11 if kind == "hard" else 0.09)))
    click = eq(np.random.default_rng(1).normal(size=len(t)), ("high", 1800), ("low", 9000)) * np.exp(-t / 0.0035)
    return (x + (0.16 if kind != "round" else 0.08) * click) * fades(len(t), 0.0004, 0.05)


def clap(soft=False):
    rng = np.random.default_rng(2)
    t = np.arange(int(0.34 * SR)) / SR
    out = []
    for side in range(2):
        n = eq(rng.normal(size=len(t)), ("high", 750), ("peak", 1400, 1.0, 6), ("low", 6000 if soft else 10000))
        env = sum(np.exp(-np.clip(t - d, 0, None) / 0.0045) * (t >= d) for d in (0, .009 + .001 * side, .019)) * 0.7 + 0.9 * np.exp(-t / 0.075) * (t > .019)
        out.append(n * env)
    return np.stack(out, 1) * 0.3 * fades(len(t), 0.0003, 0.08)[:, None]


def snap():
    """Dry rim/finger snap."""
    t = np.arange(int(0.12 * SR)) / SR
    n = np.random.default_rng(3).normal(size=len(t))
    x = 0.6 * np.sin(2 * np.pi * 1720 * t) * np.exp(-t / 0.009) + 0.4 * np.sin(2 * np.pi * 860 * t) * np.exp(-t / 0.014)
    return (x + 0.5 * eq(n, ("high", 2200), ("low", 9000)) * np.exp(-t / 0.018)) * fades(len(t), 0.0003, 0.03)


def hat(ring=0.022, seed=4):
    t = np.arange(int(min(0.4, ring * 8) * SR)) / SR
    metal = sum(np.sign(np.sin(2 * np.pi * f * t)) for f in (3170, 4210, 5330, 6470, 7930, 9110)) / 6
    n = np.random.default_rng(seed).normal(size=len(t))
    return eq(0.5 * metal + 0.6 * n, ("high", 7200), ("high", 6000)) * np.exp(-t / ring) * fades(len(t), 0.0003, 0.02)


def tom(p=45):
    """Short tuned knock around 110 Hz that doubles the off-beat kicks."""
    t = np.arange(int(0.2 * SR)) / SR
    f = hz(p) * (1 + 1.4 * np.exp(-t / 0.012))
    return np.tanh(2 * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.10)) * fades(len(t), 0.001, 0.05)


def crash(seconds=2.2):
    t = np.arange(int(seconds * SR)) / SR
    n = np.random.default_rng(5).normal(size=(len(t), 2))
    return eq(n, ("high", 3200), ("low", 12000)) * (np.exp(-t / 0.5) * fades(len(t), 0.002, 0.3))[:, None] * 0.5


def sub(song, notes, grit=0.25, late=0.0, glide=0.03, fade=0.02):
    """808: nearly a sine. notes: (start sample, end sample, pitch, slide in semitones at the end)."""
    curve, level, now, before = np.full(song.total, 36.0), np.zeros(song.total), None, 0
    for s, e, p, slide in sorted(notes):
        s += int(late * SR)
        if s - before > 0.09 * SR: now = None  # after a rest it starts on its own pitch
        before = e
        n = e - s
        if n < 400: continue
        t = np.arange(n) / SR
        c = p + ((now if now is not None else p) - p) * np.exp(-t / glide)
        if slide: c = c + slide * np.clip((t - t[-1] * .45) / (t[-1] * .4), 0, 1) ** 1.5
        curve[s:e], curve[e:], now = c, c[-1], p
        level[s:e] = np.clip(t / 0.004, 0, 1) * np.exp(-t / 1.6) * np.clip((t[-1] - t) / fade, 0, 1)
    x = np.sin(2 * np.pi * np.cumsum(hz(curve)) / SR) * level
    return np.tanh(1.5 * x) + grit * eq(np.tanh(6 * x) , ("high", 90), ("low", 900))


# ====================================================================== synths


def saw(freq, start=0.0):
    """Saw with a moving pitch, smoothed at the jump so it doesn't alias."""
    dt = freq / SR
    ph = (np.cumsum(dt) + start) % 1
    w = 2 * ph - 1
    a, b = ph < dt, ph > 1 - dt
    w[a] -= 2 * ph[a] / dt[a] - (ph[a] / dt[a]) ** 2 - 1
    w[b] -= ((ph[b] - 1) / dt[b]) ** 2 + 2 * (ph[b] - 1) / dt[b] + 1
    return w


def pad(song, chords, seed, wow=0.22, rate=1.8, bright=1800, attack=0.05, release=0.18, voices=4, spread=0.10):
    """Held detuned chords that waver together, like a stretched old sample. chords: (start, end, pitches, level)."""
    rng, out = np.random.default_rng(seed), song.empty()
    t_all = np.arange(song.total) / SR
    cycles = max(1, round(rate * song.loop / SR))  # a whole number per loop keeps the seam clean
    waver = wow * np.sin(2 * np.pi * cycles * t_all / (song.loop / SR)) * (0.8 + 0.2 * np.sin(2 * np.pi * 7 * t_all / (song.loop / SR)))
    for s, e, pitches, level in chords:
        n = min(e - s + int(release * SR), song.total - s)
        env = fades(n, attack, release) * level
        for i, p in enumerate(pitches):
            for k in range(voices):
                det = spread * (k - (voices - 1) / 2) / ((voices - 1) / 2) + rng.normal(0, .01)
                x = saw(hz(p + det + waver[s:s + n]), rng.random())
                out[s:s + n] += pan(x * env, 0.85 * (k - (voices - 1) / 2) / ((voices - 1) / 2) * (1 if i % 2 else -1)) / voices
    return eq(out, ("high", 140), ("low", bright), ("low", bright * 1.7))


def whistle(song, notes, breath=0.03, octave=0.12):
    """A pure lead that slides up into its notes. notes: (start, end, pitch, scoop in semitones)."""
    out = song.empty(False)
    rng = np.random.default_rng(9)
    for s, e, p, scoop in notes:
        n = min(e - s + int(0.05 * SR), song.total - s)
        t = np.arange(n) / SR
        c = p - scoop * (1 - np.clip((t - 0.05) / 0.055, 0, 1) ** 1.3) if scoop else np.full(n, float(p))
        c = c + 0.12 * np.clip((t - .25) / .2, 0, 1) * np.sin(2 * np.pi * 5.4 * t)
        ph = 2 * np.pi * np.cumsum(hz(c)) / SR
        x = np.sin(ph) + octave * np.sin(2 * ph) + 0.05 * np.sin(3 * ph)
        x += breath * eq(rng.normal(size=n), ("high", 2500), ("low", 8000))
        out[s:s + n] += x * fades(n, 0.008, 0.06) * (0.75 + 0.25 * np.exp(-t / 0.12))
    return out


def bell(p, seconds=0.9, index=1.6, ratio=3.0):
    """Soft FM pluck between a bell and a toy piano."""
    t = np.arange(int(seconds * SR)) / SR
    f = float(hz(p))
    m = np.sin(2 * np.pi * f * ratio * t) * index * np.exp(-t / 0.06)
    x = np.sin(2 * np.pi * f * t + m) + 0.35 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t / 0.12)
    return x * np.exp(-t / (seconds * .3)) * fades(len(t), 0.0015, 0.1)


def buzz(song, notes, glide=0.018, cut=2600, q=1.4):
    """Hard synth lead: stacked saws and a square through a filter that snaps open on every note."""
    curve, level, opened, now = np.full(song.total, 60.0), np.zeros(song.total), np.zeros(song.total), None
    for s, e, p, bend in sorted(notes):
        n = min(e, song.total) - s
        t = np.arange(n) / SR
        c = p + ((now if now is not None else p) - p) * np.exp(-t / glide)
        if bend: c = c + bend * np.clip((t - t[-1] * .35) / (t[-1] * .5), 0, 1) ** 2
        curve[s:s + n], curve[s + n:], now = c, c[-1], p
        level[s:s + n] = fades(n, 0.002, 0.02) * (0.7 + 0.3 * np.exp(-t / 0.08))
        opened[s:s + n] = np.exp(-t / 0.10)
    out = song.empty()
    for k, det in enumerate((-0.16, -0.06, 0.05, 0.15)):
        out += pan(saw(hz(curve + det), .23 * k) * level, (-.8, -.3, .3, .8)[k])
    square = np.tanh(6 * np.sin(2 * np.pi * np.cumsum(hz(curve - 12)) / SR)) * level
    out += 0.5 * pan(square, 0)
    dark, light = eq(out, ("low", cut * .55, q)), eq(out, ("low", cut * 2.2, q))
    mix = signal.sosfiltfilt(rk.biquad("low", 60)[None], opened)[:, None].clip(0, 1)
    return np.tanh(0.9 * (dark * (1 - mix) + light * mix))


# ====================================================================== the voice
# throat resonances in Hz for each vowel
VOWELS = {"a": (760, 1180, 2550), "e": (560, 1850, 2600), "i": (330, 2350, 3050), "o": (560, 900, 2500), "u": (350, 900, 2350),
          "A": (690, 1720, 2520), "@": (520, 1450, 2500), "m": (260, 1100, 2200)}
WIDTHS = np.array([75.0, 95.0, 140.0, 220.0, 300.0])


@njit(cache=True, fastmath=True)
def throat(x, formants, widths, hop):
    """Five resonators in a row whose centres move, as the mouth changes shape."""
    y1, y2, out = np.zeros(5), np.zeros(5), np.empty(len(x))
    a, b, c = np.zeros(5), np.zeros(5), np.zeros(5)
    for i in range(len(x)):
        if i % hop == 0:
            k = i // hop
            for j in range(5):
                r = np.exp(-np.pi * widths[j] / 44100)
                c[j] = -r * r
                b[j] = 2 * r * np.cos(2 * np.pi * formants[k, j] / 44100)
                a[j] = 1 - b[j] - c[j]
        v = x[i]
        for j in range(5):
            v = a[j] * v + b[j] * y1[j] + c[j] * y2[j]
            y2[j], y1[j] = y1[j], v
        out[i] = v
    return out


def sing(song, notes, seed=1, size=1.0, tune=0.016, breath=0.035, detune=0.0, vibrato=0.18):
    """One singer. notes: (start, end, pitch, syllable).

    A syllable is a consonant (h s t d n w y l k, or none) and one or two vowels it moves through;
    '<' in front slides up into the note, '>' at the end lets it fall. size: >1 = smaller throat."""
    rng = np.random.default_rng(seed)
    HOP, n = 64, song.total
    pitch, voiced, noise, hiss = np.full(n, 60.0), np.zeros(n), np.zeros(n), np.zeros(n)
    keys, now, before = [(0, VOWELS["@"])], None, -9e9
    for s, e, p, text in sorted(notes):
        s = max(0, s + int(rng.normal(0, 0.004) * SR))
        e = min(e, n)
        scoop, fall = text.startswith("<"), text.endswith(">")
        text = text.strip("<>")
        cons, vow = (text[0], text[1:]) if text[0] in "hstdnwylk" else ("", text)
        m, t = e - s, np.arange(e - s) / SR
        if m < 600: continue
        tied = s - before < 0.03 * SR and not cons
        start = now if now is not None and s - before < 0.12 * SR else p - (0 if tied else 0.6)
        c = p + (start - p) * np.exp(-t / tune)  # snaps to the note, the way pitch correction does
        if scoop: c = c - 3.0 * np.exp(-t / 0.05)
        c = c + vibrato * np.clip((t - 0.28) / 0.25, 0, 1) * np.sin(2 * np.pi * 5.3 * t + rng.uniform(0, 6))
        if fall: c = c - 7 * np.clip((t - t[-1] * .5) / (t[-1] * .5), 0, 1) ** 1.6
        pitch[s:e], pitch[e:], now = c + detune + rng.normal(0, .02), c[-1] + detune, p
        gap = {"": 0.0, "h": 0.045, "s": 0.075, "t": 0.03, "k": 0.032, "d": 0.018}.get(cons, 0.0)
        env = np.clip((t - gap) / (0.004 if tied else 0.014), 0, 1) * np.clip((t[-1] - t) / 0.035, 0, 1) * (0.86 + 0.14 * np.exp(-t / .1))
        if cons in "nml" and cons: env *= 0.45 + 0.55 * np.clip((t - .04) / .03, 0, 1)
        if fall: env *= np.clip(1.6 * (1 - t / t[-1]), 0, 1)
        voiced[s:e] = env
        noise[s:e] += breath * env
        if cons == "h": noise[s:e] += 0.30 * np.exp(-((t - .03) / .022) ** 2)
        if cons == "s": hiss[s:e] += 0.22 * np.exp(-((t - .04) / .026) ** 2)
        if cons in ("t", "k", "d"): hiss[s:e] += (0.34 if cons != "d" else .14) * np.exp(-np.clip(t - .006, 0, None) / 0.009) * (t > .006)
        lead = {"w": "u", "y": "i", "n": "m", "l": "@"}.get(cons)
        a = VOWELS[vow[0]]
        if lead:
            keys += [(s, VOWELS[lead]), (s + int(.03 * SR), VOWELS[lead])]
        keys += [(s + int((.075 if lead else .012) * SR), a), (s + int(m * .55), a)]
        if len(vow) > 1: keys.append((s + int(m * .82), VOWELS[vow[1]]))
        before = e
    keys.sort(key=lambda k: k[0])
    grid = np.arange(0, n + HOP, HOP)
    F = np.stack([np.interp(grid, [k[0] for k in keys], [k[1][j] for k in keys]) for j in range(3)] + [np.full(len(grid), 3500.0), np.full(len(grid), 4400.0)], 1) * size
    f0 = hz(pitch)
    F[:, 0] = np.maximum(F[:, 0], 1.03 * f0[np.minimum(grid, n - 1)])  # singers open their mouth on high notes
    F[:, 1] = np.maximum(F[:, 1], F[:, 0] + 250)
    source = eq(saw(f0, rng.random()), ("low", 7000, 0.6)) * voiced
    air = rng.normal(size=n)
    x = throat(source + air * noise * 1.6, F, WIDTHS, HOP)
    x = eq(x, ("peak", 3200, 0.6, 10), ("high", 150))
    return x + eq(air, ("high", 4800), ("low", 11000)) * hiss * 0.5


def vocal(song, notes, seed=1, size=1.0, harmony=(), octave=0.0, width=0.6, drive=2.2, shine=0.16, **how):
    """A finished lead vocal: main take, two doubles left and right, optional harmonies.

    harmony: functions that turn a (start sample, pitch) into another pitch."""
    main = sing(song, notes, seed, size, **how)
    out = pan(main, 0)
    for k, side in ((1, -width), (2, width)):
        double = [(s + int(.011 * k * SR), e, p, t) for s, e, p, t in notes]
        out += 0.42 * pan(sing(song, double, seed + 10 * k, size * (1 + .02 * k), detune=.07 * (-1) ** k, **how), side)
    for k, f in enumerate(harmony):
        part = [(s, e, f(s, p), t) for s, e, p, t in notes]
        for side in (-1, 1):
            out += 0.40 * pan(sing(song, part, seed + 50 + 7 * k + side, size, detune=.05 * side, **how), side * (.45 + .3 * k))
    if octave:
        out += octave * pan(sing(song, [(s, e, p - 12, t) for s, e, p, t in notes], seed + 90, size * .96, **how), 0)
    out /= np.percentile(np.abs(out[np.abs(out) > 1e-4]), 98)
    out = rk.squash(np.tanh(drive * out) / drive, 0.12, 3, 0.01, 0.0004)
    # the airy top of a close, bright vocal recording
    return out + shine * eq(np.tanh(7 * eq(out, ("high", 2300))), ("high", 5200), ("high", 4200), ("low", 13000))


# ====================================================================== mixing


def duck(song, x, hits, depth, hold=0.09, back=0.10):
    """Pushes a part down whenever a kick lands. hits: sample positions."""
    t = np.arange(int((hold + back) * SR)) / SR
    dip = 1 - depth * np.clip((hold + back - t) / back, 0, 1)
    gain = np.ones(len(x))
    for s in hits:
        s %= song.loop
        n = min(len(dip), len(x) - s)
        gain[s:s + n] = np.minimum(gain[s:s + n], dip[:n])
    gain = signal.sosfiltfilt(rk.biquad("low", 90)[None], gain)
    return x * (gain[:, None] if x.ndim > 1 else gain)


def tone(x, gains):
    """Broad tone control on a loop. gains: dB at 40, 90, 180, 370, 750, 1500, 3000, 6000, 12000 Hz."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    curve = np.interp(np.log2(np.maximum(f, 20)), np.log2([40, 90, 180, 370, 750, 1500, 3000, 6000, 12000]), gains)
    return np.fft.irfft(np.fft.rfft(x, axis=0) * (10 ** (curve / 20))[:, None], len(x), axis=0)
