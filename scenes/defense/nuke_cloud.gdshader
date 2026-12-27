shader_type spatial;
// Клубы ядерного гриба: поверхность кипит, сначала раскалена, потом темнеет в дым.
render_mode blend_mix, cull_back, depth_draw_always, shadows_disabled;

uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
// 1 — огонь, 0 — остывший дым.
uniform float heat = 1.0;
uniform float fade = 1.0;
// Скорость, с которой клубы ползут вверх по поверхности.
uniform float roll = 0.25;
uniform float bumps = 0.22;

varying float puff;

void vertex() {
	vec2 uv = UV * vec2(4.0, 2.0) + vec2(0.0, -TIME * roll);
	puff = texture(noise_texture, uv).r * 0.65 + texture(noise_texture, uv * 2.3 + 0.37).r * 0.35;
	VERTEX += NORMAL * (puff - 0.45) * bumps;
}

void fragment() {
	vec2 uv = UV * vec2(4.0, 2.0) + vec2(0.0, -TIME * roll);
	float fine = texture(noise_texture, uv * 3.1 + vec2(TIME * 0.05, 0.0)).r;
	float body = clamp(puff * 0.7 + fine * 0.4, 0.0, 1.0);
	// В складках между клубами дольше всего видно огонь.
	float crack = smoothstep(0.55, 0.2, body);
	vec3 smoke = mix(vec3(0.05, 0.045, 0.04), vec3(0.34, 0.31, 0.28), body);
	vec3 fire = mix(vec3(1.0, 0.32, 0.05), vec3(1.0, 0.85, 0.5), body);
	float hot = clamp(heat * 1.4 - (1.0 - crack) * (1.0 - heat) * 1.2, 0.0, 1.0);
	ALBEDO = mix(smoke, fire * 0.6, hot);
	EMISSION = fire * hot * (2.0 + heat * 5.0);
	ROUGHNESS = 1.0;
	float edge = smoothstep(0.0, 0.35, abs(dot(normalize(NORMAL), normalize(VIEW))));
	// Пока гриб не тает, он плотный: сквозь шапку не видно ни неба, ни ножки.
	ALPHA = clamp(mix(fade * (0.55 + body * 0.6) * edge, 1.0, smoothstep(0.85, 1.0, fade)), 0.0, 1.0);
}
