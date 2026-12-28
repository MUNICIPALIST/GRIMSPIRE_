# Звуки боссов, собранные синтезом: рёв, выход из ворот, удар о землю, смена фазы, гибель.
# Запуск: blender -b -P deploy/sounds/boss.py -- <папка assets/audio>
import sys, os, wave
import numpy as np

R = 44100
OUT = sys.argv[sys.argv.index('--') + 1]
rng = np.random.default_rng(23)


def lp(x, start, end=None):
    end = start if end is None else end
    cut = np.geomspace(start, end, len(x))
    a = 1.0 - np.exp(-2.0 * np.pi * cut / R)
    y = np.empty_like(x); s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s); y[i] = s
    return y


def hp(x, cut):
    return x - lp(x, cut)


def band(x, f, q=6.0):
    """Резонанс на частоте f: так звенит большой кусок металла."""
    w = 2 * np.pi * f / R; r = 1.0 - w / (2 * q)
    y = np.zeros_like(x); a1 = 2 * r * np.cos(w); a2 = -r * r
    y1 = y2 = 0.0
    for i in range(len(x)):
        v = x[i] + a1 * y1 + a2 * y2; y[i] = v; y2 = y1; y1 = v
    return y / (np.abs(y).max() + 1e-9)


def tone(f):
    return np.sin(2 * np.pi * np.cumsum(f) / R)


def saw(f):
    p = np.cumsum(f) / R
    return 2.0 * (p - np.floor(p + 0.5))


def env(n, attack, decay):
    t = np.arange(n) / R
    return (1.0 - np.exp(-t / attack)) * np.exp(-t / decay)


def hall(x, size=1.0, wet=0.35):
    """Эхо большой долины: редкие отражения, каждое темнее прежнего."""
    y = np.concatenate([x, np.zeros(int(1.6 * size * R))]); dry = y.copy()
    for delay, gain, cut in ((0.11, 0.5, 1800), (0.19, 0.42, 1300), (0.31, 0.34, 900), (0.47, 0.27, 650), (0.71, 0.2, 450), (1.03, 0.13, 320)):
        d = int(delay * size * R)
        y[d:] += lp(dry[:-d], cut) * gain * wet / 0.35
    return y


def write(name, x, peak=0.93):
    x = x / (np.abs(x).max() + 1e-9)
    x = np.tanh(x * 1.5) / np.tanh(1.5) * peak
    k = int(0.05 * R); x[-k:] *= np.linspace(1, 0, k)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(R)
        f.writeframes((x * 32767).astype('<i2').tobytes())
    print(name, round(len(x) / R, 2), 'с')


def boom(n, size):
    t = np.arange(n) / R
    f = 30 / size ** 0.4 + (130 / size ** 0.5) * np.exp(-t * 16 / size)
    thump = np.tanh(tone(f) * 2.4) * np.exp(-t * 3.2 / size)
    body = lp(rng.standard_normal(n), 3800 / size, 110) * np.exp(-t * 3.0 / size)
    crack = hp(rng.standard_normal(n), 1500) * np.exp(-t * 55)
    rumble = lp(rng.standard_normal(n), 240, 70) * np.exp(-t * 1.3 / size)
    return thump * 1.2 + body * 0.9 + crack * 0.5 + rumble * 0.6


def roar(length, base, growl):
    """Рёв машины: низкий гудок из расстроенных пил, рык и стон металла."""
    n = int(length * R); t = np.arange(n) / R
    # Тон набирает высоту, держится и проседает в конце.
    bend = 0.72 + 0.28 * (1 - np.exp(-t * 5)) - 0.22 * np.clip((t - length * 0.62) / (length * 0.38), 0, 1) ** 2
    f = base * bend
    horn = sum(saw(f * d) for d in (1.0, 1.007, 0.993, 1.498, 2.005, 0.5)) / 6.0
    # Рык: громкость дрожит с частотой «глотки».
    rate = growl * (1.0 + 0.25 * np.sin(2 * np.pi * 0.7 * t))
    shake = 0.55 + 0.45 * np.abs(saw(rate))
    horn = lp(horn * shake, 520, 900) + 0.5 * lp(horn, 180)
    # Шипение пара и стон корпуса.
    hiss = hp(lp(rng.standard_normal(n), 3200), 700) * shake * 0.16
    groan = (band(rng.standard_normal(n) * shake, base * 3.1, 14) + band(rng.standard_normal(n), base * 4.7, 18) * 0.7) * 0.35
    sub = tone(f * 0.5) * 0.6
    e = (1 - np.exp(-t / 0.09)) * np.clip((length - t) / (length * 0.3), 0, 1) ** 1.4
    return (np.tanh((horn * 1.6 + groan + hiss) * 2.2) + sub) * e


