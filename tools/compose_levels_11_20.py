"""Composes and renders the soundtrack for levels 11-20: original, D minor, in two versions.

Usage: python3 tools/compose_levels_11_20.py out.mp3 [stems_dir] [--breakcore]
Needs the same packages as compose_infinite_rock.py, whose strings, amp and mixer it uses.

adam's brief: a mix between two reference tracks, around 150 BPM, plus a breakcore version of
the same tune to choose from. Only the feel is borrowed, no melody, chords or audio:
  - from the first: wide layered guitars, a singing lead that slides between notes, choruses
    with a kick on every beat over a long sub bass, plucky verses in between
  - from the second: a dark muffled plucked loop alone at the start, then a hard drop into
    gliding distorted 808s and off-beat snares
  - from both: a beat of silence right before each drop
"""
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy import signal

import compose_infinite_breakcore as br
import compose_infinite_rock as rk

BREAKCORE = "--breakcore" in sys.argv
rk.configure(165 if BREAKCORE else 150, 84 if BREAKCORE else 76)
SR, BEAT, BARS, LOOP, TOTAL = rk.SR, rk.BEAT, rk.BARS, rk.LOOP, rk.TOTAL
br.BEAT, br.LOOP, br.TOTAL, br.EIGHTH = BEAT, LOOP, TOTAL, int(BEAT / 2 * SR)
eq, pan, space, at_level, unit = rk.eq, rk.pan, rk.space, rk.at_level, br.unit


def at(bar, beat=0.0):
    """Sample index of a beat inside a bar (bars count from 1)."""
    return int(((bar - 1) * 4 + beat) * BEAT * SR)


def hz(p):
    return 440 * 2 ** ((p - 69) / 12)


# ====================================================================== form and harmony
# (bass root, four chord tones)
DM, BB, GM, A7 = (26, [57, 62, 64, 65]), (34, [58, 62, 65, 69]), (31, [58, 62, 65, 67]), (33, [57, 61, 64, 67])
CC, AM = (36, [55, 60, 62, 64]), (33, [57, 60, 64, 67])
DARK = [DM, BB, GM, A7]
CHORUS = [BB, CC, AM, DM, BB, CC, A7, DM]
FORM = [("intro", 8), ("drop", 16), ("chorus", 16), ("verse", 8), ("both", 16)]
FORM += [("wild", 8)] if BREAKCORE else []  # the breakcore one gets its own breakdown of chopped drums
FORM += [("chorus", 8), ("outro", 4)]
PART, CHORD, STARTS = {}, {}, []
for name, length in FORM:
    STARTS.append((len(PART) + 1, name))
    for i in range(length):
        bar = len(PART) + 1
        PART[bar] = name
        CHORD[bar] = (CHORUS if name in ("chorus", "both") else DARK)[i % (8 if name in ("chorus", "both") else 4)]
assert len(PART) == BARS
SILENT = [s - 1 for s, name in STARTS if name in ("drop", "chorus", "both", "wild")]  # last beat is cut
LAST = [s for s, name in STARTS if name == "chorus"][-1]


def bars(*names):
    return [b for b in PART if PART[b] in names]


def first(bar):
    return next(s for s, _ in reversed(STARTS) if s <= bar)


# ====================================================================== the tune
PLUCK = [[(0, 69), (3, 74), (6, 76), (8, 77), (11, 76), (14, 74)],  # (16th step, pitch), one line per dark bar
         [(0, 70), (3, 74), (6, 77), (8, 76), (10, 74), (13, 69)],
         [(0, 67), (3, 70), (6, 74), (8, 77), (11, 74), (14, 70)],
         [(0, 69), (3, 73), (6, 76), (8, 79), (10, 77), (12, 76), (14, 73)]]
THEME = [(0, 1.5, 74), (1.5, 1, 77), (2.5, 1.5, 81), (4, 1, 79), (5, .5, 77), (5.5, 1.5, 76), (7, 1, 72),
         (8, 1.5, 76), (9.5, .5, 74), (10, 1, 72), (11, 1, 69), (12, 2.5, 74), (14.5, .5, 72), (15, 1, 74),
         (16, 1, 77), (17, .5, 76), (17.5, 1, 77), (18.5, 1.5, 82), (20, 1.5, 81), (21.5, .5, 79), (22, 2, 76),
         (24, 1, 73), (25, 1, 76), (26, 1, 79), (27, 1, 81), (28, 3, 77), (31, 1, 76)]  # (beat, length, pitch)
