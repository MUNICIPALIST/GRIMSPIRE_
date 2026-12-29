shader_type spatial;
// Стенка смерча изнутри: её видит тот, кого затянуло в столб.
render_mode blend_mix, cull_front, depth_draw_never, unshaded, shadows_disabled, fog_disabled;
#include "twister.gdshaderinc"

varying vec3 world_normal;

void vertex() {
	VERTEX += NORMAL * tw_bump(UV, TIME);
	VERTEX.xz += tw_sway(UV.y, TIME);
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 wall = tw_wall(UV, 1.0, -world_normal, TIME);
	ALBEDO = wall.rgb * 0.55;
	ALPHA = wall.a * 0.9;
}
