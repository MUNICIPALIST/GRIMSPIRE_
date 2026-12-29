// Обломки одной поломки. Рисуются за один раз: форму каждого куска,
// падение и кувырок считает видеокарта, процессор только ведёт время.
shader_type spatial;
render_mode cull_disabled;
#include "map_style.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 tint : source_color = vec3(0.6);
uniform vec2 tile_size = vec2(3.0);
// Сколько своего цвета остаётся у снимка.
uniform float own_color = 1.0;
// Насколько вещь меняет цвет вместе с видом карты.
uniform float repaint_share = 0.0;
// 0 — бетон с краской, 1 — листы железа, 2 — камень.
uniform int kind = 0;
// Сколько секунд прошло. Каждый кусок знает, когда ему падать и как долго.
uniform float age = 100.0;
// Не показывать куски, чей черёд ещё не пришёл.
uniform bool hide_waiting = false;
// От 0 до 1: обломки уходят в землю.
uniform float gone = 0.0;

varying vec3 own_point;
varying vec3 world_point;
varying float rim;
varying float side;
varying float shade;
varying float landed;

float piece_hash(float a, float b) {
	return fract(sin(a * 12.9898 + b * 78.233) * 43758.5453);
}

mat3 turn_by(vec3 way) {
	float angle = length(way);
	if (angle < 0.001) {
		return mat3(1.0);
	}
	vec3 k = way / angle;
	float s = sin(angle);
	float c = cos(angle);
	float r = 1.0 - c;
	return mat3(vec3(c + k.x * k.x * r, k.y * k.x * r + k.z * s, k.z * k.x * r - k.y * s),
		vec3(k.x * k.y * r - k.z * s, c + k.y * k.y * r, k.z * k.y * r + k.x * s),
		vec3(k.x * k.z * r + k.y * s, k.y * k.z * r - k.x * s, c + k.z * k.z * r));
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 point = VERTEX;
	// Излом у каждого куска свой: двигаем точки контура.
	if (UV2.y > 0.5) {
		float level = kind == 2 ? UV.y * 3.0 : UV.y * 0.6;
		float bite = 0.52 + 0.6 * piece_hash(UV.x + level * 7.0, id);
		point.xz *= mix(bite, 0.52 + 0.6 * piece_hash(UV.x, id), kind == 2 ? 0.3 : 0.75);
	}
	mat3 frame = mat3(MODEL_MATRIX);
	vec3 size = vec3(length(frame[0]), length(frame[1]), length(frame[2]));
	if (kind == 1) {
		// Лист помят.
		point.y += (piece_hash(UV.x + UV2.y * 3.0, id + 3.0) - 0.5) * 0.24 * min(size.x, size.z) / max(size.y, 0.01);
	} else if (kind == 2) {
		point.y *= 0.6 + 0.6 * piece_hash(UV.x + UV2.y, id + 5.0);
	}
	own_point = point * size + vec3(id * 0.37, 0.0, id * 0.61);
	rim = UV2.y;
	side = UV2.x;
	// Каждый четвёртый кусок — тёмный: крыша, каркас, закопчённая сторона.
	shade = (0.7 + 0.4 * piece_hash(id, 2.0)) * (piece_hash(id, 9.0) < 0.25 ? 0.45 : 1.0);
	// Место узла — где кусок лёг. Отсюда отсчитываем назад, где он был.
	float part = clamp((age - COLOR.a) / max(INSTANCE_CUSTOM.a, 0.05), 0.0, 1.0);
	landed = step(1.0, part);
	vec3 way = INSTANCE_CUSTOM.xyz;
	float time = INSTANCE_CUSTOM.a;
	vec3 shift = way * (1.0 - part);
	// Полёт по дуге: вниз с ускорением, как настоящий.
	shift.y = way.y * (1.0 - part) + 4.9 * time * time * part * (1.0 - part);
	float after = max(age - COLOR.a - time, 0.0);
	shift.y += abs(sin(after * 9.0)) * exp(-after * 6.0) * 0.16 * landed;
	shift.y -= gone * (size.y + 0.6);
	world_point = MODEL_MATRIX[3].xyz + shift + turn_by(COLOR.rgb * (1.0 - part)) * (frame * point);
	if (hide_waiting && age < COLOR.a) {
		world_point = MODEL_MATRIX[3].xyz;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world_point, 1.0)).xyz;
}

void fragment() {
	// Грани плоские: нормаль берём прямо из наклона поверхности.
	vec3 flat_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(flat_normal, VIEW) < 0.0 ? -flat_normal : flat_normal;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float away = length(VERTEX);
	float part = style_part(world_point.xz);
	float grain = grain_noise(own_point.xz * 9.0 + own_point.y * 13.0);
	float specks = mix(grain_noise(own_point.xz * 38.0 + own_point.yy * 41.0), 0.5, smoothstep(12.0, 28.0, away));
	vec3 color;
	float rough = 0.92;
	float metallic = 0.0;
	if (kind == 2) {
		vec3 rock = texture(albedo_texture, own_point.xz / 2.2 + own_point.y * 0.3).rgb;
		color = rock * mix(style_stone_a, style_stone_b, part).rgb * tint * 1.6;
	} else {
		vec3 paint = texture(albedo_texture, own_point.xz / tile_size).rgb;
		paint = mix(vec3(dot(paint, vec3(0.3, 0.6, 0.1))), paint, own_color) * tint;
		vec4 repaint = mix(style_paint_a, style_paint_b, part);
		float light = dot(paint, vec3(0.3, 0.6, 0.1));
		paint = mix(paint, repaint.rgb * (0.25 + light * 1.7), repaint.a * repaint_share);
		if (kind == 1) {
			// Железо: краска облезла у рваного края, там голая сталь и ржавчина.
			float torn = smoothstep(0.62, 0.95, rim + (grain - 0.5) * 0.5);
			vec3 steel = mix(vec3(0.3, 0.29, 0.28), vec3(0.22, 0.11, 0.06), smoothstep(0.5, 0.8, grain) * 0.8);
			color = mix(paint, steel, max(torn, side));
			metallic = 0.1 + 0.3 * max(torn, side) * step(grain, 0.5);
			rough = 0.55 + grain * 0.3;
		} else {
			// Бетон: снаружи краска с отбитым краем, на изломе — светлый камень с щебнем.
			vec3 core = vec3(0.27, 0.26, 0.245) * (0.62 + 0.5 * grain) * (0.8 + 0.4 * specks);
			float bare = max(side, smoothstep(0.7, 0.86, rim + (grain - 0.5) * 0.45));
			// Изнанка плиты не крашена.
			bare = max(bare, step(own_point.y, 0.0));
			color = mix(paint * (0.75 + 0.4 * grain), core, bare);
		}
	}
	color *= shade;
	// Пыль ложится сверху, копоть остаётся снизу.
	vec3 dust = mix(style_ground_a, style_ground_b, part).rgb * 0.75;
	color = mix(color, mix(vec3(0.3, 0.285, 0.265), dust * 0.8, 0.3), smoothstep(0.45, 0.95, up) * (0.25 + 0.35 * grain) * landed * (kind == 1 ? 0.35 : 1.0));
	color *= 1.0 - 0.3 * (1.0 - smoothstep(-0.2, 0.4, up));
	rain_wet(world_point, up, 1.0, color, rough);
	ALBEDO = color;
	// Мокрый гнутый лист иначе слепит белым.
	ROUGHNESS = kind == 1 ? max(rough, 0.55) : rough;
	METALLIC = metallic;
	SPECULAR = kind == 1 ? 0.25 : 0.4;
	EMISSION = style_rim(world_point.xz);
}
