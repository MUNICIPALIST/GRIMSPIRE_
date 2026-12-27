"""Второе увеличение круглой карты обороны: край 250 м -> 340 м, дальние порталы в 310 м.

Двигает край, скалы, дальние порталы и стенки у них, добавляет во внешнее кольцо
постройки и укрытия, рисует дороги заново. Запускать один раз из корня проекта:
python deploy/defense/grow2.py. Повторный запуск откажется работать.
"""
import math, random, re, struct, zlib

OLD, NEW = 250.0, 340.0
GATE = 310.0   # дальние порталы: ближе края, чтобы враги не шли слишком долго
K = NEW / OLD
D = math.pi / 180
P = 'scenes/defense/defense_level.tscn'
rng = random.Random(34)
source = open(P, encoding='utf8').read().replace('\r\n', '\n')
assert 'position = Vector3(0, 5, -250)' in source, 'карта уже увеличена'
blocks = re.split(r'\n(?=\[)', source.rstrip('\n'))
f = lambda v: (f'{v:.4f}'.rstrip('0').rstrip('.') if abs(v) > 1e-5 else '0')


def head(block):
    m = re.match(r'\[node name="([^"]+)"', block)
    p = re.search(r'parent="([^"]*)"', block.split('\n')[0])
    return (p.group(1) if p else '', m.group(1)) if m else ('', '')


def place(block):
    t = re.search(r'^transform = Transform3D\(([^)]*)\)', block, re.M)
    p = re.search(r'^position = Vector3\(([^)]*)\)', block, re.M)
    return [float(x) for x in (t or p).group(1).split(',')][-3:] if (t or p) else None


def move(block, x, z, scale=1.0):
    t = re.search(r'^transform = Transform3D\(([^)]*)\)', block, re.M)
    if t:
        v = [float(e) for e in t.group(1).split(',')]
        basis = [e * scale for e in v[:9]]
        return block.replace(t.group(0), 'transform = Transform3D(' + ', '.join(f(e) for e in basis) + f', {f(x)}, {f(v[10] * scale)}, {f(z)})')
    y = place(block)[1]
    return re.sub(r'^position = .*$', f'position = Vector3({f(x)}, {f(y)}, {f(z)})', block, count=1, flags=re.M)


for i, block in enumerate(blocks):
    parent, name = head(block)
    spot = place(block)
    if spot is None:
        continue
    x, y, z = spot
    r = math.hypot(x, z)
    if parent == 'Geometry' and re.fullmatch(r'Edge\d+', name):
        blocks[i] = move(block, x * K, z * K).replace('size = Vector3(137, 14, 1)', 'size = Vector3(186.5, 14, 1)')
    elif parent == 'HeroBounds':
        blocks[i] = move(block, x * (NEW - 1) / r, z * (NEW - 1) / r)
    elif parent == 'Decor' and re.fullmatch(r'Cliff\d+', name):
        blocks[i] = move(block, x * K, z * K, K)
    elif parent == 'Geometry' and re.fullmatch(r'Lane\d(PortalSide\d|PortalBack)', name):
        lane = round(math.atan2(x, z) / (60 * D)) * 60 * D
        blocks[i] = move(block, x + math.sin(lane) * (GATE - 240), z + math.cos(lane) * (GATE - 240))
    elif parent == 'WaveManager' and re.fullmatch(r'Portal\d+', name) and r > 200:
        blocks[i] = move(block, x * GATE / r, z * GATE / r)
    elif parent == 'Geometry' and name == 'Ground':
        blocks[i] = block.replace('size = Vector3(660, 0.5, 660)', 'size = Vector3(900, 0.5, 900)')

# Внешнее кольцо: постройки и укрытия между дорогами.
new = {'Field': [], 'Covers': [], 'Buildings': []}
taken = []


def free(x, z, room):
    return all(math.hypot(x - a, z - b) > room + c for a, b, c in taken)


def add(parent, name, res, x, z, yaw, room, groups=' groups=["navigation_source"]'):
    if not free(x, z, room):
        return False
    taken.append((x, z, room))
    new[parent].append(f'[node name="{name}" parent="{parent}"{groups} instance=ExtResource("{res}")]\nposition = Vector3({f(x)}, 0, {f(z)})\nrotation = Vector3(0, {f(yaw)}, 0)')
    return True


