shader_type spatial;
// Стенка смерча снаружи: плотный столб с рваным краем. Рисуются только стенки, обращённые к камере,
// поэтому слои не просвечивают друг сквозь друга, как плёнка.
render_mode blend_mix, cull_back, depth_draw_never, unshaded, shadows_disabled, fog_disabled;
#include "twister.gdshaderinc"

varying vec3 world_normal;

void vertex() {
	VERTEX += NORMAL * tw_bump(UV, TIME);
	VERTEX.xz += tw_sway(UV.y, TIME);
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec4 wall = tw_wall(UV, face, world_normal, TIME);
	ALBEDO = wall.rgb;
	ALPHA = wall.a;
}
