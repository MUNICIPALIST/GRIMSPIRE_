shader_type spatial;
// «Око»: командир за пультом видит вокруг себя не стены, а экран. Каркас рубки
// остаётся тонкими линиями света, чтобы не терять чувство места.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.35, 0.8, 1.0);
// 0 — стены ещё стоят, 1 — экран включён.
uniform float power : hint_range(0.0, 1.0) = 1.0;

varying vec3 place;

void vertex() {
	place = VERTEX;
}

float line(float value, float at, float wide) {
	return smoothstep(wide, 0.0, abs(value - at));
}

void fragment() {
	float turn = atan(place.x, -place.z) / TAU;
	float y = place.y;
	// Стойки каркаса: восемь тонких линий. У пола и у крыши ярче, посередине гаснут.
	float post = abs(fract(turn * 8.0 + 0.5) - 0.5);
	float ends = smoothstep(0.9, 0.1, y) + smoothstep(2.4, 3.3, y);
	float light = smoothstep(0.005, 0.0, post) * ends * 0.08;
	light += line(y, 0.05, 0.02) * 0.1 + line(y, 3.28, 0.02) * 0.12;
	// Деления сторон света под ногами: каждые 15 градусов, крупные через 45.
	float tick = abs(fract(turn * 24.0 + 0.5) - 0.5);
	light += smoothstep(0.03, 0.0, tick) * step(y, 0.16) * step(0.06, y) * 0.16;
	// Включение: полоса сот поднимается снизу вверх.
	float wave = mix(-0.6, 4.2, power);
	float sweep = smoothstep(0.7, 0.0, abs(y - wave));
	vec2 cell = abs(fract(vec2(turn * 72.0, y * 2.6)) - 0.5);
	light += sweep * (0.15 + smoothstep(0.4, 0.5, max(cell.x, cell.y)) * 0.8);
	ALBEDO = tint * light;
}
