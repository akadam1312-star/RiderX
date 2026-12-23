"""Soundtracks for the two daily levels, fifth edition: ember (easier) and wildfire (harder).

Usage: python3 tools/compose_daily_rock.py ember|wildfire out.mp3 [stems_dir]
Needs what compose_daily_guitars.py needs.

adam's brief: like the "Olivia" reference. Start with the guitar alone, then the kicks come in, and a
hard rock guitar sings where the reference has vocals. The ringing high guitar notes should sound like
the reference's. The harder track is a more intense version in which the drums play a bigger role.

Taken from the reference by measurement: the picked guitar's tone and its slow wobble (10 cents, 1.8 times
a second), one note per eighth rolled up and left ringing, kicks that fall in pitch and serve as the bass,
short wide chord stabs on steps 0 and 6. The chords and every melody are new. Both tracks share one hook.
"""
import functools, sys

import numpy as np

import compose_infinite_rock as rk
import daily_sounds as d
from compose_daily_guitars import ELECTRIC, Band, drum, hats
from compose_daily_levels import finish, level
from daily_sounds import SR, eq, pb, sample

# What turns the recorded guitar into the reference's tone: Hz, dB. The lift at 5000 is the jingle.
TONE = [(125, -9), (200, 2), (250, 1), (315, -5), (400, 0), (500, -3), (630, -5), (800, -5), (1000, 2), (1600, 1), (2000, 1), (2500, -1), (4000, -2), (5000, 5), (6300, -5), (8000, -12), (12000, -22)]

# ---------------------------------------------------------------- instruments


@functools.lru_cache(None)
def recorded():
    return d.Recorded(ELECTRIC)


def shape(x, curve):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    hz, db = zip(*curve)
    gain = 10 ** (np.interp(np.log2(np.maximum(f, 20)), np.log2(hz), db) / 20)
    return np.fft.irfft(np.fft.rfft(x, axis=0) * gain[:, None], len(x), axis=0)


def picked(song, notes, seed=2):
    """The opening guitar."""
    x = d.play(song, recorded(), notes, seed, .003, 0, spread=.35)
    x = d.fx(x, pb.Compressor(-24, 3, 8, 140), pb.Distortion(6))
    return d.hall(d.worn(shape(x, TONE), song, .00055, 1.8), .55, .16)


def string(song, notes, seed, vibrato=.33, loose=.006):
    """One string played by one finger at a time, so notes cut each other off like on a real neck.
    notes: (start, end, pitch, bend, loudness). A note that joins the previous one within two
    semitones slides or hammers on instead of being picked again."""
    sound, rng = recorded(), np.random.default_rng(seed)
    out, last, stop = np.zeros(song.total), None, -9e9
    notes = sorted(notes)
    for i, (s, e, p, bend, loud) in enumerate(notes):
        s = max(0, int(s + rng.normal(0, loose) * SR))
        nxt = notes[i + 1][0] if i + 1 < len(notes) else 9e12
        e = int(min(e, nxt + .004 * SR))
        n = min(e - s + int(.03 * SR), song.total - s)
        if n < 600: continue
        t = np.arange(n + 3000) / SR
        joined = last is not None and s - stop < .03 * SR and 0 < abs(p - last) <= 3 and rng.random() < .6
        take = min(sound.takes, key=lambda k: abs(k - p))
        curve = np.full(len(t), p - take + rng.normal(0, .03))
        if bend:
            rise = min(.16, .4 * (e - s) / SR)
            u = np.clip((t - .03) / rise, 0, 1)
            curve -= bend * (1 - u * u * (3 - 2 * u))
        elif joined:
            curve += (last - p) * np.clip(1 - t / .022, 0, 1)
        if (e - s) / SR > .32:  # the hand starts shaking once the note is held
            curve += vibrato * np.clip((t - .24) / .3, 0, 1) * np.sin(2 * np.pi * 5.6 * (t - .24))
        x = d.warp(sound.takes[take][:, None], curve)[:, 0]
        if joined: x = x[2200:]  # no pick
        x = x[:n] * d.fades(len(x[:n]), .0015 if not joined else .004, .025)
        out[s:s + len(x)] += x * loud * rng.uniform(.9, 1.05)
        last, stop = p, e
    return out


