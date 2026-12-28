# Выстрелы и сигналы серьёзнее: «пиу» лазеров приглушён и опущен, сверху — сухой треск,
# удар в грудь и короткое эхо, как у настоящего оружия. Сигналы экрана ниже и мягче.
# Запуск: blender -b -P deploy/sounds/guns.py -- <папка с прежними звуками> <папка assets/audio>
# Прежние звуки — версия 0.40.0 из git. Громкость каждого файла остаётся как у прежнего.
import sys, os, wave
import numpy as np

R = 44100
SRC, OUT = sys.argv[sys.argv.index('--') + 1:][:2]
rng = np.random.default_rng(11)

# Имя: (вес оружия, доля прежнего звука). Вес 1 — автомат, 3 — пушка.
GUNS = {
    'hero_shoot': (1.0, 0.35), 'robot_shoot': (1.1, 0.35), 'drone_shoot': (0.8, 0.4),
    'trooper_shoot': (1.0, 0.3), 'turret_gun': (1.2, 0.3), 'rover_shoot': (1.3, 0.3),
    'weapon_pulse': (0.9, 0.4), 'weapon_needle': (0.8, 0.4), 'weapon_storm': (1.1, 0.35),
    'weapon_shotgun': (1.9, 0.3), 'weapon_judge': (2.3, 0.3), 'weapon_thunder': (2.0, 0.35),
    'weapon_cannon': (2.4, 0.3), 'turret_rail': (2.0, 0.45), 'turret_mortar': (2.2, 0.35),
    'siege_shoot': (2.8, 0.35), 'tank_cannon': (3.0, 0.3), 'base_cannon': (2.8, 0.35),
    'weapon_rocket': (1.8, 0.5), 'weapon_hail': (1.6, 0.45), 'turret_rocket': (1.7, 0.5),
}
# Сигналы экрана: во сколько раз ниже тон.
SIGNALS = {
    'ui_click': 0.7, 'ui_hover': 0.7, 'ui_buy': 0.72, 'ui_kill': 0.7, 'ui_hit': 0.75,
    'ui_headshot': 0.72, 'ui_headkill': 0.7, 'ui_level_up': 0.75, 'ui_deny': 0.8,
}


def read(path):
    with wave.open(path, 'rb') as f:
        n, ch, width, rate = f.getnframes(), f.getnchannels(), f.getsampwidth(), f.getframerate()
        raw = f.readframes(n)
    if width == 2:
        x = np.frombuffer(raw, '<i2').astype(np.float64) / 32768.0
    elif width == 1:
        x = (np.frombuffer(raw, 'u1').astype(np.float64) - 128.0) / 128.0
    else:
        b = np.frombuffer(raw, 'u1').reshape(-1, width)
        x = (b[:, -1].astype(np.int8).astype(np.float64) * 256 + b[:, -2]) / 32768.0
    x = x.reshape(-1, ch).mean(axis=1)
    if rate != R:
        x = np.interp(np.arange(0, len(x), rate / R), np.arange(len(x)), x)
    return x


def write(path, x):
    with wave.open(path, 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(R)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())


def lowpass(x, cut):
    a = 1.0 - np.exp(-2.0 * np.pi * cut / R)
    y = np.empty_like(x); s = 0.0
    for i in range(len(x)):
        s += a * (x[i] - s); y[i] = s
    return y


def highpass(x, cut):
    return x - lowpass(x, cut)


def pitch(x, factor):
    """Тон ниже в factor раз (звук при этом длиннее)."""
    return np.interp(np.arange(0, len(x) - 1, factor), np.arange(len(x)), x)


def loud(x):
    """Громкость самой громкой десятой доли секунды: так её слышит ухо у коротких звуков."""
    w = int(0.1 * R)
    if len(x) <= w:
        return np.sqrt(np.mean(x * x) + 1e-12)
    c = np.cumsum(np.concatenate([[0.0], x * x]))
    return np.sqrt(np.max(c[w:] - c[:-w]) / w + 1e-12)


def shot(size, length):
    n = int(length * R)
    t = np.arange(n) / R
    # Сухой треск: самое начало выстрела.
    crack = highpass(rng.standard_normal(n), 2200 / size ** 0.5) * np.exp(-t * 160 / size)
    # Хлопок: шум в середине спектра, он и делает звук «пороховым».
    body = lowpass(highpass(rng.standard_normal(n), 180 / size), 2600 / size ** 0.6) * np.exp(-t * 34 / size)
    # Удар в грудь: низкий тон быстро падает.
    f = 48 / size ** 0.4 + (170 / size ** 0.5) * np.exp(-t * 55 / size)
    thump = np.tanh(np.sin(2 * np.pi * np.cumsum(f) / R) * 2.2) * np.exp(-t * 20 / size)
    # Эхо от стен и земли: тёмный шум, приходит чуть позже.
    tail = lowpass(rng.standard_normal(n), 900 / size ** 0.3) * np.exp(-t * 7.5 / size) * (1.0 - np.exp(-t * 60))
    x = crack * 0.9 + body * 1.0 + thump * (0.55 + 0.2 * size) + tail * 0.22
    for delay, gain in ((0.047, 0.22), (0.093, 0.13), (0.161, 0.07)):
        d = int(delay * R)
        if d < n:
            x[d:] += lowpass(x[:-d], 1400) * gain
    return np.tanh(x * 1.6)


def fit(x, n):
    return x[:n] if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])


def fade(x, time=0.03):
    k = min(int(time * R), len(x))
    x[-k:] *= np.linspace(1.0, 0.0, k)
    return x


for name, (size, share) in GUNS.items():
    old = read(os.path.join(SRC, name + '.wav'))
    # Прежний звук становится подкладкой: ниже тоном и без звенящего верха.
    under = lowpass(pitch(old, 0.78), 2400)
    length = max(len(under) / R, 0.22 + 0.16 * size)
    n = int(length * R)
    new = shot(size, length)
    mix = fit(new, n) * (1.0 - share) / (loud(new) + 1e-9) + fit(under, n) * share / (loud(under) + 1e-9)
    mix *= loud(old) / loud(mix)
    peak = np.abs(mix).max()
    if peak > 0.97:
        mix = np.tanh(mix / peak * 1.5) / np.tanh(1.5) * 0.97
    write(os.path.join(OUT, name + '.wav'), fade(mix))
    print('выстрел', name, round(length, 2), 'с')

for name, factor in SIGNALS.items():
    old = read(os.path.join(SRC, name + '.wav'))
    new = lowpass(pitch(old, factor), 3200)
    # Глухой щелчок в начале вместо звонка.
    k = min(int(0.03 * R), len(new))
    new[:k] += lowpass(rng.standard_normal(k), 700) * np.exp(-np.arange(k) / R * 150) * np.abs(new).max() * 0.6
    new *= loud(old) / loud(new)
    peak = np.abs(new).max()
    if peak > 0.97:
        new *= 0.97 / peak
    write(os.path.join(OUT, name + '.wav'), fade(new))
    print('сигнал', name)
