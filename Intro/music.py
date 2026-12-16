"""Stereo soundtrack with oscillators, filtered noise and short echoes."""
from array import array
from math import exp, pi, sin, sqrt, tanh
from random import Random
import sys
import wave

RATE = 48000
LENGTH = 30 * RATE
left, right = array("f", [0]) * LENGTH, array("f", [0]) * LENGTH
rng = Random(211126)
tau = 2 * pi


def add(start, duration, pan, generator):
    first = round(start * RATE)
    last = min(LENGTH, first + round(duration * RATE))
    a, b = sqrt((1 - pan) * 0.5), sqrt((1 + pan) * 0.5)
    for i in range(max(0, first), last):
        sample = generator((i - first) / RATE)
        left[i] += sample * a
        right[i] += sample * b


def tone(start, duration, note, level, pan, kind):
    hz = 440 * 2 ** ((note - 69) / 12)
    w = tau * hz

    if kind == "pad":
        def voice(t):
            p = w * t
            fade = min(1, t * 2.05, (duration - t) * 1.68)
            return level * fade * (0.64 * sin(p) + 0.26 * sin(p * 1.003 + 0.12) +
                                   0.17 * sin(p * 2 + sin(t * 2.6) * 0.7) + 0.07 * sin(p * 3))
    elif kind == "pluck":
        def voice(t):
            p = w * t
            fade = min(1, t * 135) * exp(-3.25 * t) * min(1, (duration - t) * 9.0)
            return level * fade * (sin(p + exp(-6*t)*0.85*sin(p*2.002)) +
                                   0.21 * sin(p * 2.003) + 0.11 * sin(p * 4.19))
    else:
        def voice(t):
            p = w * t
            return level * min(1, t * 22) * exp(-1.22 * t) * min(1, (duration - t) * 5) * (
                sin(p) + 0.30 * sin(p * 2.01 + 0.35 * sin(t * 16)) + 0.10 * sin(p * 3))
    add(start, duration, pan, voice)


def sweep(start, duration, level, pan):
    slow = quick = 0.0

    def voice(t):
        nonlocal slow, quick
        p = t / duration
        source = rng.uniform(-1, 1)
        slow += (source - slow) * (0.012 + 0.10 * p)
        quick += (source - quick) * (0.08 + 0.48 * p)
        amplitude = sin(pi * p) ** 1.70 * (0.22 + 0.78 * p)
        phase = tau * (43 * t + 88 * t * t / duration + 67 * t * p * p)
        return level * amplitude * ((quick - slow) * 1.14 + 0.41 * sin(phase) + 0.14 * sin(phase * 1.99))

    add(start, duration, pan, voice)


def strike(at, level):
    lp = 0.0

    def voice(t):
        nonlocal lp
        lp += (rng.uniform(-1, 1) - lp) * 0.088
        drop = tau * (37 * t + 11 * (1 - exp(-13 * t)))
        return level * min(1, t * 250) * (0.76 * sin(drop) * exp(-7.3 * t) +
                                          0.65 * lp * exp(-16 * t)) * min(1, (1.14 - t) * 15)
    add(at, 1.14, 0, voice)


chords = [
    (0.0, 4.9, (45, 52, 57, 60, 64)),
    (4.4, 5.0, (41, 48, 53, 57, 60)),
    (8.9, 5.05, (48, 55, 60, 64, 67)),
    (13.5, 5.5, (43, 50, 55, 57, 62)),
    (18.4, 5.78, (45, 52, 57, 60, 64)),
    (23.8, 3.80, (41, 48, 53, 57, 64)),
    (27.2, 2.80, (45, 52, 57, 64, 71))
]
for at, length, notes in chords:
    for i, note in enumerate(notes):
        tone(at, length, note, (0.055, 0.033, 0.029, 0.022, 0.016)[i],
             (0, -0.34, 0.30, -0.46, 0.45)[i], "pad")
    tone(at + 0.13, min(3.8, length - 0.13), notes[0] - 12, 0.113, 0, "bass")

phrase = [
    (0.74, 69), (1.28, 76), (2.21, 72), (3.05, 74), (3.55, 76),
    (4.47, 65), (5.03, 72), (5.61, 76), (6.42, 77), (7.45, 76), (8.02, 72),
    (9.15, 72), (9.49, 76), (9.84, 79), (10.19, 84), (11.25, 79), (12.40, 76),
    (13.68, 67), (14.54, 74), (14.84, 76), (15.15, 79), (15.45, 83), (16.33, 86),
    (18.65, 69), (19.24, 76), (19.91, 81), (20.58, 84), (21.34, 88),
    (22.68, 88), (22.85, 93), (23.03, 96),
    (24.18, 77), (24.51, 84), (24.86, 88), (25.72, 84), (26.30, 81),
    (27.31, 69), (27.69, 76), (28.09, 81), (28.46, 88), (28.79, 95)
]
for i, (at, note) in enumerate(phrase):
    tone(at, min(1.75, 30 - at), note, 0.096 if i % 3 == 0 else 0.067,
         -0.44 if i % 2 == 0 else 0.44, "pluck")

for cut, depth in [(0.63, 0.27), (4.4, 0.29), (6.45, 0.12), (8.9, 0.24), (13.5, 0.26),
                   (18.4, 0.32), (23.044, 0.38), (23.8, 0.19), (27.2, 0.32)]:
    strike(cut, depth)
    sweep(max(0.0, cut - 0.62), 0.82, depth * 0.69, -0.37 if int(cut) % 2 else 0.37)
sweep(19.0, 3.55, 0.115, 0.16)

mixed = array("h")
delays = [(int(RATE * d), gain) for d, gain in [(0.089, 0.15), (0.147, 0.13), (0.251, 0.08), (0.389, 0.05)]]
for i, (a, b) in enumerate(zip(left, right)):
    for delay, gain in delays:
        if i >= delay:
            a += gain * right[i - delay]
            b += gain * left[i - delay]
    env = min(1, i / (RATE * 0.13), (LENGTH - 1 - i) / (RATE * 0.57))
    mixed.append(round(30000 * env * tanh(1.52 * a)))
    mixed.append(round(30000 * env * tanh(1.52 * b)))

assert len(mixed) == LENGTH * 2 and 8000 < max(mixed) < 31000
with wave.open(sys.argv[1], "wb") as output:
    output.setparams((2, 2, RATE, LENGTH, "NONE", "not compressed"))
    output.writeframes(mixed.tobytes())
