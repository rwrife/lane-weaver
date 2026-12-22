"""Render the original Lane Weaver soundtrack and carnage effects to godot/art/audio.

Needs numpy, scipy and an ffmpeg with libvorbis:
    python tools/art/audio.py --ffmpeg path/to/ffmpeg
"""

import argparse
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

RATE = 44100
BPM = 148
STEP = 60 / BPM / 4
BARS = 24
OUT = Path(__file__).resolve().parents[2] / "godot" / "art" / "audio"
rng = np.random.default_rng(4701)

# E minor. Three eight-bar sections, so the loop takes about 39 seconds to repeat.
ROOTS = [40, 40, 36, 38, 40, 40, 43, 38,
         36, 36, 38, 38, 40, 40, 43, 47,
         45, 45, 36, 36, 40, 40, 38, 47]
MINOR = {40, 45, 47}
LEAD = [
    [(0, 76, 6), (6, 79, 2), (8, 78, 4), (12, 74, 4)], [(0, 76, 10), (12, 71, 2), (14, 74, 2)],
    [(0, 76, 6), (6, 79, 2), (8, 83, 4), (12, 79, 4)], [(0, 78, 12), (12, 74, 4)],
    [(0, 76, 6), (6, 79, 2), (8, 78, 4), (12, 74, 4)], [(0, 76, 8), (8, 83, 4), (12, 81, 4)],
    [(0, 79, 6), (6, 83, 6), (12, 86, 4)], [(0, 81, 12), (12, 78, 4)],
    [(0, 84, 6), (6, 83, 2), (8, 79, 8)], [(0, 76, 8), (8, 79, 8)],
    [(0, 81, 6), (6, 79, 2), (8, 78, 8)], [(0, 74, 8), (8, 78, 8)],
    [(0, 83, 6), (6, 81, 2), (8, 79, 8)], [(0, 76, 4), (4, 79, 4), (8, 83, 8)],
    [(0, 86, 6), (6, 83, 2), (8, 79, 8)], [(0, 87, 8), (8, 83, 8)],
    [(0, 88, 6), (6, 84, 2), (8, 81, 8)], [(0, 76, 4), (4, 81, 4), (8, 84, 8)],
    [(0, 88, 6), (6, 84, 2), (8, 79, 8)], [(0, 83, 8), (8, 84, 8)],
    [(0, 83, 6), (6, 79, 2), (8, 76, 8)], [(0, 79, 8), (8, 83, 8)],
    [(0, 81, 6), (6, 78, 2), (8, 74, 8)], [(0, 75, 8), (8, 78, 8)],
]


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def band(x, low=None, high=None, order=2):
    if low:
        x = sosfilt(butter(order, low, "high", fs=RATE, output="sos"), x)
    if high:
        x = sosfilt(butter(order, high, "low", fs=RATE, output="sos"), x)
    return x


def saw(note, seconds, cutoff, decay=0.0, floor=0.0, detune=0.0):
    """Additive saw with a falling filter, so nothing aliases."""
    t = clock(seconds)
    f = hz(note) * 2 ** (detune / 1200)
    cut = cutoff * (floor + (1 - floor) * np.exp(-t * decay)) if decay else np.full_like(t, cutoff)
    out = np.zeros_like(t)
    for k in range(1, int(min(48, 11000 / f)) + 1):
        out += np.sin(2 * np.pi * k * f * t + k * 1.7) / k / (1 + (k * f / cut) ** 4)
    return out


def shape(x, attack=0.003, release=0.02):
    n = len(x)
    a, r = max(1, round(attack * RATE)), max(1, round(release * RATE))
    env = np.ones(n)
    env[:a] = np.linspace(0, 1, a)
    env[-r:] *= np.linspace(1, 0, r)
    return x * env


class Loop:
    """A stereo buffer that wraps, so tails cross the loop point without a seam."""

    def __init__(self):
        self.size = round(BARS * 16 * STEP * RATE)
        self.data = np.zeros((self.size, 2))

    def add(self, x, step, gain=1.0, pan=0.0):
        at = (round(step * STEP * RATE) + np.arange(len(x))) % self.size
        np.add.at(self.data[:, 0], at, x * gain * np.sqrt((1 - pan) / 2))
        np.add.at(self.data[:, 1], at, x * gain * np.sqrt((1 + pan) / 2))


def kick():
    t = clock(0.32)
    body = np.sin(2 * np.pi * (47 * t + 6.2 * (1 - np.exp(-t * 34)))) * np.exp(-t * 11)
    return shape(np.tanh(2.1 * body) + 0.35 * band(rng.normal(size=len(t)), 2500) * np.exp(-t * 260), 0.0005)