ANSWER = [(2, .5, 81), (2.5, .5, 82), (3, 1, 81), (12, .75, 74), (12.75, .75, 77), (13.5, 2, 81),
          (18, .5, 82), (18.5, .5, 81), (19, 1, 77), (28, .75, 77), (28.75, .75, 81), (29.5, 2, 86)]  # trumpets


def placed(notes, bar, up=0):
    return [((bar - 1) * 4 + b, n, p + up) for b, n, p in notes]


# ====================================================================== guitars


def pluck_loop():
    """The dark plucked loop: a simulated clean string, doubled an octave down."""
    high, low = rk.Voice(700, 0.004), rk.Voice(701, 0.004)
    for bar in bars("intro", "drop", "both", "wild", "outro", "verse"):
        if PART[bar] == "both":  # follows the chorus chords there
            t = CHORD[bar][1]
            line = [(s, t[k] + 12) for s, k in ((0, 0), (3, 1), (6, 2), (8, 3), (11, 2), (14, 1))]
        else:
            line = PLUCK[(bar - 1) % 4]
        for k, (step, p) in enumerate(line):
            end = line[k + 1][0] if k + 1 < len(line) else 16
            high.add((bar - 1) * 4 + step / 4, (end - step) / 4 * 0.9, p, 0.9 if step % 8 == 0 else 0.7, vib=False)
            if step % 8 == 0 or step == 14:
                low.add((bar - 1) * 4 + step / 4, 0.9, p - 12, 0.7, vib=False)
    x = unit(high.render()) + 0.6 * unit(low.render())
    x = eq(np.tanh(1.8 * x), ("high", 130), ("peak", 420, 0.7, 5), ("low", 3600), ("low", 5200))
    x = br.wobble(rk.echo(x, 0.75, 0.3))
    return at_level(x + 0.4 * space(x, 2.2, 3500, 5), -21)


STRUM = "D--Du-DuD-Dud-Du"  # D down, d soft down, u up, - keep ringing


def strummed(seed):
    """One player strumming the chorus chords; two of them sit left and right."""
    voices = [rk.Voice(seed + k, 0.004) for k in range(4)]
    for bar in bars("chorus", "both"):
        tones = CHORD[bar][1]
        for step, stroke in enumerate(STRUM):
            if stroke == "-":
                continue
            hold = 1
            while step + hold < 16 and STRUM[step + hold] == "-":
                hold += 1
            order = tones[::-1] if stroke == "u" else tones
            for k, p in enumerate(tones):
                voices[k].add((bar - 1) * 4 + step / 4 + order.index(p) * 0.02, hold / 4, p + (12 if k == 0 else 0),
                              {"D": 1, "d": 0.6, "u": 0.7}[stroke], vib=False)
    x = unit(sum(v.render() for v in voices))
    x = eq(np.tanh(2.6 * x), ("high", 150), ("peak", 330, 0.8, 4), ("peak", 3000, 0.9, 2), ("low", 6500))
    t = np.arange(TOTAL)
    chorus = np.interp(t - (0.011 + 0.0025 * np.sin(2 * np.pi * 0.6 * t / SR + seed)) * SR, t, x)
    return x + 0.7 * chorus


def strum_left():
    return strummed(100)


def strum_right():
    return strummed(200)


def heavy():
    """Overdriven power chords underneath: long in the choruses, chugging where it peaks."""
    song = {}
    for bar in bars("chorus", "both", "wild"):
        r = (CHORD[bar][0] - 26) % 12
        song[bar] = (f"{r}P - - - - - {r}P - - - {r}P - - - {r}m {r}m" if PART[bar] == "chorus" else
                     f"{r}P - {r}m {r}m {r}m {r}m {r}P - {r}m {r}m {r}P - {r}m {r}m {r}P -")
    rk.SONG = song
    left, right = rk.amp(rk.rhythm_guitar(300), 17), rk.amp(rk.rhythm_guitar(400), 14, mids=1.5, dark=4600)
    return at_level(pan(left, -0.9) + pan(right, 0.9), -22)


