// Краска техники: к запечённым текстурам добавляет сколы до голого металла,
// грязь в щелях, пыль сверху, мелкое зерно вблизи и мокрый блеск под дождём.
// Рисунок привязан к самой детали, поэтому едет вместе с машиной.
shader_type spatial;
#include "res://scenes/defense/map_style.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_texture : filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
// Оттенок: вражеская техника темнее и рыжее своей.
uniform vec3 tint : source_color = vec3(1.0);
// Насколько машина потрёпана: сколы и царапины.
uniform float wear : hint_range(0.0, 1.5) = 0.8;
// Грязь в щелях и пыль на верхних листах.
uniform float dirt : hint_range(0.0, 1.5) = 0.8;
// Камуфляж: три краски пятнами поверх светлой заводской. 0 — заводская краска как есть.
uniform float camo : hint_range(0.0, 1.0) = 0.0;
uniform vec3 camo_a : source_color = vec3(0.2, 0.23, 0.15);
uniform vec3 camo_b : source_color = vec3(0.11, 0.13, 0.1);
uniform vec3 camo_c : source_color = vec3(0.05, 0.05, 0.05);
// Размер пятен: больше число — мельче пятна.
uniform float camo_scale = 0.55;
// Что считать крашеным листом: от какой яркости, до какой цветности, и какая яркость — «обычная».
// У вражеской техники пороги шире: она перекрашивается целиком, а не только по серой краске.
uniform float coat_from = 0.085;
uniform float coat_vivid = 0.4;
uniform float coat_bright = 0.2;
// Яркие заводские метки (жёлтые полосы) приглушаются до этого цвета.
uniform vec3 mark : source_color = vec3(0.55, 0.3, 0.06);

varying vec3 own_point;
varying vec3 world_point;
varying vec3 world_normal;

void vertex() {
	own_point = VERTEX;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// Шум по трём сторонам детали: швов на углах не видно.
float body_noise(vec3 p, vec3 n) {
	vec3 w = abs(n);
	w /= w.x + w.y + w.z;
	return grain_noise(p.yz) * w.x + grain_noise(p.xz) * w.y + grain_noise(p.xy) * w.z;
}

void fragment() {
	vec3 color = texture(albedo_texture, UV).rgb;
	if (camo > 0.0) {
		float bright = dot(color, vec3(0.299, 0.587, 0.114));
		float high = max(color.r, max(color.g, color.b));
		float vivid = (high - min(color.r, min(color.g, color.b))) / max(high, 0.001);
		// Крашеный лист — светлый и почти серый. Тёмные узлы, резина и стекло остаются как были.
		float coat = smoothstep(coat_from, coat_from * 1.53, bright) * (1.0 - smoothstep(coat_vivid, coat_vivid + 0.2, vivid));
		vec3 n0 = normalize(cross(dFdx(own_point), dFdy(own_point)));
		float blob = body_noise(own_point * camo_scale + 3.7, n0) * 0.75 + body_noise(own_point * camo_scale * 2.7 + 11.0, n0) * 0.25;
		float edge = 0.012;
		vec3 pattern = mix(camo_a, camo_b, smoothstep(0.5 - edge, 0.5 + edge, blob));
		pattern = mix(pattern, camo_c, smoothstep(0.63 - edge, 0.63 + edge, blob));
		// Запечённые тени и стыки листов остаются: краска умножается на прежнюю яркость.
		color = mix(color, pattern * clamp(bright / coat_bright, 0.3, 1.3), coat * camo);
		color = mix(color, mark * bright * 1.4, smoothstep(0.55, 0.75, vivid) * smoothstep(0.2, 0.4, bright) * camo);
	}
	color *= tint;
	vec3 orm = texture(orm_texture, UV).rgb;
	float away = length(VERTEX);
	float rough = orm.g;
	float metal = orm.b;
	vec3 flat_normal = normalize(cross(dFdx(own_point), dFdy(own_point)));

	// Сколы: пятна голого металла, чаще там, где и так темно от углов и стыков.
	float patches = body_noise(own_point * 9.0, flat_normal);
	float specks = body_noise(own_point * 41.0, flat_normal);
	float chip = smoothstep(0.7, 0.76, patches * 0.5 + specks * 0.5 + (1.0 - orm.r) * 0.3) * wear;
	chip = clamp(chip, 0.0, 1.0);
	color = mix(color, vec3(0.2, 0.195, 0.19), chip * 0.8);
	rough = mix(rough, 0.32, chip);
	metal = mix(metal, 0.92, chip);

	// Царапины вдоль корпуса.
	float scratch = smoothstep(0.9, 0.99, grain_noise(vec2(own_point.x * 1.3 + own_point.z, own_point.y * 60.0 + own_point.z * 22.0))) * smoothstep(0.45, 0.7, patches) * wear;
	color = mix(color, color * 1.25 + 0.02, scratch * 0.35);
	rough = mix(rough, 0.4, scratch * 0.5);

	// Грязь: в щелях её много, на ровных листах — разводы.
	float stains = body_noise(own_point * 1.3 + 7.0, flat_normal);
	float grime = clamp(((1.0 - orm.r) * 1.6 + smoothstep(0.45, 0.8, stains) * 0.45) * dirt, 0.0, 0.85);
	vec3 soil = mix(vec3(0.16, 0.14, 0.11), style_ground_a.rgb * 0.7, 0.5);
	color = mix(color, soil, grime * 0.6 * (1.0 - chip));
	rough = mix(rough, 0.95, grime * 0.8);
	metal *= 1.0 - grime * 0.7;

	// Пыль на том, что смотрит вверх.
	float top = smoothstep(0.55, 0.95, world_normal.y) * dirt * (0.35 + 0.3 * stains);
	color = mix(color, style_ground_a.rgb * 0.9 + 0.05, top * 0.35);
	rough = mix(rough, 0.9, top * 0.6);

	// Зерно вблизи: металл в метре от глаз не выглядит размытым.
	color *= grit(own_point.xz + own_point.yy * 0.7, away);

	rain_wet(world_point, world_normal.y, 1.0, color, rough);
	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = clamp(metal, 0.0, 1.0);
	AO = orm.r;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
}
