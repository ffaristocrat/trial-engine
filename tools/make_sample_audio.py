#!/usr/bin/env python3
"""Makes the sample case's music and sounds. Needs ffmpeg.

    tools/make_sample_audio.py

Every note is written below, so it is original. The results are CC0; see sample_game/LICENSE.md. The three rhythm songs keep exactly to the tempos in
eight_strokes.toml; change both together.
"""
import array
import math
import pathlib
import random
import subprocess
import tempfile
import wave

RATE = 32000
AUDIO = pathlib.Path(__file__).resolve().parent.parent / "sample_game" / "audio"
STEPS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def pitch(name):
    """A4 is 440 Hz. A # or b may follow the letter."""
    step = STEPS[name[0]] + name.count("#") - name[1:].count("b")
    return 440.0 * 2 ** ((step - 9) / 12 + int(name[-1]) - 4)


class Song:
    def __init__(self, tempo, beats, tail=0.0):
        self.beat = 60.0 / tempo
        self.length = round(beats * self.beat * RATE)
        self.loops = tail == 0.0
        self.sound = [0.0] * (self.length + round(tail * RATE))

    def add(self, at, seconds, make, volume):
        start = round(at * self.beat * RATE)
        for i in range(round(seconds * RATE)):
            # What rings on past the end is heard at the start, so that the loop has no seam.
            place = (start + i) % self.length if self.loops else start + i
            if place < len(self.sound):
                self.sound[place] += make(i / RATE) * volume

    def pluck(self, at, name, volume=0.22, ring=1.4):
        f = pitch(name)
        self.add(at, ring, lambda t: min(t * 200, 1) * math.exp(-t * 4 / ring) * (
            math.sin(math.tau * f * t) + 0.4 * math.sin(math.tau * 2 * f * t) * math.exp(-t * 4) + 0.15 * math.sin(math.tau * 3 * f * t) * math.exp(-t * 8)), volume)

    def pad(self, at, beats, names, volume=0.05):
        seconds = beats * self.beat
        for name in names:
            f = pitch(name)
            self.add(at, seconds + 0.5, lambda t: min(t / 0.5, 1, (seconds + 0.5 - t) / 0.5) * (
                math.sin(math.tau * f * t) + math.sin(math.tau * f * 1.004 * t) + 0.3 * math.sin(math.tau * 2 * f * t)), volume)

    def bass(self, at, beats, name, volume=0.2):
        f = pitch(name)
        seconds = beats * self.beat * 0.9
        self.add(at, seconds, lambda t: min(t * 100, 1, (seconds - t) * 40) * math.exp(-t * 1.5) * (
            math.sin(math.tau * f * t) + 0.35 * math.sin(math.tau * 2 * f * t) + 0.2 * math.sin(math.tau * 3 * f * t)), volume)

    def lead(self, at, beats, name, volume=0.09):
        f = pitch(name)
        seconds = beats * self.beat * 0.95
        self.add(at, seconds, lambda t: min(t * 60, 1, (seconds - t) * 30) * sum(
            math.sin(math.tau * f * n * t + 0.12 * math.sin(math.tau * 5.5 * t)) / n for n in (1, 3, 5)), volume)

    def kick(self, at, volume=0.5):
        self.add(at, 0.22, lambda t: math.sin(math.tau * (45 * t + 5 * (1 - math.exp(-t * 30)))) * math.exp(-t * 16), volume)

    def snare(self, at, volume=0.16):
        noise = random.Random(7)
        self.add(at, 0.16, lambda t: (noise.uniform(-1, 1) + 0.5 * math.sin(math.tau * 190 * t)) * math.exp(-t * 24), volume)

    def tick(self, at, volume=0.06):
        noise = random.Random(3)
        self.add(at, 0.04, lambda t: noise.uniform(-1, 1) * math.exp(-t * 110), volume)

    def bell(self, at, name, volume=0.3, ring=4.0):
        f = pitch(name)
        parts = ((0.5, 0.6, 0.7), (1, 1, 1), (1.19, 0.6, 1.4), (1.5, 0.5, 1.6), (2, 0.6, 2), (2.74, 0.3, 3), (3.76, 0.2, 5))
        self.add(at, ring, lambda t: min(t * 400, 1) * sum(a * math.exp(-t * d * 4 / ring) * math.sin(math.tau * f * m * t) for m, a, d in parts), volume / 2.5)

    def save(self, name, loudest=0.75):
        AUDIO.mkdir(parents=True, exist_ok=True)
        top = max(abs(x) for x in self.sound)
        data = array.array("h", (int(x / top * loudest * 32767) for x in self.sound))
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder) / "song.wav"
            with wave.open(str(path), "wb") as out:
                out.setnchannels(1)
                out.setsampwidth(2)
                out.setframerate(RATE)
                out.writeframes(data.tobytes())
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-map_metadata", "-1", "-ac", "2", "-c:a", "vorbis", "-strict", "-2", "-q:a", "3", AUDIO / f"{name}.ogg"], check=True)
        print(name, round(len(self.sound) / RATE, 1), "seconds")


