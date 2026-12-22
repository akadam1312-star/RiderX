"""Composes and renders the breakcore infinite-mode track: original, G minor, 170 BPM.

Usage: python3 tools/compose_infinite_breakcore.py out.mp3 [stems_dir]
Needs the same packages as compose_infinite_rock.py, whose guitars, amp and mixer it uses.

The drum loop is performed here, then cut into eighth-note slices that are reordered,
repeated, reversed and re-pitched, the way breakcore treats a sampled drum break.
"""
import sys
from concurrent.futures import ProcessPoolExecutor

import mido
import numpy as np
from numba import njit

import compose_infinite_rock as rk

rk.configure(170, 96)
SR, BEAT, LOOP, TOTAL = rk.SR, rk.BEAT, rk.LOOP, rk.TOTAL
eq = rk.eq

# ====================================================================== harmony: 2 bars a chord
# root (semitones above low D), chord tones
EB, DM, CM, GM = (1, [63, 67, 70, 74]), (0, [62, 65, 69, 72]), (10, [60, 63, 67, 74]), (5, [62, 65, 67, 70])
D7, BB = (0, [60, 62, 66, 69]), (8, [62, 65, 70, 74])
A, B, R = [EB, DM, CM, GM], [CM, D7, GM, BB], [GM, GM, GM, GM]
FORM = [(1, "A"), (9, "A"), (17, "A"), (25, "R"), (33, "B"), (41, "B"), (49, "A"), (57, "R"), (65, "A"),
        (73, "B"), (81, "B"), (89, "A")]
