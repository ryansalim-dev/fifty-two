#!/usr/bin/env python3
"""Synthesizes every sound in assets/audio/ from scratch: no samples, no
third-party audio. Standard library only.

    python3 tool/make_sounds.py

Each sound is built from sine partials, filtered noise and simple envelopes.
The ambient loop is a short original piece (chords, soft keys, pad, bass and a
few high notes) rendered with a small Schroeder reverb, its tail wrapped back
to the start so it loops without a seam.
"""

import math
import os
import random
import struct
import wave

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio')
TAU = 2 * math.pi


def write(name, samples, sr=SR, gain=0.9, loop=False):
    if not loop:  # a short fade so a cut-off tail doesn't click
        f = int(0.006 * sr)
        samples = samples[:-f] + [s * (1 - (i + 1) / f) for i, s in enumerate(samples[-f:])]
    peak = max(1e-9, max(abs(s) for s in samples))
    k = gain / peak
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, s * k)) * 32767)) for s in samples))
    print(f'{name}.wav  {len(samples) / sr:.2f}s')


def silence(sec, sr=SR):
    return [0.0] * int(sec * sr)


def mix(dst, src, at=0.0, gain=1.0, sr=SR):
    i0 = int(at * sr)
    need = i0 + len(src)
    if need > len(dst):
        dst.extend([0.0] * (need - len(dst)))
    for i, s in enumerate(src):
        dst[i0 + i] += s * gain
    return dst


def lowpass(x, cutoff, sr=SR):
    a = 1 - math.exp(-TAU * cutoff / sr)
    y, out = 0.0, []
    for s in x:
        y += a * (s - y)
        out.append(y)
    return out


def highpass(x, cutoff, sr=SR):
    lp = lowpass(x, cutoff, sr)
    return [a - b for a, b in zip(x, lp)]