def lead(song, notes, seed=5, gain=17, wet=.26, both=True):
    """The hard rock guitar that takes the vocal's place: two takes of the same tune, one amp each."""
    a = rk.amp(evened(string(song, notes, seed)), gain, mids=6, dark=5400)
    x = np.stack([a, a], 1) / a.std()
    if both:
        b = rk.amp(evened(string(song, notes, seed + 40, .28, .010)), gain * .7, mids=3, dark=4800)
        b = b / b.std()
        x += .38 * np.stack([b, -.2 * b], 1) + .38 * np.roll(np.stack([-.2 * b, b], 1), int(.011 * SR), 0)
    x = d.fx(eq(x, ("high", 190), ("peak", 700, .8, -4)), pb.HighShelfFilter(1700, 7), pb.Compressor(-8, 2.5, 6, 120))
    return d.hall(d.echo(x, song, 3, .20, .35), .72, wet)


def wah(x, song, low=420, high=2100):
    """A foot rocking a wah pedal: a narrow peak that opens on each attack and sweeps back slowly."""
    fast = eq(np.abs(x), ("low", 6))
    push = np.clip(fast / (np.percentile(fast, 95) + 1e-9), 0, 1)
    rock = .5 + .5 * np.sin(2 * np.pi * np.arange(len(x)) / (8 * song.step * SR) - np.pi / 2)
    where = np.log2(low) + (np.log2(high) - np.log2(low)) * np.clip(.45 * push + .6 * rock, 0, 1)
    marks = np.linspace(np.log2(low), np.log2(high), 9)
    place, out = (where - marks[0]) / (marks[1] - marks[0]), np.zeros(len(x))
    for i, m in enumerate(marks):
        out += eq(x, ("peak", 2 ** m, 3.0, 20), ("low", 2 ** m * 2.2)) * np.clip(1 - np.abs(place - i), 0, 1)
    return out


def fuzz(x):
    """Two transistors turned all the way up: nearly square, lopsided, with the octave above leaking in."""
    x = x / (np.percentile(np.abs(x[np.abs(x) > 1e-4]), 95) + 1e-9)
    gate = np.clip(eq(np.abs(x), ("low", 25)) / .05, 0, 1) ** 2
    up = d.signal.resample_poly(eq(x, ("high", 110), ("low", 2600)), 4, 1)
    y = np.tanh(40 * up + 6) + .35 * np.tanh(12 * (np.abs(up) - .35))
    y = d.signal.resample_poly(y, 1, 4) * gate
    return eq(y, ("high", 120), ("peak", 260, .8, 5), ("peak", 900, .7, -7), ("peak", 2600, .9, 5), ("low", 5200), ("low", 6500))


def styled(song, notes, style, seed=5):
    """The lead guitars adam can pick from for the easier track. Same tune, different guitar, amp and player."""
    middle = lambda x: np.stack([x, x], 1) / x.std()
    if style == "crunch":  # seventies: an amp just breaking up, hard picking, dry little room
        x = middle(rk.amp(string(song, notes, seed, .22), 4.5, mids=7, dark=6200))
        x = d.fx(x, pb.HighpassFilter(170), pb.PeakFilter(1200, 4, .7), pb.HighShelfFilter(2200, 7), pb.Compressor(-10, 3, 12, 120))
        return d.hall(x + .3 * np.roll(x, int(.09 * SR), 0) * [[.3, 1]], .35, .16)
    if style == "singing":  # neck pickup, tone knob down, endless sustain, long echoes
        x = middle(rk.amp(eq(evened(string(song, notes, seed, .42)), ("low", 1100)), 13, mids=8, dark=2700))
        x = d.fx(x, pb.HighpassFilter(200), pb.PeakFilter(850, 4, .8), pb.Compressor(-10, 3, 8, 200))
        return d.hall(d.echo(x, song, 6, .34, .45), .88, .42)
    if style == "fuzz":
        return d.hall(d.fx(middle(fuzz(evened(string(song, notes, seed, .25)))), pb.HighpassFilter(140), pb.Compressor(-8, 2, 8, 120)), .45, .14)
    if style == "wah":
        x = middle(rk.amp(wah(evened(string(song, notes, seed, .3)), song), 8, mids=3, dark=6000))
        return d.hall(d.echo(d.fx(x, pb.HighpassFilter(220), pb.HighShelfFilter(2000, 4)), song, 3, .16, .3), .6, .2)
    if style == "twin":  # eighties: two players in harmony, bright, wide, chorus
        sides = []
        for k, tune in enumerate((notes, [(a, e, under(p), b, v) for a, e, p, b, v in notes])):
            y = rk.amp(evened(string(song, tune, seed + 30 * k, .3, .004)), 24, mids=0, dark=6500)
            sides.append(y / y.std())
        a, b = sides
        x = np.stack([a + .35 * b, .35 * a + .95 * b], 1)
        x = d.fx(x, pb.HighpassFilter(210), pb.HighShelfFilter(2400, 8), pb.Chorus(.7, .18, 8, 0, .35), pb.Compressor(-8, 2.5, 6, 120))
        return d.hall(d.echo(x, song, 3, .24, .4), .85, .34)
    raise KeyError(style)


