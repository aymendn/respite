#!/usr/bin/env python3
"""Synthesize Respite's original, soft UI sounds (bells / plucks) as 16-bit mono WAV files.

Usage: python3 -I tools/make_sounds.py Respite/Resources/Sounds
No third-party packages; everything is additive synthesis with exponential decays.
"""
import math
import os
import struct
import sys
import wave

RATE = 44100


def bell(freq, start, dur, amp=1.0, decay=2.2, partials=((1, 1.0), (2.0, 0.42), (2.76, 0.22), (5.4, 0.06))):
    """One soft bell strike: list of (start_sample, samples)."""
    n = int(dur * RATE)
    out = [0.0] * n
    for ratio, pamp in partials:
        f = freq * ratio
        # Higher partials die faster, which keeps it gentle.
        d = decay * (1.0 + ratio * 0.9)
        for i in range(n):
            t = i / RATE
            out[i] += pamp * math.sin(2 * math.pi * f * t) * math.exp(-d * t)
    attack = int(0.006 * RATE)
    for i in range(min(attack, n)):
        out[i] *= i / attack
    return int(start * RATE), [s * amp for s in out]


def pluck(freq, start, dur, amp=1.0, decay=6.0):
    return bell(freq, start, dur, amp, decay, partials=((1, 1.0), (2, 0.25), (3, 0.08)))


def render(events, length, gain_db=-11.0):
    total = int(length * RATE)
    buf = [0.0] * total
    for start, samples in events:
        for i, s in enumerate(samples):
            j = start + i
            if j < total:
                buf[j] += s
    peak = max(1e-9, max(abs(s) for s in buf))
    target = 10 ** (gain_db / 20)
    fade = int(0.08 * RATE)
    for i in range(fade):
        buf[total - 1 - i] *= i / fade
    return [s / peak * target for s in buf]


def write(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


def note(name):
    names = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}
    pitch, octave = name[:-1], int(name[-1])
    midi = 12 * (octave + 1) + names[pitch]
    return 440.0 * 2 ** ((midi - 69) / 12)


SOUNDS = {
    # Break begins: two low, warm strikes that settle.
    "respite-break-start": ([bell(note("E4"), 0.0, 3.2, 0.9, 1.6), bell(note("B4"), 0.22, 3.0, 0.7, 1.7)], 3.4, -12.0),
    # Break over: three rising strikes, a little brighter.
    "respite-break-end": ([bell(note("G4"), 0.0, 2.6, 0.8), bell(note("B4"), 0.16, 2.6, 0.75), bell(note("E5"), 0.32, 3.0, 0.8, 1.8)], 3.4, -11.0),
    # Heads-up: soft two-note marimba-like knock.
    "respite-heads-up": ([pluck(note("A4"), 0.0, 1.2, 0.9), pluck(note("E5"), 0.12, 1.4, 0.8)], 1.6, -13.0),
    # Posture: a rising fifth, like "sit up".
    "respite-posture": ([pluck(note("D5"), 0.0, 1.2, 0.8, 5.0), pluck(note("A5"), 0.14, 1.4, 0.8, 4.5)], 1.6, -14.0),
    # Blink: a tiny glassy tink.
    "respite-blink": ([bell(note("E6"), 0.0, 1.0, 0.7, 4.0), bell(note("B6"), 0.09, 0.9, 0.4, 4.5)], 1.2, -17.0),
    # Onboarding step: single soft pluck.
    "respite-step": ([pluck(note("C5"), 0.0, 0.9, 1.0, 7.0)], 1.0, -16.0),
    # Ready / start focusing: a small major arpeggio.
    "respite-ready": ([bell(note("C5"), 0.0, 2.2, 0.7), bell(note("E5"), 0.11, 2.2, 0.65), bell(note("G5"), 0.22, 2.2, 0.6), bell(note("C6"), 0.33, 2.6, 0.55, 2.0)], 2.9, -12.0),
}


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out_dir, exist_ok=True)
    for name, (events, length, gain) in SOUNDS.items():
        path = os.path.join(out_dir, name + ".wav")
        write(path, render(events, length, gain))
        print("wrote", path)


if __name__ == "__main__":
    main()
