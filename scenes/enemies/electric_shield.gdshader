// Энергощит боссов и носителя: прозрачный шар из сот с ярким краем,
// по нему снизу вверх идут волны и изредка пробегает тонкий разряд.
// Ничего не скачет рывками: всё течёт плавно, босса за щитом видно.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.35, 0.75, 1.0, 1.0);
// От 0 до 1: щит поднимается снизу вверх и так же гаснет.
uniform float power = 1.0;
// Сколько сот помещается по шару.
uniform float cells = 9.0;

varying vec3 at;
varying vec3 shape;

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

// Расстояние до края соты (0 на ребре) и номер соты.
vec3 hex(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	bool first = dot(h.xy, h.xy) < dot(h.zw, h.zw);
	vec2 local = first ? h.xy : h.zw;
	vec2 id = first ? c.xy : c.zw + 0.5;
	local = abs(local);
	float edge = 0.5 - max(dot(local, s * 0.5), local.x);
	return vec3(edge, id);
}

void vertex() {
	at = VERTEX;
	// Шар растянут под корпус: соты считаем в настоящих размерах, иначе они вытянутся.
	shape = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	vec3 n = normalize(at);
	float size = max(length(shape), 0.001);
	vec3 p = shape / size * cells;
	// Соты с трёх сторон, смешанные по направлению: без швов и без сжатия у полюсов.
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec3 hx = hex(p.zy);
	vec3 hy = hex(p.xz);
	vec3 hz = hex(p.xy);
	float edge = hx.x * w.x + hy.x * w.y + hz.x * w.z;
	vec2 id = hx.yz * w.x + hy.yz * w.y + hz.yz * w.z;
	float lines = smoothstep(0.07, 0.0, edge);

	// Щит встаёт снизу вверх: выше границы его ещё нет, на границе яркая кромка.
	float level = n.y * 0.5 + 0.5;
	float raise = power * 1.25;
	float shown = smoothstep(raise, raise - 0.12, level);
	float lip = smoothstep(0.1, 0.0, abs(level - raise + 0.06)) * step(power, 0.98);

	// Две волны бегут по шару, соты в них разгораются.
	float sweep = pow(0.5 + 0.5 * sin(level * 9.0 - TIME * 2.2), 6.0) + pow(0.5 + 0.5 * sin(n.x * 5.0 + n.z * 3.0 + TIME * 1.3), 10.0) * 0.6;
	// Отдельные соты медленно мерцают сами по себе.
	float cell = pow(0.5 + 0.5 * sin(TIME * 1.6 + hash(vec3(id, 1.7)) * 40.0), 8.0) * smoothstep(0.0, 0.2, edge);

	// Редкий тонкий разряд: линия уровня плавного шума, которая медленно ползёт.
	float field = noise(n * 2.6 + vec3(0.0, TIME * 0.35, TIME * 0.2)) + noise(n * 5.5 - vec3(TIME * 0.3, 0.0, 0.0)) * 0.35;
	float gate = smoothstep(0.55, 0.8, noise(n * 1.3 + vec3(TIME * 0.5)));
	float arc = smoothstep(0.016, 0.0, abs(field - 0.72)) * gate;

	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	// Дальняя стенка еле видна: иначе шар выглядит сплошным и закрывает босса.
	float side = FRONT_FACING ? 1.0 : 0.22;
	float glow = (0.025 + rim * 0.75 + lines * (0.1 + sweep * 0.5 + rim * 0.5) + cell * 0.1 + arc * 1.3) * side + lip * 1.5;
	glow *= shown * smoothstep(0.0, 0.15, power);
	ALBEDO = tint.rgb * glow * 1.7 + vec3(1.0) * (arc * side * 0.7 + lip * 0.5) * shown;
	ALPHA = clamp(glow, 0.0, 1.0);
}
