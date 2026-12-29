shader_type spatial;
// Энергостекло рубки: почти не видно, расходится там, где через него проходят
// или стреляют вплотную. Когда командир за пультом, снаружи по нему бегут соты.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.25, 0.75, 1.0);
uniform float busy : hint_range(0.0, 1.0) = 0.0;
// Где раздвинуть стекло: точка в координатах рубки и радиус.
uniform vec4 gate = vec4(0.0);

varying vec3 place;

float hexagon(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	vec2 q = dot(h.xy, h.xy) < dot(h.zw, h.zw) ? h.xy : h.zw;
	q = abs(q);
	return 0.5 - max(dot(q, s * 0.5), q.x);
}

void vertex() {
	place = VERTEX;
}

void fragment() {
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 3.0);
	float low = smoothstep(0.9, 0.28, place.y) * 0.05 + smoothstep(2.7, 3.2, place.y) * 0.04;
	vec2 p = vec2(atan(place.x, place.z) * 7.6, place.y * 1.9);
	float cell = hexagon(p);
	float grid = smoothstep(0.06, 0.02, cell);
	float wave = pow(max(sin(place.y * 1.6 - TIME * 1.7) * 0.5 + 0.5, 0.0), 4.0);
	float light = 0.012 + edge * 0.09 + low;
	light += busy * (0.05 + grid * (0.07 + wave * 0.35));
	if (gate.w > 0.01) {
		float away = distance(place, gate.xyz);
		light *= smoothstep(gate.w * 0.85, gate.w, away);
		light += smoothstep(0.12, 0.0, abs(away - gate.w)) * 0.5 * min(gate.w, 1.0);
	}
	ALBEDO = tint * light;
}
