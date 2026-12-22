"""Composes and renders the soundtrack for levels 1-10: dark synth-string pop, 135 BPM, F minor.

Usage: python3 tools/compose_levels_1_10.py out.mp3 [stems_dir]
Needs: pip install mido numpy scipy numba; apt install ffmpeg
       and the Salamander Grand Piano samples (see PIANO_DIR below).

adam's brief: the mood of a dark, driving 135 BPM pop reference (style only, nothing copied),
synth strings up front, only a little piano played as short staccato octaves and syncopated
chord stabs, and a soft undertone under everything.

Nothing here is a General MIDI sound. The synth strings, bass, undertone and drums are
synthesised below. The piano is the Salamander Grand Piano by Alexander Holm (CC BY 3.0,
https://github.com/sfzinstruments/SalamanderGrandPiano): set PIANO_DIR to its Samples folder.
"""
import os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy import signal

import compose_infinite_rock as rk

rk.configure(135, 68)
SR, BEAT, LOOP, TOTAL = rk.SR, rk.BEAT, rk.LOOP, rk.TOTAL
eq, pan, space, at_level = rk.eq, rk.pan, rk.space, rk.at_level
PIANO_DIR = os.environ.get("PIANO_DIR", "/home/user/dl/sal/repo/Samples")


def at(bar, beat=0.0):
    """Sample index of a beat inside a bar (bars count from 1)."""
    return int(((bar - 1) * 4 + beat) * BEAT * SR)


def hz(p):
    return 440 * 2 ** ((p - 69) / 12)


# ====================================================================== harmony: one chord a bar
# name: (bass root, chord tones around middle C)
FM, DB, BBM, C, EB = (29, [53, 56, 60, 65]), (37, [53, 56, 61, 65]), (34, [53, 58, 61, 65]), \
    (36, [52, 55, 60, 64]), (39, [55, 58, 63, 67])
VERSE, DROP = [FM, DB, BBM, C], [DB, EB, FM, C]
# (first bar, last bar, progression, section)
FORM = [(1, 8, VERSE, "intro"), (9, 24, VERSE, "verse"), (25, 32, DROP, "break"), (33, 48, DROP, "drop"),
        (49, 56, VERSE, "bridge"), (57, 64, DROP, "drop"), (65, 68, VERSE, "outro")]
CHORD, PART = {}, {}
for a, b, prog, name in FORM:
    for bar in range(a, b + 1):
        CHORD[bar], PART[bar] = prog[(bar - a) % 4], name


def bars(*names):
    return [b for b in range(1, 69) if PART[b] in names]


# ====================================================================== the parts as notes
# piano motif, one entry per bar of VERSE: (16th step, pitch); played as octaves
MOTIF = [[(0, 65), (3, 72), (6, 68), (8, 67), (10, 65), (12, 60)],
         [(0, 65), (3, 68), (6, 73), (8, 72), (10, 68), (14, 65)],
         [(0, 65), (3, 70), (6, 73), (8, 70), (10, 68), (12, 65)],
         [(0, 64), (2, 67), (4, 72), (7, 70), (8, 67), (11, 64), (14, 60)]]
STAB_STEPS = ([0, 3, 6, 10, 12], [0, 3, 6, 8, 11, 14])  # syncopated chord hits, alternating bars
# lead synth strings over DROP, 8 bars: (beat in the 8 bars, length, pitch)
LEAD = [(0, 1.5, 68), (1.5, .5, 65), (2, 1, 68), (3, 1, 70),
        (4, 2, 72), (6, 1, 70), (7, 1, 67),
        (8, 1.5, 68), (9.5, .5, 67), (10, 2, 65),
        (12, 1, 64), (13, 1, 67), (14, 2, 72),
        (16, 1, 68), (17, 1, 72), (18, 2, 73),
        (20, 1.5, 75), (21.5, .5, 73), (22, 1, 72), (23, 1, 70),
        (24, 1, 72), (25, 1, 68), (26, 1, 65), (27, 1, 67),
        (28, 3, 64), (31, 1, 67)]