def answers():
    """Fast overdriven licks in the gaps of the second drop."""
    v = rk.Voice(500, 0.003)
    for start, name in STARTS:
        if name not in ("both", "wild", "drop"):
            continue
        for bar in range(start + 3, start + (8 if name == "wild" else 16), 4):
            if name == "drop" and bar < start + 8:
                continue
            t = [p + 12 for p in CHORD[bar][1]]
            run = [t[3], t[2], t[1], t[2], t[3], t[3] + 5, t[3], t[2], t[1], t[2], t[1], t[0]]
            for i, p in enumerate(run):
                v.add((bar - 1) * 4 + i / 4, 0.25, p, 1.0, leg=i % 4 != 0)
            if bar not in SILENT:
                v.add((bar - 1) * 4 + 3, 1, t[1] + 12, 1.0, bend=2)
    x = rk.echo(rk.amp(v.render(), 24, mids=4, dark=5600), 0.75, 0.3)
    return at_level(x + 0.22 * space(x, 1.6, 5000, 11), -20.5)


def slap_bass():
    """Dry, short electric bass in the verse, where the 808 rests."""
    v = rk.Voice(900, 0.003)
    for bar in bars("verse"):
        r = CHORD[bar][0] + (12 if CHORD[bar][0] < 30 else 0)
        for step, n, up in ((0, 2, 0), (3, 1, 12), (4, 1, 0), (6, 2, 10), (8, 1, 12), (10, 2, 0), (13, 1, 7), (14, 2, 12)):
            v.add((bar - 1) * 4 + step / 4, n / 4 * 0.8, r + up, 1.0, vib=False)
    x = unit(v.render())
    x = eq(np.tanh(3 * x), ("high", 45), ("peak", 90, 0.8, 4), ("peak", 1800, 0.9, 4), ("low", 4500))
    return at_level(pan(x, 0), -18.5)


# ====================================================================== lead and trumpets


def lead():
    """A singing lead: detuned saws through a vowel-like filter, sliding from note to note."""
    notes = []
    for bar, name in STARTS:
        if name == "chorus":
            notes += placed(THEME, bar)
            if bar != LAST:
                notes += placed(THEME, bar + 8)
        if name == "both":
            notes += placed(THEME, bar + 8)
    curve, level = np.full(TOTAL, 74.0), np.zeros(TOTAL)
    now = 74.0
    for beat, length, p in sorted(notes):
        s, n = int(beat * BEAT * SR), int(length * BEAT * SR)
        t = np.arange(n) / SR
        c = p + (now - p) * np.exp(-t / 0.045)
        if length >= 1:
            c = c + 0.28 * np.clip((t - 0.2) / 0.25, 0, 1) * np.sin(2 * np.pi * 5.6 * t)
        curve[s:s + n], curve[s + n:], now = c, p, p
        level[s:s + n] = np.clip((t[-1] - t) / 0.03 + 0.25, 0, 1) * (0.85 + 0.25 * np.exp(-t / 0.08))
    level = signal.sosfiltfilt(rk.biquad("low", 18)[None], level).clip(0)
    out = np.zeros((TOTAL, 2))
    for k, det in enumerate((-0.14, -0.05, 0.06, 0.13)):
        out += pan(_saw(hz(curve + det), 0.2 * k) * level, (-0.7, -0.2, 0.2, 0.7)[k])
    octave = _saw(hz(curve + 12.04), 0.1) * level
    out += 0.35 * pan(octave, 0)
    out = np.tanh(1.2 * eq(out, ("high", 260), ("peak", 800, 1.6, 5), ("peak", 1250, 1.8, 4), ("peak", 2900, 1.6, 5),
                           ("low", 6000)))
    out = rk.echo(out.mean(1), 0.75, 0.3) + out + 0.4 * space(out, 2.2, 5500, 15)
    return at_level(out, -18.5)