def snare():
    t = clock(0.3)
    noise = band(rng.normal(size=len(t)), 1300, 9500)
    return shape(np.tanh(1.1 * noise * np.exp(-t * 17) + 0.9 * np.sin(2 * np.pi * (186 * t)) * np.exp(-t * 26)), 0.0005)


def hat(seconds, decay):
    t = clock(seconds)
    return shape(band(rng.normal(size=len(t)), 7500) * np.exp(-t * decay), 0.0005)


def chord(root):
    third = 3 if root in MINOR else 4
    return [root + 12, root + 19, root + 24, root + 24 + third]


def music():
    drums, tonal, rage = Loop(), Loop(), Loop()
    k, s, closed, opened = kick(), snare(), hat(0.06, 75), hat(0.22, 16)
    crash_cymbal = hat(1.8, 2.6)
    bass_cache = {}
    for bar in range(BARS):
        at, root = bar * 16, ROOTS[bar]
        for beat in range(4):
            drums.add(k, at + beat * 4, 0.78)
            drums.add(opened, at + beat * 4 + 2, 0.30, 0.25)
        if bar % 4 == 3:
            drums.add(k, at + 14, 0.7)
        for hit in (4, 12):
            drums.add(s, at + hit, 0.62)
        for step in range(16):
            drums.add(closed, at + step, 0.24 if step % 2 else 0.15, -0.3)
        if bar % 8 == 7:
            for i, step in enumerate(range(8, 16)):
                drums.add(s, at + step, 0.22 + 0.05 * i)
        if bar % 8 == 0:
            drums.add(crash_cymbal, at, 0.26)
        for step in range(16):
            if step % 4 == 0:
                continue
            note = root + (12 if step % 4 == 3 else 0)
            if note not in bass_cache:
                x = saw(note, STEP * 1.05, 1500, 16, 0.16) + 0.8 * np.sin(2 * np.pi * hz(note) * clock(STEP * 1.05))
                bass_cache[note] = shape(np.tanh(1.5 * x), 0.002, 0.02)
            tonal.add(bass_cache[note], at + step, 0.27)
        tones = chord(root)
        for i, note in enumerate(tones[1:]):
            for cents, pan in ((-9, -0.75), (8, 0.75)):
                pad = shape(saw(note, STEP * 16.4, 1300, detune=cents), 0.05, 0.09)
                tonal.add(pad, at, 0.07, pan)
        for step in range(16):
            note = tones[[0, 2, 1, 3, 2, 1, 3, 2][step % 8]] + 12
            pluck = shape(saw(note, 0.24, 4200, 18, 0.08), 0.002, 0.05)
            pan = 0.55 if step % 2 else -0.55
            tonal.add(pluck, at + step, 0.20, pan)
            tonal.add(pluck, at + step + 3, 0.075, -pan)

        # The boost layer rides on top: power chords, double-time drums and the lead.
        for step in (0, 3, 6, 8, 11, 14):
            length = STEP * 2.7
            stack = sum(saw(root + n, length, 5200, detune=c) for n in (0, 7, 12) for c in (-6, 7))
            rage.add(shape(band(np.tanh(2.6 * stack), 90, 5200), 0.002, 0.03), at + step, 0.17, -0.45 if step % 2 else 0.45)
        for step in (2, 6, 10, 14):
            rage.add(s, at + step, 0.20)
        for step in (3, 7, 11, 15):
            rage.add(k, at + step - 1, 0.42)
        for step, note, length in LEAD[bar]:
            t = clock(length * STEP * 1.02)
            vibrato = 0.10 * np.sin(2 * np.pi * 5.6 * t) * np.minimum(1, t * 4)
            phase = 2 * np.pi * np.cumsum(hz(note + vibrato)) / RATE
            tone = sum(np.sin(j * phase) / j / (1 + (j * hz(note) / 5200) ** 4) for j in range(1, 14))
            lead = shape(np.tanh(1.7 * tone), 0.006, 0.05)
            rage.add(lead, at + step, 0.23)
            rage.add(lead, at + step + 3, 0.07, 0.8)
            rage.add(lead, at + step + 6, 0.04, -0.8)
    # Duck everything tonal on each kick for the pumping feel.
    beat = np.arange(drums.size) / RATE % (4 * STEP)
    duck = (1 - 0.62 * np.exp(-beat * 11))[:, None]
    base = np.tanh(0.95 * (drums.data + tonal.data * duck * 1.25))
    boost = np.tanh(0.95 * rage.data * (0.45 + 0.55 * duck))
    return base * 0.8, boost * 0.7