def island():
    """The title: a slow waltz with a clock in it."""
    song = Song(84, 48)
    chords = [("D3", "A3 D4 F4"), ("Bb2", "Bb3 D4 F4"), ("G2", "G3 Bb3 D4"), ("A2", "A3 C#4 E4"),
              ("D3", "A3 D4 F4"), ("C3", "G3 C4 E4"), ("Bb2", "F3 Bb3 D4"), ("A2", "A3 C#4 E4"),
              ("G2", "G3 Bb3 D4"), ("D3", "A3 D4 F4"), ("E3", "G3 Bb3 C#4"), ("A2", "A3 C#4 E4"),
              ("Bb2", "F3 Bb3 D4"), ("C3", "G3 C4 E4"), ("D3", "A3 D4 F4"), ("D3", "A3 D4 F4")]
    tune = "A4 - F4 D5 - - Bb4 - G4 A4 - - F4 - A4 G4 - E4 F4 D4 - E4 - - G4 - Bb4 A4 - F4 G4 E4 - C#4 - - D4 - F4 E4 - G4 D4 - - - - -".split()
    for i, (low, high) in enumerate(chords):
        song.bass(i * 3, 2.6, low, 0.16)
        song.pad(i * 3, 3, high.split(), 0.028)
        for j, name in enumerate(high.split()):
            song.pluck(i * 3 + j, name, 0.08, 1.2)
    for i, name in enumerate(tune):
        song.tick(i, 0.05 if i % 2 else 0.08)
        if name != "-":
            song.pluck(i, name.replace("4", "5") if name[-1] == "4" else name, 0.2, 2.2)
    song.save("island")


def halls():
    """Walking about: light, in four, never quite at rest."""
    song = Song(100, 64)
    chords = [("F2", "A3 C4 E4"), ("D3", "F3 A3 C4"), ("Bb2", "F3 Bb3 D4"), ("C3", "G3 Bb3 E4")]
    tune = {0: "C5", 1.5: "A4", 2: "C5", 3: "E5", 4: "D5", 6: "A4", 8: "Bb4", 9.5: "D5", 10: "F5", 11: "D5", 12: "E5", 14: "C5",
            16: "A4", 17.5: "C5", 18: "F5", 20: "E5", 21: "D5", 22: "C5", 24: "D5", 25.5: "Bb4", 26: "G4", 28: "C5"}
    for bar in range(16):
        low, high = chords[bar % 4]
        song.bass(bar * 4, 1.5, low, 0.15)
        song.bass(bar * 4 + 2.5, 1, low, 0.1)
        song.pad(bar * 4, 4, high.split(), 0.018)
        for j in range(8):
            song.pluck(bar * 4 + j * 0.5, high.split()[(j * 2 + bar) % 3], 0.07, 0.6)
            song.tick(bar * 4 + j * 0.5, 0.04 if j % 2 else 0.02)
    for half in range(2):
        for at, name in tune.items():
            song.pluck(half * 32 + at, name, 0.17 if half == 0 else 0.12, 1.3)
            if half:
                song.pluck(half * 32 + at + 0.02, name[:-1] + str(int(name[-1]) + 1), 0.06, 1.0)
    song.save("halls", 0.6)