def _saw(freq, start):
    """Saw with a sweeping pitch, smoothed at the jump so it doesn't alias."""
    dt = freq / SR
    ph = (np.cumsum(dt) + start) % 1
    w = 2 * ph - 1
    a, b = ph < dt, ph > 1 - dt
    w[a] -= 2 * ph[a] / dt[a] - (ph[a] / dt[a]) ** 2 - 1
    w[b] -= ((ph[b] - 1) / dt[b]) ** 2 + 2 * (ph[b] - 1) / dt[b] + 1
    return w


def trumpets():
    """Answers between the lead's phrases in the last chorus, and the riff over the second drop."""
    notes = placed(ANSWER, LAST)
    for bar, name in STARTS:
        if name in ("both", "wild"):
            for i in range(0, 8, 2):
                root = [p for p in CHORD[bar + i][1]]
                notes += placed([(0, .5, root[3] + 12), (.75, .5, root[3] + 12), (1.5, 1, root[1] + 24),
                                 (5.5, .5, root[2] + 12), (6, .5, root[1] + 12), (6.5, .5, root[2] + 12)], bar + i)
    x = unit(br.section(notes, 40)) + 0.5 * unit(br.section([(b, n, p - 12) for b, n, p in notes], 60, 2))
    x = np.tanh(1.5 * eq(x, ("high", 170), ("peak", 2600, 0.8, 2), ("low", 9000)))
    return at_level(x + 0.35 * space(x, 1.6, 5000, 31), -20)


def pads():
    """Bowed-sounding wash that widens the choruses."""
    rng = np.random.default_rng(5)
    out = np.zeros((TOTAL, 2))
    n = int(4.4 * BEAT * SR)
    t = np.arange(n) / SR
    env = np.minimum(1, t / 0.12) * np.minimum(1, (t[-1] - t) / 0.2)
    cache = {}
    for bar in bars("chorus", "both", "verse"):
        for p in CHORD[bar][1]:
            if p not in cache:
                cache[p] = br.saws(hz(p), n, rng, 7, 0.16) * env[:, None]
            out[at(bar):at(bar) + n] += cache[p]
    out = eq(out, ("high", 200), ("peak", 380, 0.7, 4), ("low", 2600), ("low", 3600))
    return at_level(out + 0.6 * space(out, 2.8, 4200, 7), -23)


# ====================================================================== 808 and drums
# two-bar patterns in 16ths; the 808 plays with the kick
KICKS = ["K.....K...K.....", "K..K......K...K."]
SNARES = ["......S.....S...", "......S.....S..s"]


def bass_808():
    """Drops: distorted gliding 808. Choruses: the same sound held under the whole bar."""
    curve, level = np.full(TOTAL, 38.0), np.zeros(TOTAL)
    now = 38.0
    hits = []
    for bar in bars("drop", "chorus", "both", "wild"):
        root = CHORD[bar][0] + (0 if CHORD[bar][0] > 28 else 12)
        root -= 12 if root > 36 else 0
        if PART[bar] == "chorus":
            hits.append((at(bar), at(bar + 1), root, 0))
            continue
        steps = [i for i, c in enumerate(KICKS[(bar - 1) % 2]) if c == "K"] + [16]
        for k in range(len(steps) - 1):
            slide = 12 if steps[k + 1] == 16 and bar % 4 == 0 else 0
            hits.append((at(bar, steps[k] / 4), at(bar, steps[k + 1] / 4), root, slide))
    for s, e, p, slide in hits:
        t = np.arange(e - s) / SR
        c = p + (now - p) * np.exp(-t / 0.03) + 9 * np.exp(-t / 0.012)
        c += slide * np.clip((t - t[-1] * 0.4) / (t[-1] * 0.4), 0, 1) ** 2
        curve[s:e], now = c, p
        level[s:e] = np.minimum(1, t / 0.002) * np.exp(-t / 1.1) * np.clip((t[-1] - t) / 0.012, 0, 1)
    x = np.sin(2 * np.pi * np.cumsum(hz(curve)) / SR) * level
    dirt = eq(np.tanh(7 * x + 0.5) - np.tanh(0.5), ("high", 110), ("low", 1100), ("low", 1900))
    return at_level(pan(np.tanh(1.6 * x) + 0.45 * dirt, 0), -16)