def evened(x):
    """Sustain: the string's fading is mostly undone before the amp."""
    slow = np.sqrt(eq(x * x, ("low", 9)).clip(1e-9))
    return x * (slow + .012) ** -.55


def wall(song, chords, seed=60, gain=11):
    """Short chords, one take hard left and one hard right. chords: (start, end, pitches, loudness)."""
    sides = []
    for k in (0, 1):
        x = np.zeros(song.total)
        for j in range(3):
            notes = [(s + j * (190 + 60 * k), e, c[j], 0, v) for s, e, c, v in chords if j < len(c)]
            if notes: x += string(song, notes, seed + 7 * k + j, 0, .003)
        y = rk.amp(x, gain * (1 - .2 * k), mids=2 + k, dark=5600 - 500 * k)
        sides.append(y / y.std())
    l, r = sides
    return d.hall(d.fx(np.stack([l, r], 1), pb.HighShelfFilter(1700, 6)), .3, .07)


def falling_kick(low=47, length=.25, drive=3.2, start=230):
    """The reference's kick: drops from a mid tone to a bass note in about a tenth of a second."""
    t = np.arange(int(length * SR)) / SR
    f = low + start * np.exp(-t / .030) + 1100 * np.exp(-t / .0035)
    x = np.tanh(drive * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (length * .75)))
    tick = eq(np.random.default_rng(1).normal(size=len(t)), ("high", 2500)) * np.exp(-t / .003)
    return (x + .22 * tick) * d.fades(len(t), .0003, .05)


def snare(hard):
    """A real snare drum over a clipped electronic one."""
    n = int(.24 * SR)
    fit = lambda x: np.pad(x[:n], ((0, max(0, n - len(x))), (0, 0)))
    x = fit(sample("drum_snare_hard")) * 1.0 + .6 * fit(sample("sn_dolf")) + .5 * fit(sample("CP/CP", 0, .2))
    t = np.arange(n) / SR
    x += (.5 * np.sin(2 * np.pi * np.cumsum(185 + 120 * np.exp(-t / .012)) / SR) * np.exp(-t / .06))[:, None]
    return np.tanh((3.2 if hard else 2.0) * x / np.abs(x).max()) * d.fades(n, .0002, .08)[:, None]


# ---------------------------------------------------------------- the shared material, in D minor

# Dm9 | Bbmaj7 | Gm9 | Am7: rolled up one note per eighth, then a small answer on the high strings
ROLLS = [[(0, 16, 50), (2, 14, 57), (4, 12, 65), (6, 10, 76), (12, 4, 72)], [(0, 16, 58), (2, 14, 62), (4, 12, 69), (6, 10, 74), (13, 3, 69)],
         [(0, 16, 55), (2, 14, 62), (4, 12, 70), (6, 6, 69), (10, 6, 74)], [(0, 16, 57), (2, 14, 64), (4, 4, 67), (6, 4, 72), (8, 4, 76), (10, 3, 79), (12, 4, 72)],
         [(0, 16, 50), (2, 14, 57), (4, 12, 65), (6, 6, 76), (11, 5, 77)], [(0, 16, 58), (2, 14, 62), (4, 12, 69), (6, 8, 77), (14, 2, 74)],
         [(0, 16, 55), (2, 14, 62), (4, 12, 70), (6, 4, 81), (10, 6, 77)], [(0, 16, 57), (2, 14, 64), (4, 4, 67), (6, 4, 76), (8, 4, 72), (10, 6, 67)]]
