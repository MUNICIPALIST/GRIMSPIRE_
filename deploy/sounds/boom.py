# Взрывы и сигнал волны, собранные синтезом: низкий удар, треск, раскат и эхо.
# Запуск: blender -b -P deploy/sounds/boom.py -- <папка assets/audio>
# Громкость каждого файла подгоняется под ту, что была у прежнего.
import sys, os, wave, struct
import numpy as np

R = 44100
OUT = sys.argv[sys.argv.index('--') + 1]
rng = np.random.default_rng(7)


def lowpass(x, start, end):
    """Фильтр, который со временем закрывается: взрыв глохнет."""
    y = np.zeros_like(x)
    cut = np.geomspace(start, end, len(x))
    a = 1.0 - np.exp(-2.0 * np.pi * cut / R)
    s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s)
        y[i] = s
    return y


def highpass(x, cut):
    return x - lowpass(x, cut, cut)


def sweep(n, f0, f1, speed):
    t = np.arange(n) / R
    f = f1 + (f0 - f1) * np.exp(-t * speed)
    return np.sin(2 * np.pi * np.cumsum(f) / R)


def echo(x, taps):
    y = x.copy()
    for delay, gain, cut in taps:
        d = int(delay * R)
        if d < len(x):
            y[d:] += lowpass(x[:-d], cut, cut * 0.6) * gain
    return y


def blast(length, size):
    """size: 1 — обычный взрыв, больше — ниже, дольше и тяжелее."""
    n = int(length * R)
    t = np.arange(n) / R
    # Удар в грудь: тон быстро падает вниз.
    thump = sweep(n, 150 / size, 34 / size, 14 / size) * np.exp(-t * 4.2 / size)
    thump = np.tanh(thump * 2.6)
    # Треск разрыва в первые сотые доли секунды.
    crack = highpass(rng.standard_normal(n), 1800) * np.exp(-t * 70)
    crack += rng.standard_normal(n) * np.exp(-t * 28) * 0.5
    # Тело взрыва: шум, который быстро темнеет.
    body = lowpass(rng.standard_normal(n), 5200 / size, 160) * np.exp(-t * 3.6 / size)
    # Раскат и осыпающиеся обломки.
    slow = lowpass(rng.standard_normal(n), 3, 3)
    slow = slow / (np.abs(slow).max() + 1e-9)
    rumble = lowpass(rng.standard_normal(n), 420, 110) * (0.6 + 0.4 * slow) * np.exp(-t * 1.5 / size)
    grit = np.zeros(n)
    for at in rng.uniform(0.12, length * 0.8, int(26 * size)):
        i = int(at * R)
        k = min(int(0.012 * R), n - i)
        grit[i:i + k] += rng.standard_normal(k) * np.exp(-np.arange(k) / (0.003 * R)) * rng.uniform(0.2, 0.8) * np.exp(-at * 2.2)
    grit = highpass(lowpass(grit, 6000, 3000), 600)
    x = thump * 1.0 + crack * 0.55 + body * 0.9 + rumble * 0.7 + grit * 0.35
    x = echo(x, [(0.11, 0.3, 1800), (0.23, 0.22, 1100), (0.41, 0.15, 700), (0.67, 0.1, 450)])
    x = np.tanh(x * 1.3)
    fade = np.minimum(1.0, (n - np.arange(n)) / (0.25 * R))
    return x * fade


def crumble(length):
    """Обвал: без огня, только удар и долгий камнепад."""
    n = int(length * R)
    t = np.arange(n) / R
    thud = sweep(n, 90, 38, 9) * np.exp(-t * 5.0)
    slow = lowpass(rng.standard_normal(n), 5, 5)
    slow = slow / (np.abs(slow).max() + 1e-9)
    rocks = lowpass(rng.standard_normal(n), 2600, 300) * (0.5 + 0.5 * slow) * np.exp(-t * 1.7)
    hits = np.zeros(n)
    for at in rng.uniform(0.02, length * 0.85, 60):
        i = int(at * R)
        k = min(int(0.03 * R), n - i)
        hits[i:i + k] += rng.standard_normal(k) * np.exp(-np.arange(k) / (0.006 * R)) * rng.uniform(0.3, 1.0) * np.exp(-at * 1.3)
    hits = lowpass(hits, 3500, 1200)
    x = thud * 0.9 + rocks * 0.8 + hits * 0.7
    x = echo(x, [(0.13, 0.25, 1500), (0.31, 0.15, 800)])
    fade = np.minimum(1.0, (n - np.arange(n)) / (0.2 * R))
    return np.tanh(x * 1.2) * fade


def wave_call(length):
    """Начало волны: нарастающий гул, удар и низкая медь, как в трейлерах."""
    n = int(length * R)
    t = np.arange(n) / R
    hit = 0.28
    after = np.maximum(t - hit, 0.0)
    rise = lowpass(rng.standard_normal(n), 300, 5000) * np.clip(t / hit, 0, 1) ** 2.5 * (t < hit)
    brass = np.zeros(n)
    for tone, gain in [(55.0, 1.0), (55.0 * 1.006, 0.8), (82.4, 0.5), (110.0 * 0.996, 0.45), (164.8, 0.2)]:
        phase = (t * tone) % 1.0
        brass += (2.0 * phase - 1.0) * gain
    brass = lowpass(brass * (t >= hit), 2400, 260) * np.exp(-after * 2.6)
    sub = sweep(n, 95, 40, 10) * np.exp(-after * 3.4) * (t >= hit)
    snap = highpass(rng.standard_normal(n), 2500) * np.exp(-after * 55) * (t >= hit)
    x = rise * 0.5 + np.tanh(brass * 1.6) * 0.9 + np.roll(sub, int(hit * R)) * 0.0 + sub * 1.0 + snap * 0.25
    x = echo(x, [(0.09, 0.3, 2200), (0.19, 0.2, 1400), (0.33, 0.13, 900)])
    fade = np.minimum(1.0, (n - np.arange(n)) / (0.3 * R))
    return np.tanh(x * 1.2) * fade


def loudness(x):
    """Как громко это слышит ухо: низы и самые верхи слышны хуже."""
    y = highpass(lowpass(x, 6000, 6000), 120)
    return float(np.sqrt(np.mean(y * y)) + 1e-9)


def put(name, x):
    path = os.path.join(OUT, name + '.wav')
    old = wave.open(path)
    data = np.frombuffer(old.readframes(old.getnframes()), dtype='<i2').astype(np.float64) / 32768.0
    old.close()
    x = x * loudness(data) / loudness(x)
    peak = np.abs(x).max()
    if peak > 0.92:
        x = np.tanh(x / peak * 1.6) / np.tanh(1.6) * 0.92
    out = wave.open(path, 'wb')
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(R)
    out.writeframes((x * 32767).astype('<i2').tobytes())
    out.close()
    print(name, round(len(x) / R, 2), 'с, пик', round(float(np.abs(x).max()), 2))


put('blast_big', blast(3.0, 1.5))
put('robot_explosion', blast(2.4, 1.0))
put('cover_break', crumble(1.2))
put('collapse', crumble(2.8))
put('ui_wave', wave_call(2.2))