def kick_shot():
    t = np.arange(int(0.32 * SR)) / SR
    body = np.sin(2 * np.pi * (47 * t + 3.2 * (1 - np.exp(-t * 38)))) * np.exp(-t * 11)
    click = eq(np.random.default_rng(1).normal(size=len(t)), ("high", 2200)) * np.exp(-t * 330)
    return np.tanh(2.2 * body) + 0.25 * click


def beat():
    """The main version's drums: sampled kit for the bite, synthesised low end for the weight."""
    K, S, H, O, C = rk.KICK, rk.SNARE, rk.HAT, rk.OPEN, rk.CRASH
    rk.hits.clear()
    for bar, part in PART.items():
        i = (bar - 1) % 2
        fill = bar in SILENT
        if part in ("drop", "both"):
            for s in range(16):
                if KICKS[i][s] == "K": rk.hit(bar, s, K, 122)
                if SNARES[i][s] == "S": rk.hit(bar, s, S, 124)
                if SNARES[i][s] == "s": rk.hit(bar, s, S, 55)
                if s % 2 == 0: rk.hit(bar, s, H, 96 if s % 4 == 0 else 72)
                elif part == "both" or bar % 4 == 0 and s > 9: rk.hit(bar, s, H, 58)
        if part == "chorus":
            for s in range(0, 16, 4):
                rk.hit(bar, s, K, 122)
                rk.hit(bar, s + 2, O, 92)
            for s in range(16):
                if s % 4 != 2: rk.hit(bar, s, H, 74 if s % 4 == 0 else 52)
            for s in (4, 12): rk.hit(bar, s, S, 124)
            rk.hit(bar, 15 if i else 7, S, 44)
        if part == "verse":
            for s in (0, 7, 10): rk.hit(bar, s, K, 110)
            for s in (4, 12): rk.hit(bar, s, S, 112)
            for s in range(0, 16, 2): rk.hit(bar, s, H, 84 if s % 4 == 0 else 62)
        if part == "intro" and bar > 4:
            for s in range(0, 16, 4): rk.hit(bar, s, H, 60 + 4 * bar)
        if fill:
            for s in range(6, 12):
                rk.hit(bar, s, S, 70 + 9 * (s - 6))
                if part != "intro": rk.hit(bar, s, rk.TOMS[min(3, (s - 6) // 2)], 100)
    for start, name in STARTS:
        if name not in ("intro", "outro", "verse"): rk.hit(start, 0, C, 118)
    rk.hit(first(LAST - 1) + 8, 0, C, 112)
    rng = np.random.default_rng(8)
    crack = lambda t: (0.6 * np.sin(2 * np.pi * (185 * t + 0.6 * (1 - np.exp(-t * 60)))) * np.exp(-t * 24)
                       + 0.55 * eq(rng.normal(size=len(t)), ("high", 1100), ("low", 9500)) * np.exp(-t * 17))
    shot = kick_shot()
    kick = np.zeros(TOTAL)
    for b, which, vel in rk.hits:
        if which == K:
            s = int(b * BEAT * SR)
            kick[s:s + len(shot)] += shot * vel / 127
    dry = (0.4 * rk.kit({K}) + 0.8 * pan(kick, 0) + 0.6 * rk.kit({S}) + 0.6 * rk.layer(S, crack)
           + 0.5 * rk.kit(set(rk.TOMS)) + 0.27 * eq(rk.kit({H, O, C}), ("high", 400)))
    room = space(eq(dry, ("high", 180)), 0.7, 6500, 21)
    return at_level(np.tanh(1.25 * (dry + 0.22 * room + 0.4 * rk.squash(dry, 0.12, 6, 0.02, 0.0006))), -15)


def breaks():
    """The breakcore version's drums: one performed break, chopped up more and more."""
    how = {"intro": 0, "drop": 1.5, "chorus": 1.9, "verse": 0.7, "both": 2.4, "wild": 3, "outro": 0}
    spans, fills = [], []
    for start, name in STARTS:
        length = sum(1 for b in PART if first(b) == start)
        if name == "outro":
            continue
        spans.append((start + (4 if name == "intro" else 0), start + length - 1, how[name]))
        fills += [b for b in range(start + 7, start + length, 8)]
    x = br.chopped(spans, fills, seed=1120)
    rk.hits.clear()
    for start, name in STARTS:
        if name not in ("intro", "outro", "verse"): rk.hit(start, 0, rk.CRASH, 118)
    crash = 0.5 * eq(rk.kit({rk.CRASH}), ("high", 400))
    kick, shot = np.zeros(TOTAL), kick_shot()
    for bar in bars("drop", "chorus", "both", "wild"):
        for step in ([0, 4, 8, 12] if PART[bar] == "chorus" else
                     [i for i, c in enumerate(KICKS[(bar - 1) % 2]) if c == "K"]):
            kick[at(bar, step / 4):][:len(shot)] += shot
    x = unit(x) + 0.42 * pan(kick, 0) + crash
    return at_level(np.tanh(1.3 * eq(x, ("peak", 200, 0.9, 2), ("peak", 4500, 0.8, 2))), -15)


def riser():
    """Noise that climbs into each drop."""
    rng = np.random.default_rng(61)
    out = np.zeros((TOTAL, 2))
    for bar in SILENT:
        s, e = at(bar - 1), at(bar, 3)
        t = np.linspace(0, 1, e - s)[:, None]
        noise = rng.normal(size=(e - s, 2))
        out[s:e] += (eq(noise, ("high", 500), ("low", 1800)) * (1 - t) + eq(noise, ("high", 3500)) * t) * t ** 2
    return at_level(out, -27)


# ====================================================================== mix


def main():
    out = [a for a in sys.argv[1:] if not a.startswith("--")]
    drums = breaks if BREAKCORE else beat
    parts = (pluck_loop, strum_left, strum_right, heavy, answers, slap_bass, lead, trumpets, pads, bass_808, drums, riser)
    with ProcessPoolExecutor(4) as pool:
        jobs = [(p.__name__, pool.submit(p)) for p in parts]
        done = {name: job.result() for name, job in jobs}
    done["drums"] = done.pop(drums.__name__)
    done["strums"] = at_level(pan(done.pop("strum_left"), -0.8) + pan(done.pop("strum_right"), 0.8), -21)
    # everything soft breathes with the drums
    level = np.convolve(np.abs(eq(done["drums"], ("low", 160))).max(1), np.ones(900) / 900, "same")
    duck = 1 - np.clip(level / np.percentile(level, 97), 0, 1)[:, None]
    for name, amount in (("pads", .6), ("strums", .35), ("pluck_loop", .25), ("bass_808", .3), ("heavy", .3), ("lead", .12)):
        done[name] = done[name] * (1 - amount + amount * duck)
    # the plucked loop starts muffled and opens up into the first drop; the outro closes it again
    at_bar = np.arange(LOOP) / (4 * BEAT * SR) + 1
    points = [(1, 0), (4, .15), (8.7, .9), (9, 1), (BARS - 3, 1), (BARS - 2.5, .3), (BARS + 1, 0)]
    opened = np.interp(at_bar, *zip(*points))[:, None]
    loop = done["pluck_loop"]
    done["pluck_loop"] = loop * opened + 1.25 * eq(loop, ("low", 750)) * (1 - opened)
    done["pluck_loop"] *= np.interp(at_bar, [1, 8.7, 9, BARS - 3, BARS - 2.5], [1.5, 1.5, 1, 1, 1.5])[:, None]
    if BREAKCORE:  # the break starts far off, and drops back a little in the verse
        near = np.interp(at_bar, [1, 6, 9, 9.01], [0, 0, .5, 1])[:, None]
        done["drums"] = done["drums"] * near ** 2 + 0.6 * eq(done["drums"], ("low", 650), ("high", 90)) * (1 - near)
    # one beat of silence before every drop
    gate = np.ones(LOOP)
    for bar in SILENT:
        s, e = at(bar, 3), at(bar + 1)
        gate[s:e] = 0.02
    gate = np.convolve(gate, np.ones(300) / 300, "same")[:, None]
    done = {name: x * gate for name, x in done.items()}
    rk.master(done, *out[:2])


if __name__ == "__main__":
    main()
