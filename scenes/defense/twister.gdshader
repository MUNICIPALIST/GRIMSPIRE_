shader_type spatial;
// Стенка смерча: клочья пыли быстро бегут по кругу и вверх.
// Сам столб качается, вверху сильнее.
render_mode blend_mix, cull_disabled, depth_draw_never, unshaded, shadows_disabled;

uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.2, 0.19, 0.18, 1.0);
uniform vec4 rim : source_color = vec4(0.5, 0.47, 0.43, 1.0);
uniform float spin = 1.0;
uniform float power = 1.0;
uniform float sway = 1.0;

void vertex() {
	float h = UV.y;
	VERTEX.x += (sin(TIME * 1.3 + h * 5.0) * 2.4 + sin(TIME * 0.5 + h * 2.0) * 3.0) * h * sway;
	VERTEX.z += (cos(TIME * 1.1 + h * 4.0) * 2.4 + cos(TIME * 0.4 + h * 2.6) * 3.0) * h * sway;
}

void fragment() {
	vec2 uv = vec2(UV.x * 3.0 + TIME * 0.55 * spin - UV.y * 1.6, UV.y * 2.2 - TIME * 0.32);
	float a = texture(noise_texture, uv).r;
	float b = texture(noise_texture, uv * vec2(2.0, 1.7) + vec2(TIME * 0.4 * spin, 0.3)).r;
	float cloud = smoothstep(0.28, 0.75, a * 0.65 + b * 0.5);
	// Края столба мягкие, у земли и у туч он растворяется.
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = smoothstep(0.0, 0.32, face);
	float ends = smoothstep(0.0, 0.04, UV.y) * (1.0 - smoothstep(0.8, 1.0, UV.y));
	ALBEDO = mix(tint.rgb, rim.rgb, b * 0.6 + (1.0 - edge) * 0.3);
	ALPHA = clamp((0.62 + cloud * 0.38) * edge * ends * power, 0.0, 1.0);
}
