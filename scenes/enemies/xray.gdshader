// Подсветка врага сквозь стены. Красным заливается только то, что закрыто стеной
// или другим предметом; там, где врага и так видно, остаётся тонкий контур.
// Раньше красным был весь враг целиком, и это выглядело как поломка.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix, cull_back;

uniform vec3 color : source_color = vec3(1.0, 0.22, 0.15);
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

void fragment() {
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float scene = -seen.z / seen.w;
	float own = -VERTEX.z;
	// Насколько точка врага дальше того, что нарисовано на этом месте экрана.
	float hidden = smoothstep(0.2, 0.7, own - scene);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = color;
	ALPHA = max(hidden * 0.55, rim * 0.5);
}