SHAPES = [(50, 57, 62), (46, 53, 58), (43, 50, 55), (45, 52, 57)]

HOOK = [[(2, 2, 69), (4, 2, 72), (6, 6.5, 74, 2), (13, 1, 72), (14, 2, 69)], [(0, 2, 70), (2, 1, 69), (3, 5, 65), (10, 2, 67), (12, 4, 69)],
        [(0, 2, 70), (2, 2, 72), (4, 7, 74, 2), (12, 2, 77), (14, 2, 74)], [(0, 6, 76, 1), (8, 1, 74), (9, 1, 72), (10, 5.5, 69)],
        [(2, 2, 69), (4, 2, 72), (6, 4, 77, 1), (10, 2, 76), (12, 4, 74)], [(0, 2, 77), (2, 2, 76), (4, 2, 72), (6, 8, 74, 2)],
        [(0, 1, 67), (1, 1, 70), (2, 1, 74), (3, 1, 72), (4, 1, 70), (5, 1, 74), (6, 2, 77), (8, 6, 79, 2), (14, 2, 77)], [(0, 3, 76), (3, 1, 74), (4, 2, 72), (6, 8, 69)]]
HIGH = [[(0, 10, 81, 2), (12, 2, 79), (14, 2, 77)], [(0, 5, 77), (6, 2, 76), (8, 6, 74, 2)], [(0, 3, 74), (3, 1, 77), (4, 8, 79, 2), (13, 1, 77), (14, 2, 74)], [(0, 10, 76, 1), (12, 1, 72), (13, 1, 74), (14, 2, 76)],
        [(0, 6, 81, 2), (6, 2, 79), (8, 2, 81), (10, 6, 84, 2)], [(0, 4, 82, 1), (4, 2, 81), (6, 2, 77), (8, 7, 74)],
        [(i, 1, p) for i, p in enumerate((82, 81, 77, 81, 77, 74, 77, 74, 72, 74, 72, 70, 72, 70, 69, 67))], [(0, 3, 69), (3, 1, 72), (4, 11, 76, 1)]]
CALM = [[(6, 9, 69, 2)], [(4, 2, 72), (6, 8, 69)], [(4, 2, 70), (6, 2, 72), (8, 7, 74, 2)], [(4, 10, 72)]]


def under(p):
    """A third below, inside D minor."""
    scale = [n for n in range(40, 100) if n % 12 in (2, 4, 5, 7, 9, 10, 0)]
    return scale[scale.index(p) - 2] if p in scale else p - 3


def guitar_part(song, up, chopped=()):
    out = []
    for b, name in song.part.items():
        i = (b - song.first[b]) % 8
        roll = [(s, min(n, 16 - s), p) for s, n, p in ROLLS[i]]
        if name in chopped:  # stop with the band
            roll = [(s, min(n, 11 - s), p) for s, n, p in roll if s < 9]
        out += [(a, e, p, 2 if j == 0 and i % 2 else 0, v) for j, (a, e, p, _, v) in enumerate(song.phrase(b, roll, up))]
    return out


def shifted(tune, by):
    return [[(n[0], n[1], n[2] + by, *n[3:]) for n in bar] for bar in tune]


def stab(song, b, step, length, up, loud=1.0):
    c = SHAPES[(b - song.first[b]) % 4]
    return song.at(b, step), song.at(b, step) + int(length * song.step * SR), tuple(p + up for p in c), loud


def riser(song, bar, bars=1):
    return song.swell(bar, bars)


def put_kicks(song, where, up, **sound):
    """Each kick lands on the chord's own low note, so the kicks play the bass line."""
    out = song.empty()
    for b, x, loud in where:
        p = SHAPES[(b - song.first[b]) % 4][0] + up - 12
        while p < 29: p += 12  # nothing below 43 Hz
        while p > 38: p -= 12
        song.put(out, falling_kick(float(d.hz(p)), **sound), song.at(b, x), loud)
    return out, sorted(song.at(b, x) for b, x, _ in where)