polar = lambda angle, r: (math.sin(angle) * r, math.cos(angle) * r)
for k in range(6):
    lane = k * 60 * D
    for r in range(246, 336, 3):                       # дорога свободна
        taken.append((*polar(lane, r), 5.5))
    middle = (30 + 60 * k) * D
    x, z = polar(middle + (10 if k % 2 else -10) * D, 300)
    add('Buildings', f'OuterFarGate{k + 1}', 'b_post', x, z, -middle + rng.choice((0, math.pi / 2, -math.pi / 2)), 6.0, '')
    things = ['f_fuel_tank', 'f_mast', 'f_shelter', 'f_turbine', 'f_pillbox', 'f_shelter', 'f_fuel_tank', 'f_mast', 'f_pillbox', 'f_turbine', 'f_shelter', 'f_pillbox']
    names = {'f_fuel_tank': 'FuelTank', 'f_mast': 'Mast', 'f_shelter': 'Shelter', 'f_turbine': 'Turbine', 'f_pillbox': 'Pillbox'}
    for j, res in enumerate(things):
        for attempt in range(40):
            angle = middle + rng.uniform(-25, 25) * D
            r = rng.uniform(258, 328)
            if abs(r - 290) < 6:                        # кольцевая дорога
                continue
            if add('Field', f'OuterFar{names[res]}{k * 20 + j}', res, *polar(angle, r), rng.uniform(0, 6.28), 9.0 if res != 'f_mast' else 5.0):
                break
    for j in range(17):
        res = ('cov_low', 'cov_high', 'cov_crates')[j % 3]
        for attempt in range(40):
            if j < 4:                                   # у дороги к порталу
                side = 1 if j % 2 else -1
                r = 256 + j // 2 * 26 + rng.uniform(0, 8)
                x, z = polar(lane, r)
                x += math.cos(lane) * side * 8.5
                z -= math.sin(lane) * side * 8.5
                yaw = -lane + rng.choice((0, 0.3, -0.3))
            else:
                x, z = polar(middle + rng.uniform(-26, 26) * D, rng.uniform(254, 330))
                yaw = rng.uniform(0, 6.28)
            if add('Covers', f'Outer{k}{res.split("_")[1].capitalize()}{j}', res, x, z, yaw, 3.2):
                break

for parent, rows in new.items():
    last = max(j for j, b in enumerate(blocks) if head(b)[0] == parent)
    blocks[last + 1:last + 1] = rows
out = '\n\n'.join(b.rstrip('\n') for b in blocks) + '\n'
out = re.sub(r'(\[ext_resource[^\n]*\])\n\n(?=\[ext_resource)', r'\1\n', out)


def swap(a, b):
    global out
    assert out.count(a) == 1, (a, out.count(a))
    out = out.replace(a, b)


swap('size = Vector3(137, 90, 1)', 'size = Vector3(186.5, 90, 1)')
swap('area = Rect2(-247, -247, 494, 494)', 'area = Rect2(-337, -337, 674, 674)')
swap('limits = Rect2(-242, -242, 484, 484)\nmax_height = 300.0', 'limits = Rect2(-332, -332, 664, 664)\nmax_height = 400.0')
swap('half_size = Vector2(240, 240)', 'half_size = Vector2(330, 330)')
swap('stones = 2600', 'stones = 3600')
open(P, 'w', encoding='utf8', newline='\n').write(out)
print({k: len(v) for k, v in new.items()})

ground = 'scenes/defense/snow_ground_center.tres'
text = open(ground, encoding='utf8').read()
text = text.replace('area = Vector4(-257, -257, 514, 514)', 'area = Vector4(-350, -350, 700, 700)').replace('road_end = 234.0', 'road_end = 304.0')
open(ground, 'w', encoding='utf8', newline='\n').write(text)

# Дороги: белое — расчищено.
W = 2048
A0, A1 = -350.0, 700.0
chunk = lambda kind, data: struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
yards = [(28, 22), (24, 16), (26, 18), (26, 20), (28, 20), (24, 18)]
lanes = [(math.sin(k * 60 * D), -math.cos(k * 60 * D)) for k in range(6)]
sectors = [(math.sin((30 + 60 * k) * D), -math.cos((30 + 60 * k) * D), yards[k][0] / 2 + 5, yards[k][1] / 2 + 4.5) for k in range(6)]
rows = bytearray()
for j in range(W):
    rows.append(0)
    z = A0 + A1 * (j + 0.5) / W
    for i in range(W):
        x = A0 + A1 * (i + 0.5) / W
        q = math.hypot(x, z)
        v = max(0, 1 - max(0, q - 13.5) / 3, (1 - abs(q - 21) / 2.6) * 0.75, (1 - max(0, abs(q - 66) - 2.4) / 2.6) * 0.95,
                (1 - max(0, abs(q - 126) - 3) / 3.2) * 0.95, (1 - max(0, abs(q - 205) - 3) / 3.2) * 0.9, (1 - max(0, abs(q - 290) - 3) / 3.2) * 0.9)
        if v < 1 and q < NEW - 2:
            for a, b in lanes:
                along = x * a + z * b
                if along > 0:
                    v = max(v, 1 - max(0, math.hypot(abs(x * b - z * a), max(0, along - (GATE + 2))) - 3) / 4.5)
            for a, b, half_width, half_depth in sectors:
                along = x * a + z * b
                across = abs(x * b - z * a)
                v = max(v, (1 - max(0, across - half_width, abs(along - 87) - half_depth) / 3) * 0.93)
                if along > 90:
                    v = max(v, (1 - max(0, across - 2.6, along - 290) / 4) * 0.85)
        rows.append(int(255 * max(0, min(1, v))))
open('assets/models/snow_base/textures/lanes_center.png', 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, W, 8, 0, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(bytes(rows), 9)) + chunk(b'IEND', b''))
print('готово')
