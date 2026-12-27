// Купол зеркальщика и бастиона: тонкие соты, яркий край и кромка у земли.
// Изнутри почти не виден, чтобы не мешал целиться.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.85, 0.92, 1.0, 1.0);
uniform float power = 1.0;
uniform float radius = 11.0;
// Зеркало: по куполу бегут блики.
uniform float mirror = 1.0;

varying vec3 at;

// Расстояние до края шестиугольной соты.
float hex_edge(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return 0.5 - max(g.x, dot(g, normalize(r)));
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 way = normalize(at);
	// Развёртка купола: угол вокруг и высота.
	vec2 uv = vec2(atan(way.z, way.x) * radius * 0.55, asin(clamp(way.y, -1.0, 1.0)) * radius * 0.95);
	float edge = hex_edge(uv * 0.8);
	float lines = smoothstep(0.022, 0.0, edge);
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	// Кромка у самой земли: видно, где кончается купол.
	float foot = smoothstep(0.05, 0.0, way.y);
	float sweep = 0.0;
	if (mirror > 0.5) {
		float band = fract(way.y * 1.6 - TIME * 0.22 + atan(way.z, way.x) * 0.16);
		sweep = smoothstep(0.92, 1.0, band) * 0.55;
	}
	float pulse = 0.85 + 0.15 * sin(TIME * 2.2 + way.y * 5.0);
	// Изнутри оставляем только кромку и намёк на соты.
	float glow = FRONT_FACING ? (lines * 0.2 + rim * 0.32 + sweep * rim) * pulse + foot * 0.45 : lines * 0.07 + foot * 0.3;
	ALBEDO = tint.rgb * glow * power;
}
