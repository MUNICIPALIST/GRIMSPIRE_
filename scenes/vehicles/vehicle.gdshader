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
	vec3 color = texture(albedo_texture, UV).rgb * tint;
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