# Рёв босса: три вдоха, каждый ниже и длиннее.
x = np.concatenate([roar(0.7, 78, 31), np.zeros(int(0.08 * R)), roar(2.3, 62, 24)])
write('boss_roar', hall(x, 1.2, 0.45))

# Ворота копят силу, и босс выходит: гул растёт, трещат разряды, в конце удар.
n = int(3.4 * R); t = np.arange(n) / R; rise = (t / 3.4) ** 2.2
hum = (tone(28 + 46 * rise) + 0.6 * saw(56 + 92 * rise) * rise) * rise
whine = lp(saw(180 + 900 * rise ** 2), 2400) * rise ** 3 * 0.35
zap = np.zeros(n)
for at in rng.uniform(0.3, 3.2, 26):
    i = int(at * R); k = int(rng.uniform(0.02, 0.07) * R)
    zap[i:i + k] += hp(rng.standard_normal(k), 2500) * np.exp(-np.arange(k) / R * 60) * (at / 3.4) ** 1.5
air = hp(lp(rng.standard_normal(n), 900, 5200), 300) * rise ** 2 * 0.4
build = hum * 0.9 + whine + zap * 0.55 + air
hit = boom(int(2.6 * R), 2.6)
x = np.concatenate([build, np.zeros(len(hit))]); x[n - int(0.02 * R):n - int(0.02 * R) + len(hit)] += hit * 2.2
write('boss_gate', hall(x, 1.3, 0.4))

# Тяжёлый шаг или удар о землю.
n = int(2.2 * R); t = np.arange(n) / R
x = boom(n, 3.2) + band(rng.standard_normal(n) * np.exp(-t * 9), 95, 9) * 0.6 + band(rng.standard_normal(n) * np.exp(-t * 6), 210, 16) * 0.3
write('boss_land', hall(x, 1.1, 0.4))

# Смена фазы: два удара сирены-гудка и металлический лязг.
def honk(length, f0):
    n = int(length * R); t = np.arange(n) / R
    f = f0 * (1.0 - 0.06 * t / length)
    h = sum(saw(f * d) for d in (1.0, 1.01, 1.5, 0.5)) / 4
    return np.tanh(lp(h, 1400) * 3.0) * (1 - np.exp(-t / 0.03)) * np.clip((length - t) / 0.18, 0, 1)
n = int(0.5 * R); t = np.arange(n) / R
clang = (band(rng.standard_normal(n) * np.exp(-t * 30), 340, 30) + band(rng.standard_normal(n) * np.exp(-t * 30), 790, 40) * 0.6) * np.exp(-t * 5)
x = np.concatenate([clang * 0.8 + boom(n, 1.6) * 0.7, honk(0.75, 98), np.zeros(int(0.1 * R)), honk(1.25, 73.5)])
write('boss_phase', hall(x, 1.2, 0.45))

# Гибель: стон рвущегося металла, цепочка взрывов, последний удар и долгий раскат.
n = int(6.2 * R); t = np.arange(n) / R; x = np.zeros(n)
gr = int(3.2 * R); tg = np.arange(gr) / R
slide = 150 * np.exp(-tg * 0.55) * (1 + 0.05 * np.sin(2 * np.pi * 5.5 * tg))
moan = (band(saw(slide) + 0.3 * rng.standard_normal(gr), 260, 5)[:gr] * 0.0 + np.tanh(lp(saw(slide) + saw(slide * 1.51) * 0.6, 700) * 3)) * env(gr, 0.25, 2.2)
screech = band(rng.standard_normal(gr), 1250, 40) * np.abs(np.sin(2 * np.pi * 3.1 * tg)) ** 3 * np.exp(-tg * 0.8) * 0.3
x[:gr] += moan * 0.8 + screech
for at, size in ((0.25, 1.0), (0.7, 1.2), (1.15, 0.9), (1.6, 1.4), (2.1, 1.1), (2.5, 1.5)):
    i = int(at * R); b = boom(int(1.4 * R), size); k = min(len(b), n - i); x[i:i + k] += b[:k] * 0.75
i = int(3.0 * R); b = boom(n - i, 4.0); x[i:] += b * 2.4
x[i:] += band(rng.standard_normal(n - i) * np.exp(-np.arange(n - i) / R * 2.5), 70, 6) * 1.2
write('boss_death', hall(x, 1.4, 0.5))
