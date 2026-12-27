"""Собирает карты «Две базы» и «Четыре базы» из большой круглой карты обороны.

Запуск из корня проекта:  python deploy/bases/level.py
Берёт сектор defense_level.tscn (половину или четверть), повторяет его вокруг
середины и ставит базы, точки захвата, технику и ориентиры. Сцены
two_bases_level.tscn и four_bases_level.tscn руками не правь: перезапишутся.
После запуска: godot --import, затем deploy/bake_map.gd -- bases и -- four.
"""
import math
import re
import struct
import zlib

P = 'scenes/defense/'
D = math.pi / 180
BASE = 108.0      # от середины до базы
POST = 62.0       # до боковых точек захвата
EDGE = 180.0
CONTAINERS = ('Geometry', 'Covers', 'Gadgets', 'Decor', 'Crystals', 'Buildings', 'Field')
UNIQUE = ('Wreck', 'Spire', 'Colossus', 'SpirePad', 'WreckPad')
# Вышка в середине: её опоры стоят на этих углах, площадки ставим между ними.
SPIRE_PADS = {2: (30, 210), 4: (30, 90, 210, 270)}

f = lambda v: ('%.4f' % v).rstrip('0').rstrip('.') if abs(v) > 1e-5 else '0'


def name_of(block):
    m = re.match(r'\[node name="([^"]+)"(?:[^\]]*? parent="([^"]*)")?', block)
    return (m[1], m[2]) if m else (None, None)


def origin(block):
    m = re.search(r'^transform = Transform3D\((.*)\)', block, re.M)
    if m:
        return [float(q) for q in m[1].split(',')][9:]
    m = re.search(r'^position = Vector3\((.*)\)', block, re.M)
    return [float(q) for q in m[1].split(',')] if m else [0, 0, 0]


def spin(x, z, a):
    return math.cos(a) * x + math.sin(a) * z, -math.sin(a) * x + math.cos(a) * z


def turn(block, a):
    """Поворачивает узел вокруг середины карты на угол a."""
    c, q = math.cos(a), math.sin(a)
    m = re.search(r'^transform = Transform3D\((.*)\)', block, re.M)
    if m:
        v = [float(t) for t in m[1].split(',')]
        r = [v[0:3], v[3:6], v[6:9]]
        n = [[c * r[0][k] + q * r[2][k] for k in range(3)], r[1], [-q * r[0][k] + c * r[2][k] for k in range(3)]]
        o = v[9:]
        w = n[0] + n[1] + n[2] + [c * o[0] + q * o[2], o[1], -q * o[0] + c * o[2]]
        return block.replace(m[0], 'transform = Transform3D(' + ', '.join(map(f, w)) + ')')
    x, y, z = origin(block)
    place = 'position = Vector3(%s, %s, %s)' % (f(c * x + q * z), f(y), f(-q * x + c * z))
    m = re.search(r'^rotation = Vector3\((.*)\)', block, re.M)
    rx, ry, rz = [float(t) for t in m[1].split(',')] if m else (0, 0, 0)
    way = 'rotation = Vector3(%s, %s, %s)' % (f(rx), f((ry + a + math.pi) % (2 * math.pi) - math.pi), f(rz))
    block = re.sub(r'^rotation = .*\n?', '', block, flags=re.M).rstrip('\n')
    if 'position = ' in block:
        return re.sub(r'^position = .*', place + '\n' + way, block, flags=re.M)
    lines = block.split('\n')
    return '\n'.join([lines[0], place, way] + lines[1:])


def stem(name):
    if re.match(r'Ridge\dHead', name):
        return name[:10]
    # «YardContainerBody6» и «YardContainer6», «Watch3Body» и «Watch3Tower» — одна вещь:
    # столкновение и модель убираем только вместе.
    name = re.sub(r'Body(\d*)$', r'\1', name)
    return re.sub(r'(Head.*|Cliff\d.*|Ramp.*|Light.*|Tower)$', '', name)


def at(x, z, t, y=0.0):
    q = spin(x, z, t)
    return 'position = Vector3(%s, %s, %s)' % (f(q[0]), f(y), f(q[1]))