# ---------------------------------------------------------------- easier


def ember(out, dump):
    song = Band(150, [("intro", 8), ("one", 16), ("break", 4), ("two", 16), ("calm", 8), ("last", 8), ("end", 4)])
    s = {k: v[0] for k, v in song.starts.items()}
    rng = np.random.default_rng(3)
    k = lambda b: (b - song.first[b]) % 4
    guitar = picked(song, guitar_part(song, 0, ("break",)))

    tune = song.phrase(s["one"] - 1, [(10, 2, 67), (12, 2, 69), (14, 2, 72)])
    tune += song.bars_song(s["one"], [[(0, 9, 74, 2)], [], [(8, 2, 72), (10, 6, 74, 2)], [(0, 3, 72), (4, 8, 69)]] + [[]] * 0) + song.bars_song(s["one"] + 4, HOOK + HOOK[:4])
    tune += song.bars_song(s["break"], CALM[:3]) + song.phrase(s["two"] - 1, [(8, 1, 69), (9, 1, 72), (10, 2, 74), (12, 2, 76), (14, 2, 79)])
    tune += song.bars_song(s["two"], HIGH + HOOK) + song.bars_song(s["calm"] + 2, CALM) + song.bars_song(s["last"], HIGH[:4] + HOOK[4:])
    voice = lead(song, tune, 5, 14, .32)
    second = lead(song, [(a, e, under(p), b, v) for a, e, p, b, v in song.bars_song(s["last"], HIGH[:4] + HOOK[4:]) + song.bars_song(s["two"] + 8, HOOK)], 9, 10, .4, False)

    chords = [stab(song, b, x, n, 0) for b in song.bars_of("break", "two", "last") for x, n in ((0, 2.4), (6, 2.4))]
    chords += [stab(song, b, x, 1.6, 0) for b in song.bars_of("two", "last") if k(b) == 3 for x in (12, 14)]
    amps = wall(song, chords, 60, 8)

    where = [(b, x, 1) for b in song.bars_of("one") for x in ((0, 4, 8, 11, 14), (0, 4, 8, 11, 14), (0, 4, 8, 11, 14), (0, 4, 8, 12, 14))[k(b)]]
    where += [(b, x, 1) for b in song.bars_of("two", "last") for x in ((0, 3, 6, 10), (0, 3, 6, 10, 14), (0, 3, 6, 10), (0, 3, 6, 8, 11))[k(b)]]
    where += [(b, 0, .9) for b in song.bars_of("calm")] + [(b, x, .85) for b in song.bars_of("calm")[4:] for x in (8, 11)]
    kick, hits = put_kicks(song, where, 0, length=.26, drive=2.6)
    beat = song.bars_of("two", "last")
    crack = song.hits(snare(False), [(b, x, 1) for b in beat for x in (4, 12)] + [(b, 12, .8) for b in song.bars_of("one")[8:]], 0, 1, .002)
    snap = drum(song, "perc_snap", [(b, x, 1) for b in song.bars_of("one", "calm") for x in (4, 12)], spread=.1)
    hat = drum(song, "CH/CH", hats(song, song.bars_of("one")[8:] + beat, rng, .15), 0, .25)
    toms = song.hits(sample("drum_tom_mid_hard"), [(s["two"] - 1, x, .9) for x in (8, 10)]) + song.hits(sample("drum_tom_lo_hard"), [(s["two"] - 1, x, 1) for x in (12, 14)])
    big = [s["one"], s["two"], s["two"] + 8, s["last"], s["end"]]
    crash = song.hits(sample("drum_cymbal_hard"), [(b, 0, 1) for b in big[1:]], .2) + sum(riser(song, b) for b in (s["one"], s["two"], s["last"]))
    finish(song, {"kick": level(kick, -9)},
           {"guitar": level(d.duck(song, guitar, hits, .3), -15.5), "voice": level(d.duck(song, voice, hits, .12), -15.2), "second": level(second, -22.5), "amps": level(d.duck(song, amps, hits, .2), -15.5),
            "snare": level(crack, -15.5), "snap": level(snap, -22), "hat": level(hat, -25), "toms": level(toms, -18), "crash": level(crash, -25)},
           [(song.at(b, 14.6), song.at(b + 1) - 150) for b in (s["two"] - 1, s["last"] - 1)], 1.0, [0, 0, 0, -1, -3, 0, 1, 2, 3], out, dump)


