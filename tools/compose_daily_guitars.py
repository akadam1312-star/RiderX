"""Guitar-led soundtracks for the two daily levels: two easier (dusk, window), two harder (fever, tape).

Usage: python3 tools/compose_daily_guitars.py dusk|window|fever|tape out.mp3 [stems_dir]
Needs what compose_daily_levels.py needs, plus the guitar and piano recordings named in daily_sounds.py.

adam found the synth versions "a bit gamified" and named what makes the references good. So here a light
guitar takes the place of the vocals and phrases like a singer, with rests, bends and late notes. From the
references come only ideas, never notes: picked guitar with slides into a sudden drop, small guitar notes in
the gaps and a piano part (first reference), a wobbling guitar over falling kicks, bumps and stop-start drums
(third), a beat that spins up like a tape machine and a dark synth (second).
"""
import sys

import numpy as np

import daily_sounds as d
from compose_daily_levels import CLUB, Track, finish, level
from daily_sounds import SR, pb, sample

ELECTRIC, NYLON, PIANO = "tonejs-instrument-guitar-electric-wav", "tonejs-instrument-guitar-nylon-mp3", "_audio-samples_piano-mp3-velocity8"


class Band(Track):
    def phrase(self, bar, notes, up=0, loud=1.0):
        """(step, length, pitch[, bend[, loudness]]) -> timed notes for d.play."""
        out = []
        for n in notes:
            s, ln, p, bend, v = (*n, *(0, 1.0)[len(n) - 3:])
            out.append((self.at(bar + int(s // 16), s % 16), self.at(bar + int((s + ln) // 16), (s + ln) % 16), p + up, bend, v * loud))
        return out

    def bars_song(self, start, bars, up=0, loud=1.0):
        """A tune written bar by bar."""
        return [n for i, b in enumerate(bars) for n in self.phrase(start + i, b, up, loud)]

    def picked(self, bar, chord, pattern, loud=1.0, until=16):
        """Finger picking: (step, string, bend). A string rings until it is picked again or the chord ends."""
        out = []
        for j, (s, i, *bend) in enumerate(pattern):
            if s >= until: continue
            end = min([q[0] for q in pattern[j + 1:] if q[1] == i] + [until])
            out += self.phrase(bar, [(s, end - s, chord[i], bend[0] if bend else 0, .95 if i < 2 else .8)], 0, loud)
        return out


def light(song, notes, seed=1, wow=.16, wet=.35, late=3):
    """The guitar that sings: clean, evened out so it sustains, a little air and a lot of room."""
    x = d.play(song, d.Recorded(ELECTRIC), notes, seed, .009, wow)
    x = d.fx(x, pb.HighpassFilter(170), pb.Compressor(-26, 5, 4, 160), pb.Distortion(7), pb.HighShelfFilter(1900, 7), pb.LowpassFilter(8500), pb.Chorus(.6, .12, 9, 0, .25))
    return d.hall(d.echo(x, song, late, .24, .35), .75, wet)


def warm(song, notes, seed=2, wobble=.0011, rate=1.1, wet=.25, drive=5):
    """The guitar that carries the chords, slightly worn like a sampled record."""
    x = d.play(song, d.Recorded(ELECTRIC), notes, seed, .005, 0, spread=.45)
    x = d.fx(x, pb.HighpassFilter(120), pb.Compressor(-24, 3, 8, 140), pb.Distortion(drive), pb.HighShelfFilter(1800, 5), pb.LowpassFilter(6500))
    return d.hall(d.worn(x, song, wobble, rate), .7, wet)


def under(x, lead, depth=.35):
    """Steps back while the lead guitar is sounding, so the two guitars don't fight."""
    env = np.convolve(np.abs(lead).max(1), np.ones(2400) / 2400, "same")
    env = np.clip(env / (np.percentile(env, 90) + 1e-9), 0, 1)
    return x * (1 - depth * np.convolve(env, np.ones(6000) / 6000, "same"))[:, None]


def sprinkle(song, notes, seed=3):
    """Small nylon notes in the gaps."""
    x = d.play(song, d.Recorded(NYLON, ("D5",)), notes, seed, .008, 0, spread=.8)
    return d.hall(d.echo(d.fx(x, pb.HighpassFilter(250), pb.HighShelfFilter(2500, 4)), song, 3, .45, .5), .85, .5)


def grand(song, notes, seed=4, wet=.3):
    x = d.play(song, d.Recorded(PIANO), notes, seed, .006, 0, damp=.25, spread=.3)
    x = d.fx(x, pb.HighpassFilter(70), pb.Compressor(-22, 3, 10, 200), pb.HighShelfFilter(2500, 4), pb.LowpassFilter(9000))
    return d.hall(d.worn(x, song, .0006, .7), .8, wet)


def backwards(song, notes, length, seed=5):
    """A strummed chord turned round, swelling into a bar. notes: (bar it leads to, pitches)."""
    out, guitar = song.empty(), d.Recorded(ELECTRIC)
    n = int(length * song.step * SR)
    for bar, chord in notes:
        x = sum(np.pad(guitar.note(p, n - i * 700)[:, 0], (i * 700, 0))[:n] for i, p in enumerate(chord) if True)
        x = d.hall(np.stack([x, x], 1), .8, .6)[::-1] * d.fades(n, .1, .012)[:, None]
        song.put(out, x, song.at(bar) - n)
    return out


def drum(song, name, where, tune=0, spread=0, seed=1, human=.003, seconds=None):
    return song.hits(sample(name, tune, seconds), where, spread, seed, human)


def hats(song, bars, rng, busy=.35, base=2):
    """A hat player: steady eighths, some ghost notes, the odd roll, sometimes a gap."""
    out = []
    for b in bars:
        gap = rng.choice([None, 14, 6], p=[.7, .2, .1])
        for x in range(16):
            if gap is not None and gap <= x < gap + 2: continue
            if x % base == 0: out.append((b, x, .95 if x % 4 == 2 else .6))
            elif rng.random() < busy: out.append((b, x, .35))
        if rng.random() < .3:
            s = rng.choice([3, 7, 11, 15])
            out += [(b, s + q, .3 + .1 * i) for i, q in enumerate((0, .33, .67))]
    return out


def kicks_on(song, where, kick):
    return song.hits(kick[:, None] * [[1, 1]], where), [song.at(b, x) for b, x, _ in where]


def bass_line(song, rows, after=.09, **sound):
    """rows: (bar, step, length, pitch, slide). Notes that share a step with a kick wait for it to fall."""
    return d.sub(song, [(song.at(b, s) + int(after * SR * (s % 4 == 0)), song.at(b + int((s + n) // 16), (s + n) % 16) - 150, p, sl) for b, s, n, p, sl in rows], **sound)


# ====================================================================== EASIER 1: dusk


def dusk(out, dump):
    song = Band(101, [("intro", 2), ("drop", 8), ("verse", 8), ("piano", 8), ("drop", 8), ("last", 8), ("end", 4)], .55)
    s = song.starts
    rng = np.random.default_rng(4)
    k = lambda b: (b - song.first[b]) % 4
    # E minor: Em9 | Bm7 | Cmaj7 | Am9, D
    strings = [[40, 47, 55, 59, 62, 66], [47, 54, 57, 62, 66, 69], [48, 52, 55, 59, 64, 67], [45, 52, 55, 60, 64, 71]]
    turn = [50, 57, 62, 64, 66, 69]
    picking = [[(0, 0), (2, 2), (3, 3), (4, 5, 2), (7, 4), (8, 1), (10, 3), (11, 5), (14, 4)], [(0, 0), (3, 2), (4, 3), (6, 5, 2), (8, 1), (9, 3), (12, 4), (14, 5)],
               [(0, 0), (2, 3), (3, 4), (6, 5, 2), (8, 1), (11, 3), (12, 5), (14, 4), (15, 3)], [(0, 0), (2, 3), (4, 5, 2), (6, 4)]]
    riff = []
    for b in song.part:
        c, loud = k(b), 1.0 if song.part[b] in ("intro", "end") else .8
        if song.part[b] == "piano" and c in (0, 2): continue
        riff += song.picked(b, strings[c], picking[(c + (b // 8)) % 3 if c < 3 else 3], loud, 8 if c == 3 else 16)
        if c == 3:
            riff += [(a + song.at(b, 8) - song.at(b), e + song.at(b, 8) - song.at(b), p, bend, v) for a, e, p, bend, v in song.picked(b, turn, [(0, 0), (1, 2), (3, 3), (4, 5, 2), (6, 4)], loud, 8)]
    # the last two beats before the drop: short full strums, then nothing
    riff = [n for n in riff if not song.at(2, 10) <= n[0] < song.at(3)]
    riff += [n for x, ln in ((10, 1.6), (13, 1.5)) for n in song.phrase(2, [(x + i * .12, ln, p, 0, 1.1) for i, p in enumerate(turn[1:])])]
    guitar = warm(song, riff)

    sung = [[(6, 1, 71), (7, 1, 74), (8, 3.6, 76, 2), (12, 1.5, 74), (14, 2, 71)], [(0, 5, 69), (8, 1, 67), (9, 1, 69), (10, 5, 71, 2)], [(4, 1.5, 71), (6, 1.5, 74), (8, 2, 79, 2), (10.5, 1, 78), (12, 3.6, 74)],
            [(0, 1.5, 76), (2, 5, 71), (10, 1, 69), (11, 1, 71), (12, 1, 69), (13, 3, 66)], [(6, 1, 71), (7, 1, 74), (8, 2, 76, 2), (10.5, 1, 74), (11.5, 4, 78, 2)],
            [(2, 1, 78), (3, 1, 74), (4, 5, 76, 2), (12, 1, 74), (13, 1, 76), (14, 2, 74)], [(0, 6, 71), (8, 1, 67), (9, 1, 71), (10, 1, 74), (11, 5, 76, 2)], [(0, 3, 72, 1), (4, 1, 71), (5, 1, 67), (6, 2, 69), (8, 6, 64)]]
    low = [[], [(8, 1, 66), (9, 1, 69), (10, 5, 71, 2)], [(8, 2, 67), (10, 5, 64)], [(2, 1, 67), (3, 1, 69), (4, 4, 71, 2)], [(10, 1, 71), (11, 1, 74), (12, 4, 71)], [(6, 1, 69), (7, 1, 66), (8, 6, 62)], [(4, 1, 64), (5, 1, 67), (6, 6, 71, 2)], [(4, 4, 69), (10, 2, 66), (12, 4, 64)]]
    end = [[(6, 1, 71), (7, 1, 74), (8, 6, 76, 2)], [(8, 1, 74), (9, 1, 71), (10, 5, 69)], [(4, 4, 71, 2), (10, 5, 67)], [(0, 6, 64)]]
    voice = song.bars_song(s["drop"][0], sung) + song.bars_song(s["verse"][0], low) + song.bars_song(s["drop"][1], sung) + song.bars_song(s["last"][0], sung) + song.bars_song(s["end"][0], end)
    voice += song.phrase(s["piano"][0] + 6, [(8, 1, 71), (9, 1, 74), (10, 6, 76, 2), (16, 2, 78), (18, 5, 74), (26, 1, 71), (27, 1, 74), (28, 3, 76)])
    voice = light(song, voice)
    harmony = light(song, [(a, e, {79: 76, 78: 74, 76: 71, 74: 71, 72: 69, 71: 67, 69: 66, 67: 64, 66: 62, 64: 59}[p], b, v) for a, e, p, b, v in song.bars_song(s["last"][0], sung)], 9, .1, .5)

    gaps = []
    for b in song.bars_of("drop", "verse", "last", "piano"):
        c = strings[k(b)]
        for x in {0: (1, 2.5, 4), 1: (6, 7), 2: (1, 2, 3), 3: (7, 8, 15)}[k(b)]:
            if rng.random() < .8: gaps += song.phrase(b, [(x, 2, c[rng.integers(3, 6)] + 12, 0, rng.uniform(.6, 1))])
    gaps = sprinkle(song, gaps)

    keys = []
    hands = [[28, 40, 55, 59, 62, 66, 71], [35, 47, 57, 62, 66, 69, 74], [36, 48, 55, 59, 64, 67, 71], [33, 45, 55, 60, 64, 71, 72]]
    top = [[(6, 2, 78), (8, 3, 79), (12, 3, 74)], [(4, 2, 73 + 1), (6, 2, 76), (8, 7, 78)], [(4, 2, 79), (6, 2, 78), (8, 4, 74), (12, 4, 71)], [(4, 3, 72), (8, 3, 74), (12, 4, 69)]]
    for b in song.bars_of("piano", "last"):
        c, first = k(b), song.part[b] == "piano"
        h = hands[c] if c < 3 else hands[3][:5]
        keys += song.phrase(b, [(i * .10, 7.8 if c == 3 else 15.5, p, 0, 1.0 if i < 2 else .75) for i, p in enumerate(h) if first or i > 1])
        if c == 3: keys += song.phrase(b, [(8 + i * .1, 7.6, p, 0, .9) for i, p in enumerate([38, 50, 57, 62, 66]) if first or i > 1])
        if first:
            keys += song.phrase(b, top[c], 0, .95)
            if (b - song.first[b]) >= 4: keys += song.phrase(b, [(x, 1.5, h[j], 0, .55) for x, j in ((3, 3), (6, 4), (10, 3), (11, 2), (14, 4)) if x < 8 or c < 3])
    keys = grand(song, keys)

    beat = song.bars_of("drop", "verse", "last")
    where = [(b, x, 1) for b in beat for x in (0, 4, 8, 12)] + [(b, x, .85) for b in beat for x in ({1: (7,), 3: (14, 15)}.get(k(b), ()))]
    where += [(3, 2, .9), (3, 7, .9)] + [(b, 0, .8) for b in song.bars_of("end")]
    kick, hits = kicks_on(song, where, d.kick(38, length=.15, drive=2.4))
    deep = {0: (28 + 12, 28), 1: (35, 35), 2: (36, 36), 3: (33, 38)}
    rows = []
    for b in beat:
        r, q = deep[k(b)]
        rows += [[(b, 0, 3.6, q, 0), (b, 6, 1.4, r + (12 if r == q else 0), 0), (b, 8, 3.8, q, 0), (b, 12, 1.8, q, 0), (b, 14.5, 1.3, r, 0)], [(b, 0, 6, r, 0), (b, 8, 2.6, r, 0), (b, 11, 1, r + 12, 0), (b, 12, 3.8, r, 0)],
                 [(b, 0, 2.6, r, 0), (b, 3, 1, r + 12, 0), (b, 4, 3.6, r, 0), (b, 8, 7.6, r, -1)], [(b, 0, 3.8, r, 0), (b, 4, 3, r, 0), (b, 8, 3.8, q, 0), (b, 12, 1.6, q, 0), (b, 14, 1.8, q + 12, 0)]][k(b)]
    bass = bass_line(song, rows, drive=1.8, grit=.25, glide=.012)
    clap = drum(song, "CP/CP", [(b, x, 1) for b in beat for x in (4, 12)], seconds=.35)
    snap = drum(song, "perc_snap", [(b, x, 1) for b in song.bars_of("piano", "end") for x in (4, 12)], spread=.2)
    rim = drum(song, "RS/RS", [(b, x, .8) for b in beat for x in ((2, 11), (7, 10), (3, 14), (6, 9))[k(b)] if rng.random() < .85], -1, .4)
    hat = drum(song, "CH/CH", hats(song, song.bars_of("drop", "last"), rng) + hats(song, song.bars_of("verse"), rng, .15, 4), 0, .25)
    shake = drum(song, "MA/MA", [(b, x, .5 + .3 * (x % 4 == 2)) for b in song.bars_of("piano", "last") for x in range(0, 16, 2)], 0, .4)
    drops = [3, s["drop"][1], s["last"][0]]
    air = sum(song.swell(x) for x in drops) + song.hits(sample("drum_splash_soft"), [(x, 0, .8) for x in drops + [s["verse"][0]]])
    turned = backwards(song, [(s["piano"][0], strings[0][1:]), (s["drop"][1], turn[1:]), (s["last"][0], turn[1:])], 8)
    pad = d.hall(d.chords(song, d.patch("haze"), [(song.at(b), song.at(b, 15.9), strings[k(b)][2:5], 1) for b in song.bars_of("drop", "last")]), .8, .3)
    finish(song, {"kick": level(kick, -9.5), "bass": level(bass, -9.5)},
           {"guitar": level(d.duck(song, under(guitar, voice), hits, .55), -19), "voice": level(d.duck(song, voice, hits, .2), -17.5), "harmony": level(harmony, -25), "gaps": level(gaps, -25), "keys": level(d.duck(song, keys, hits, .5), -18.5),
            "pad": level(d.duck(song, pad, hits, .7), -26), "clap": level(clap, -22), "snap": level(snap, -27), "rim": level(rim, -27), "hat": level(hat, -29), "shake": level(shake, -33), "air": level(air, -29), "turned": level(turned, -23)},
           [(song.at(x, 0) - int(n * song.step * SR), song.at(x) - 150) for x, n in ((3, 1.4), (s["drop"][1], 1), (s["last"][0], 2))], 1.7, GAINS["dusk"], out, dump)


# ====================================================================== EASIER 2: window


def window(out, dump):
    song = Band(142, [("intro", 4), ("one", 16), ("piano", 8), ("two", 16), ("three", 16), ("end", 4)], .54)
    s = song.starts
    rng = np.random.default_rng(8)
    k = lambda b: (b - song.first[b]) % 4
    # B minor: Bm9 | Gmaj9 | Em9 | F#m7, on a guitar that wobbles like a sample
    strings = [[47, 54, 61, 62, 66, 69], [43, 54, 57, 59, 66, 71], [40, 55, 59, 62, 66, 71], [42, 52, 57, 61, 64, 69]]
    rolls = [[(0, 0, 2), (1, 1), (2, 2), (3, 3), (6, 5), (10, 4), (12, 5, 2)], [(0, 0, 2), (1, 1), (2, 2), (3, 3), (6, 4), (8, 5, 2), (14, 4)], [(0, 0, 2), (1, 1), (2, 2), (3, 4), (7, 5), (10, 3), (12, 4)], [(0, 0, 2), (1, 1), (2, 2), (3, 3), (6, 4), (8, 5), (11, 4, 2)]]
    riff = [n for b in song.part if song.part[b] != "piano" for n in song.picked(b, strings[k(b)], rolls[k(b)])]
    riff += [n for b in song.bars_of("piano") if k(b) == 3 for n in song.picked(b, strings[3], rolls[3])]
    guitar = warm(song, riff, 2, .0017, 1.8, .3)

    sung = [[(4, 2, 71), (6, 6, 73, 2), (12, 2, 74), (14, 2, 71)], [(0, 7, 69), (10, 2, 66), (12, 4, 69)], [(0, 2, 71), (2, 2, 73), (4, 8, 74, 1), (14, 2, 76)], [(0, 6, 73), (6, 2, 71), (8, 6, 69)],
            [(4, 2, 73), (6, 2, 74), (8, 6, 78, 2), (14, 2, 76)], [(0, 4, 74), (6, 2, 73), (8, 2, 74), (10, 6, 69)], [(2, 2, 71), (4, 2, 74), (6, 2, 73), (8, 2, 71), (10, 6, 64)], [(0, 8, 66)]]
    reply = [[(10, 2, 66), (12, 2, 69), (14, 2, 73)], [(0, 8, 71, 2)], [(10, 2, 71), (12, 2, 74), (14, 2, 73)], [(0, 3, 71), (4, 6, 69)],
             [(6, 2, 78), (8, 2, 76), (10, 6, 78, 2)], [(4, 2, 76), (6, 2, 74), (8, 7, 71)], [(8, 2, 74), (10, 2, 76), (12, 4, 78, 2)], [(0, 3, 76), (4, 2, 73), (6, 8, 69)]]
    a, b2, c2 = s["one"][0], s["two"][0], s["three"][0]
    voice = song.bars_song(a, [[]] * 4 + sung[:4] + sung[4:] + [[]] * 0) + song.bars_song(a + 12, reply[:4]) + song.bars_song(b2, sung + reply) + song.bars_song(c2, reply[4:] + sung[:4] + sung[4:] + reply[4:])
    voice += song.bars_song(s["piano"][0] + 4, reply[:3])
    voice = light(song, voice, 1, .14, .45)
    gaps = [n for b in song.bars_of("one", "two", "three") if k(b) in (1, 3) for n in song.phrase(b, [(x, 2, strings[k(b)][rng.integers(2, 6)] + 12, 0, rng.uniform(.5, 1)) for x in (7, 9, 10, 15) if rng.random() < .6])]
    gaps = sprinkle(song, gaps)
    keys = []
    for b in song.bars_of("piano", "three"):
        c, alone = strings[k(b)], song.part[b] == "piano"
        if alone: keys += song.phrase(b, [(0, 15.5, c[0] - 12, 0, 1), (.1, 15.5, c[0], 0, .8)])
        keys += song.phrase(b, [(.2 + .1 * i, 15.5, p, 0, .7) for i, p in enumerate(c[1:5])])
        keys += song.phrase(b, [(x, 3, c[j] + 12, 0, .7) for x, j in (((6, 3), (8, 4), (11, 5), (14, 4)) if k(b) % 2 else ((3, 5), (6, 4), (12, 3)))])
    keys = grand(song, keys, 4, .4)

    beat = song.bars_of("one", "two", "three")
    where = [(b, x, 1) for b in beat for x in ((0, 6, 10), (0, 7, 10), (0, 6, 10, 14), (0, 3, 10))[k(b)]] + [(b, x, 1) for b in song.bars_of("three") if k(b) < 3 for x in (4,)]
    kick, hits = kicks_on(song, where, d.kick(42, .02, .19, 1.9, .10))
    rows = []
    for b in beat:
        r = strings[k(b)][0] - 12
        r = r + 12 if r < 30 else r
        rows += [[(b, 0, 5.6, r, 0), (b, 6, 3.6, r, 0), (b, 10, 5, r, 0)], [(b, 0, 6.6, r, 0), (b, 7, 2, r + 12, 0), (b, 10, 5.5, r, 0)], [(b, 0, 5.6, r, 0), (b, 6, 3.6, r, 0), (b, 10, 3.6, r, 0), (b, 14, 1.8, r + 12, -5)], [(b, 0, 2.6, r, 0), (b, 3, 6, r, 0), (b, 10, 5.6, r, 2)]][k(b)]
    bass = bass_line(song, rows, .07, drive=1.5, grit=.2, glide=.02)
    clap = drum(song, "CP/CP", [(b, 8, 1) for b in beat], 1, seconds=.3) + .8 * drum(song, "perc_snap", [(b, 8, 1) for b in beat + song.bars_of("piano")])
    rim = drum(song, "RS/RS", [(b, x, .7) for b in beat for x in ((3, 14), (5, 11), (3, 13), (6, 15))[k(b)] if rng.random() < .8], 0, .5)
    hat = drum(song, "CH/CH", hats(song, song.bars_of("two", "three"), rng, .2) + hats(song, song.bars_of("one"), rng, .1), 1, .25)
    shake = drum(song, "MA/MA", [(b, x, .7 if x % 4 == 2 else .4) for b in song.bars_of("piano", "three") for x in range(0, 16, 2)], 0, .4)
    starts = [a, b2, c2]
    air = sum(song.swell(x) for x in starts) + song.hits(sample("drum_splash_soft"), [(x, 0, .8) for x in starts])
    turned = backwards(song, [(a, strings[3][1:]), (b2, strings[3][1:]), (c2, strings[3][1:])], 12)
    pad = d.hall(d.chords(song, d.patch("haze"), [(song.at(b), song.at(b, 15.9), strings[k(b)][1:5], 1) for b in song.bars_of("two", "three")]), .8, .4)
    finish(song, {"kick": level(kick, -10.5), "bass": level(bass, -10.5)},
           {"guitar": level(d.duck(song, under(guitar, voice), hits, .4), -16.5), "voice": level(d.duck(song, voice, hits, .15), -17.5), "gaps": level(gaps, -26), "keys": level(d.duck(song, keys, hits, .3), -20), "pad": level(d.duck(song, pad, hits, .5), -27),
            "clap": level(clap, -22), "rim": level(rim, -29), "hat": level(hat, -30), "shake": level(shake, -33), "air": level(air, -30), "turned": level(turned, -23)},
           [(song.at(x) - int(n * song.step * SR), song.at(x) - 150) for x, n in ((a, 1), (b2, 2), (c2, 2))], 1.55, GAINS["window"], out, dump)


# ====================================================================== HARDER 1: fever


def fever(out, dump):
    song = Band(161, [("intro", 4), ("one", 16), ("stop", 16), ("piano", 8), ("drop", 16), ("last", 8), ("end", 4)])
    s = song.starts
    rng = np.random.default_rng(12)
    k = lambda b: (b - song.first[b]) % 4
    # F sharp minor: Dmaj7 | C#m7 | Bm9 | F#m9
    strings = [[50, 57, 61, 66, 69, 73], [49, 56, 59, 64, 68, 71], [47, 54, 57, 62, 66, 73], [54, 57, 61, 64, 68, 73]]
    root = [38, 37, 35, 30]
    # rolled chord with the bottom string slid into, then a small answer on the top strings
    rolls = [[(0, 0, 2), (1, 1), (2, 3), (3, 5), (7, 4), (10, 5, 2), (13, 4)], [(0, 0, 1), (1, 1), (2, 3), (3, 4), (6, 5, 2), (10, 4), (12, 3)], [(0, 0, 2), (1, 1), (2, 3), (3, 5, 2), (8, 4), (10, 3), (12, 4)], [(0, 0, 2), (1, 1), (2, 3), (3, 4), (6, 5), (8, 4), (11, 5, 2)]]
    chop = [(0, 0), (.1, 1), (.2, 3), (.3, 5), (3, 2), (3.1, 4), (6, 1), (6.1, 3), (6.2, 5), (10, 4, 2)]
    riff = []
    for b, name in song.part.items():
        if name == "piano": continue
        riff += song.picked(b, strings[k(b)], chop if name == "stop" and k(b) != 3 else rolls[k(b)], until=12 if name == "stop" else 16)
    guitar = warm(song, riff, 2, .0015, 1.8, .22, 9)

    sung = [[(0, 2, 73), (2, 1, 76), (3, 4, 78, 2), (8, 2, 76), (10, 1, 73), (11, 4, 76)], [(2, 2, 76), (4, 1, 73), (5, 4, 71), (10, 2, 68), (12, 4, 71, 1)], [(0, 2, 73), (2, 1, 74), (3, 6, 73), (10, 2, 71), (12, 1, 69), (13, 3, 66)], [(2, 2, 69), (4, 2, 71), (6, 8, 73, 2)],
            [(0, 2, 73), (2, 1, 76), (3, 4, 81, 2), (8, 2, 80), (10, 1, 78), (11, 4, 76)], [(2, 2, 76), (4, 1, 78), (5, 4, 80, 2), (10, 2, 76), (12, 4, 73)], [(0, 3, 74, 1), (4, 2, 73), (6, 2, 71), (8, 3, 73), (12, 2, 71), (14, 2, 69)], [(0, 9, 66), (12, 2, 69), (14, 2, 71)]]
    short = [[], [(8, 1, 76), (10, 1, 76), (11, 4, 78, 2)], [], [(4, 1, 73), (5, 1, 76), (6, 5, 73, 2)], [], [(8, 1, 80), (10, 1, 80), (11, 4, 81, 2)], [], [(0, 1.5, 78), (2, 1.5, 76), (4, 6, 73, 2)]]
    one, stop, drop, last = s["one"][0], s["stop"][0], s["drop"][0], s["last"][0]
    voice = song.bars_song(one, sung + sung) + song.bars_song(stop, short + short) + song.bars_song(drop, sung + sung) + song.bars_song(last, sung) + song.bars_song(s["piano"][0] + 4, sung[:3])
    voice = [n for n in voice if not song.at(one + 9) <= n[0] < song.at(one + 10)]
    voice = light(song, voice, 1, .16, .3)
    pair = light(song, [n for n in song.bars_song(drop + 8, sung) + song.bars_song(last, sung)], 7, .1, .5)
    pair = np.roll(pair, int(.018 * SR), 0)[:, ::-1]
    gaps = [n for b in song.bars_of("one", "drop", "last", "stop") if k(b) % 2 for n in song.phrase(b, [(x, 1.5, strings[k(b)][rng.integers(2, 6)] + 12, 0, rng.uniform(.6, 1)) for x in (0, 1, 8, 9, 14, 15) if rng.random() < .55])]
    gaps = sprinkle(song, gaps)
    keys = []
    for b in song.bars_of("piano", "drop", "last"):
        c, alone = strings[k(b)], song.part[b] == "piano"
        if alone: keys += song.phrase(b, [(0, 15.6, root[k(b)], 0, 1.1), (0, 15.6, root[k(b)] + 12, 0, .9)])
        keys += song.phrase(b, [(.12 * i, 15.4, p, 0, .85) for i, p in enumerate(c[1:])])
        if alone: keys += song.phrase(b, [(x, 3, c[j] + 12, 0, .8) for x, j in ((4, 3), (6, 4), (8, 5), (11, 4), (14, 3))])
    keys = grand(song, keys, 4, .35)

    where, bumps = [], []
    for b, name in song.part.items():
        if name in ("one", "last"):
            where += [(b, x, 1) for x in (CLUB if k(b) != 3 else [(0, 4, 8, 10, 11, 12, 14), (0, 4, 8, 11, 12, 13, 14, 15), (0, 4, 8, 11), (0, 3, 6, 8, 10, 12, 14)][(b // 4) % 4])]
        if name == "stop":
            where += [(b, x, 1) for x in ((0, 3, 6, 10), (0, 3, 6), (0, 3, 6, 10), (0, 2, 4, 8))[k(b)]]
            bumps += [(b, x, 1) for x in ((12, 14), (10, 12, 14), (12, 13, 14), (10, 11))[k(b)]]
        if name == "drop":
            where += [(b, x, 1) for x in (0, 4, 8, 12)] + [(b, x, .9) for x in ((), (7,), (), (11, 14))[k(b)]]
    where += [(drop, 2, .9), (drop, 6, .9)]
    kick = song.empty()
    for b, x, loud in where:
        r = root[k(b)]
        song.put(kick, d.kick(39, length=.14, drive=2.8, click=.2) if song.part[b] == "drop" else d.kick(float(d.hz(r if r > 32 else r + 12)) * (.5 if r > 36 else 1), .040, .24, 3.2, .2), song.at(b, x), loud)
    hits = [song.at(b, x) for b, x, _ in where]
    rows = []
    for b in song.bars_of("drop"):
        r = root[k(b)]
        rows += [[(b, 0, 4, r, 0), (b, 4, 2, r, 0), (b, 7, 1, r + 12, 0), (b, 8, 4, r, 0), (b, 12, 3.8, r, 0)], [(b, 0, 6, r, 0), (b, 8, 2, r, 0), (b, 11, 1, r + 12, 0), (b, 12, 3.8, r, 0)]][b % 2]
    bass = bass_line(song, rows, .08, drive=2.2, grit=.35, glide=.012)
    beat = song.bars_of("one", "drop", "last")
    clap = drum(song, "CP/CP", [(b, x, 1) for b in beat for x in (4, 12)] + [(b, 8, 1) for b in song.bars_of("stop")], seconds=.3)
    snare = drum(song, "sn_dub", [(b, x, .9) for b in song.bars_of("drop", "last") for x in (4, 12)] + [(b, 8, .9) for b in song.bars_of("stop")] + [(b, x, .5) for b in beat if k(b) == 3 for x in (13, 14, 15)], 1)
    hat = drum(song, "CH/CH", hats(song, beat, rng, .3) + hats(song, song.bars_of("stop"), rng, .1), 1, .3)
    ohat = drum(song, "OH/OH25", [(b, x, .9) for b in song.bars_of("drop") for x in (2, 6, 10, 14)], 0, .15)
    bump = drum(song, "LT/LT75", bumps, 3) + drum(song, "MT/MT25", bumps, -7)
    big = [one, stop, drop, drop + 8, last]
    air = sum(song.swell(x, 2 if x == drop else 1) for x in (one, drop, last)) + song.hits(sample("drum_splash_hard"), [(x, 0, .9) for x in big])
    turned = backwards(song, [(one, strings[3]), (s["piano"][0], strings[0]), (drop, strings[3]), (last, strings[3])], 14)
    cuts = [(song.at(x) - int(n * song.step * SR), song.at(x) - 150) for x, n in ((one, 1.5), (drop, 2), (last, 2))] + [(song.at(b, 13), song.at(b + 1) - 150) for b in (stop + 3, stop + 11)]
    finish(song, {"kick": level(kick, -8.5), "bass": level(bass, -9.5)},
           {"guitar": level(d.duck(song, under(guitar, voice), hits, .35), -15.5), "voice": level(d.duck(song, voice, hits, .15), -16), "pair": level(pair, -22), "gaps": level(gaps, -25), "keys": level(d.duck(song, keys, hits, .5), -20.5),
            "clap": level(clap, -19.5), "snare": level(snare, -23), "hat": level(hat, -27), "ohat": level(ohat, -26), "bump": level(bump, -18), "air": level(air, -27), "turned": level(turned, -21)},
           cuts, 2.0, GAINS["fever"], out, dump)


# ====================================================================== HARDER 2: tape


def tape(out, dump):
    song = Band(156, [("spin", 4), ("one", 16), ("quiet", 8), ("drop", 16), ("two", 16), ("end", 4)])
    s = song.starts
    rng = np.random.default_rng(16)
    i = lambda b: b - song.first[b]
    one, quiet, drop, two = s["one"][0], s["quiet"][0], s["drop"][0], s["two"][0]
    # D minor, almost one chord: a dark synth stays put while bass and guitars move
    club = song.bars_of("one", "two", "end")
    steps = [[(0, 38), (4, 38), (8, 41), (12, 31), (20, 31), (26, 31)], [(0, 38), (4, 38), (8, 36), (12, 34), (20, 34), (26, 33)]]
    where, rows = [], []
    for b in club:
        if i(b) % 2: continue
        row = steps[i(b) // 2 % 2]
        for j, (x, p) in enumerate(row):
            where.append((b + x // 16, x % 16, 1))
            rows.append((b + x // 16, x % 16, (row[j + 1][0] if j < 5 else 32) - x, p, 12 if x == 26 and i(b) % 8 == 6 else 0))
        if i(b) % 8 == 6: where += [(b + 1, 13, .85), (b + 1, 14, .9)]
    for b in song.bars_of("drop"):
        r = (34, 36, 38, 33)[i(b) % 4]
        where += [(b, x, 1) for x in (0, 4, 8, 12)] + [(b, x, .9) for x in ((), (7,), (), (10, 14))[i(b) % 4]]
        rows += [[(b, 0, 4, r, 0), (b, 4, 2, r, 0), (b, 7, 1, r + 12, 0), (b, 8, 4, r, 0), (b, 12, 3.8, r, 0)], [(b, 0, 6, r, 0), (b, 8, 2, r, 0), (b, 10.5, 1.4, r + 12, 0), (b, 12, 3.8, r, 0)]][b % 2]
    where += [(drop, 2, .9), (drop, 6, .9)]
    kick, hits = kicks_on(song, where, d.kick(41, length=.13, drive=3, click=.25))
    bass = bass_line(song, rows, .05, drive=2.3, grit=.4, glide=.02)

    row = lambda b: [[50, 57, 60, 64, 65], [50, 57, 62, 64, 69]][i(b) // 4 % 2] if song.part[b] != "drop" else [[53, 57, 60, 62], [55, 60, 62, 64], [53, 57, 60, 64], [52, 55, 57, 61]][i(b) % 4]
    blocks = [(song.at(b), song.at(b, 15.95), row(b), 1) for b in song.part]
    pad = d.chords(song, d.patch("dark"), blocks) + .45 * d.chords(song, d.patch("haze"), blocks)
    pad = d.hall(d.filtered(d.worn(pad, song, .001, .8), song, [(0, 5000), (song.at(quiet) - 1, 5000), (song.at(quiet), 900), (song.at(drop) - 1, 6000), (song.at(drop), 4500), (song.total, 4500)]), .7, .3)

    grit = [(0, 2, 50), (3, 1, 50), (4, 2, 53), (6, 3, 57, 1), (10, 1, 55), (11, 3, 53), (16, 2, 50), (19, 1, 48), (20, 2, 50), (22, 4, 57, 2), (27, 1, 55), (28, 3, 52)]
    grit2 = [(0, 2, 50), (3, 1, 50), (4, 2, 53), (6, 3, 57, 1), (10, 1, 60), (11, 3, 57), (16, 2, 58), (19, 1, 57), (20, 2, 53), (22, 4, 55, 2), (27, 1, 53), (28, 3, 49)]
    rough = []
    for b in club:
        if i(b) % 4 == 0: rough += song.phrase(b, grit)
        if i(b) % 4 == 2: rough += song.phrase(b, grit2 if i(b) % 8 == 6 or song.part[b] == "two" else grit[:8])
    rough = d.play(song, d.Recorded(ELECTRIC), rough, 21, .004, .1)
    rough = d.fx(rough, pb.HighpassFilter(110), pb.Compressor(-24, 4, 3, 120), pb.Distortion(24), pb.HighpassFilter(140), pb.PeakFilter(1600, 5, .8), pb.LowpassFilter(5200), pb.LowpassFilter(7000))
    rough = d.hall(rough, .45, .12)

    sung = [[(6, 2, 74), (8, 1, 77), (9, 4, 76, 2), (14, 2, 72)], [(0, 7, 74)], [(6, 2, 74), (8, 1, 77), (9, 2, 79, 2), (11, 4, 81)], [(0, 2, 79), (2, 2, 77), (4, 7, 74, 2)],
            [(4, 1, 81), (5, 1, 81), (6, 2, 84, 2), (8, 2, 81), (10, 2, 79), (12, 4, 77)], [(2, 2, 79), (4, 2, 77), (6, 8, 76, 1)], [(0, 2, 77), (2, 1, 76), (3, 4, 74), (8, 2, 72), (10, 5, 74, 2)], [(0, 9, 69)]]
    wide = [[(0, 6, 77, 1), (8, 2, 76), (10, 2, 74), (12, 4, 77)], [(0, 7, 79, 2), (10, 2, 76), (12, 4, 72)], [(0, 3, 74), (4, 3, 76), (8, 7, 81, 2)], [(0, 2, 79), (2, 2, 76), (4, 6, 73, 1), (12, 2, 74), (14, 2, 76)]]
    wide2 = wide[:2] + [[(0, 2, 81), (2, 2, 82), (4, 7, 84, 2), (13, 1, 81), (14, 2, 79)], [(0, 3, 76), (4, 2, 73), (6, 8, 69)]]
    calm = [[(4, 4, 69, 2), (8, 2, 72), (10, 6, 74)], [], [(4, 2, 77), (6, 2, 76), (8, 7, 72)], [(6, 2, 69), (8, 7, 74, 2)], [(4, 4, 76, 1), (8, 2, 77), (10, 6, 74)], [], [(2, 2, 74), (4, 2, 72), (6, 8, 76, 2)], [(0, 6, 76)]]
    voice = song.bars_song(one, [[]] * 4 + sung[4:] + sung) + song.bars_song(quiet, calm) + song.bars_song(drop, wide + wide2 + wide + wide2) + song.bars_song(two, sung + sung) + song.bars_song(s["end"][0], sung[:2])
    voice = light(song, voice, 1, .16, .32)
    pair = np.roll(light(song, song.bars_song(drop + 8, wide + wide2) + song.bars_song(two + 8, sung), 7, .1, .5), int(.018 * SR), 0)
    gaps = [n for b in song.bars_of("one", "two", "drop", "quiet") if i(b) % 2 for n in song.phrase(b, [(x, 1.5, int(rng.choice([74, 77, 81, 84, 86])), 0, rng.uniform(.6, 1)) for x in (9, 10, 11, 14, 15) if rng.random() < .55])]
    gaps = sprinkle(song, gaps)
    keys = []
    for b in song.bars_of("quiet", "drop"):
        low = [38, 34, 41, 33][i(b) // 2 % 4] if song.part[b] == "quiet" else None
        c = [[57, 60, 64, 65], [57, 58, 62, 65], [57, 60, 64, 67], [55, 57, 61, 64]][i(b) // 2 % 4] if low else row(b)
        if low and i(b) % 2 == 0: keys += song.phrase(b, [(0, 31, low, 0, 1.1), (0, 31, low + 12, 0, .8)] + [(.13 * j, 31, p, 0, .85) for j, p in enumerate(c)])
        if low: keys += song.phrase(b, [(x, 3, c[j] + 12, 0, .75) for x, j in (((6, 0), (8, 2), (11, 3)) if i(b) % 2 == 0 else ((0, 2), (3, 1), (8, 3), (14, 2)))])
        else: keys += song.phrase(b, [(x + .1 * j, 5, p + 12, 0, .8) for x in (0, 6, 12) for j, p in enumerate(c)])
    keys = grand(song, keys, 4, .35)
    # the bright synth that catches the beat as the tape arrives, holds, then dives
    dive = d.line(song, d.patch("cry"), [n for b in (one, two) for n in [(song.at(b - 1, 6), song.at(b - 1, 14.5), 69, 5), (song.at(b, 6), song.at(b, 8), 72, 0), (song.at(b, 8), song.at(b, 13), 69, 0)]], .05, .1)
    dive = d.hall(d.echo(dive, song, 3, .3), .7, .35)

    beat = club + song.bars_of("drop")
    clap = drum(song, "CP/CP", [(b, x, 1) for b in beat for x in (4, 12)], seconds=.3)
    snare = drum(song, "sn_dub", [(b, x, .9) for b in beat for x in (4, 12)] + [(b, x, .35 + x / 40) for b in (drop - 1,) for x in range(4, 14)] + [(b, x, .5) for b in beat if i(b) % 8 == 7 for x in (10, 13, 14, 15)], 2)
    hat = drum(song, "CH/CH", hats(song, beat, rng, .3), 1.5, .3)
    ohat = drum(song, "OH/OH25", [(b, x, .8) for b in song.bars_of("drop", "two") for x in (2, 6, 10, 14)], 0, .15)
    perc = drum(song, "RS/RS", [(b, x, .8) for b in beat for x in ((6, 15) if b % 2 else (3, 9)) if rng.random() < .8], 0, .5)
    big = [one, quiet, drop, drop + 8, two]
    air = sum(song.swell(x, 2 if x == drop else 1) for x in (drop, two)) + song.hits(sample("drum_splash_hard"), [(x, 0, .9) for x in big])
    boom = drum(song, "misc_cineboom", [(x, 0, 1) for x in (quiet, drop)], seconds=2.5)
    turned = backwards(song, [(quiet, [50, 57, 62, 65, 69]), (drop, [45, 52, 57, 61, 64, 69]), (two, [45, 52, 57, 61, 64, 69])], 14)

    def machine(mix):  # the beat spins up at the start and runs down at the end, so the loop closes on itself
        intro = d.tape(mix, song, 0, song.at(one), song.at(one + 8), .5)
        intro[:song.at(one)] *= np.linspace(.3, 1, song.at(one))[:, None]
        bright = level(dive, -12)[:song.at(one)]
        intro[:song.at(one)] += bright
        gap = song.at(one) - int(.9 * song.step * SR)
        intro[gap:song.at(one) - 100] *= .02
        stop = song.at(s["end"][0] + 2)
        done = d.tape(intro, song, stop, song.loop, None, .35, True)
        done[stop:] *= np.linspace(1, .3, song.loop - stop)[:, None]
        return done

    finish(song, {"kick": level(kick, -9), "bass": level(d.duck(song, bass, hits, .7, .04, .03), -8.5)},
           {"pad": level(d.duck(song, pad, hits, .55), -20.5), "rough": level(d.duck(song, under(rough, voice), hits, .25), -17.5), "voice": level(d.duck(song, voice, hits, .15), -16.5), "pair": level(pair, -22), "gaps": level(gaps, -25), "keys": level(d.duck(song, keys, hits, .5), -19),
            "dive": level(dive, -20), "clap": level(clap, -19.5), "snare": level(snare, -23), "hat": level(hat, -27), "ohat": level(ohat, -27), "perc": level(perc, -27), "air": level(air, -27), "boom": level(boom, -24), "turned": level(turned, -21)},
           [(song.at(x) - int(n * song.step * SR), song.at(x) - 150) for x, n in ((drop, 2), (two, 2))], 2.05, GAINS["tape"], out, dump, machine)


GAINS = {"dusk": [1, 0, 0, 0, -1, 0, -1.5, 2, 1], "window": [1, 0, 0, 0, -1, 0, -1.5, 2, 1], "fever": [2, 0, 1, 0, -2.5, 0, -1.5, 1, 0], "tape": [0, 0, 0, 0, -1.5, 0, 0, 1, 0]}
SONGS = {"dusk": dusk, "window": window, "fever": fever, "tape": tape}

if __name__ == "__main__":
    SONGS[sys.argv[1]](sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