def bandpass(x, f, q, sr=SR):
    """RBJ biquad band-pass; f may be a function of the sample index."""
    out = []
    x1 = x2 = y1 = y2 = 0.0
    for i, s in enumerate(x):
        fc = f(i) if callable(f) else f
        w0 = TAU * fc / sr
        al = math.sin(w0) / (2 * q)
        b0, b2 = al, -al
        a0, a1, a2 = 1 + al, -2 * math.cos(w0), 1 - al
        y = (b0 * s + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1, y2, y1 = x1, s, y1, y
        out.append(y)
    return out


def noise(sec, rnd, sr=SR):
    return [rnd.uniform(-1, 1) for _ in range(int(sec * sr))]


def env(n, attack, decay, sr=SR):
    """Fast attack, exponential decay (decay = seconds to fall to ~1/e)."""
    a = max(1, int(attack * sr))
    return [(i / a) if i < a else math.exp(-(i - a) / (decay * sr)) for i in range(n)]


def tone(freq, sec, partials=((1, 1.0),), attack=0.002, decay=0.2, sr=SR, vibrato=0.0, phase=0.0):
    n = int(sec * sr)
    e = env(n, attack, decay, sr)
    out = []
    for i in range(n):
        t = i / sr
        v = 1 + vibrato * math.sin(TAU * 5.2 * t)
        s = sum(amp * math.sin(TAU * freq * mult * v * t + phase * mult) for mult, amp in partials)
        out.append(s * e[i])
    return out


def note(n):
    """MIDI note to Hz."""
    return 440 * 2 ** ((n - 69) / 12)


# ------------------------------------------------------------------ cards

def card_deal(seed):
    rnd = random.Random(seed)
    n = noise(0.07, rnd)
    snap = bandpass(n, 2600 + rnd.uniform(-300, 300), 0.9)
    e = env(len(snap), 0.0008, 0.012)
    body = [s * k for s, k in zip(snap, e)]
    thump = tone(170 + rnd.uniform(-15, 15), 0.07, attack=0.001, decay=0.016)
    out = silence(0.0)
    mix(out, body)
    mix(out, thump, gain=0.35)
    return out


def card_tap():
    rnd = random.Random(11)
    n = highpass(noise(0.03, rnd), 3000)
    e = env(len(n), 0.0005, 0.004)
    click = [s * k for s, k in zip(n, e)]
    blip = tone(2300, 0.04, partials=((1, 1), (2.01, 0.25)), attack=0.001, decay=0.008)
    out = []
    mix(out, click, gain=0.6)
    mix(out, blip, gain=0.35)
    return out


def card_play():
    """A small stack of cards slapped onto felt."""
    rnd = random.Random(5)
    out = []
    for k in range(5):
        n = bandpass(noise(0.09, rnd), 1500 + k * 180, 0.8)
        e = env(len(n), 0.001, 0.018)
        mix(out, [s * v for s, v in zip(n, e)], at=k * 0.011, gain=0.8 - k * 0.08)
    thud = lowpass(noise(0.16, rnd), 300)
    e = env(len(thud), 0.002, 0.04)
    mix(out, [s * v * 3 for s, v in zip(thud, e)], gain=0.9)
    mix(out, tone(110, 0.16, attack=0.002, decay=0.045), gain=0.35)
    return out


def button():
    """A soft wooden tock."""
    n = int(0.09 * SR)
    out = []
    for i in range(n):
        t = i / SR
        f = 520 * (1 + 0.5 * math.exp(-t / 0.006))
        out.append(math.sin(TAU * f * t) * math.exp(-t / 0.018))
    rnd = random.Random(3)
    nz = bandpass(noise(0.02, rnd), 1800, 1.2)
    mix(out, [s * v for s, v in zip(nz, env(len(nz), 0.0005, 0.004))], gain=0.5)
    return out


# ------------------------------------------------------------------ chips

def clink(f, rnd):
    """One ceramic chip against another: bright, inharmonic, short."""
    parts = ((1, 1.0), (1.58, 0.6), (2.31, 0.45), (3.07, 0.25))
    sec = 0.16
    out = tone(f, sec, partials=parts, attack=0.0005, decay=0.03 + rnd.uniform(0, 0.015), phase=rnd.uniform(0, 6))
    n = highpass(noise(0.012, rnd), 4000)
    mix(out, [s * v for s, v in zip(n, env(len(n), 0.0003, 0.002))], gain=0.6)
    return out


def chips(seed, hits):
    rnd = random.Random(seed)
    out, t = [], 0.0
    for k in range(hits):
        mix(out, clink(rnd.uniform(2600, 3600), rnd), at=t, gain=1 - k * 0.12)
        t += rnd.uniform(0.035, 0.07)
    # The chips settle: a low rattle.
    r = bandpass(noise(0.12, rnd), 900, 0.7)
    mix(out, [s * v for s, v in zip(r, env(len(r), 0.004, 0.03))], at=t * 0.6, gain=0.35)
    return out


# ------------------------------------------------------------------ chimes

BELL = ((1, 1.0), (2.0, 0.35), (2.76, 0.28), (5.40, 0.12), (8.93, 0.05))


def bell(freq, sec=1.4, decay=0.35, gain=1.0):
    return [s * gain for s in tone(freq, sec, partials=BELL, attack=0.0015, decay=decay)]


def bounty():
    """Rising four-note bell arpeggio with a shimmer on top."""
    out = []
    for k, n in enumerate([76, 80, 83, 88]):  # E5 G#5 B5 E6
        mix(out, bell(note(n), 1.3, 0.28 + k * 0.05), at=k * 0.075, gain=0.8)
    rnd = random.Random(9)
    for k in range(10):
        f = note(rnd.choice([88, 92, 95, 100]))
        mix(out, tone(f, 0.3, attack=0.002, decay=0.06), at=0.25 + k * 0.035, gain=0.12)
    return out


def win():
    """Par beaten: a warm chord swell under a bell cascade."""
    out = silence(2.6)
    for n in [62, 66, 69, 74]:  # D major
        mix(out, swell(note(n), 2.4, 0.25, 1.4), gain=0.18)
    for k, n in enumerate([74, 78, 81, 86, 90, 93]):
        mix(out, bell(note(n), 1.6, 0.4), at=0.05 + k * 0.09, gain=0.55)
    return out


def lose():
    """Short of par: two soft descending notes, no drama."""
    out = []
    mix(out, tone(note(64), 0.9, partials=((1, 1), (2, 0.2)), attack=0.01, decay=0.3), gain=0.6)
    mix(out, tone(note(59), 1.2, partials=((1, 1), (2, 0.2)), attack=0.01, decay=0.45), at=0.22, gain=0.6)
    return lowpass(out, 2500)


def big_hand():
    """Full house or better: a quick rising flourish."""
    out = []
    for k, n in enumerate([67, 71, 74, 79]):  # G B D G
        mix(out, tone(note(n), 0.7, partials=((1, 1), (2, 0.5), (3, 0.25), (4, 0.12)), attack=0.004, decay=0.16),
            at=k * 0.05, gain=0.5)
    mix(out, bell(note(91), 1.0, 0.3), at=0.2, gain=0.35)
    return lowpass(out, 6000)


def perk():
    out = []
    for k, n in enumerate([69, 76, 81]):
        mix(out, bell(note(n), 1.2, 0.35), at=k * 0.11, gain=0.7)
    return out


# ------------------------------------------------------------------ burn

def burn():
    """Whoosh of flame with crackle."""
    rnd = random.Random(21)
    sec = 0.75
    n = noise(sec, rnd)
    N = len(n)
    sweep = lambda i: 500 + 2600 * math.sin(math.pi * min(1, i / N * 1.4)) ** 1.5
    w = bandpass(n, sweep, 1.1)
    out = []
    for i, s in enumerate(w):
        t = i / N
        a = min(1, t / 0.12) * (1 - t) ** 1.6
        out.append(s * a)
    for _ in range(26):
        at = rnd.uniform(0.05, 0.6)
        c = highpass(noise(0.006, rnd), 2500)
        mix(out, [s * v for s, v in zip(c, env(len(c), 0.0002, 0.0015))], at=at, gain=rnd.uniform(0.3, 0.8))
    return out


# ------------------------------------------------------------------ music

MSR = 22050


def swell(freq, sec, attack, release_t, sr=SR, detune=0.004):
    """A soft pad voice: two detuned triangles under a slow envelope."""
    n = int(sec * sr)
    out = []
    p1 = p2 = 0.0
    for i in range(n):
        t = i / sr
        a = min(1, t / attack) * (1 if t < sec - release_t else max(0, (sec - t) / release_t))
        p1 += freq * (1 + detune) / sr
        p2 += freq * (1 - detune) / sr
        tri = (2 * abs(2 * (p1 % 1) - 1) - 1) + (2 * abs(2 * (p2 % 1) - 1) - 1)
        out.append(tri * 0.5 * a)
    return out


def keys(freq, sec, sr=MSR):
    """Soft electric-piano-ish note: sine with a little bell and tremolo."""
    n = int(sec * sr)
    out = []
    for i in range(n):
        t = i / sr
        e = min(1, t / 0.004) * math.exp(-t / 0.9)
        trem = 1 + 0.12 * math.sin(TAU * 4.5 * t)
        s = math.sin(TAU * freq * t) + 0.22 * math.sin(TAU * freq * 2 * t) * math.exp(-t / 0.25) \
            + 0.08 * math.sin(TAU * freq * 3.98 * t) * math.exp(-t / 0.08)
        out.append(s * e * trem)
    return out


def reverb(x, sr=MSR, wet=0.35):
    def comb(sig, d, g):
        buf, out = [0.0] * d, []
        j = 0
        lp = 0.0
        for s in sig:
            y = buf[j]
            lp = y * 0.6 + lp * 0.4  # damping
            buf[j] = s + lp * g
            j = (j + 1) % d
            out.append(y)
        return out

    def allpass(sig, d, g=0.5):
        buf, out = [0.0] * d, []
        j = 0
        for s in sig:
            b = buf[j]
            y = -s + b
            buf[j] = s + b * g
            j = (j + 1) % d
            out.append(y)
        return out

    scale = sr / 44100
    combs = [int(d * scale) for d in (1557, 1617, 1491, 1422)]
    acc = [0.0] * len(x)
    for d in combs:
        for i, s in enumerate(comb(x, d, 0.84)):
            acc[i] += s * 0.25
    for d in (int(225 * scale), int(556 * scale)):
        acc = allpass(acc, d)
    return [d * (1 - wet) + w * wet for d, w in zip(x, acc)]


def ambient():
    bpm = 72
    beat = 60 / bpm
    bar = beat * 4
    # Original progression in D: Dmaj9, Bm9, Gmaj7(#11 colour), A6sus -> A6.
    chords = [
        [50, 57, 61, 64, 69],  # D A C# E A
        [47, 54, 57, 61, 66],  # B F# A C# F#
        [43, 50, 54, 57, 61],  # G D F# A C#
        [45, 52, 57, 59, 62],  # A E A B D  (sus)
        [50, 57, 61, 64, 66],  # D A C# E F#
        [47, 54, 57, 62, 66],  # B F# A D F#
        [43, 50, 55, 59, 62],  # G D G B D
        [45, 52, 57, 61, 66],  # A E A C# F#
    ]
    loop = bar * len(chords)
    tail = 4.0
    out = [0.0] * int((loop + tail) * MSR)
    rnd = random.Random(52)
    melody_pool = [74, 76, 78, 81, 83, 86]  # D major pentatonic, high
    for k, ch in enumerate(chords):
        t0 = k * bar
        # Pad: the upper four notes, held through the bar with overlap.
        for n in ch[1:]:
            mix(out, swell(note(n), bar + 1.2, 0.9, 1.0, sr=MSR), at=t0, gain=0.05, sr=MSR)
        # Bass: root on beat 1, fifth softly on beat 3.
        mix(out, tone(note(ch[0] - 12), bar * 0.9, partials=((1, 1), (2, 0.3)), attack=0.02, decay=1.2, sr=MSR),
            at=t0, gain=0.22, sr=MSR)
        mix(out, tone(note(ch[0] - 5), beat * 1.6, partials=((1, 1), (2, 0.2)), attack=0.02, decay=0.6, sr=MSR),
            at=t0 + beat * 2, gain=0.1, sr=MSR)
        # Keys: a lazy broken chord.
        pattern = [(0.0, 2), (0.5, 3), (1.5, 4), (2.5, 3), (3.0, 1)]
        for b, idx in pattern:
            jitter = rnd.uniform(-0.012, 0.012)
            mix(out, keys(note(ch[idx]), 2.2), at=t0 + b * beat + jitter, gain=0.1 * rnd.uniform(0.85, 1.0), sr=MSR)
        # A sparse high melody note every other bar.
        if k % 2 == 1:
            n = rnd.choice(melody_pool)
            mix(out, tone(note(n), 2.0, partials=BELL[:3], attack=0.003, decay=0.6, sr=MSR),
                at=t0 + beat * rnd.choice([1, 1.5, 2.5]), gain=0.05, sr=MSR)
    # Soft brushed shaker on the off-beats, very quiet.
    for k in range(int(loop / (beat / 2))):
        if k % 2 == 1:
            nz = highpass(noise(0.08, rnd, sr=MSR), 5000, sr=MSR)
            e = env(len(nz), 0.01, 0.02, sr=MSR)
            mix(out, [s * v for s, v in zip(nz, e)], at=k * beat / 2, gain=0.012, sr=MSR)
    out = lowpass(out, 5500, sr=MSR)
    out = reverb(out)
    # Wrap the tail into the start so the loop is seamless.
    L = int(loop * MSR)
    for i in range(len(out) - L):
        out[i] += out[L + i]
    return out[:L]


if __name__ == '__main__':
    for k in range(3):
        write(f'deal_{k + 1}', card_deal(100 + k), gain=0.7)
    write('tap', card_tap(), gain=0.5)
    write('play', card_play(), gain=0.8)
    write('button', button(), gain=0.55)
    for k in range(2):
        write(f'chips_{k + 1}', chips(200 + k, 4 + k), gain=0.7)
    write('bounty', bounty(), gain=0.85)
    write('big', big_hand(), gain=0.75)
    write('win', win(), gain=0.85)
    write('lose', lose(), gain=0.6)
    write('perk', perk(), gain=0.75)
    write('burn', burn(), gain=0.8)
    write('ambient', ambient(), sr=MSR, gain=0.8, loop=True)
