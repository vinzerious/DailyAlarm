"""Run `python3 scripts/generate-alarm-sounds.py` to regenerate both sets of alarm WAV files."""
from array import array
from math import pi, sin, tau
from pathlib import Path
import sys
import wave

RATE = 24000
ROOT = Path(__file__).resolve().parents[1]
OUTPUTS = (ROOT / "DailyAlarm/Resources/Sounds", ROOT / "web/public/sounds")


def tone(samples, start, length, frequency, volume, timbre="sine", end_frequency=None):
    first = round(start * RATE)
    for step in range(min(round(length * RATE), len(samples) - first)):
        time = step / RATE
        phase = tau * frequency * time
        if end_frequency is not None:
            phase += pi * (end_frequency - frequency) * time * time / length
        envelope = min(time / 0.01, (length - time) / 0.08, 1)
        if timbre == "square":
            value = 1 if sin(phase) >= 0 else -1
        elif timbre == "bell":
            value = (sin(phase) + 0.28 * sin(2.01 * phase) + 0.08 * sin(3.51 * phase)) / 1.36
            envelope *= (1 - time / length) ** 2
        else:
            value = sin(phase)
        samples[first + step] += value * volume * envelope


def synthesize():
    classic = [0.0] * round(1.4 * RATE)
    for index, pitch in enumerate((880, 1175, 880, 1175)):
        tone(classic, index * 0.22, 0.2, pitch, 0.35, "square")
    yield "classic", classic

    chime = [0.0] * (2 * RATE)
    for index, pitch in enumerate((523.25, 659.25, 783.99)):
        tone(chime, index * 0.24, 1.0, pitch, 0.36, "bell")
    yield "chime", chime

    bells = [0.0] * (3 * RATE)
    for start, pitch in ((0, 392), (0.35, 523.25), (0.9, 587.33), (1.3, 440)):
        tone(bells, start, 1.6, pitch, 0.27, "bell")
    yield "soft-bells", bells

    digital = [0.0] * (2 * RATE)
    for start, pitch in ((0, 740), (0.14, 988), (0.45, 740), (0.59, 1109), (0.86, 1319)):
        tone(digital, start, 0.15, pitch, 0.31)
        tone(digital, start, 0.15, pitch * 2, 0.06)
    yield "digital", digital

    rising = [0.0] * (3 * RATE)
    for start, low, high in ((0, 280, 530), (0.65, 340, 650), (1.3, 420, 840)):
        tone(rising, start, 0.6, low, 0.41, end_frequency=high)
    yield "rising", rising


def main():
    for directory in OUTPUTS:
        directory.mkdir(parents=True, exist_ok=True)
    for name, samples in synthesize():
        pcm = array("h", (round(max(-1, min(1, sample)) * 32767) for sample in samples))
        if sys.byteorder != "little":
            pcm.byteswap()
        for directory in OUTPUTS:
            with wave.open(str(directory / f"{name}.wav"), "wb") as file:
                file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
                file.writeframes(pcm.tobytes())


if __name__ == "__main__":
    main()
