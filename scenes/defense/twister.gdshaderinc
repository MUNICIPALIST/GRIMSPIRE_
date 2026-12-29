// Общая часть смерча: шум, качание столба и цвет стенки.
uniform vec4 dark : source_color = vec4(0.17, 0.165, 0.17, 1.0);
uniform vec4 light : source_color = vec4(0.62, 0.61, 0.6, 1.0);
uniform vec4 dirt : source_color = vec4(0.21, 0.17, 0.13, 1.0);
uniform float spin = 1.0;
uniform float power = 1.0;
uniform float sway = 1.0;
// Плотность слоя: у ядра 1, у наружных клочьев меньше.
uniform float density = 1.0;
uniform float twist = 5.0;
// С какой высоты слой тает (доля высоты).
uniform float fade_from = 0.93;
// 1 — слой у земли: весь цвета пыли.
uniform float ground = 0.0;
uniform vec3 sun = vec3(0.45, 0.7, 0.35);
// Вспышка молнии внутри столба: от 0 до 1, и на какой высоте (доля).
uniform float flash = 0.0;
uniform float flash_height = 0.5;
// Самая большая плотность слоя: наружные клочья остаются полупрозрачными.
uniform float top_alpha = 1.0;

float tw_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float tw_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(tw_hash(i), tw_hash(i + vec3(1, 0, 0)), f.x), mix(tw_hash(i + vec3(0, 1, 0)), tw_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(tw_hash(i + vec3(0, 0, 1)), tw_hash(i + vec3(1, 0, 1)), f.x), mix(tw_hash(i + vec3(0, 1, 1)), tw_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float tw_fbm(vec3 p) {
	float sum = 0.0;
	float size = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += tw_noise(p) * size;
		p = p * 2.03 + vec3(3.1, 1.7, 5.3);
		size *= 0.5;
	}
	return sum / 0.9375;
}

// Столб изгибается, как хобот: у земли стоит на месте, выше уходит в сторону.
vec2 tw_sway(float h, float time) {
	float reach = h * (1.25 - 0.45 * h);
	vec2 slow = vec2(sin(time * 0.42 + h * 2.6), cos(time * 0.35 + h * 2.1)) * 8.0;
	vec2 quick = vec2(sin(time * 1.6 + h * 8.0), cos(time * 1.4 + h * 7.0)) * 0.9;
	return (slow + quick) * reach * sway;
}

// Бугры на стенке: силуэт столба клубится, а не идёт ровной линией.
uniform float bump = 1.5;
float tw_bump(vec2 uv, float time) {
	float angle = uv.x * 6.2831853 + uv.y * twist - time * spin * (1.9 - uv.y * 1.1);
	float lump = tw_fbm(vec3(cos(angle) * 1.6, uv.y * 7.0 - time * 0.45, sin(angle) * 1.6));
	return (lump - 0.45) * bump * (0.6 + uv.y * 4.0);
}

// Цвет и плотность стенки. face — насколько стенка повёрнута к камере (0 — край силуэта).
vec4 tw_wall(vec2 uv, float face, vec3 world_normal, float time) {
	float h = uv.y;
	float angle = uv.x * 6.2831853 + h * twist - time * spin * (1.9 - h * 1.1);
	vec3 p = vec3(cos(angle) * 2.6, h * 9.0 - time * 0.55, sin(angle) * 2.6);
	float big = tw_fbm(p);
	float fine = tw_fbm(p * 3.3 + vec3(7.0));
	// Длинные струи вдоль закрутки.
	float streak = tw_noise(vec3(cos(angle) * 4.0, h * 6.0 - time * 0.9, sin(angle) * 4.0));
	float cloud = big * 0.55 + fine * 0.25 + streak * 0.2;
	float body = smoothstep(0.0, 0.6, face);
	// В середине слой плотный, к краю силуэта остаются только клочья.
	float alpha = clamp((cloud - (0.85 - body * density * 0.8)) * 2.6, 0.0, 1.0);
	alpha *= 1.0 - smoothstep(fade_from, 1.0, h);
	// Сам край силуэта всегда мягкий.
	alpha *= smoothstep(0.0, 0.45, face) * top_alpha;
	// У самой земли столб тонет в пыли, а не обрезан.
	alpha *= mix(smoothstep(0.0, 0.05, h), 1.0, ground);
	float lit = clamp(dot(world_normal, normalize(sun)) * 0.5 + 0.5, 0.0, 1.0);
	// Клубы: светлые бока и тёмные провалы между ними, плюс тёмные витки вдоль закрутки.
	float puff = smoothstep(0.2, 0.8, big * 0.7 + fine * 0.3);
	float band = smoothstep(0.2, 0.8, streak);
	vec3 color = mix(dark.rgb, light.rgb, clamp(lit * (0.3 + 0.7 * puff), 0.0, 1.0));
	color = mix(dirt.rgb * (0.5 + lit * 0.8), color, clamp(smoothstep(0.0, 0.3, h) - ground, 0.0, 1.0));
	color *= (0.5 + 0.65 * puff) * (0.9 + 0.1 * band);
	// Освещённый край клуба светлее: столб читается как облако, а не как труба.
	color += light.rgb * 0.18 * lit * smoothstep(0.55, 0.9, puff);
	// Молния подсвечивает клубы изнутри: ярче в провалах между ними.
	float near = exp(-pow((h - flash_height) * 5.0, 2.0));
	color += vec3(0.6, 0.75, 1.0) * flash * near * (1.3 - puff) * 0.8;
	return vec4(color, alpha * power);
}