CHORD = {}
for start, name in FORM:
    for i in range(8):
        CHORD[start + i] = {"A": A, "B": B, "R": R}[name][i // 2]

# ====================================================================== melody
# (beat within 8 bars, length, pitch)
THEME_A = [(0, 3, 79), (3, 1, 77), (4, 1.5, 74), (5.5, 1.5, 70), (7, 1, 72),
           (8, 3, 74), (11, 1, 72), (12, 3, 69), (15, 1, 70),
           (16, 2, 72), (18, 1, 74), (19, 1, 75), (20, 3, 79), (23, 1, 77),
           (24, 1.5, 74), (25.5, .5, 72), (26, 3, 70), (29, 1, 69), (30, 2, 67)]
THEME_B = [(0, 1.5, 75), (1.5, 1.5, 79), (3, 1, 82), (4, 3, 84), (7, 1, 82),
           (8, 2, 81), (10, 1, 78), (11, 1, 81), (12, 3, 74), (15, 1, 72),
           (16, 1.5, 74), (17.5, 1.5, 79), (19, 1, 81), (20, 3, 82), (23, 1, 81),
           (24, 2, 77), (26, 2, 74), (28, 1, 72), (29, 1, 70), (30, 2, 72)]
STABS = [(0, .5, 79), (.75, .5, 79), (1.5, .75, 82), (6, .5, 80), (6.75, 1, 79)]  # over the riff


def placed(theme, bar):
    return [((bar - 1) * 4 + b, n, p) for b, n, p in theme]


def under(notes, drop=3):
    """Second voice: nearest chord tone at least a third below."""
    out = []
    for b, n, p in notes:
        tones = {t % 12 for t in CHORD[int(b // 4) + 1][1]}
        out.append((b, n, next(q for q in range(p - drop, p - drop - 12, -1) if q % 12 in tones)))
    return out


FAR = placed(THEME_A, 1) + placed(THEME_A[:9], 49) + placed(THEME_A[9:14], 49) + placed(THEME_A, 89)
FRONT = (placed(THEME_A, 9) + placed(THEME_A, 17) + placed(THEME_B, 33) + placed(THEME_B, 41)
         + placed(THEME_A[9:], 65) + placed(THEME_B, 73) + placed(THEME_B, 81))
SECOND = under([n for n in FRONT if n[0] >= 16 * 4])
for bar in (25, 27, 29, 31, 61, 63):
    FRONT += placed(STABS, bar)
    SECOND += [(b, n, p - 5) for b, n, p in placed(STABS, bar)]

# ====================================================================== brass


@njit(cache=True)
def horn(freq, level, bright, noise, top):
    """Sum of overtones that open up as the player blows harder."""
    n = len(freq)
    out = np.zeros(n)
    phase = 0.0
    for i in range(n):
        phase += freq[i] / 44100
        if level[i] < 1e-4:
            continue
        roll = np.exp(-freq[i] / (260 + 1500 * bright[i]))
        a, total = 1.0, 0.0
        for k in range(1, top):
            f = k * freq[i]
            if f > 14000:
                break
            formant = 1 + 1.3 * np.exp(-((f - 1250) / 600) ** 2)
            total += a * formant * np.sin(2 * np.pi * k * phase)
            a *= roll
        out[i] = level[i] * (total + 0.05 * noise[i])
    return out


def trumpet(notes, seed):
    """One player: tongued attack, small scoop into the note, vibrato on long ones."""
    rng = np.random.default_rng(seed)
    semis, level, bright = np.full(TOTAL, 70.0), np.zeros(TOTAL), np.zeros(TOTAL)
    tune = rng.normal(0, 0.05)
    for beat, length, pitch in sorted(notes):
        s = max(0, int((beat * BEAT + rng.normal(0.004, 0.006)) * SR))
        n = int(length * BEAT * 0.97 * SR)
        t = np.arange(n) / SR
        dur = n / SR
        c = pitch + tune + rng.normal(0, 0.03) - 0.7 * np.exp(-t / 0.018)
        c += 0.22 * np.clip((t - 0.28) / 0.3, 0, 1) * np.sin(2 * np.pi * (5.2 + rng.normal(0, .2)) * t)
        env = np.minimum(1, t / 0.022) * (0.80 + 0.3 * np.exp(-t / 0.06) + 0.12 * np.clip(t / 0.8, 0, 1))
        env *= np.clip((dur - t) / 0.045, 0, 1)
        semis[s:s + n], level[s:s + n] = c, env
        bright[s:s + n] = env * (0.85 + 0.25 * np.exp(-t / 0.05))
    air = eq(rng.normal(size=TOTAL), ("high", 1500), ("low", 6000))
    return horn(440 * 2 ** ((semis - 69) / 12), level, bright, air, 28)


def section(notes, seed, players=3):
    side = np.linspace(-0.5, 0.5, players)
    return sum(rk.pan(trumpet(notes, seed + i), side[i]) for i in range(players))


def soundfont(notes, program, vel=100):
    """A sampled layer from the soundfont, blended under the simulated players."""
    ev = []
    for beat, length, pitch in notes:
        ev += [(int(beat * 960), 1, mido.Message("note_on", note=pitch, velocity=vel)),
               (int((beat + length * 0.96) * 960), 0, mido.Message("note_off", note=pitch))]
    ev.sort(key=lambda e: e[:2])
    return rk.play_midi(ev, program)


def wobble(x):
    """Worn tape: slow pitch drift."""
    t = np.arange(len(x))
    at = t - SR * (0.004 + 0.0016 * np.sin(2 * np.pi * 0.55 * t / SR) + 0.00025 * np.sin(2 * np.pi * 6.1 * t / SR))
    return np.stack([np.interp(at, t, x[:, c]) for c in (0, 1)], 1)


def unit(x):
    return x / (np.abs(x).max() + 1e-9)


def trumpets_front():
    x = unit(section(FRONT, 40)) + 0.6 * unit(section(SECOND, 60, 2)) + 0.5 * unit(soundfont(FRONT, 56))
    x = np.tanh(1.5 * eq(x, ("high", 170), ("peak", 2600, 0.8, 2), ("low", 9000)))
    return rk.at_level(x + 0.35 * rk.space(x, 1.6, 5000, 31), -17.5)


def trumpets_far():
    x = unit(section(FAR, 80, 2)) + 0.5 * unit(soundfont(FAR, 56))
    x = np.tanh(2 * eq(x, ("high", 400), ("high", 300), ("low", 2600), ("low", 3200)))
    return rk.at_level(wobble(0.6 * x + 0.9 * rk.space(x, 3.0, 2600, 32)), -23)


# ====================================================================== guitars and bass
RIFF = ["5m 5m 17 5m 5m 15 5m 5m 12 5m 13 5m 12 10 8 7", "5m 5m 17 5m 5m 18 5m 5m 17 5m 15 5m 13 12 10 8",
        "5m 5m 17 5m 5m 15 5m 5m 12 5m 13 5m 12 10 8 7", "5P - 5m 5m 8P - 5m 5m 10P - 11P - 10P - 8P -"]


def guitar_score():
    song = {}
    for bar in list(range(25, 33)) + list(range(57, 65)):
        song[bar] = RIFF[(bar - 25) % 4]
    for bar in list(range(17, 25)) + list(range(33, 49)) + list(range(65, 89)):
        r = CHORD[bar][0]
        song[bar] = (f"{r}P - - - - - {r}m {r}m {r}P - {r}m {r}m {r}P - - -" if bar < 25 or 65 <= bar < 73 else
                     f"{r}P - {r}m {r}m {r}P - {r}m {r}m {r}m {r}m {r}P - {r}P - {r}m {r}m")
    song[88] = "8P - - - - - - - . . . . . . . ."
    return song


rk.SONG = guitar_score()


def rhythm():
    return rk.amp(rk.rhythm_guitar(100), 20)


def rhythm_two():
    return rk.amp(rk.rhythm_guitar(200), 16, mids=1.5, dark=4700)


G_MINOR = [0, 2, 3, 5, 7, 8, 11]


def ladder(start, count, way):
    steps = [o * 12 + 7 + s for o in range(9) for s in G_MINOR]
    at = min(range(len(steps)), key=lambda i: abs(steps[i] - start))
    return [steps[at + way * (i // 4 + i % 4)] for i in range(count)]


def solo_score():
    out = []
    def one(bar, beat, n, p, **o): out.append(((bar - 1) * 4 + beat, n, p, o))
    def run(bar, beat, ps, per=4):
        for i, p in enumerate(ps): one(bar, beat + i / per, 1 / per, p, leg=i % per != 0)
    one(57, 0, 3, 86, bend=2); run(57, 3, [84, 82, 79, 77])
    run(58, 0, [79, 82, 79, 74] * 4)
    run(59, 0, ladder(91, 16, -1)); run(60, 0, ladder(74, 12, 1)); one(60, 3, 1, 86, bend=2)
    run(61, 0, [91, 86, 82, 79, 82, 86] * 2 + [92, 87, 84, 80, 84, 87] * 2, 6)
    run(62, 0, [90, 87, 84, 81, 84, 87] * 4, 6)
    one(63, 0, 2, 86, bend=2); one(63, 2, 2, 79, sq=True, fall=7)
    run(64, 0, ladder(74, 16, 1))
    one(65, 0, 3, 86, bend=2); one(65, 3, 1, 82); one(66, 0, 2, 79, bend=2); run(66, 2, [77, 74, 70, 74, 77, 79, 82, 86])
    for bar in (42, 44, 46, 48, 82, 84, 86):  # fast answers while the trumpets hold notes
        t = [p + 12 for p in CHORD[bar][1]]
        run(bar, 0, [t[0], t[1], t[2], t[3], t[3] + 0, t[2], t[1], t[2]] + [t[3], t[2], t[1], t[0]])
    for bar in (30, 32):
        one(bar, 2, 2, 74, sq=True, bend=2, fall=5)
    return out


def solo():
    x = rk.echo(rk.solo_guitar(solo_score(), 300), 0.75, 0.3)
    return rk.at_level(x + 0.22 * rk.space(x, 1.6, 5000, 11), -19.5)


def clean():
    """Dusty clean guitar chords in the quiet parts, in place of a piano."""
    voices = [rk.Voice(700 + k, 0.006) for k in range(4)]
    for bar in list(range(1, 17)) + list(range(49, 57)) + list(range(89, 97)):
        for k, p in enumerate(CHORD[bar][1]):
            for at, n in ((0, 2.4), (2.5, 1.4)) if bar % 2 else ((0.5, 1.4), (2, 1.9)):
                voices[k].add((bar - 1) * 4 + at + k * 0.03, n, p, 0.55, vib=False)
    x = unit(sum(v.render() for v in voices))
    x = eq(np.tanh(2 * x), ("high", 140), ("peak", 350, 0.7, 6), ("low", 2400), ("low", 3800))
    x = wobble(np.stack([x, x], 1))
    return rk.at_level(x + 0.6 * rk.space(x, 2.0, 3000, 5), -23)


def bass():
    v = rk.Voice(900, 0.003)
    sub = np.zeros(TOTAL)
    for bar in range(5, 97):
        if 49 <= bar < 53 or bar == 88:
            continue
        r = CHORD[bar][0]
        low = 26 + (r if r < 8 else r - 0)
        busy = [(0, .75), (.75, .5), (1.5, .5), (2.5, .5), (3, .5), (3.5, .5)]
        calm = [(0, 2.5), (2.5, 1.4)]
        for i, (at, n) in enumerate(calm if bar < 9 or 53 <= bar < 57 or bar >= 89 else busy):
            v.add((bar - 1) * 4 + at, n * 0.95, low + (12 if i in (2, 5) else 0), 1.0, vib=False)
        s, n = int((bar - 1) * 4 * BEAT * SR), int(3.9 * BEAT * SR)
        t = np.arange(n) / SR
        f = 440 * 2 ** ((low + (12 if low < 29 else 0) - 69) / 12)
        glide = f * (1 + 0.5 * np.exp(-t / 0.02))
        sub[s:s + n] += np.sin(2 * np.pi * np.cumsum(glide) / SR) * np.minimum(1, (n / SR - t) / 0.03)
    x = v.render()
    x /= np.percentile(np.abs(x), 99)
    body = eq(np.tanh(3 * x), ("low", 1400), ("high", 45), ("peak", 700, 0.8, 3))
    return rk.at_level(rk.pan(np.tanh(0.8 * body + 0.75 * sub), 0), -19)


# ====================================================================== synth and strings
def saws(freq, n, rng, voices=5, spread=0.09):
    out = np.zeros((n, 2))
    t = np.arange(n) / SR
    for k in range(voices):
        f = freq * 2 ** (spread * (k - voices // 2) / (voices // 2) / 12)
        ph = (f * t + rng.random()) % 1
        dt = f / SR
        w = 2 * ph - 1  # smoothed at the jump so it doesn't alias
        a, b = ph < dt, ph > 1 - dt
        w[a] -= 2 * ph[a] / dt - (ph[a] / dt) ** 2 - 1
        w[b] -= ((ph[b] - 1) / dt) ** 2 + 2 * (ph[b] - 1) / dt + 1
        out += rk.pan(w, 0.8 * (k - voices // 2) / (voices // 2))
    return out / voices


def synth():
    rng = np.random.default_rng(12)
    out = np.zeros((TOTAL, 2))
    cache = {}
    for bar in list(range(9, 25)) + list(range(33, 49)) + list(range(53, 57)) + list(range(65, 88)):
        tones = [p + 12 for p in CHORD[bar][1]]
        order = [0, 2, 1, 3, 2, 0, 3, 1] if bar % 2 else [3, 1, 2, 0, 1, 3, 0, 2]
        for i in range(16):
            if i % 8 in (3, 6) and bar < 33:
                continue
            p = tones[order[i % 8]]
            if p not in cache:
                n = int(0.16 * SR)
                t = np.arange(n) / SR
                w = saws(440 * 2 ** ((p - 69) / 12), n, rng)
                cache[p] = w * (np.minimum(1, t / 0.003) * np.exp(-t / 0.055))[:, None]
            s = int(((bar - 1) * 4 + i / 4) * BEAT * SR)
            out[s:s + len(cache[p])] += cache[p] * (1 if i % 4 == 0 else 0.7)
    out = eq(np.tanh(1.5 * out), ("high", 350), ("low", 4200))
    return rk.at_level(out + 0.4 * rk.space(out, 1.8, 4500, 14), -25)


def strings():
    pads, high = [], []
    for bar in range(17, 97, 2):
        if 25 <= bar < 33 or 57 <= bar < 65:
            continue
        pads += [((bar - 1) * 4, 7.9, p) for p in CHORD[bar][1]]
    for bar in list(range(33, 49)) + list(range(73, 88)):  # short bowed octaves driving the choruses
        t = CHORD[bar][1]
        high += [((bar - 1) * 4 + i / 2, .32, t[(0, 2, 3, 2, 1, 2, 3, 2)[i]] + 12) for i in range(8)]
    x = 0.8 * unit(soundfont(pads, 48, 85)) + 0.9 * unit(soundfont(high, 48, 112))
    x = np.tanh(1.8 * eq(x, ("high", 220), ("low", 5200)))
    return rk.at_level(x + 0.5 * rk.space(x, 2.6, 4500, 15), -23)


# ====================================================================== the break
K, S, H, O, C = rk.KICK, rk.SNARE, rk.HAT, rk.OPEN, rk.CRASH
# two bars of 16ths each; lower case = quiet
BREAKS = [("K..K..K...KK..K.", "....S..s.s..S..s", "h.h.h.h.h.h.h.o."), ("K..K..K..K.K....", "..s.S..s.s....S.", "h.h.o.h.h.h.h.h."),
          ("K.K...K..K..K.K.", "....S.ss..s.S.ss", "o.h.h.h.o.h.h.h."), ("K.....KK..K...K.", "..s.S..s..S.s.SS", "h.h.h.o.h.h.o.h.")]
EIGHTH = int(BEAT / 2 * SR)


def perform_break():
    """Plays the four one-bar loops once and returns them as 32 eighth-note slices."""
    rk.hits.clear()
    for b, (kick, snare, top) in enumerate(BREAKS):
        for s in range(16):
            if kick[s] == "K": rk.hit(b + 1, s, K, 118)
            if snare[s] == "S": rk.hit(b + 1, s, S, 124)
            if snare[s] == "s": rk.hit(b + 1, s, S, 52)
            if top[s] == "h": rk.hit(b + 1, s, H, 92 if s % 4 == 0 else 74)
            if top[s] == "o": rk.hit(b + 1, s, O, 90)
    x = 0.8 * rk.kit({K}) + 0.9 * rk.kit({S}) + 0.4 * rk.kit({H, O})
    x = x[: 34 * EIGHTH]
    x = x + 0.35 * rk.space(x, 0.45, 6000, 77)
    x = rk.squash(x, 0.10, 6, 0.02, 0.0008)
    x = np.tanh(3.2 * unit(x))
    held = x[np.arange(len(x)) // 2 * 2]  # half sample rate and 10 bits: old-sampler grit
    x = 0.55 * x + 0.45 * np.round(held * 512) / 512
    return [x[i * EIGHTH: (i + 2) * EIGHTH] for i in range(32)]


# how wild each part is: 0 plain break ... 3 everything
WILD = ((5, 8, 0), (9, 16, 1), (17, 24, 1.6), (25, 32, 2.6), (33, 40, 1.8), (41, 48, 2.3), (53, 56, .6),
        (57, 64, 3), (65, 72, 2), (73, 80, 2.4), (81, 87, 3), (89, 92, 1))
FILLS = (8, 16, 24, 32, 40, 48, 56, 64, 72, 80, 87)


def chopped(parts=WILD, fills=FILLS, seed=1700):
    slices = perform_break()
    rng = np.random.default_rng(seed)
    out = np.zeros((TOTAL, 2))
    snare_slices = [2, 10, 18, 22, 26, 31]
    kick_slices = [0, 3, 8, 16, 19, 24]

    def put(at, length, idx, semis=0.0, back=False, gain=1.0):
        src = slices[idx]
        n = int(length)
        if back:
            src = src[:EIGHTH][::-1]
        pos = np.arange(n) * 2 ** (semis / 12)
        pos = pos[pos < len(src) - 1]
        seg = np.stack([np.interp(pos, np.arange(len(src)), src[:, c]) for c in (0, 1)], 1)
        edge = min(90, len(seg) // 4)
        seg[:edge // 3] *= np.linspace(0, 1, edge // 3)[:, None]
        seg[-edge:] *= np.linspace(1, 0, edge)[:, None]
        s = int(at)
        out[s:s + len(seg)] += seg * gain

    wild = {}
    for a, b, w in parts:
        for bar in range(a, b + 1):
            wild[bar] = w
    for bar, w in wild.items():
        base = ((bar - 1) % 4) * 8
        for slot in range(8):
            at = ((bar - 1) * 8 + slot) * BEAT / 2 * SR
            backbeat = slot in (2, 6)
            idx = base + slot
            if backbeat and rng.random() < 0.75:
                idx = int(rng.choice(snare_slices))
            elif slot == 0:
                idx = int(rng.choice(kick_slices))
            elif rng.random() < 0.14 * w:
                idx = int(rng.integers(32))
            pitch = 2.0 + (rng.choice([-5, -2, 3, 5, 7]) if rng.random() < 0.09 * w else 0)
            roll = rng.random()
            if roll < 0.10 * w and slot != 0:  # stutter
                parts = int(rng.choice([2, 3, 4, 6] if w > 1.5 else [2, 3]))
                rise = rng.choice([0, 0, 1.5, -2])
                for k in range(parts):
                    put(at + k * EIGHTH / parts, EIGHTH / parts, idx, pitch + rise * k, gain=0.75 + 0.25 * k / parts)
            elif roll < 0.10 * w + 0.03 * w and not backbeat and slot != 0:
                put(at, EIGHTH, idx, pitch, back=True)
            else:
                put(at, EIGHTH, idx, pitch)
    for bar in fills:  # machine-gun snare into the next part
        s = int((bar * 4 - 2) * BEAT * SR)
        out[s:s + 4 * EIGHTH] = 0
        at = 0.0
        for beat_part, div in ((0, 4), (0.5, 6), (1, 8), (1.5, 12)):
            for k in range(div // 2 if beat_part < 1 else div // 2 + 2):
                n = div // 2 if beat_part < 1 else div // 2 + 2
                put(s + (beat_part + 0.5 * k / n) * BEAT * SR, 0.5 * BEAT * SR / n, 2 if bar % 16 else 26,
                    2 + at, gain=0.6 + 0.045 * at)
                at += 0.55
    return out


def drums():
    x = chopped()
    # clean low thump on the first kick of each bar, crashes on section starts
    rk.hits.clear()
    for start in (9, 17, 25, 33, 41, 57, 65, 73, 81, 88):
        rk.hit(start, 0, C, 118)
    crash = 0.5 * eq(rk.kit({C}), ("high", 400))
    rk.hits.clear()
    for bar in list(range(9, 49)) + list(range(57, 89)):
        rk.hit(bar, 0, K, 120)
        if bar != 88:
            rk.hit(bar, 10, K, 105)
    thump = rk.layer(K, lambda t: np.sin(2 * np.pi * (48 * t + 2.4 * (1 - np.exp(-t * 45)))) * np.exp(-t * 14))
    x = unit(x) + 0.45 * thump + crash
    return rk.at_level(np.tanh(1.3 * eq(x, ("peak", 200, 0.9, 2), ("peak", 4500, 0.8, 2))), -15.5)


def dust():
    """Vinyl crackle in the quiet parts."""
    rng = np.random.default_rng(4)
    pops = np.where(rng.random((TOTAL, 2)) < 0.0002, rng.normal(size=(TOTAL, 2)) * 6, 0)
    x = eq(pops + 0.02 * rng.normal(size=(TOTAL, 2)), ("high", 900), ("low", 6500))
    gate = np.zeros(TOTAL)
    for a, b in ((1, 9), (49, 57), (89, 97)):
        gate[int((a - 1) * 4 * BEAT * SR): int((b - 1) * 4 * BEAT * SR)] = 1
    return rk.at_level(x * gate[:, None], -40)


def main():
    parts = (rhythm, rhythm_two, solo, clean, trumpets_front, trumpets_far, drums, strings, synth, bass, dust)
    with ProcessPoolExecutor(4) as pool:
        done = dict(zip([p.__name__ for p in parts], [j.result() for j in [pool.submit(p) for p in parts]]))
    done["guitars"] = rk.at_level(rk.pan(done.pop("rhythm"), -0.85) + rk.pan(done.pop("rhythm_two"), 0.85), -20)
    # everything soft breathes with the drums
    level = np.convolve(np.abs(done["drums"]).max(1), np.ones(900) / 900, "same")
    duck = 1 - 0.35 * np.clip(level / np.percentile(level, 95), 0, 1)
    for soft in ("synth", "strings", "bass"):
        done[soft] = done[soft] * duck[:, None]
    # quiet parts: the break sounds muffled and far off, then opens up into the drop
    at = lambda bar: (bar - 1) * 4 * BEAT * SR
    points = [(1, 0), (7, 0), (9, 1), (49, 1), (49.02, 0), (55, 0), (57, 1), (89, 1), (89.02, 0), (97, 0)]
    openness = np.interp(np.arange(LOOP), [at(b) for b, _ in points], [v for _, v in points])[:, None]
    muffled = eq(done["drums"], ("low", 650), ("high", 90))
    done["drums"] = done["drums"] * openness ** 2 + muffled * (1 - openness)
    done = {name: x * (0.6 + 0.4 * openness) for name, x in done.items()}
    rk.master(done, *sys.argv[1:3])


if __name__ == "__main__":
    main()
