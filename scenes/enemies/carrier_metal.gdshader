shader_type spatial;
// Броня носителя: текстуры нет, всё рисуется по положению на самой детали.
// Стыки листов, сколы до голого металла, потёки, грязь в низинах и пыль сверху.
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 paint : source_color = vec3(0.1, 0.105, 0.115);
uniform vec3 bare : source_color = vec3(0.42, 0.4, 0.38);
uniform float panel = 1.3;
uniform float wear : hint_range(0.0, 1.5) = 0.8;

varying vec3 place;
varying vec3 facing;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float fbm(vec3 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 3.1) * 0.3 + noise(p * 4.3 + 7.7) * 0.2;
}

void vertex() {
	place = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec3 side = abs(normalize(facing));
	// Листы брони: сетка на той плоскости, куда смотрит грань.
	vec2 sheet = side.y > 0.6 ? place.xz : (side.x > 0.6 ? place.zy : place.xy);
	vec2 cell = sheet / panel;
	vec2 line = abs(fract(cell) - 0.5);
	float seam = smoothstep(0.485, 0.497, max(line.x, line.y));
	// Каждый лист чуть своего оттенка.
	float shade = hash(vec3(floor(cell), floor(side.x * 2.0 + side.y * 4.0)));
	float rough_noise = fbm(place * 3.0);
	float chips = smoothstep(0.68 - wear * 0.08, 0.76, fbm(place * 11.0 + 11.0)) * smoothstep(0.45, 0.7, noise(place * 1.3 + 4.0));
	// У стыков краска облезает сильнее.
	chips = max(chips, smoothstep(0.42, 0.49, max(line.x, line.y)) * smoothstep(0.5, 0.75, noise(place * 9.0)) * wear);
	// Потёки вниз по бортам.
	float streak = smoothstep(0.55, 0.9, noise(vec3(sheet.x * 5.0, place.y * 0.5, 2.0))) * (1.0 - side.y) * 0.5;
	vec3 base = paint * (0.75 + shade * 0.5) * (0.8 + rough_noise * 0.4);
	base = mix(base, base * 0.45, streak * wear);
	base = mix(base, bare, chips * 0.85);
	// Пыль ложится на то, что смотрит вверх.
	float dust = smoothstep(0.5, 1.0, normalize(facing).y) * smoothstep(0.3, 0.7, fbm(place * 1.7 + 20.0)) * 0.5;
	base = mix(base, vec3(0.3, 0.27, 0.23), dust * wear);
	ALBEDO = mix(base, vec3(0.012), seam) * tint;
	METALLIC = mix(0.55, 1.0, chips) * (1.0 - dust);
	ROUGHNESS = clamp(mix(0.5 + rough_noise * 0.25, 0.3, chips) + dust * 0.4, 0.05, 1.0);
}
