#include "res://scenes/defense/map_style.gdshaderinc"
#ifdef RUINED
#include "res://scenes/buildings/ruin.gdshaderinc"
#endif

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Красный — тени в щелях, зелёный — шероховатость, синий — металл.
uniform sampler2D orm_texture : filter_linear_mipmap_anisotropic, repeat_enable;
// Зелёный — грязь, синий — оттенок.
uniform sampler2D mask_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 tile_size = vec2(3.0);
uniform vec3 tint : source_color = vec3(1.0);
// Сколько своего цвета остаётся у снимка.
uniform float own_color = 1.0;
uniform float metal = 1.0;
// Металл поверх снимка: для крашеных вещей.
uniform float shine = 0.0;
uniform float dirt = 0.6;
// Насколько снаружи здание перекрашивает стиль карты.
uniform float repaint_share = 0.0;
// Крашеная полоса по низу стены: цвет и высота.
uniform vec4 band = vec4(0.0);
// Через сколько метров полоса повторяется: этажи.
uniform float floor_step = 3.2;
// Из этого материала сделаны перекрытия крыши.
uniform bool is_roof = false;
// Жёлто-чёрная кайма вокруг свободного прохода.
uniform float stripes = 0.0;
// Половина ширины, высота потолка и половина глубины: внутри снега нет.
uniform vec3 room = vec3(1000.0);

varying vec3 own_point;
varying vec3 own_normal;
varying vec3 world_point;

void vertex() {
	own_point = VERTEX;
	own_normal = NORMAL;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
	if (abs(NORMAL.y) < 0.6) {
		TANGENT = abs(NORMAL.x) > abs(NORMAL.z) ? vec3(0.0, 0.0, -sign(NORMAL.x)) : vec3(sign(NORMAL.z), 0.0, 0.0);
		BINORMAL = vec3(0.0, 1.0, 0.0);
	}
#ifdef RUINED
	VERTEX = ruin_fall(VERTEX, MODEL_MATRIX);
#endif
}

