// Световая стенка вокруг места задания: растёт вверх по мере работы,
// по ней бегут вверх полосы. Только свет, пройти сквозь неё можно.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, blend_add, depth_draw_never;

uniform vec3 color : source_color = vec3(1.0, 0.8, 0.25);
uniform float progress = 0.0;

void fragment() {
	// UV.y: 0 наверху, 1 у земли.
	float up = 1.0 - UV.y;
	float lines = step(fract(up * 9.0 - TIME * 0.6), 0.12);
	float posts = step(fract(UV.x * 24.0), 0.06);
	float fade = pow(1.0 - up, 2.2);
	ALBEDO = color;
	ALPHA = (fade * 0.22 + lines * fade * 0.3 + posts * fade * 0.25) * (0.35 + 0.65 * progress);
}
