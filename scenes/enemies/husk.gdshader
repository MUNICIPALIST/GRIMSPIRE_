shader_type spatial;
render_mode blend_mix, cull_back;
// Копоть и тлеющие трещины поверх брони погибшего босса.

uniform float heat = 1.0;
uniform float gone = 0.0;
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
	// Тлеют только отдельные очаги, а не вся броня.
	float spot = smoothstep(0.52, 0.7, cloud(place * 0.35 + 3.0));
	float crack = smoothstep(0.02, 0.0, abs(cloud(place * 1.6 + 9.0) - 0.5)) * spot;
	float pulse = 0.65 + 0.35 * sin(TIME * 1.7 + soot * 24.0);
	ALBEDO = mix(vec3(0.012), vec3(0.06, 0.052, 0.045), soot);
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
	SPECULAR = 0.1;
	EMISSION = vec3(1.0, 0.3, 0.05) * crack * heat * pulse * 2.2;
	ALPHA = clamp(0.72 + soot * 0.4 + crack * heat, 0.0, 0.96) * (1.0 - gone);
}
