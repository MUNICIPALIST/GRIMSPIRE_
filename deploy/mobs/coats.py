"""Броня рядовых врагов: пишет assets/models/monsters/*_metal.tres на шейдере boss_armor.gdshader.
Картинки прежние, запечённые. Запуск из корня проекта: python deploy/mobs/coats.py
У каждого вида свои краски, чтобы врага узнавали издали. Зеркальщика здесь нет: он хромовый."""
import os

FLAT = (9.0, 9.0)   # лист больше 4 м — без стыков и заклёпок: мелким врагам они не по росту
# имя: основная краска, вторая, метка, доля второй, доля метки, размер пятна, лист обшивки, износ, грязь
COATS = {
    'spider':  ((.40, .41, .38), (.15, .155, .16), (.50, .30, .05), .40, .08, 7, FLAT, .9, .8),
    'scarab':  ((.56, .36, .14), (.17, .14, .11), (.62, .55, .42), .42, .08, 7, FLAT, .9, .7),
    'drone':   ((.60, .61, .63), (.20, .21, .24), (.52, .08, .04), .34, .10, 7, FLAT, .7, .4),
    'trooper': ((.50, .51, .48), (.20, .21, .20), (.46, .09, .05), .42, .06, 9, FLAT, .8, .8),
    'sniper':  ((.52, .46, .33), (.24, .21, .16), (.12, .13, .12), .42, .14, 8, FLAT, .7, .9),
    'phantom': ((.17, .165, .20), (.08, .08, .10), (.34, .16, .55), .45, .07, 8, FLAT, .5, .3),
    'oracle':  ((.74, .73, .70), (.34, .30, .42), (.55, .40, .12), .30, .09, 6, FLAT, .5, .4),
    'reaper':  ((.22, .22, .24), (.10, .10, .11), (.50, .05, .03), .40, .10, 7, FLAT, .9, .6),
    'charger': ((.50, .34, .20), (.17, .16, .155), (.60, .46, .08), .40, .10, 5, (.75, .5), 1.1, .9),
    'ravager': ((.46, .18, .10), (.15, .14, .14), (.58, .50, .38), .40, .08, 5, (.8, .5), 1.1, .9),
    'strider': ((.44, .47, .42), (.19, .20, .20), (.52, .24, .05), .38, .08, 4, (.9, .6), .9, .9),
    'siege':   ((.43, .42, .32), (.19, .19, .16), (.55, .42, .07), .40, .08, 4, (.9, .55), 1., 1.),
    'jammer':  ((.33, .37, .43), (.14, .15, .18), (.10, .42, .50), .38, .09, 5, (.7, .5), .8, .7),
    'mender':  ((.66, .67, .62), (.26, .30, .27), (.10, .44, .20), .30, .10, 5, (.7, .5), .7, .7),
    'surgeon': ((.72, .73, .70), (.24, .27, .26), (.08, .46, .18), .28, .10, 5, (.8, .55), .7, .6),
    'bastion': ((.36, .42, .50), (.15, .17, .21), (.60, .60, .56), .38, .08, 4, (.95, .6), .9, .7),
    'breaker': ((.54, .28, .11), (.14, .135, .135), (.62, .50, .10), .40, .10, 5, (.85, .55), 1.1, .8),
}
ROOT = 'res://assets/models/monsters/'

for name, (a, b, c, part_b, part_c, splinter, sheet, wear, dirt) in COATS.items():
    lines = ['[gd_resource type="ShaderMaterial" format=3]', '',
             '[ext_resource type="Shader" path="res://scenes/enemies/boss_armor.gdshader" id="1"]']
    for i, kind in enumerate(('albedo', 'orm', 'normal')):
        lines.append(f'[ext_resource type="Texture2D" path="{ROOT}{name}_{kind}.jpg" id="{i + 2}"]')
    lines += ['', '[resource]', 'shader = ExtResource("1")']
    for i, kind in enumerate(('albedo', 'orm', 'normal')):
        lines.append(f'shader_parameter/{kind}_texture = ExtResource("{i + 2}")')
    for key, coat in (('coat_a', a), ('coat_b', b), ('coat_c', c)):
        lines.append(f'shader_parameter/{key} = Color({coat[0]}, {coat[1]}, {coat[2]}, 1)')
    lines += [f'shader_parameter/share_b = {part_b}', f'shader_parameter/share_c = {part_c}',
              f'shader_parameter/splinter = {float(splinter)}', f'shader_parameter/sheet = Vector2({sheet[0]}, {sheet[1]})',
              f'shader_parameter/wear = {float(wear)}', f'shader_parameter/dirt = {float(dirt)}', '']
    with open(os.path.join('assets', 'models', 'monsters', name + '_metal.tres'), 'w', encoding='utf8', newline='\n') as out:
        out.write('\n'.join(lines))
print('готово:', len(COATS))