def boom(seconds, depth, decay, crackle):
    t = clock(seconds)
    n = len(t)
    sub = np.sin(2 * np.pi * (depth * t + 5.5 * (1 - np.exp(-t * 17)))) * np.exp(-t * decay)
    left, right = (band(rng.normal(size=n), 70, 1500) for _ in range(2))
    snap = band(rng.normal(size=n), 900) * np.exp(-t * 26)
    debris = np.zeros(n)
    for start in rng.uniform(0.08, seconds * 0.7, crackle):
        i = round(start * RATE)
        m = min(n - i, round(rng.uniform(0.01, 0.05) * RATE))
        debris[i:i + m] += band(rng.normal(size=m), rng.uniform(900, 3500)) * np.exp(-np.arange(m) / m * 5) * rng.uniform(0.1, 0.5) * np.exp(-start * 1.6)
    out = []
    fade = shape(np.ones(n), 0.0005, 0.25)
    for rumble in (left, right):
        rumble = rumble / np.std(rumble)
        out.append(np.tanh(1.05 * sub + 1.0 * rumble * np.exp(-t * decay * 0.8) + 0.8 * snap + debris) * fade)
    return np.stack(out, 1) * 0.92


def crunch():
    seconds = 0.75
    t = clock(seconds)
    x = 1.1 * np.sin(2 * np.pi * (68 * t + 2.4 * (1 - np.exp(-t * 40)))) * np.exp(-t * 15)
    x += 0.9 * band(rng.normal(size=len(t)), 250, 4200) * np.exp(-t * 15)
    for f in rng.uniform(420, 3900, 14):
        x += 0.13 * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t * rng.uniform(9, 26))
    for start in rng.uniform(0.03, 0.5, 26):
        i = round(start * RATE)
        ring = clock(0.09)[:len(t) - i]
        x[i:i + len(ring)] += 0.17 * np.sin(2 * np.pi * rng.uniform(3200, 8800) * ring) * np.exp(-ring * 60) * np.exp(-start * 3)
    return shape(np.tanh(1.3 * x), 0.0005, 0.1) * 0.9


def ignite():
    t = clock(1.1)
    noise = rng.normal(size=len(t))
    rise = band(noise, 500, 6500) * np.minimum(1, t / 0.12) * np.exp(-np.maximum(0, t - 0.12) * 4.2)
    tone = np.sin(2 * np.pi * np.cumsum(90 + 330 * (1 - np.exp(-t * 7))) / RATE) * np.exp(-t * 3.4)
    thud = np.sin(2 * np.pi * (44 * t + 4 * (1 - np.exp(-t * 22)))) * np.exp(-t * 7)
    return shape(np.tanh(1.3 * rise + 0.6 * tone + 0.8 * thud), 0.001, 0.2) * 0.9


def roar():
    """One-second loop, filtered in the frequency domain so the seam is exact."""
    n = RATE
    spectrum = np.fft.rfft(rng.normal(size=n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    spectrum *= (f / 130) / (1 + (f / 130) ** 2) * (1 + 0.5 * np.exp(-((f - 900) / 420) ** 2))
    x = np.fft.irfft(spectrum, n)
    t = clock(1)
    flutter = 1 + 0.28 * np.sin(2 * np.pi * 31 * t) + 0.16 * np.sin(2 * np.pi * 47 * t)
    return np.tanh(1.3 * x / np.std(x) * flutter) * 0.62


def chime():
    t = clock(0.42)
    x = sum(np.sin(2 * np.pi * 659.26 * m * t) * a * np.exp(-t * d)
            for m, a, d in ((1, 0.6, 9), (2, 0.3, 13), (3.01, 0.16, 20), (1.5, 0.25, 11)))
    return shape(x, 0.002, 0.1) * 0.7


def write(name, x, ffmpeg, quality):
    OUT.mkdir(parents=True, exist_ok=True)
    x = np.clip(x, -1, 1)
    with tempfile.TemporaryDirectory() as temp:
        source = Path(temp) / "x.wav"
        wavfile.write(source, RATE, np.round(x * 32000).astype(np.int16))
        subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", str(source), "-c:a", "libvorbis",
                        "-q:a", str(quality), "-map_metadata", "-1", "-fflags", "+bitexact",
                        "-flags:a", "+bitexact", str(OUT / f"{name}.ogg")], check=True)
    peak, rms = np.abs(x).max(), np.sqrt(np.mean(x ** 2))
    print(f"{name:8} {len(x) / RATE:6.2f}s peak {peak:.2f} rms {rms:.3f} {(OUT / (name + '.ogg')).stat().st_size // 1024} KB")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--ffmpeg", default="ffmpeg")
    tool = parser.parse_args().ffmpeg
    ride, boost = music()
    write("ride", ride, tool, 3)
    write("rampage", boost, tool, 3)
    write("blast", boom(2.6, 36, 2.1, 46), tool, 4)
    write("boom", boom(1.5, 46, 4.0, 20), tool, 4)
    write("crunch0", crunch(), tool, 4)
    write("crunch1", crunch(), tool, 4)
    write("ignite", ignite(), tool, 4)
    write("roar", roar(), tool, 4)
    write("chime", chime(), tool, 4)