def beat(song, bar, chords, style):
    """One bar of the trial's band."""
    low, high = chords[bar % len(chords)]
    notes = high.split()
    for j in range(8):
        song.bass(bar * 4 + j * 0.5, 0.5, low if j % 4 != 3 else low[:-1] + str(int(low[-1]) + 1), 0.15)
        song.tick(bar * 4 + j * 0.5, 0.07 if j % 2 else 0.04)
    for j in range(16 if style > 1 else 8):
        step = 0.25 if style > 1 else 0.5
        song.pluck(bar * 4 + j * step, notes[[0, 1, 2, 1][j % 4]].replace("3", "4"), 0.07, 0.35)
    song.pad(bar * 4, 4, notes, 0.02)
    song.kick(bar * 4)
    song.kick(bar * 4 + 2)
    if style > 0:
        song.kick(bar * 4 + 2.5, 0.35)
        song.snare(bar * 4 + 1)
        song.snare(bar * 4 + 3)
    if style > 2:
        song.kick(bar * 4 + 1.5, 0.35)
        song.snare(bar * 4 + 3.75, 0.1)


MINOR = [("A2", "A3 C4 E4"), ("F2", "A3 C4 F4"), ("D2", "A3 D4 F4"), ("E2", "G#3 B3 E4")]


def stand():
    """The trial: an argument that keeps going round."""
    song = Song(124, 64)
    tune = {0: ("E5", 1.5), 1.5: ("C5", 0.5), 2: ("A4", 2), 4: ("F5", 1.5), 5.5: ("E5", 0.5), 6: ("C5", 2), 8: ("D5", 1), 9: ("F5", 1), 10: ("A5", 1.5), 11.5: ("G#5", 0.5), 12: ("B4", 1), 13: ("E5", 3)}
    for bar in range(16):
        beat(song, bar, MINOR, 0 if bar < 4 else 1 if bar < 12 else 2)
    for start in (16, 32, 48):
        for at, (name, beats) in tune.items():
            song.lead(start + at, beats, name, 0.06)
    song.save("stand", 0.62)


def strokes(name, tempo, style):
    """One stage of the rhythm battle: sixteen bars in exact time."""
    song = Song(tempo, 64)
    riffs = [{0: ("A4", 1), 2: ("E5", 1), 3: ("D5", 0.5), 3.5: ("C5", 0.5)}, {0: ("C5", 1), 2: ("F5", 1), 3: ("E5", 1)},
             {0: ("D5", 1.5), 2: ("A4", 0.5), 2.5: ("D5", 0.5), 3: ("F5", 1)}, {0: ("E5", 2), 2: ("G#4", 1), 3: ("B4", 1)}]
    for bar in range(16):
        beat(song, bar, MINOR, style)
        for at, (note, beats) in riffs[bar % 4].items():
            song.lead(bar * 4 + at, beats, note, 0.05)
            if style > 2:
                song.lead(bar * 4 + at, beats, note[:-1] + str(int(note[-1]) + 1), 0.02)
    song.bell(0, "A4", 0.2, 3.0)
    song.save(name, 0.66)


def farewell():
    """Endings: the waltz again, in the major and at peace."""
    song = Song(72, 48)
    chords = [("D3", "A3 D4 F#4"), ("G2", "G3 B3 D4"), ("D3", "A3 D4 F#4"), ("A2", "A3 C#4 E4"), ("B2", "F#3 B3 D4"), ("G2", "G3 B3 D4"), ("A2", "A3 C#4 E4"), ("D3", "A3 D4 F#4")] * 2
    tune = "F#5 - D5 B4 - D5 A4 - - C#5 - E5 D5 - B4 G4 - B4 A4 - C#5 D5 - -".split() * 2
    for i, (low, high) in enumerate(chords):
        song.bass(i * 3, 2.6, low, 0.15)
        song.pad(i * 3, 3, high.split(), 0.03)
        for j, name in enumerate(high.split()):
            song.pluck(i * 3 + j, name, 0.07, 1.4)
    for i, name in enumerate(tune):
        if name != "-":
            song.pluck(i, name, 0.2, 2.4)
    song.save("farewell", 0.6)


def chime():
    song = Song(60, 1, tail=5.0)
    song.bell(0, "E4", 0.5, 5.0)
    song.bell(1.1, "E4", 0.4, 4.5)
    song.save("chime", 0.6)


if __name__ == "__main__":
    island()
    halls()
    stand()
    strokes("strokes_1", 96, 1)
    strokes("strokes_2", 116, 2)
    strokes("strokes_3", 138, 3)
    farewell()
    chime()