void fragment() {
#ifdef RUINED
	float ruin = get_ruin(world_point);
	if (ruin > 0.5) {
		discard;
	}
#endif
	vec3 side = abs(own_normal);
	float is_wall = step(side.y, 0.6);
	vec2 place = side.y >= 0.6 ? own_point.xz : side.x > side.z ? vec2(-sign(own_normal.x) * own_point.z, -own_point.y) : vec2(sign(own_normal.z) * own_point.x, -own_point.y);
	vec2 uv = place / tile_size;
	vec3 orm = texture(orm_texture, uv).rgb;
	vec3 color = texture(albedo_texture, uv).rgb;
	color = mix(vec3(dot(color, vec3(0.3, 0.6, 0.1))), color, own_color) * tint;
	color *= grit(place, length(VERTEX));
	bool is_inside = abs(own_point.x) < room.x && abs(own_point.z) < room.z && own_point.y < room.y;
	float outside = is_inside ? 0.0 : 1.0;

	vec3 broad = texture(mask_texture, place * 0.09 + 0.3).rgb;
	vec3 fine = texture(mask_texture, place * 0.37).rgb;
	if (band.a > 0.0) {
		// Краска стёрта неровно, поверх неё тонкая линия.
		float worn = smoothstep(0.05, 0.3, fine.b * 0.6 + broad.b * 0.4);
		float level = own_point.y - floor(own_point.y / floor_step) * floor_step;
		float low = step(level, band.a);
		float line = step(abs(level - band.a - 0.06), 0.025);
		color = mix(color, color * band.rgb * 1.6, max(low, line) * is_wall * worn * (1.0 - outside));
	}
	if (stripes > 0.0) {
		vec2 edge = room.xz * 0.0 + abs(own_point.xz);
		float border = step(abs(edge.x - 4.0), 0.13);
		float hatch = step(0.5, fract((own_point.x + own_point.z) * 0.9));
		color = mix(color, mix(vec3(0.02), vec3(0.6, 0.34, 0.03), hatch), border * smoothstep(0.2, 0.5, fine.b + 0.15) * 0.9);
	}
	float far = length(VERTEX);
	float lap = 0.0;
	float puddle = 0.0;
	float is_top = float(is_roof) * outside * (1.0 - is_wall) * step(room.y, own_point.y) * step(0.0, own_normal.y);
	if (is_top > 0.5) {
		// Крыша: полосы рулонного покрытия внахлёст, у каждой свой оттенок.
		vec2 sheet = own_point.xz / vec2(1.6, 7.0);
		sheet.y += rain_hash(vec2(floor(sheet.x), 3.0)).x;
		vec3 lot = rain_hash(floor(sheet) + 11.0);
		vec2 brim = (0.5 - abs(fract(sheet) - 0.5)) * vec2(1.6, 7.0);
		lap = 1.0 - smoothstep(0.02, 0.05 + far * 0.002, min(brim.x, brim.y));
		vec3 felt = vec3(0.17, 0.175, 0.18) * mix(0.7, 1.25, lot.x) * (0.75 + 0.5 * fine.b);
		// Заплаты новые и темнее, выгоревшие места светлее.
		felt *= mix(1.0, 0.6, step(0.88, lot.y));
		felt = mix(felt, vec3(0.3, 0.295, 0.28), smoothstep(0.45, 0.75, broad.b) * 0.45);
		color = mix(color, felt * tint, 0.9);
		color *= 1.0 - lap * 0.45;
		// Вода застаивается: после неё остаются тёмные круги.
		puddle = smoothstep(0.55, 0.62, grain_noise(place * 0.3 + 3.0) * 0.7 + grain_noise(place * 1.3) * 0.3);
		color *= 1.0 - puddle * 0.35;
		// Край крыши отмечен жёлтым.
		vec2 margin = room.xz - abs(own_point.xz);
		float brink = min(margin.x, margin.y);
		float mark = step(abs(brink - 1.05), 0.07) * step(1.0, brink);
		color = mix(color, vec3(0.5, 0.33, 0.05), mark * smoothstep(0.2, 0.45, fine.b) * 0.8);
	} else if (outside > 0.5 && is_wall > 0.5) {
		// Листы обшивки ставили в разное время: оттенок немного гуляет.
		vec3 lot = rain_hash(floor(place / vec2(1.5, 3.0)) + 5.0);
		color *= mix(0.84, 1.14, lot.x);
		// Верх выгорел, низ забрызган грязью с земли.
		color *= mix(0.86, 1.1, smoothstep(0.0, room.y, own_point.y));
		float splash = 1.0 - smoothstep(0.1, 1.3, own_point.y - fine.g * 0.9);
		color = mix(color, color * 0.35 + vec3(0.035, 0.028, 0.02), splash * 0.55 * dirt);
	} else if (is_wall < 0.5 && own_normal.y > 0.5) {
		// Полы: протоптано посередине, вокруг натёкшие пятна и чёрные следы колёс.
		float cloudy = grain_noise(place * 0.55 + 7.0) * 0.6 + grain_noise(place * 1.9) * 0.28 + grain_noise(place * 6.0) * 0.12;
		float stain = smoothstep(0.52, 0.72, cloudy);
		color *= 1.0 - stain * 0.4 * dirt;
		float scuff = smoothstep(0.66, 0.85, grain_noise(vec2(place.x * 0.35 + place.y * 0.1, place.y * 3.5 - place.x)) * (0.55 + 0.6 * grain_noise(place * 0.4 + 30.0)));
		color *= 1.0 - scuff * 0.3 * dirt;
	} else if (is_wall > 0.5) {
		// Плинтус обит ногами и тележками.
		float kick = 1.0 - smoothstep(0.16, 0.19, own_point.y);
		color *= 1.0 - kick * 0.55 * step(0.0, own_point.y);
	}
	// Крупные пятна прячут повторы, у пола и по углам грязнее.
	color *= mix(1.0, 0.7 + 0.6 * broad.b, 0.55);
	float streak = smoothstep(0.35, 0.85, texture(mask_texture, vec2(place.x * 0.5, place.y * 0.05)).g) * is_wall;
	float foot = smoothstep(0.6, 0.0, own_point.y + (fine.g - 0.4) * 0.5) * is_wall;
	float grime = clamp(broad.g * 0.5 + streak * (0.4 + outside * 0.5) + foot * 0.5, 0.0, 1.0) * dirt;
	color = mix(color, color * vec3(0.42, 0.38, 0.34), grime);
	float metallic = max(orm.b * metal, shine);
	float rough = clamp(orm.g + grime * 0.25 + (broad.b - 0.5) * 0.15, 0.08, 1.0);
	metallic *= 1.0 - is_top * 0.9;
	rough = mix(rough, 0.88 - puddle * 0.25, is_top);

	float part = style_part(world_point.xz);
	vec4 repaint = mix(style_paint_a, style_paint_b, part);
	float light = dot(color, vec3(0.3, 0.6, 0.1));
	color = mix(color, repaint.rgb * (0.25 + light * 1.7), repaint.a * repaint_share * outside * (1.0 - is_top));
	vec4 cover_look = mix(style_cover_a, style_cover_b, part);
	float uneven = texture(snow_normal, world_point.xz * 0.23).x;
	float cap = smoothstep(0.62, 0.8, own_normal.y + (uneven - 0.5) * 0.7 - (1.0 - cover_look.a) * 0.6) * outside;
	float bank = smoothstep(0.08, -0.04, own_point.y - (broad.b - 0.3) * 0.5) * is_wall * outside * smoothstep(0.05, 0.5, cover_look.a);
	float cover = max(cap, bank);

	rain_wet(world_point, own_normal.y, outside, color, rough);
	vec3 mound = vec3(0.8, 0.86, 0.95) * cover_look.rgb;
	if (cover > 0.01 && mix(style_extra_a.g, style_extra_b.g, part) < 0.5) {
		mound = style_ledge(world_point.xz, part);
	}
	ALBEDO = mix(color, mound, cover);
	METALLIC = metallic * (1.0 - cover);
	ROUGHNESS = mix(rough, 0.8, cover);
	SPECULAR = 0.45;
	AO = mix(orm.r, 1.0, cover);
	AO_LIGHT_AFFECT = 0.4;
	NORMAL_MAP = mix(texture(normal_texture, uv).rgb, texture(snow_normal, world_point.xz * 0.4).rgb, cover);
	NORMAL_MAP_DEPTH = 1.2;
	EMISSION = style_rim(world_point.xz) * outside;
#ifdef RUINED
	// Светлый излом бетона по самому краю дыры, дальше копоть. Изнанка стены — сплошной излом.
	float burnt = FRONT_FACING ? smoothstep(0.08, 0.42, ruin) : 1.0;
	float grain = ruin_noise(world_point * 14.0);
	float broken = FRONT_FACING ? smoothstep(0.36, 0.43, ruin) : 1.0;
	vec3 core = vec3(0.34, 0.325, 0.3) * (0.55 + grain * 0.7);
	ALBEDO = mix(mix(ALBEDO, vec3(0.12, 0.11, 0.1) * (0.35 + grain * 1.1), burnt * 0.8), core, broken);
	ROUGHNESS = mix(ROUGHNESS, 0.95, burnt);
	METALLIC *= 1.0 - burnt;
	EMISSION *= 1.0 - burnt;
#endif
}
