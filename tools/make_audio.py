"""Makes the stand-in sounds in audio/. Run: python3 tools/make_audio.py

All of it is shaped noise and ringing tones, so there is nothing to license.
Needs numpy. The loops cross-fade into themselves, so they repeat cleanly.
"""
import pathlib
import wave

import numpy as np

RATE = 44100
OUT = pathlib.Path(__file__).resolve().parent.parent / "audio"
rng = np.random.default_rng(4)


def band(seconds, low, high, tilt=0.0):
    """Noise between two frequencies. Tilt is dB per octave."""
    n = int(seconds * RATE)
    f = np.fft.rfftfreq(n, 1 / RATE)
    spectrum = np.fft.rfft(rng.standard_normal(n))
    shape = 1 / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4)
    shape *= (np.maximum(f, 20) / 1000) ** (tilt / 6.02)
    return np.fft.irfft(spectrum * shape, n)


def wobble(seconds, rate, depth):
    """Slow random volume changes that also loop."""
    n = int(seconds * RATE)
    f = np.fft.rfftfreq(n, 1 / RATE)
    spectrum = np.fft.rfft(rng.standard_normal(n)) * (f < rate)
    spectrum[0] = 0
    w = np.fft.irfft(spectrum, n)
    return 1 + depth * w / np.abs(w).max()


def ring(seconds, partials):
    t = np.arange(int(seconds * RATE)) / RATE
    return sum(a * np.exp(-t * d) * np.sin(2 * np.pi * f * t) for f, a, d in partials)


def decay(x, rate, attack=0.002):
    t = np.arange(len(x)) / RATE
    return x * np.exp(-t * rate) * np.minimum(1, t / attack)


def save(name, x, peak=0.8):
    x = x / np.abs(x).max() * peak
    OUT.mkdir(exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


# Filtering in the frequency domain wraps around, so these loop by themselves.
save("wind", band(4, 90, 900, -4) * wobble(4, 3, 0.5))
save("glide", band(3, 350, 5200, -2.5) * wobble(3, 24, 0.35))
save("carve", band(3, 900, 9000, -1) * wobble(3, 60, 0.6) + 0.5 * band(3, 120, 420) * wobble(3, 14, 0.4))
hum = sum(a * np.sin(2 * np.pi * f * np.arange(2 * RATE) / RATE)
          for f, a in [(412, 0.35), (1033, 0.22), (1719, 0.16), (2688, 0.1)])
save("rail", band(2, 700, 7000) * wobble(2, 90, 0.7) + 0.030 * hum * wobble(2, 20, 0.5))

save("pop", decay(band(0.35, 180, 2600), 26) + 0.05 * ring(0.35, [(165, 1, 30), (310, 0.6, 42)]))
thump = decay(band(0.6, 40, 420), 13) + 0.12 * ring(0.6, [(58, 1, 12), (92, 0.5, 18)])
save("land", thump + 0.55 * decay(band(0.6, 700, 6500, -2), 9, 0.006))
save("clank", ring(0.9, [(418, 1, 9), (1047, 0.8, 11), (1733, 0.6, 14), (2711, 0.45, 18), (4020, 0.25, 26)])
     + 3.0 * decay(band(0.9, 900, 8000), 60))
save("tumble", decay(band(1.1, 60, 1500, -3) * wobble(1.1, 9, 0.9), 3.2, 0.01))
