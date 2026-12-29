// Броня боссов. Запечённые картинки говорят, где крашеный лист, где голая сталь
// и где резина (это видно по «металличности»). Всё мелкое — стыки, заклёпки,
// сколы, царапины — рисуется здесь по месту на самой детали, поэтому вблизи
// не размывается, а у великанов листов больше, а не крупнее.
shader_type spatial;
#include "res://scenes/defense/map_style.gdshaderinc"
#include "res://scenes/enemies/armor.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_texture : filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
// Три краски: основная, вторая и метка. Пятна угловатые, с резким краем.
uniform vec3 coat_a : source_color = vec3(0.3, 0.31, 0.32);
uniform vec3 coat_b : source_color = vec3(0.12, 0.125, 0.135);
uniform vec3 coat_c : source_color = vec3(0.3, 0.05, 0.03);
// Доля второй краски и метки.
uniform float share_b : hint_range(0.0, 1.0) = 0.38;
uniform float share_c : hint_range(0.0, 1.0) = 0.12;
// Размер пятна в долях модели: больше число — мельче.
uniform float splinter = 6.0;
// Размер листа обшивки, метры.
uniform vec2 sheet = vec2(1.1, 0.7);
// У техники героев краска записана иначе: она вовсе не металл, а резину выдаёт темнота.
uniform bool is_vehicle = false;
uniform float wear : hint_range(0.0, 1.5) = 0.8;
uniform float dirt : hint_range(0.0, 1.5) = 0.7;

varying vec3 own_point;
varying vec3 own_normal;
varying vec3 world_point;
varying vec3 world_normal;
varying float size;

void vertex() {
	own_point = VERTEX;
	own_normal = NORMAL;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Наибольшая сторона: при выходе из ворот модель сплющена, а рисунок стоит.
	size = max(length(MODEL_MATRIX[0].xyz), max(length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)));
}

void fragment() {
	vec3 picture = texture(albedo_texture, UV).rgb;
	vec3 orm = texture(orm_texture, UV).rgb;
	float away = length(VERTEX);
	vec3 side = abs(normalize(own_normal));
	vec3 p = own_point * size;
	vec3 along_u;
	vec3 along_v;
	vec2 flat_point = lay_flat(p, side, along_u, along_v);

	float bright = dot(picture, vec3(0.299, 0.587, 0.114));
	float high = max(picture.r, max(picture.g, picture.b));
	float vivid = (high - min(picture.r, min(picture.g, picture.b))) / max(high, 0.001);
	float stripe_plate = smoothstep(0.55, 0.7, vivid) * smoothstep(0.12, 0.25, bright);
	float steel = smoothstep(0.42, 0.58, orm.b);
	float coat = smoothstep(0.13, 0.22, orm.b) * (1.0 - steel);
	if (is_vehicle) {
		coat = smoothstep(0.025, 0.045, bright) * (1.0 - steel);
	}

	// Краска ложится на запечённые тени и рыжие потёки.
	vec3 paint = splinter_paint(own_point * splinter, coat_a, coat_b, coat_c, share_b, share_c) * clamp(bright / 0.1, 0.45, 1.5);
	float specks = grain_noise(flat_point * 17.0);
	float rusty = clamp((picture.r - picture.b) * 6.0 - 0.35, 0.0, 1.0);
	paint = mix(paint, vec3(0.16, 0.065, 0.028) * (0.6 + specks * 0.7), rusty * 0.55);
	// Жёлтые накладки — косые предупредительные полосы.
	float hazard = smoothstep(0.47, 0.53, abs(fract((flat_point.x + flat_point.y) * 2.2) - 0.5) * 2.0);
	vec3 color = mix(picture * 1.5, mix(vec3(0.5, 0.27, 0.03), vec3(0.025), hazard) * (0.7 + specks * 0.5), stripe_plate);
	coat *= 1.0 - stripe_plate;
	float rough = mix(orm.g, 0.5 + specks * 0.12, coat * 0.7);
	// Краска — не металл: в тени она светится небом, а не чернеет.
	float metal = mix(orm.b * 0.85, 0.12, coat);
	float bend = length(fwidth(own_normal)) / max(length(fwidth(p)), 0.0001);
	vec2 lean = wear_armor(color, rough, metal, paint, flat_point, sheet, coat, orm.r, bend, 1.0 - side.y, world_normal.y, away, wear, dirt);

	color *= tint * grit(flat_point, away);
	rain_wet(world_point, world_normal.y, 1.0, color, rough);

	vec3 baked = texture(normal_texture, UV).rgb * 2.0 - 1.0;
	baked.z = sqrt(max(1.0 - dot(baked.xy, baked.xy), 0.0));
	vec3 view_normal = normalize(TANGENT * baked.x + BINORMAL * baked.y + NORMAL * baked.z);
	mat3 turn = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) / size;
	view_normal = normalize(view_normal + turn * (along_u * lean.x + along_v * lean.y));
	NORMAL = view_normal;
	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = clamp(metal, 0.0, 1.0);
	AO = mix(orm.r, 1.0, 0.35);
	// Отсвет по контуру: ночью великан не сливается в чёрное пятно.
	float rim = pow(1.0 - clamp(dot(view_normal, VIEW), 0.0, 1.0), 3.0);
	EMISSION = color * (0.07 + rim * 0.14) * orm.r;
}