def polar(r, degrees, y=0.0):
    return 'position = Vector3(%s, %s, %s)' % (f(r * math.sin(degrees * D)), f(y), f(r * math.cos(degrees * D)))


def build(count):
    source = open('deploy/bases/source_level.txt', encoding='utf8').read().replace('\r\n', '\n')
    i = source.index('[node ')
    head = source[:i]
    blocks = [b.strip('\n') for b in re.split(r'\n(?=\[(?:node|editable|connection))', source[i:])]
    half = 180.0 / count
    turns = [k * 2 * math.pi / count for k in range(count)]
    # Что расчищаем в секторе: расстояние, угол, радиус. Угол — от оси базы.
    rooms = [(BASE, 0, 17.0), (0, 0, 21.0), (BASE - 4, 13, 7.0), (BASE + 9, -14, 8.0), (BASE + 12, 15, 9.0), (BASE - 6, -9, 5.0), (BASE - 15, 5.5, 4.5), (37, -14, 5.0), (40, 0, 5.0), (17, 30, 4.0), (138.2, -14.2, 8.0)]
    if count == 2:
        rooms += [(POST, 90, 9.0), (POST, -90, 9.0), (120, 90, 30.0), (120, -90, 30.0)]
    else:
        rooms += [(POST + 14, 45, 9.0), (POST + 14, -45, 9.0), (120, 45, 30.0), (120, -45, 30.0)]
    bad = set()
    keep = {}
    subs = {}
    for b in blocks:
        n, p = name_of(b)
        if p and '/' in p and p.split('/')[0] in CONTAINERS:
            subs.setdefault(p, []).append(b)
        if p not in CONTAINERS:
            continue
        x, y, z = origin(b)
        if (p == 'Geometry' and (n == 'Ground' or n.startswith('Edge'))) or n.startswith('Cliff') or n.startswith('Skyrail'):
            keep[(p, n)] = ('all', b)
            continue
        if 'Portal' in n or n in UNIQUE or re.match(r'(LongPad|BackPad|Helicopter|Jet|Tank)', n):
            continue
        angle = math.degrees(math.atan2(x, z))
        r = math.hypot(x, z)
        d = (angle + 180) % 360 - 180
        if not -half <= d < half:
            continue
        m = re.search(r'^size = Vector3\((.*)\)', b, re.M)
        w = 0.0
        if m and p == 'Geometry':
            q = [float(t) for t in m[1].split(',')]
            w = min(q[0], q[2]) * 0.5
        lx, lz = r * math.sin(d * D), r * math.cos(d * D)
        for far, where, room in rooms:
            if math.hypot(lx - far * math.sin(where * D), lz - far * math.cos(where * D)) - w < room:
                bad.add(n if p == 'Crystals' else stem(n))
        # У шва соседних секторов крупное не ставим: половинки наложатся.
        if w and r * math.sin(min((half - abs(d)) * D, math.pi / 2)) < w + 0.6:
            bad.add(stem(n))
        keep[(p, n)] = ('turn', b)
    out = {c: [] for c in CONTAINERS}
    editable = []
    probes = 0
    for (p, n), (kind, b) in keep.items():
        if kind == 'all':
            out[p].append(b)
            continue
        if (n if p == 'Crystals' else stem(n)) in bad:
            continue
        for t in range(count):
            new = '%s_%d' % (n, t + 1)
            # Отражения считаются не больше чем в 12 комнатах: малые посты без них.
            if p == 'Buildings' and (n.startswith('Post') or probes >= 11):
                new = 'FarSide' + new
            elif p == 'Buildings' and not n.startswith('Far'):
                probes += 1
            out[p].append(turn(b, turns[t]).replace('name="%s"' % n, 'name="%s"' % new, 1))
            for u in subs.get(p + '/' + n, []):
                out[p].append(u.replace('parent="%s/%s"' % (p, n), 'parent="%s/%s"' % (p, new)))
            if '[editable path="%s/%s"]' % (p, n) in blocks:
                editable.append('[editable path="%s/%s"]' % (p, new))
    print(count, 'баз: убрано', len(bad), {c: len(v) for c, v in out.items()}, 'комнат с отражениями', probes)

    cores = ('Core', 'RedCore', 'GreenCore', 'YellowCore')[:count]
    posts = count + 1
    result = []
    for b in blocks:
        n, p = name_of(b)
        if n is None or (p and p.split('/')[0] in CONTAINERS):
            continue
        if (p in ('WaveManager', 'Session', 'Pads') and n != 'WaveSync') or n in ('BoonMenu', 'Player') or re.match(r'(Helicopter|Jet|Tank|Hoverbike|Rover|Artillery)\d', n):
            continue
        if n == 'WaveManager':
            paths = '"red_core", ' + ('"more_cores", ' if count == 4 else '') + '"posts", "core", "towers", "enemies"'
            b = '[node name="WaveManager" type="Node3D" parent="." node_paths=PackedStringArray(%s) groups=["wave_manager"]]\nscript = ExtResource("waves")\nred_core = NodePath("../Pads/RedCore")\n' % paths
            if count == 4:
                b += 'more_cores = [NodePath("../Pads/GreenCore"), NodePath("../Pads/YellowCore")]\n'
            b += 'posts = [%s]\n' % ', '.join('NodePath("../Pads/Outpost%d")' % (k + 1) for k in range(posts))
            b += 'gate = Vector2(18, %s)\ntime_limit = %s\ncore = NodePath("../Pads/Core")\ntowers = NodePath("../Pads")\narea = Rect2(-177, -177, 354, 354)\nrestart_delay = 15.0\nwave_delay = 30.0\nenemies = NodePath("../Enemies")' % (f(BASE + 3), '0.0')
        if n == 'HUD':
            result.append('[node name="Player" parent="." instance=ExtResource("player")]\n' + at(-2, BASE - 8, 0))
        if n == 'Commander':
            b = re.sub(r'position = .*', 'position = Vector3(0, 0, %s)' % f(BASE - 16), b)
        if n == 'Dressing':
            b = re.sub(r'\ncables = .*', '', b)
        if n == 'SkillsMenu':
            b += '\n\n[node name="ArmyPanel" parent="." node_paths=PackedStringArray("waves", "commander") instance=ExtResource("army")]\nwaves = NodePath("../WaveManager")\ncommander = NodePath("../Commander")'
        if n == 'Enemies':
            result.append(b)
            # Техника у каждой базы. Нос смотрит к середине карты.
            for t in range(count):
                face = f((turns[t] + math.pi) % (2 * math.pi))
                for kind, scene, x, z in (('Rover', 'rover', 13, BASE - 4), ('Hoverbike', 'v_hoverbike', -11, BASE - 6), ('Tank', 'v_tank', -26, BASE + 9), ('Helicopter', 'v_helicopter', 28, BASE + 12), ('Artillery', 'v_artillery', -34, BASE + 26)):
                    result.append('[node name="%s%d" parent="." instance=ExtResource("%s")]\n%s\nrotation = Vector3(0, %s, 0)' % (kind, t + 1, scene, at(x, z, turns[t], 0.0 if kind in ('Rover', 'Hoverbike') else 0.06), face))
            if count == 4:
                for k, where in enumerate((225, 315)):
                    result.append('[node name="Jet%d" parent="." instance=ExtResource("v_jet")]\n%s\nrotation = Vector3(0, %s, 0)' % (k + 1, polar(120, where, 0.06), f((where + 180) * D)))
            continue
        result.append(b)
        if n in CONTAINERS:
            result += out[n]
        if n == 'Field':
            for t in range(count):
                face = f((turns[t] + math.pi) % (2 * math.pi))
                for kind, x, z in (('Tank', -26, BASE + 9), ('Helicopter', 28, BASE + 12), ('Artillery', -34, BASE + 26)):
                    result.append('[node name="%s%dPad" parent="Field" instance=ExtResource("f_pad")]\n%s\nrotation = Vector3(0, %s, 0)' % (kind, t + 1, at(x, z, turns[t]), face))
            result.append('[node name="Spire" parent="Field" groups=["navigation_source"] instance=ExtResource("f_spire")]')
            wreck, giant = (90, -90) if count == 2 else (45, 135)
            result.append('[node name="Wreck" parent="Field" groups=["navigation_source"] instance=ExtResource("f_wreck")]\n%s\nrotation = Vector3(0, %s, 0)' % (polar(120, wreck), f(wreck * D)))
            result.append('[node name="Colossus" parent="Field" groups=["navigation_source"] instance=ExtResource("f_colossus")]\n%s\nrotation = Vector3(0, %s, 0)' % (polar(120, giant), f(giant * D)))
            if count == 4:
                for k, where in enumerate((225, 315)):
                    result.append('[node name="Jet%dPad" parent="Field" instance=ExtResource("f_pad")]\n%s\nrotation = Vector3(0, %s, 0)' % (k + 1, polar(120, where), f((where + 180) * D)))
        if n == 'Gadgets':
            for k, where in enumerate(SPIRE_PADS[count]):
                result.append('[node name="SpirePad%d" parent="Gadgets" instance=ExtResource("g_jump")]\n%s\nrotation = Vector3(0, %s, 0)\narc = 4.0\n\n[node name="Target" parent="Gadgets/SpirePad%d" index="3"]\nposition = Vector3(0, 16.05, -10.8)' % (k + 1, polar(17, where), f(where * D), k + 1))
            # Площадка на крушение: стоит так же, как на карте обороны.
            wreck = (90 if count == 2 else 45) * D
            dx, dz = spin(18.85, 7.14, wreck + 81 * D)
            wx, wz = 120 * math.sin(wreck), 120 * math.cos(wreck)
            result.append('[node name="WreckPad" parent="Gadgets" instance=ExtResource("g_jump")]\nposition = Vector3(%s, 0, %s)\nrotation = Vector3(0, %s, 0)\narc = 4.0\n\n[node name="Target" parent="Gadgets/WreckPad" index="3"]\nposition = Vector3(0, 8.6, -17.2073)' % (f(wx + dx), f(wz + dz), f(1.6988 + wreck + 81 * D)))
            for t in range(count):
                # От базы к середине и обратно.
                result.append('[node name="LongPad%d" parent="Gadgets" instance=ExtResource("g_jump")]\n%s\nrotation = Vector3(0, %s, 0)\narc = 9.0\n\n[node name="Target" parent="Gadgets/LongPad%d" index="3"]\nposition = Vector3(0, 0.2, %s)' % (t + 1, at(9, BASE - 15, turns[t]), f(turns[t]), t + 1, f(-(BASE - 15 - 40))))
                result.append('[node name="BackPad%d" parent="Gadgets" instance=ExtResource("g_jump")]\n%s\nrotation = Vector3(0, %s, 0)\narc = 9.0\n\n[node name="Target" parent="Gadgets/BackPad%d" index="3"]\nposition = Vector3(0, 0.2, %s)' % (t + 1, at(-9, 36, turns[t]), f((turns[t] + math.pi) % (2 * math.pi)), t + 1, f(-(BASE - 20 - 36))))
        if n == 'Pads':
            for t, core in enumerate(cores):
                result.append('[node name="%s" parent="Pads" instance=ExtResource("core")]\n%s\nrotation = Vector3(0, %s, 0)' % (core, at(0, BASE, turns[t]), f(turns[t])) + ('\nteam = %d' % t if t else ''))
            # Первая точка — наверху вышки: её берёт только герой, зато она богаче.
            result.append('[node name="Outpost1" parent="Pads" instance=ExtResource("outpost")]\nposition = Vector3(0, 16.0, 5.2)\nincome = 3.0')
            for t in range(count):
                where = turns[t] + (math.pi / 2 if count == 2 else math.pi / 4)
                result.append('[node name="Outpost%d" parent="Pads" instance=ExtResource("outpost")]\n%s' % (t + 2, at(0, POST if count == 2 else POST + 14, where)))
        if n == 'Session':
            for k in range(4):
                t = k % count
                result.append('[node name="HeroSpawn%d" type="Marker3D" parent="Session"]\n%s' % (k + 1, at(-2 + 4 * (k // count), BASE - 8, turns[t])))
    body = '\n\n'.join(result + editable) + '\n'
    ground = 'snow_ground_%s.tres' % ('four' if count == 4 else 'bases')
    head = head.replace('snow_ground_center.tres', ground)
    head = re.sub(r'\[ext_resource[^\n]*id="waves"\]', '[ext_resource type="Script" path="res://scenes/defense/bases_match.gd" id="waves"]', head)
    head = re.sub(r'\[ext_resource[^\n]*id="sync"\]', '[ext_resource type="SceneReplicationConfig" path="res://scenes/net/net_bases.tres" id="sync"]', head)
    extra = '[ext_resource type="PackedScene" path="res://scenes/vehicles/artillery.tscn" id="v_artillery"]\n[ext_resource type="PackedScene" path="res://scenes/defense/outpost.tscn" id="outpost"]\n[ext_resource type="PackedScene" path="res://scenes/defense/army_panel.tscn" id="army"]\n'
    head = head.replace('[ext_resource', extra + '[ext_resource', 1)
    for line in re.findall(r'\[ext_resource[^\n]*\n', head):
        if 'ExtResource("%s")' % re.search(r' id="([^"]*)"', line)[1] not in body + head:
            head = head.replace(line, '')
    head = re.sub(r'^\[gd_scene[^\]]*\]', '[gd_scene format=3]', head)
    target = 'four_bases_level.tscn' if count == 4 else 'two_bases_level.tscn'
    open(P + target, 'w', encoding='utf8', newline='\n').write(head + body)
    material = open('deploy/bases/source_ground.txt', encoding='utf8').read()
    material = material.replace('lanes_center.png', 'lanes_%s.png' % ('four' if count == 4 else 'bases'))
    material = re.sub(r'ring = [\d.]+', 'ring = 0.0', material)
    material = re.sub(r' uid="[^"]*"', '', material)
    material = re.sub(r'shader_parameter/area = .*', 'shader_parameter/area = Vector4(-190, -190, 380, 380)', material)
    material = re.sub(r'shader_parameter/road_end = .*', 'shader_parameter/road_end = 172.0', material)
    open(P + ground, 'w', encoding='utf8', newline='\n').write(material)
    paint_roads(count)


def segment(x, z, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz)))
    return math.hypot(x - a[0] - dx * t, z - a[1] - dz * t)


def paint_roads(count):
    """Картинка дорог: от каждой базы к середине и к точкам, кольцо у зданий."""
    side = 1024
    low, span = -190.0, 380.0
    step = math.pi / count
    post_angle = (90 if count == 2 else 45) * D
    post_far = POST if count == 2 else POST + 14
    post = (post_far * math.sin(post_angle), post_far * math.cos(post_angle))

    def value(x, z):
        r = math.hypot(x, z)
        if r > EDGE - 4:
            return 0.0
        a = (math.atan2(x, z) + step) % (2 * step) - step
        x, z = abs(r * math.sin(a)), r * math.cos(a)
        v = 1 - max(0.0, r - 21) / 3
        v = max(v, 1 - max(0.0, math.hypot(x, z - BASE) - 17) / 3, 1 - max(0.0, math.hypot(x - post[0], z - post[1]) - 7) / 3)
        v = max(v, 1 - max(0.0, segment(x, z, (0, 0), (0, BASE)) - 3.2) / 4.2)
        v = max(v, (1 - max(0.0, segment(x, z, (0, BASE), post) - 2.6) / 4.0) * 0.95)
        v = max(v, (1 - max(0.0, segment(x, z, (0, 0), post) - 2.2) / 4.0) * 0.9)
        v = max(v, (1 - max(0.0, abs(r - 70) - 2.4) / 4.0) * 0.85)
        v = max(v, (1 - max(0.0, segment(x, z, (0, BASE), (0, EDGE - 30)) - 2.0) / 3.6) * 0.8)
        return max(0.0, min(1.0, v))

    rows = bytearray()
    for j in range(side):
        rows.append(0)
        z = low + span * (j + 0.5) / side
        rows += bytes(int(255 * value(low + span * (i + 0.5) / side, z)) for i in range(side))
    chunk = lambda tag, data: struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data))
    name = 'assets/models/snow_base/textures/lanes_%s.png' % ('four' if count == 4 else 'bases')
    open(name, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', side, side, 8, 0, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(bytes(rows), 9)) + chunk(b'IEND', b''))


build(2)
build(4)
