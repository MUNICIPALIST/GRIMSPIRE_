shader_type spatial;
// Воронка от ядерного заряда: выжженная земля, стекло в середине, раскалённые
// трещины, которые остывают, лучи выброшенного грунта и пепел по краю.
// kind 0 — плоский след на земле, 1 — вал земли по краю (у него своя высота).
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float seed = 0.0;
uniform float heat = 1.0;
uniform float fade = 1.0;
uniform float grow = 1.0;
uniform float kind = 0.0;
// Во сколько раз вал растянут: у малых воронок он один на всех и лепится единичным.
uniform float rim_size = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float size = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise(p) * size;
		p = p * 2.03 + vec2(17.0, 9.0);
		size *= 0.5;
	}
	return sum;
}

// Расстояние до границы ячейки: из него получаются трещины.
float cracks(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 shift = vec2(float(x), float(y));
			vec2 point = shift + vec2(hash(cell + shift), hash(cell + shift + 31.0)) - local;
			float d = dot(point, point);
			if (d < first) {
				second = first;
				first = d;
			} else if (d < second) {
				second = d;
			}
		}
	}
	return sqrt(second) - sqrt(first);
}

varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x);
	float rough = fbm(p * 5.0);
	float fine = fbm(p * 26.0);
	if (kind > 0.5) {
		// Вал: комья горелой земли, сверху светлее от пепла.
		float lumps = fbm(place.xz * rim_size * 1.6) * 0.6 + fine * 0.4;
		ALBEDO = mix(vec3(0.02, 0.018, 0.016), vec3(0.085, 0.075, 0.065), lumps * smoothstep(0.0, 0.7 / rim_size, place.y));
		ROUGHNESS = 0.95;
		float glow = smoothstep(0.62, 0.9, fbm(place.xz * rim_size * 3.0 + 4.0)) * heat;
		EMISSION = vec3(1.0, 0.32, 0.05) * glow * 1.6;
		ALPHA = fade * smoothstep(0.0, 0.25, grow);
	} else {
		float edge = 1.0 + (fbm(vec2(angle * 2.0, seed)) - 0.5) * 0.35;
		float r = length(p) / (edge * max(grow, 0.02));
		// Лучи выброшенного грунта расходятся от середины.
		float streaks = pow(fbm(vec2(angle * 9.0, r * 1.5 + seed)), 2.2) * smoothstep(1.0, 0.3, r) * smoothstep(0.2, 0.42, r);
		float scorch = smoothstep(1.0, 0.72, r + (rough - 0.5) * 0.35);
		float pit = smoothstep(0.34, 0.2, r + (rough - 0.5) * 0.08);
		float glass = smoothstep(0.2, 0.1, r);
		float lines = smoothstep(0.09, 0.0, cracks(p * 13.0 + rough * 1.5));
		float wide = smoothstep(0.06, 0.0, cracks(p * 5.0 + 3.0));
		float cracked = max(lines * smoothstep(0.55, 0.15, r), wide * smoothstep(0.75, 0.2, r));
		vec3 ash = mix(vec3(0.035, 0.032, 0.03), vec3(0.085, 0.078, 0.07), fine);
		vec3 burnt = mix(vec3(0.018, 0.016, 0.015), vec3(0.006), pit);
		vec3 color = mix(ash, burnt, smoothstep(0.85, 0.5, r));
		color = mix(color, vec3(0.012, 0.014, 0.016), glass * 0.8);
		color = mix(color, vec3(0.008), cracked * 0.8);
		color += vec3(0.07, 0.062, 0.055) * streaks;
		ALBEDO = color;
		// Оплавленная середина чуть глаже золы, но без зеркала: небо в ней давало белое пятно.
		ROUGHNESS = mix(0.97, 0.8, glass);
		SPECULAR = 0.12;
		// Ложная глубина: склон воронки темнее к середине.
		color *= 1.0 - 0.45 * smoothstep(0.42, 0.22, r) * (1.0 - glass * 0.5);
		ALBEDO = color;
		// Жар: трещины светятся дольше всего, середина остывает первой до тёмного стекла.
		float pulse = 0.75 + 0.25 * sin(TIME * 2.3 + rough * 20.0);
		float hot = cracked * smoothstep(0.0, 0.35, heat) * pulse;
		float bed = smoothstep(0.5, 0.0, r) * smoothstep(0.35, 1.0, heat);
		float sparks = smoothstep(0.83, 0.9, noise(p * 60.0 + floor(TIME * 3.0))) * smoothstep(0.9, 0.3, r) * heat;
		EMISSION = (vec3(1.0, 0.36, 0.06) * hot * 3.2 + vec3(1.0, 0.55, 0.18) * bed * 2.4 + vec3(1.0, 0.5, 0.1) * sparks * 1.5) * fade;
		ALPHA = clamp(scorch * 0.97 + streaks * 0.7, 0.0, 0.97) * fade;
	}
}