# ====================================================================== piano (sampled)
_SAMPLES = {}


def piano_sample(pitch, layer):
    """Nearest Salamander sample (they are a minor third apart), tuned to the pitch."""
    names = "C D# F# A".split()
    base = min((p for p in range(21, 109) if p % 12 in (0, 3, 6, 9)), key=lambda p: abs(p - pitch))
    key = (base, layer)
    if key not in _SAMPLES:
        f = f"{PIANO_DIR}/{names[(base % 12) // 3]}{base // 12 - 1}v{layer}.flac"
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", f, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                             capture_output=True, check=True).stdout
        _SAMPLES[key] = np.frombuffer(raw, "<f4").reshape(-1, 2)[: 3 * SR].astype(float)
    x = _SAMPLES[key]
    ratio = 2 ** ((pitch - base) / 12)
    pos = np.arange(0, len(x) - 1, ratio)
    return np.stack([np.interp(pos, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)


def piano():
    rng = np.random.default_rng(31)
    out = np.zeros((TOTAL, 2))

    def strike(s, pitch, beats, layer, vel):
        x = piano_sample(pitch, layer)
        hold = int(beats * BEAT * SR)
        n = min(len(x), hold + int(0.35 * SR))
        env = np.ones(n)
        env[hold:] = np.exp(-np.arange(n - hold) / (0.07 * SR))  # damper comes down: staccato
        s = max(0, s + int(rng.normal(0, 0.004) * SR))
        n = min(n, TOTAL - s)
        out[s:s + n] += x[:n] * env[:n, None] * vel * (1 + rng.normal(0, 0.06))

    motif_bars = bars("intro", "bridge", "outro") + [b for b in bars("verse") if (b - 9) % 8 >= 4]
    for bar in motif_bars:
        for step, p in MOTIF[(bar - 1) % 4]:
            for q, v in ((p, 1.0), (p + 12, 0.7)):  # octaves, like the reference
                strike(at(bar, step / 4), q, 0.22, 8, v)
    for bar in bars("break", "drop"):
        if PART[bar] == "drop" and bar % 2 == 0:
            continue  # only a little piano in the drops: every other bar
        root, tones = CHORD[bar]
        for step in STAB_STEPS[bar % 2]:
            for q in [root + 12, root + 24] + [t + 12 for t in tones[1:]]:
                strike(at(bar, step / 4), q, 0.2, 12, 0.32)
    out = eq(out, ("high", 70), ("peak", 3000, 0.8, 1.5))
    return at_level(out + 0.3 * space(out, 2.2, 6000, 41), -25.5)


# ====================================================================== synth strings


def saw(freq, t_or_phase, phase=True):
    """Band-limited saw from a running phase in cycles (or seconds when phase=False)."""
    ph = (t_or_phase if phase else freq * t_or_phase) % 1
    dt = np.broadcast_to(freq / SR, ph.shape)
    w = 2 * ph - 1
    a, b = ph < dt, ph > 1 - dt
    w[a] -= 2 * ph[a] / dt[a] - (ph[a] / dt[a]) ** 2 - 1
    w[b] -= ((ph[b] - 1) / dt[b]) ** 2 + 2 * (ph[b] - 1) / dt[b] + 1
    return w


def ensemble(x, seed):
    """String-machine chorus: three slowly wobbling delays per side."""
    rng = np.random.default_rng(seed)
    n = len(x)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    for c in (0, 1):
        for k in range(3):
            d = 0.012 + 0.003 * np.sin(2 * np.pi * (0.55 + 0.1 * k) * t + rng.random() * 6.3) \
                + 0.0006 * np.sin(2 * np.pi * 6.1 * t + rng.random() * 6.3)
            out[:, c] += np.interp(t - d, t, x[:, c], left=0)
    return 0.5 * x + 0.5 * out / 3


def section_notes(n, attack, release, freq, rng, voices=7, spread=0.16):
    t = np.arange(n) / SR
    out = np.zeros((n, 2))
    for k in range(voices):
        f = freq * 2 ** (spread * (k - voices // 2) / (voices // 2) / 12)
        out += pan(saw(f, t + rng.random() / f, phase=False), 0.9 * (k - voices // 2) / (voices // 2))
    env = np.minimum(1, t / attack) * np.minimum(1, (t[-1] - t) / release)
    return out * env[:, None] / voices


def pads():
    """Held chords, swelling in, slightly darker in the quiet parts."""
    rng = np.random.default_rng(5)
    out = np.zeros((TOTAL, 2))
    for bar in range(1, 69):
        n = int(4.6 * BEAT * SR)
        for p in CHORD[bar][1]:
            x = section_notes(n, 0.35, 0.5, hz(p + 12), rng)
            quiet = PART[bar] in ("intro", "outro")
            s = at(bar)
            out[s:s + n] += x * (0.45 if quiet else 1.0)
    out = ensemble(eq(out, ("high", 180), ("low", 2600, 0.6), ("low", 3400, 0.6)), 6)
    return at_level(out + 0.55 * space(out, 3.0, 4200, 7), -22)


def ostinato():
    """Short bowed 16ths on chord tones, driving the breakdown and the drops."""
    rng = np.random.default_rng(9)
    out = np.zeros((TOTAL, 2))
    cache = {}
    order = [0, 2, 3, 2, 1, 2, 3, 2]
    for bar in bars("break", "drop"):
        tones = [p + 12 for p in CHORD[bar][1]]
        soft = PART[bar] == "break"
        for i in range(16):
            if soft and i % 2:
                continue
            p = tones[order[i % 8]] + (12 if i % 8 == 0 and not soft else 0)
            if p not in cache:
                n = int(0.2 * SR)
                t = np.arange(n) / SR
                cache[p] = section_notes(n, 0.006, 0.02, hz(p), rng, voices=5, spread=0.12) * np.exp(-t / 0.07)[:, None]
            s = at(bar, i / 4)
            accent = 1.0 if i % 4 == 0 else 0.65
            ramp = 0.35 + 0.65 * (bar - 25) / 8 if soft else 1.0  # the breakdown builds up
            out[s:s + len(cache[p])] += cache[p] * accent * ramp
    out = ensemble(eq(np.tanh(1.4 * out), ("high", 300), ("low", 4500)), 10)
    return at_level(out + 0.35 * space(out, 1.6, 4500, 11), -25)


def lead():
    """The melody on a bowed synth-string lead: glides between notes, vibrato on long ones."""
    rng = np.random.default_rng(13)
    starts = [33, 41, 57]
    curve, level = np.full(TOTAL, 65.0), np.zeros(TOTAL)
    for first in starts:
        lift = 12 if first == 57 else 0
        for beat, length, p in LEAD:
            s = at(first, beat)
            n = int(length * BEAT * SR)
            t = np.arange(n) / SR
            prev = curve[s - 1]
            c = p + lift + (prev - p - lift) * np.exp(-t / 0.035)  # portamento
            if length >= 1:
                c += 0.22 * np.clip((t - 0.25) / 0.3, 0, 1) * np.sin(2 * np.pi * 5.4 * t)
            curve[s:s + n] = c
            curve[s + n:] = c[-1]
            level[s:s + n] = np.minimum(1, t / 0.06) * np.minimum(1, (t[-1] - t) / 0.04 + 0.3) * (0.92 + 0.08 * rng.random())
    level = signal.sosfilt(np.array([rk.biquad("low", 30)]), level)
    phase = np.cumsum(hz(curve)) / SR
    out = np.zeros((TOTAL, 2))
    for k, det in enumerate((-0.09, 0, 0.11)):
        f = hz(curve) * 2 ** (det / 12)
        ph = np.cumsum(f) / SR + rng.random()
        out += pan(saw(f, ph) * level, (-0.4, 0, 0.4)[k])
    out += 0.4 * pan(np.sin(2 * np.pi * phase) * level, 0)  # body
    out = ensemble(eq(out, ("high", 220), ("peak", 1200, 0.8, 2), ("low", 3600, 0.7)), 14)
    mono = out.mean(1)
    out = rk.echo(mono, 0.75, 0.28) + 0.3 * space(out, 2.4, 5000, 15)
    return at_level(out, -19)


# ====================================================================== undertone and bass


def undertone():
    """The soft bed under everything: warm low sine and a muffled triangle a fifth and octave up,
    gliding with the chord roots and breathing slowly."""
    roots = np.zeros(TOTAL)
    for bar in range(1, 69):
        roots[at(bar): at(bar + 1)] = CHORD[bar][0] + 12
    roots[at(69):] = roots[at(68)]
    roots = signal.sosfiltfilt(np.array([rk.biquad("low", 3)]), roots)  # slow glides
    t = np.arange(TOTAL) / SR
    ph = np.cumsum(hz(roots)) / SR
    tri = lambda x: 2 * np.abs(2 * (x % 1) - 1) - 1
    x = np.sin(2 * np.pi * ph) + 0.35 * tri(2 * ph + 0.1) + 0.18 * tri(3 * ph + 0.3)
    x = eq(x, ("low", 380), ("low", 520))
    breathe = 0.8 + 0.2 * np.sin(2 * np.pi * t / (8 * 4 * BEAT))
    out = pan(x * breathe, -0.15) + pan(np.roll(x, 400) * breathe, 0.15)
    return at_level(out, -25)


def bass():
    """Pulsing synth bass: 8ths in the verses, rolling 16ths in the drops."""
    rng = np.random.default_rng(17)
    out = np.zeros(TOTAL)
    for bar in bars("verse", "drop"):
        root = CHORD[bar][0]
        drop = PART[bar] == "drop"
        steps = range(16) if drop else range(0, 16, 2)
        for i in steps:
            p = root + (12 if drop and i % 4 == 2 else 0)
            n = int((0.22 if drop else 0.45) * BEAT * SR)
            t = np.arange(n) / SR
            f = hz(p)
            w = 0.6 * saw(f, t + rng.random() / f, phase=False) + 0.6 * saw(f * 1.004, t, phase=False) + np.sin(2 * np.pi * f * t)
            env = np.minimum(1, t / 0.003) * np.exp(-t / (0.09 if drop else 0.16))
            s = at(bar, i / 4)
            out[s:s + n] += w * env * (1.0 if i % 4 == 0 else 0.8)
    out = eq(np.tanh(1.6 * out), ("low", 900), ("high", 35), ("peak", 90, 0.8, 3))
    return at_level(pan(out, 0), -18)


# ====================================================================== drums (all synthesised)


def kick_hit(n):
    t = np.arange(n) / SR
    f = 48 + 110 * np.exp(-t / 0.03)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.28)
    return np.tanh(1.8 * x) + 0.3 * np.exp(-t / 0.002) * np.random.default_rng(1).normal(size=n)


def clap_hit(n, rng):
    t = np.arange(n) / SR
    noise = eq(rng.normal(size=n), ("peak", 1300, 1.2, 8), ("high", 700), ("low", 7000))
    env = sum(np.exp(-np.clip(t - d, 0, None) / 0.006) * (t >= d) for d in (0, 0.009, 0.019))
    env += 0.6 * np.exp(-np.clip(t - 0.028, 0, None) / 0.11) * (t >= 0.028)
    return noise * env


def hat_hit(n, rng, decay):
    t = np.arange(n) / SR
    return eq(rng.normal(size=n), ("high", 7500), ("peak", 10000, 1, 4)) * np.exp(-t / decay)


def drums():
    rng = np.random.default_rng(23)
    kick, clap, hats = np.zeros(TOTAL), np.zeros(TOTAL), np.zeros(TOTAL)
    k_, c_ = kick_hit(int(0.5 * SR)), clap_hit(int(0.4 * SR), rng)
    closed, opened = hat_hit(int(0.08 * SR), rng, 0.022), hat_hit(int(0.4 * SR), rng, 0.14)

    def put(buf, s, x, g=1.0):
        n = min(len(x), TOTAL - s)
        buf[s:s + n] += x[:n] * g

    for bar in range(1, 69):
        part = PART[bar]
        for beat in range(4):
            if part in ("verse", "drop"):
                put(kick, at(bar, beat), k_)
            if part == "bridge" and beat == 0:
                put(kick, at(bar, 0), k_, 0.8)
            if part in ("verse", "drop") and beat in (1, 3):
                put(clap, at(bar, beat), c_)
            if part == "bridge" and beat == 2:
                put(clap, at(bar, 2), c_, 0.8)
            if part == "verse" or (part == "intro" and bar >= 5):
                put(hats, at(bar, beat + .5), opened if part == "verse" else closed, 0.6 if part == "verse" else 0.35)
            if part == "drop":
                for q in range(4):
                    put(hats, at(bar, beat + q / 4), opened if q == 2 else closed, (1.0, 0.45, 0.75, 0.5)[q])
            if part in ("break", "bridge") and bar % 2 == 0:
                put(hats, at(bar, beat + .5), closed, 0.4)
    # snare roll into the drop, getting faster and louder
    roll = [(31, b / 2) for b in range(8)] + [(32, b / 4) for b in range(16)]
    for k, (bar, beat) in enumerate(roll):
        put(clap, at(bar, beat), c_, 0.25 + 0.75 * k / len(roll))
    # riser: noise sweeping up through the breakdown's last two bars
    s, e = at(31), at(33)
    t = np.arange(e - s) / (e - s)
    noise = rng.normal(size=e - s)
    sweep = np.zeros(e - s)
    for j in range(16):
        a, b = j * len(t) // 16, (j + 1) * len(t) // 16
        sweep[a:b] = eq(noise[a:b], ("peak", 600 * 2 ** (j / 3.5), 2, 12), ("high", 400))
    hats[s:e] += 0.5 * sweep * t ** 2
    # crashes on the downbeats of sections
    crash = hat_hit(int(2.2 * SR), rng, 0.7) * 0.8 + eq(rng.normal(size=int(2.2 * SR)), ("high", 3000)) \
        * np.exp(-np.arange(int(2.2 * SR)) / SR / 0.5) * 0.4
    for bar in (9, 25, 33, 49, 57):
        put(hats, at(bar), crash)
    stereo = pan(kick, 0) + pan(clap * 0.55, 0) + 0.22 * (pan(hats, -0.2) * 0.7 + pan(np.roll(hats, 300), 0.3) * 0.7)
    stereo += 0.18 * space(clap * 0.55 + 0.22 * hats, 1.1, 6000, 25)
    return at_level(np.tanh(1.2 * stereo), -15.5), kick


# ====================================================================== mix


def main():
    parts = (piano, pads, ostinato, lead, undertone, bass)
    with ProcessPoolExecutor(4) as pool:
        jobs = {p.__name__: pool.submit(p) for p in parts}
        done = {k: j.result() for k, j in jobs.items()}
    done["drums"], kick = drums()
    # pads, bass and strings breathe with the kick (side-chain)
    level = np.convolve(np.abs(rk.fold(kick)), np.ones(600) / 600, "same")
    duck = 1 - 0.45 * np.clip(level / np.percentile(level, 99), 0, 1)
    for soft in ("pads", "ostinato", "bass", "undertone"):
        done[soft] = done[soft] * duck[:, None]
    # the intro and outro sound a little closed in, so the verse opens up
    points = [(1, 0.4), (8.5, 0.6), (9, 1), (64.9, 1), (65, 0.55), (69, 0.4)]
    x = np.arange(LOOP) / (4 * BEAT * SR) + 1
    openness = np.interp(x, [b for b, _ in points], [v for _, v in points])[:, None]
    for name in ("pads", "piano", "undertone"):
        done[name] = done[name] * (0.55 + 0.45 * openness) + eq(done[name], ("low", 900)) * 0.45 * (1 - openness)
    rk.master(done, *sys.argv[1:3])


if __name__ == "__main__":
    main()
