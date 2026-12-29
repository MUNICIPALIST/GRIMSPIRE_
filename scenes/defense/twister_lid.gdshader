shader_type spatial;
// Туча над смерчем: тёмный диск, закрученный к столбу.
render_mode blend_mix, cull_disabled, depth_draw_never, unshaded, shadows_disabled, fog_disabled;
#include "twister.gdshaderinc"

void vertex() {
	VERTEX.xz += tw_sway(1.0, TIME);
}

void fragment() {
	float r = UV.y;
	float angle = UV.x * 6.2831853 - TIME * 0.3 * spin + r * 2.2;
	vec3 p = vec3(cos(angle) * (0.6 + r * 4.0), TIME * 0.12, sin(angle) * (0.6 + r * 4.0));
	float cloud = tw_fbm(p) * 0.6 + tw_fbm(p * 3.1 + vec3(4.0)) * 0.4;
	float puff = smoothstep(0.3, 0.7, cloud);
	// Край тучи рваный: клочья, а не ровный круг.
	float alpha = 1.0 - smoothstep(0.3, 0.95, r + (cloud - 0.5) * 1.1);
	// К столбу туча темнеет.
	ALBEDO = mix(dark.rgb, light.rgb * 0.85, puff * (0.35 + 0.65 * smoothstep(0.1, 0.8, r))) * (0.7 + 0.4 * puff);
	ALPHA = clamp(alpha * 1.4, 0.0, 1.0) * power;
}
