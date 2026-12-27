shader_type spatial;
// Клубы ядерного гриба: поверхность вся в буграх, как цветная капуста. Сначала она
// раскалена целиком, потом огонь остаётся только в складках между клубами и гаснет.
// Свет считаем сами (unshaded): в тумане и под ярким небом освещённый дым выцветал в ровное пятно.
render_mode blend_mix, cull_back, depth_draw_always, shadows_disabled, unshaded, fog_disabled;

// 1 — огонь, 0 — остывший дым.
uniform float heat = 1.0;
uniform float fade = 1.0;
// Скорость, с которой клубы ползут вверх по поверхности.
uniform float roll = 0.25;
// Высота бугров и их размер.
uniform float bumps = 0.22;
uniform float grain = 3.0;

varying vec3 place;
varying float puff;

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

// Круглые клубы: у обычного шума срезаем середину, получаются бугры с острыми складками.
float billow(vec3 p) {
	return 1.0 - abs(noise(p) * 2.0 - 1.0);
}

void vertex() {
	place = VERTEX * grain + vec3(0.0, -TIME * roll, 0.0);
	puff = billow(place) * 0.65 + billow(place * 2.1 + 7.3) * 0.35;
	VERTEX += NORMAL * (puff - 0.35) * bumps;
}

void fragment() {
	float fine = billow(place * 4.3 + 2.1) * 0.6 + billow(place * 9.1 + 5.7) * 0.4;
	float body = clamp(puff * 0.72 + fine * 0.34, 0.0, 1.0);
	// Свет сверху рисуем сами: низ клубов тёмный, верх светлый, складки почти чёрные.
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float top = dot(normalize(NORMAL), up) * 0.5 + 0.5;
	float shade = mix(0.3, 1.0, top) * mix(0.35, 1.0, smoothstep(0.15, 0.75, body));
	vec3 smoke = mix(vec3(0.05, 0.042, 0.038), vec3(0.3, 0.27, 0.25), body) * shade;
	vec3 fire = mix(vec3(1.0, 0.2, 0.02), vec3(1.0, 0.8, 0.4), body * heat + heat * 0.3);
	// Порог огня уходит в складки: чем холоднее, тем глубже он прячется.
	float limit = mix(0.95, -0.3, heat);
	float hot = smoothstep(limit, limit + 0.3, 1.0 - body);
	// Огонь изнутри подсвечивает дым вокруг складок.
	vec3 lit = smoke * 0.6 + vec3(0.5, 0.16, 0.03) * heat * (1.0 - body) * 0.8;
	ALBEDO = mix(lit, fire * (1.5 + heat * 7.0), hot);
	// Край почти не тает: гриб плотный, сквозь него не видно (просьба «поднять альфу»).
	float edge = mix(0.75, 1.0, smoothstep(0.0, 0.14, abs(dot(normalize(NORMAL), normalize(VIEW)))));
	// Пока гриб не тает, он плотный. Тает он клочьями: сначала пропадают тонкие места.
	float thin = smoothstep(1.0 - fade * 1.3, 1.0 - fade * 1.3 + 0.25, body + 0.4);
	ALPHA = clamp(mix(thin * edge, 1.0, smoothstep(0.9, 1.0, fade)), 0.0, 1.0);
}
