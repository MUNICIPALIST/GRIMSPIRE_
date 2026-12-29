shader_type spatial;
// Броня носителя, воздушных врагов и ракетниц боссов: текстуры нет, всё рисуется
// по положению на самой детали. Листы, заклёпки и износ — armor.gdshaderinc.
#include "res://scenes/defense/map_style.gdshaderinc"
#include "res://scenes/enemies/armor.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 paint : source_color = vec3(0.1, 0.105, 0.115);
// Вторая краска и метка пятнами. Доля 0 — одна краска.
uniform vec3 paint_b : source_color = vec3(0.1, 0.105, 0.115);
uniform vec3 paint_c : source_color = vec3(0.4, 0.06, 0.03);
uniform float share_b : hint_range(0.0, 1.0) = 0.0;
uniform float share_c : hint_range(0.0, 1.0) = 0.0;
// Размер пятна: больше число — мельче, на метр.
uniform float splinter = 0.4;
// Ширина листа, метры. От 4 и больше стыков нет: это трубы и мелкие детали.
uniform float panel = 1.3;
uniform float wear : hint_range(0.0, 1.5) = 0.8;
uniform float dirt : hint_range(0.0, 1.5) = 0.7;

varying vec3 place;
varying vec3 facing;
varying vec3 world_point;
varying vec3 world_normal;
varying float size;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	size = max(length(MODEL_MATRIX[0].xyz), max(length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)));
}

void fragment() {
	vec3 side = abs(normalize(facing));
	vec3 p = place * size;
	float away = length(VERTEX);
	vec3 along_u;
	vec3 along_v;
	vec2 flat_point = lay_flat(p, side, along_u, along_v);
	vec3 coat = splinter_paint(p * splinter, paint, paint_b, paint_c, share_b, share_c);
	vec3 color = coat;
	float rough = 0.5 + grain_noise(flat_point * 3.0) * 0.15;
	float metal = 0.18;
	float bend = length(fwidth(facing)) / max(length(fwidth(p)), 0.0001);
	vec2 lean = wear_armor(color, rough, metal, coat, flat_point, vec2(panel, panel * 0.62), 1.0, 1.0, bend, 1.0 - side.y, world_normal.y, away, wear, dirt);
	color *= tint * grit(flat_point, away);
	rain_wet(world_point, world_normal.y, 1.0, color, rough);
	mat3 turn = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) / size;
	NORMAL = normalize(NORMAL + turn * (along_u * lean.x + along_v * lean.y));
	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = clamp(metal, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = color * (0.05 + rim * 0.12);
}
