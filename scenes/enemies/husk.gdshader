shader_type spatial;
render_mode blend_mix, cull_back;
// Копоть и тлеющие трещины поверх брони погибшего босса.

uniform float heat = 1.0;
uniform float gone = 0.0;
// Насколько сильнее обгорел: у боссов краска светлая, копоти нужно больше.
uniform float burnt = 0.0;
varying vec3 place;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float cloud(vec3 p) {
	return noise(p) * 0.55 + noise(p * 2.3) * 0.3 + noise(p * 5.1) * 0.15;
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float soot = cloud(place * 0.8);
	// Копоть лежит пятнами: между ними видна сама броня с её швами и краской.
	float patch = smoothstep(0.38 - burnt * 0.3, 0.66 - burnt * 0.3, cloud(place * 0.22 + 5.0) * 0.6 + soot * 0.4);
	// Тлеют только отдельные очаги, а не вся броня.
	float spot = smoothstep(0.52, 0.7, cloud(place * 0.35 + 3.0));
	float crack = smoothstep(0.02, 0.0, abs(cloud(place * 1.6 + 9.0) - 0.5)) * spot;
	float pulse = 0.65 + 0.35 * sin(TIME * 1.7 + soot * 24.0);
	// Мелкая сажа и потёки, чтобы пятно не было ровным.
	float grain = noise(place * 14.0);
	float streak = noise(vec3(place.x * 6.0, place.y * 0.7, place.z * 6.0));
	ALBEDO = mix(vec3(0.01), vec3(0.075, 0.062, 0.05), soot * 0.6 + grain * 0.4) * (0.75 + 0.5 * streak);
	ROUGHNESS = mix(0.7, 0.98, grain);
	METALLIC = 0.0;
	SPECULAR = 0.15;
	EMISSION = vec3(1.0, 0.3, 0.05) * crack * heat * pulse * 2.2;
	ALPHA = clamp(mix(0.22 + burnt, 0.9, patch) + streak * 0.12 + crack * heat, 0.0, 0.95) * (1.0 - gone);
}
