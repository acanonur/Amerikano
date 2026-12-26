#!/usr/bin/env python3
"""Makes the game's sounds (App/Sounds/*.wav, and android/app/src/main/res/raw/*.wav when the Android app is there).

Everything is computed here, so there is no recording to license and both apps sound the same. The notes sit between
390 and 1050 Hz, where older ears still hear well, and every sound starts and ends softly.

Usage: python3 Tools/make_sounds.py            writes the files (always the same bytes)
       python3 Tools/make_sounds.py --check    fails if the files in the repository are different
"""
import io
import math
import os
import random
import struct
import sys
import wave

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RATE = 22_050


def silence(seconds):
    return [0.0] * int(seconds * RATE)


def add(into, sound, at=0.0):
    start = int(at * RATE)
    if len(into) < start + len(sound):
        into.extend([0.0] * (start + len(sound) - len(into)))
    for i, v in enumerate(sound):
        into[start + i] += v
    return into


def note(freq, seconds, level):
    """A soft wooden bar: a sine with one quiet overtone that fades much faster."""
    out = []
    for i in range(int(seconds * RATE)):
        t = i / RATE
        attack = min(1.0, t / 0.006)
        body = math.exp(-t * 7.0) * math.sin(2 * math.pi * freq * t)
        overtone = 0.22 * math.exp(-t * 26.0) * math.sin(2 * math.pi * freq * 3.9 * t)
        out.append(level * attack * (body + overtone))
    return out


def noise(seconds, seed, low, high, level, rise, fall):
    """Paper: noise between two frequencies (two low-pass steps and a high-pass one), swelling for `rise` and dying away over `fall` seconds."""
    rnd = random.Random(seed)
    a_low = 1 - math.exp(-2 * math.pi * low / RATE)
    a_high = 1 - math.exp(-2 * math.pi * high / RATE)
    slow = fast = faster = 0.0
    out = []
    for i in range(int(seconds * RATE)):
        t = i / RATE
        x = rnd.uniform(-1, 1)
        faster += a_high * (x - faster)
        fast += a_high * (faster - fast)
        slow += a_low * (fast - slow)
        env = min(1.0, t / rise) * math.exp(-max(0.0, t - rise) / fall)
        out.append(level * env * (fast - slow))
    return out


def thump(freq, seconds, level):
    return [level * min(1.0, i / RATE / 0.002) * math.exp(-i / RATE * 45) * math.sin(2 * math.pi * freq * i / RATE)
            for i in range(int(seconds * RATE))]


def finish(samples, peak):
    """Sets the loudest point to `peak`, removes any offset and fades the last 15 ms."""
    mean = sum(samples) / len(samples)
    samples = [s - mean for s in samples]
    top = max(abs(s) for s in samples)
    n = int(0.015 * RATE)
    out = []
    for i, s in enumerate(samples):
        fade = min(1.0, (len(samples) - 1 - i) / n, i / 20)
        out.append(s / top * peak * fade)
    return out


def sounds():
    slide = noise(0.20, 7, 500, 1900, 1.0, 0.05, 0.045)
    place = add(noise(0.12, 11, 400, 2400, 0.9, 0.003, 0.018), thump(150, 0.12, 0.8))
    tick = add(noise(0.04, 5, 700, 3000, 0.5, 0.002, 0.006), thump(320, 0.04, 0.35))
    turn = add(add(silence(0.62), note(523.25, 0.5, 0.8)), note(783.99, 0.5, 0.8), 0.12)       # C5, G5: "your turn"
    offer = add(add(silence(0.55), note(659.26, 0.4, 0.8)), note(659.26, 0.4, 0.7), 0.15)      # E5 twice: a question
    opened = silence(0.85)
    for i, f in enumerate((523.25, 659.26, 783.99)):                                           # C, E, G
        add(opened, note(f, 0.6, 0.75), 0.10 * i)
    won = silence(1.5)
    for i, f in enumerate((523.25, 659.26, 783.99, 1046.50, 783.99, 1046.50)):
        add(won, note(f, 0.8, 0.7), 0.13 * i)
    return {
        "card_slide": finish(slide, 0.30),
        "card_place": finish(place, 0.42),
        "tick": finish(tick, 0.18),
        "your_turn": finish(turn, 0.42),
        "offer": finish(offer, 0.40),
        "opened": finish(opened, 0.45),
        "won": finish(won, 0.50),
    }


def encode(samples):
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(round(max(-1.0, min(1.0, s)) * 32767))) for s in samples))
    return buf.getvalue()


def main():
    folders = [os.path.join(ROOT, "App/Sounds")]
    if os.path.isdir(os.path.join(ROOT, "android/app/src/main")):
        folders.append(os.path.join(ROOT, "android/app/src/main/res/raw"))
    check = "--check" in sys.argv
    wrong = []
    for name, samples in sounds().items():
        data = encode(samples)
        for folder in folders:
            path = os.path.join(folder, name + ".wav")
            if check:
                if not os.path.exists(path) or open(path, "rb").read() != data:
                    wrong.append(os.path.relpath(path, ROOT))
            else:
                os.makedirs(folder, exist_ok=True)
                with open(path, "wb") as f:
                    f.write(data)
        print(f"{name:11} {len(samples) / RATE:.2f} s  {len(data) / 1024:.0f} KB")
    if wrong:
        print("Different from Tools/make_sounds.py: " + ", ".join(wrong))
        sys.exit(1)


if __name__ == "__main__":
    main()
