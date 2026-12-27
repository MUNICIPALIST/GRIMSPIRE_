// Электрический щит Арахны: по шару бегут ветвистые разряды.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.35, 0.75, 1.0, 1.0);
uniform float power = 1.0;

varying vec3 at;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.103, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	// Разряд — тонкая линия там, где шум проходит через середину. Картинка скачет рывками, как ток.
	float jump = floor(TIME * 14.0);
	vec3 p = normalize(at) * 3.2;
	float a = noise(p + vec3(0.0, jump * 1.7, jump * 0.9)) + noise(p * 2.3 - vec3(jump * 1.3, 0.0, 0.0)) * 0.5;
	float b = noise(p * 1.6 + vec3(jump * 0.7, 4.0, 0.0)) + noise(p * 3.1 + vec3(0.0, 0.0, jump * 2.1)) * 0.5;
	float bolts = smoothstep(0.035, 0.0, abs(a - 0.75)) + smoothstep(0.03, 0.0, abs(b - 0.75)) * 0.8;
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.5);
	// Дальняя стенка шара даёт только разряды: иначе внутри стояла бы сплошная заливка.
	float hum = FRONT_FACING ? 0.03 + rim * 0.4 : 0.0;
	bolts *= FRONT_FACING ? 1.0 : 0.45;
	ALBEDO = tint.rgb * (bolts * 5.0 + hum) * power + vec3(1.0) * bolts * 1.5 * power;
	ALPHA = clamp(bolts + hum, 0.0, 1.0) * power;
}
