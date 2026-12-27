"""Голос заставки: «GrimSpire. Hold the line.»

Исходные фразы говорит нейросетевой голос Piper (см. README рядом), здесь к нему
добавляется немного низа и плотности,
эхо большого зала, удар и нарастающий гул перед названием.
Запуск: blender -b --python deploy/voice/intro.py -- папка_с_фразами выход.wav
"""
import sys, wave
import numpy as np

RATE = 44100
args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[:2]
# Тон (1 — как записано), доля слоя октавой ниже, плотность.
TONE, DEEP, DRIVE = (float(v) for v in (args[2:5] if len(args) >= 5 else ("0.94", "0.22", "1.3")))
# Сила «киношных» слоёв: 0 — только удар и гул, 1 — медь, провал баса, металл, хвост.
EPIC = float(args[5]) if len(args) >= 6 else 1.0
rng = np.random.default_rng(7)


def load(name):
    with wave.open(f"{src}/{name}.wav") as f:
        data = np.frombuffer(f.readframes(f.getnframes()), np.int16).astype(np.float64) / 32768
        rate = f.getframerate()
    # Piper пишет 22 кГц: приводим к общей частоте.
    data = np.interp(np.arange(0, len(data) - 1, rate / RATE), np.arange(len(data)), data)
    loud = np.flatnonzero(np.abs(data) > 0.02)
    return data[max(loud[0] - 400, 0):loud[-1] + 2000]


def shift(data, factor):
    """Тон и скорость вместе: factor 0.85 — ниже и медленнее."""
    at = np.arange(0, len(data) - 1, factor)
    return np.interp(at, np.arange(len(data)), data)


def lowpass(data, cutoff):
    spectrum = np.fft.rfft(data)
    freq = np.fft.rfftfreq(len(data), 1 / RATE)
    return np.fft.irfft(spectrum / np.sqrt(1 + (freq / cutoff) ** 6), len(data))


def highpass(data, cutoff):
    return data - lowpass(data, cutoff)


def voice(name):
    raw = load(name)
    main = shift(raw, TONE)
    deep = shift(raw, TONE * 0.5)[::2][:len(main)]          # октавой ниже, та же длина
    deep = np.pad(deep, (0, len(main) - len(deep)))
    mix = main + lowpass(deep, 900) * DEEP
    mix = highpass(mix, 70) + lowpass(mix, 260) * 0.3       # грудь
    mix = mix / np.abs(mix).max()
    mix = np.tanh(mix * DRIVE) / np.tanh(DRIVE)                 # плотность
    return mix / np.abs(mix).max()


def boom(length=2.4):
    t = np.arange(int(length * RATE)) / RATE
    tone = np.sin(2 * np.pi * (38 + 34 * np.exp(-t * 9)) * t) * np.exp(-t * 2.2)
    crack = lowpass(rng.standard_normal(len(t)), 1800) * np.exp(-t * 26) * 0.5
    return tone + crack


def riser(length=1.3):
    t = np.arange(int(length * RATE)) / RATE
    noise = lowpass(rng.standard_normal(len(t)), 2400)
    hum = np.sin(2 * np.pi * (55 * t + 30 * t * t))
    return (noise * 0.35 + hum * 0.5) * (t / length) ** 3


def hall(length=3.2):
    t = np.arange(int(length * RATE)) / RATE
    left, right = (lowpass(rng.standard_normal(len(t)), 5200) * np.exp(-t * 2.1) for _ in range(2))
    left[:int(0.02 * RATE)] = 0
    right[:int(0.027 * RATE)] = 0
    return left, right


def braam(length=3.4):
    """Низкая «медь» из трейлеров: расстроенные пилы, медленно открывается и рычит."""
    t = np.arange(int(length * RATE)) / RATE
    tone = np.zeros(len(t))
    for base, gain in ((41.2, 1.0), (61.7, 0.6), (82.4, 0.5)):
        for detune in (-0.006, 0.0, 0.007):
            phase = base * (1 + detune) * t
            tone += gain * (2 * (phase % 1) - 1)
    tone = lowpass(tone, 520)
    growl = 1 + 0.25 * np.sin(2 * np.pi * 27 * t) * np.exp(-t * 1.2)
    shape = np.minimum(t / 0.09, 1) * np.exp(-np.maximum(t - 0.9, 0) * 1.5)
    out = np.tanh(tone * growl * shape * 0.9)
    return out / np.abs(out).max()


def drop(length=2.2):
    """Провал баса: тон падает с 90 до 28 Гц."""
    t = np.arange(int(length * RATE)) / RATE
    freq = 28 + 62 * np.exp(-t * 3.2)
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t * 1.5)


def clang(length=2.6):
    """Удар по металлу: несозвучные тоны, как у большого листа."""
    t = np.arange(int(length * RATE)) / RATE
    out = np.zeros(len(t))
    for ratio, decay in ((1.0, 2.2), (1.593, 3.0), (2.136, 3.8), (2.65, 5.0), (3.507, 6.5), (4.21, 9.0)):
        out += np.sin(2 * np.pi * 173 * ratio * t + rng.uniform(0, 6.28)) * np.exp(-t * decay) / ratio
    out += highpass(rng.standard_normal(len(t)), 3000) * np.exp(-t * 40) * 0.6
    return out / np.abs(out).max()


def sweep(length=1.25):
    """Шипение, которое нарастает и обрывается на ударе."""
    t = np.arange(int(length * RATE)) / RATE
    out = highpass(rng.standard_normal(len(t)), 1500) * (t / length) ** 4
    return out / np.abs(out).max()


def convolve(a, b):
    size = 1 << int(np.ceil(np.log2(len(a) + len(b))))
    return np.fft.irfft(np.fft.rfft(a, size) * np.fft.rfft(b, size), size)[:len(a) + len(b)]


name, line = voice("name"), voice("line")
start = int(1.3 * RATE)
second = start + len(name) + int(0.55 * RATE)
total = second + len(line) + int(3.6 * RATE)
dry = np.zeros(total)
fx = np.zeros(total)
dry[start:start + len(name)] += name
dry[second:second + len(line)] += line * 0.8
rise = riser()
fx[:len(rise)] += rise * 0.5
hit = boom()
fx[start:start + len(hit)] += hit * 0.9
fx[second:second + len(hit)] += hit * 0.35
if EPIC > 0.0:
    for part, at, gain in ((braam(), start, 0.8), (drop(), start, 0.7), (clang(), start, 0.28), (braam(2.6), second, 0.45), (drop(1.6), second, 0.35)):
        fx[at:at + len(part)] += part[:total - at] * gain * EPIC
    hiss = sweep()
    fx[start - len(hiss):start] += hiss * 0.3 * EPIC

channels = []
for tail in hall():
    wet = convolve(dry + fx * 0.4, tail)[:total]
    wet /= np.abs(wet).max()
    channels.append(dry * (0.9 + 0.25 * EPIC) + fx * 0.75 + wet * 0.42)
sound = np.stack(channels, 1)
fade = int(0.8 * RATE)
sound[-fade:] *= np.linspace(1, 0, fade)[:, None]
sound = np.tanh(sound / np.abs(sound).max() * 1.5) / np.tanh(1.5) * 0.89
with wave.open(out, "wb") as f:
    f.setnchannels(2)
    f.setsampwidth(2)
    f.setframerate(RATE)
    f.writeframes((sound * 32767).astype(np.int16).tobytes())
print("ГОТОВО", out, round(total / RATE, 2), "с")
