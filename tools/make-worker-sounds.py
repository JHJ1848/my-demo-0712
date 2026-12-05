"""Generate original worker Foley. Use --material-pickup to build just the crate lift."""
import argparse
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 32000
OUT = Path(__file__).resolve().parents[1] / "assets/audio/sfx/worker"
RNG = np.random.default_rng(712)


def noise(length, low, high):
    return sosfilt(butter(2, [low, high], fs=RATE, btype="bandpass", output="sos"),
                   RNG.normal(size=length))


def save(name, samples):
    samples[-160:] *= np.linspace(1, 0, 160)
    pcm = (samples * (26500 / np.max(np.abs(samples)))).astype("<i2")
    with wave.open(str(OUT / (name + ".wav")), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        wav.writeframes(pcm.tobytes())


def boot(name, heavy):
    t = np.arange(int(RATE * 0.19)) / RATE
    # Heel impact, sole compression, then a short scatter of loose grit.
    attack = 1 - np.exp(-t * 720)
    body = np.sin(2 * np.pi * (65 * t + 1.1 * (1 - np.exp(-42 * t))))
    sound = attack * np.exp(-t * (46 if heavy else 55)) * (0.58 * body + noise(len(t), 85, 850))
    for delay in (0.008, 0.022, 0.045, 0.071):
        age = np.maximum(0, t - delay - RNG.uniform(0, 0.005))
        sound += (1 - np.exp(-age * 1200)) * np.exp(-age * 95) * noise(len(t), 600, 4800) * 0.32
    save(name, sound)


def murmur(name, pitch, tract):
    t = np.arange(int(RATE * 0.53)) / RATE
    sound = np.zeros_like(t)
    for start, length, base, formants in [
        (0, 0.19, pitch, (290, 900, 2150)), (0.205, 0.285, pitch * 1.12, (465, 1420, 2540))
    ]:
        i = (t >= start) & (t < start + length)
        u = (t[i] - start) / length
        f0 = base * (1.03 - 0.19 * u + 0.025 * np.sin(2 * np.pi * u))
        phase = 2 * np.pi * np.cumsum(f0) / RATE
        voiced = np.zeros_like(u)
        for h in range(1, 42):
            hz = h * f0
            weight = 0.14 * np.exp(-hz / 650)
            for center, width, gain in zip(formants, (100, 135, 170), (1.0, 0.48, 0.22)):
                weight += gain * np.exp(-0.5 * ((hz - center * tract) / width) ** 2)
            voiced += weight * np.sin(h * phase) / h ** 0.65
        env = np.sin(np.pi * u) ** 0.8
        sound[i] = env * (voiced + 0.05 * noise(len(u), 700, 4000))
    save(name, sound)


def material_pickup():
    t = np.arange(int(RATE * 0.22)) / RATE
    # Sliding wood grain followed by two damped knocks as the crate clears its stack.
    grain = sosfilt(butter(2, [420, 3100], fs=RATE, btype="bandpass", output="sos"),
                    np.random.default_rng(20261202).normal(size=len(t)))
    sound = 0.18 * grain * (1 - np.exp(-t * 150)) * np.exp(-t * 25)
    for start, strength in [(0.020, 1.0), (0.075, 0.57)]:
        age = np.maximum(0, t - start)
        knock = sum(gain * np.sin(2 * np.pi * hz * age) * np.exp(-decay * age)
                    for hz, decay, gain in [(188, 41, 0.48), (412, 59, 0.35), (841, 88, 0.17)])
        sound += strength * (1 - np.exp(-age * 1250)) * knock
    save("material-pickup", sound)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--material-pickup", action="store_true")
    options = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if options.material_pickup:
        material_pickup()
    else:
        boot("boot-earth", False)
        boot("boot-road", True)
        murmur("murmur-low", 119, 1)
        murmur("murmur-high", 177, 1.16)