# ---------------------------------------------------------------- harder


def wildfire(out, dump):
    song = Band(165, [("intro", 4), ("one", 16), ("break", 4), ("two", 16), ("drums", 8), ("last", 16), ("end", 4)])
    s = {k: v[0] for k, v in song.starts.items()}
    rng = np.random.default_rng(6)
    i = lambda b: b - song.first[b]
    k = lambda b: i(b) % 4
    up = 2  # E minor: the guitar's lowest string is the home note
    guitar = picked(song, guitar_part(song, up, ("break", "drums")))

    fast = [[(j, 1, p) for j, p in enumerate((69, 72, 74, 72, 74, 77, 74, 77, 79, 77, 79, 81, 79, 81, 84, 81))]]
    tune = song.bars_song(s["one"], [[(0, 10, 74, 2)], [(4, 1, 69), (5, 1, 72), (6, 2, 74), (8, 6, 72)], [(6, 1, 70), (7, 1, 72), (8, 8, 74, 2)], [(0, 1, 77), (1, 1, 74), (2, 1, 72), (3, 1, 74), (4, 1, 72), (5, 1, 69), (6, 8, 69)]], up)
    tune += song.bars_song(s["one"] + 4, HOOK + HOOK[:3] + fast, up)
    tune += song.bars_song(s["break"], [[(0, 12, 81, 2)], [(0, 3, 79), (4, 3, 77), (8, 6, 74, 2)], [(0, 15, 77, 1)]], up)
    tune += song.bars_song(s["two"], HIGH + HOOK, up)
    tune += song.bars_song(s["drums"] + 3, [[(8, 1, 69), (9, 1, 72), (10, 5, 74, 2)], [], [], [], fast[0]], up)
    tune += song.bars_song(s["last"], HIGH + HIGH[:4] + HOOK[4:], up) + song.phrase(s["end"], [(0, 26, 74, 2)], up)
    voice = lead(song, tune, 15, 20, .22)
    second = lead(song, [(a, e, under(p - up) + up, b, v) for a, e, p, b, v in song.bars_song(s["last"], HIGH + HIGH[:4] + HOOK[4:], up) + song.bars_song(s["two"] + 8, HOOK, up)], 19, 14, .3, False)

    chords = [stab(song, b, x, n, up) for b in song.bars_of("break", "two", "last") for x, n in ((0, 2.5), (6, 2.5))]
    chords += [stab(song, b, x, n, up) for b in song.bars_of("two", "last") for x, n in (((12, 1.6), (14, 1.6)) if k(b) % 2 else ((11, 3),))]
    chords += [stab(song, b, x, 1.5, up) for b in song.bars_of("drums") for x in ((0, 3, 6), (0, 3, 6, 10), (0, 3, 6), (0, 2, 4, 6))[k(b)]]
    amps = wall(song, chords, 80, 13)
    # palm-muted low string: a pushing sixteenth figure under the second half of the first part and the end
    chug = [(a, e, 40 if k(b) != 1 else 48 - 12 + 0, 0, v) for b in song.bars_of("one")[8:] + song.bars_of("last") for a, e, _, _, v in song.phrase(b, [(x, .8, 40, 0, 1 if x % 4 == 0 else .7) for x in (2, 3, 4, 5, 8, 9, 10, 13, 14, 15)])]
    chug = [(a, e, max(40, p), b, v) for a, e, p, b, v in chug]
    t = eq(string(song, chug, 90, 0, .002), ("low", 1600))
    low = rk.amp(t, 9, dark=4200)
    low = np.stack([low, np.roll(low, int(.013 * SR))], 1)

    first = [(0, 4, 8, 11, 14), (0, 4, 8, 11, 14), (0, 4, 8, 11, 14), (0, 4, 7, 8, 11, 12, 14, 15)]
    full = [(0, 2, 3, 6, 8, 10, 14), (0, 3, 6, 8, 10, 11, 14), (0, 2, 3, 6, 8, 10, 14), (0, 2, 3, 6, 7, 8, 10, 11)]
    solo = [(0, 3, 6, 10, 14, 15), (0, 3, 6, 10, 11, 14), (0, 3, 6, 9, 10, 14, 15), (0, 2, 4, 6)]
    where = [(b, x, 1) for b in song.bars_of("one") for x in first[k(b)]] + [(b, x, 1 if x % 2 == 0 else .9) for b in song.bars_of("two", "last") for x in full[k(b)]]
    where += [(b, x, 1) for b in song.bars_of("drums") for x in solo[k(b)]] + [(s["end"], 0, 1)]
    kick, hits = put_kicks(song, where, up, length=.22, drive=3.8, start=250)

    beat = song.bars_of("two", "last")
    hit = [(b, x, 1) for b in song.bars_of("one") + beat for x in (4, 12)] + [(b, x, 1) for b in song.bars_of("drums") for x in ((4, 12), (4, 12), (4, 12), (8,))[k(b)]]
    ghost = [(b, x, .28) for b in beat + song.bars_of("drums") if k(b) != 3 for x in (7, 9, 15)] + [(b, x, .28) for b in song.bars_of("one") for x in (10,)]
    fills, tom = [], {"hi": [], "mid": [], "lo": []}
    ends = [s["one"] + 7, s["two"] - 1, s["two"] + 7, s["drums"] - 1, s["drums"] + 3, s["last"] - 1, s["last"] + 7, s["end"] - 1]
    for n, b in enumerate(ends):  # sixteenths round the kit into every new part
        fills += [(b, x, .55 + .03 * x) for x in (8, 9, 10, 11)]
        for x, name in zip((12, 13, 14, 15), (("hi", "hi", "mid", "lo"), ("mid", "mid", "lo", "lo"))[n % 2]): tom[name].append((b, x, 1))
    for b in (s["drums"] + 1, s["drums"] + 5): tom["mid"] += [(b, 7, .8), (b, 8, .9)]; tom["lo"] += [(b, 9, 1), (b, 13, .9)]
    fills += [(s["last"] - 1, x, .5 + .05 * x) for x in range(8)]
    skip = {(b, 12) for b in ends}
    crack = song.hits(snare(True), [h for h in hit if (h[0], h[1]) not in skip] + ghost + fills, 0, 2, .0015)
    toms = sum(song.hits(sample(f"drum_tom_{n}_hard"), w, .3, 3, .002) for n, w in tom.items())
    hat = drum(song, "CH/CH", hats(song, song.bars_of("one", "drums") + beat, rng, .4), 0, .25)
    ride = song.hits(sample("drum_cymbal_open", 0, .5), [(b, x, .9 if x % 4 == 0 else .6) for b in beat for x in range(0, 16, 4)], .15, 4, .002)
    big = [s["one"], s["one"] + 8, s["break"], s["two"], s["two"] + 8, s["drums"], s["drums"] + 4, s["last"], s["last"] + 8, s["end"]]
    crash = song.hits(sample("drum_cymbal_hard"), [(b, 0, 1) for b in big], .3) + sum(riser(song, b) for b in (s["one"], s["two"], s["last"]))
    finish(song, {"kick": level(kick, -7.5)},
           {"guitar": level(d.duck(song, guitar, hits, .3), -17), "voice": level(d.duck(song, voice, hits, .12), -14.8), "second": level(second, -21.5), "amps": level(d.duck(song, amps, hits, .2), -14), "chug": level(low, -22),
            "snare": level(crack, -12), "hat": level(hat, -24), "ride": level(ride, -25), "toms": level(toms, -14.5), "crash": level(crash, -23)},
           [(song.at(b, 15), song.at(b + 1) - 150) for b in (s["one"] - 1,)], 1.25, [1, 0, 0, 0, -3, 0, 1, 1, 1], out, dump)


SONGS = {"ember": ember, "wildfire": wildfire}

if __name__ == "__main__":
    SONGS[sys.argv[1]](sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
