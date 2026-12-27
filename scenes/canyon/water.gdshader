// Вода плотины. mode 0 — падающая струя, 1 — пена внизу, 2 — озеро.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
#include "res://scenes/defense/map_style.gdshaderinc"

uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int mode = 0;
uniform float speed = 1.0;

varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.103));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.1 + 3.7) * 0.28 + noise(p * 4.3 + 9.1) * 0.17;
}

void fragment() {
	if (mode == 2) {
		// Озеро: слои ряби разного размера, тёмная глубина и светлый отблеск неба вдали.
		vec2 p = world_point.xz * 0.11;
		vec3 wave = texture(wave_normal, p + TIME * vec2(0.012, 0.008)).xyz + texture(wave_normal, p * 2.7 - TIME * vec2(0.02, -0.013)).xyz - 1.0;
		wave += (texture(wave_normal, p * 7.3 + TIME * vec2(-0.03, 0.04)).xyz - 0.5) * 0.5;
		vec3 normal = normalize(vec3(wave.x * 0.3, 1.0, wave.y * 0.3));
		NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
		float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		float patch_of = fbm(world_point.xz * 0.03 + TIME * 0.01);
		vec3 deep = mix(vec3(0.008, 0.035, 0.045), vec3(0.02, 0.08, 0.075), patch_of);
		ALBEDO = mix(deep, vec3(0.16, 0.26, 0.3), glance * 0.7);
		// Редкие барашки там, где ветер гонит рябь.
		float crest = smoothstep(0.66, 0.8, fbm(world_point.xz * 0.35 + wave.xy * 0.6 + TIME * vec2(0.05, 0.03))) * smoothstep(0.5, 0.7, patch_of);
		ALBEDO = mix(ALBEDO, vec3(0.75, 0.82, 0.84), crest * 0.3);
		ROUGHNESS = 0.05 + crest * 0.3;
		SPECULAR = 0.7;
		METALLIC = 0.15;
	} else if (mode == 0) {
		// Струя падает вниз. Рисунок привязан к высоте в мире, а не к развёртке:
		// с развёрткой вода на части водосбросов текла вверх.
		float across = world_point.x * 0.9 + world_point.z * 0.25;
		float fall = world_point.y + TIME * 9.0 * speed;
		// Вдоль падения рисунок вытянут в длинные пряди, поперёк он мелкий.
		float strands = fbm(vec2(across * 6.0, fall * 0.06));
		float lumps = fbm(vec2(across * 2.6, fall * 0.2 + 4.0));
		float spray = noise(vec2(across * 14.0, fall * 0.45));
		float foam = smoothstep(0.38, 0.72, strands * 0.55 + lumps * 0.35 + spray * 0.2);
		vec3 body = mix(vec3(0.16, 0.34, 0.42), vec3(0.42, 0.6, 0.66), lumps);
		ALBEDO = mix(body, vec3(0.95, 0.98, 1.0), foam);
		ALPHA = clamp(0.7 + foam * 0.3, 0.0, 1.0);
		ROUGHNESS = mix(0.15, 0.7, foam);
		SPECULAR = 0.5;
		BACKLIGHT = vec3(0.2, 0.26, 0.28);
	} else {
		// Пена у подножия кипит: два слоя ползут навстречу друг другу.
		vec2 q = world_point.xz * 0.6;
		float foam = smoothstep(0.35, 0.7, fbm(q + TIME * vec2(0.5, 0.3)) * 0.6 + fbm(q * 2.3 - TIME * vec2(0.4, 0.7)) * 0.55);
		ALBEDO = mix(vec3(0.2, 0.36, 0.42), vec3(0.93, 0.97, 0.99), foam);
		ALPHA = clamp(0.55 + foam * 0.45, 0.0, 1.0);
		ROUGHNESS = 0.4;
		SPECULAR = 0.5;
		BACKLIGHT = vec3(0.15, 0.2, 0.22);
	}
}
