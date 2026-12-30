// Скалы каньона. Форма лежит в самой сетке, тень и рёбра — в цвете вершин,
// а камень ложится по миру с трёх сторон, крупно и мелко сразу.
shader_type spatial;
#include "res://scenes/defense/map_style.gdshaderinc"

uniform sampler2D detail_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_arh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(0.95, 0.99, 1.05);
uniform float detail_size = 3.2;
uniform float snow : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float part = style_part(world_point.xz);
	vec4 style = mix(style_cover_a, style_cover_b, part);
	vec4 stone = mix(style_stone_a, style_stone_b, part);
	vec3 form = normalize(NORMAL);
	vec3 up = normalize((INV_VIEW_MATRIX * vec4(form, 0.0)).xyz);
	float shade = COLOR.r;
	float ridge = COLOR.g;

	// Три стороны света: у каждой свой вес, стык короткий и потому незаметен.
	vec3 weight = pow(abs(up), vec3(6.0));
	weight /= weight.x + weight.y + weight.z;
	// Сторону, которой почти не видно, не читаем: у большинства точек она одна.
	weight = max(weight - 0.05, vec3(0.0));
	weight /= weight.x + weight.y + weight.z;
	vec3 p = world_point / detail_size;
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	vec3 fine = vec3(0.0);
	vec3 arh = vec3(0.0);
	vec2 nx = vec2(0.0);
	vec2 ny = vec2(0.0);
	vec2 nz = vec2(0.0);
	// Те же складки камня, но в пять раз крупнее: издали стена не гладкая.
	float broad = 0.0;
	if (weight.x > 0.0) {
		fine += textureGrad(detail_albedo, p.zy, px.zy, py.zy).rgb * weight.x;
		arh += textureGrad(detail_arh, p.zy, px.zy, py.zy).rgb * weight.x;
		nx = textureGrad(detail_normal, p.zy, px.zy, py.zy).xy * 2.0 - 1.0;
		nx += (textureGrad(detail_normal, p.zy * 0.19, px.zy * 0.19, py.zy * 0.19).xy * 2.0 - 1.0) * 1.3;
		broad += textureGrad(detail_arh, p.zy * 0.19, px.zy * 0.19, py.zy * 0.19).b * weight.x;
	}
	if (weight.y > 0.0) {
		fine += textureGrad(detail_albedo, p.xz, px.xz, py.xz).rgb * weight.y;
		arh += textureGrad(detail_arh, p.xz, px.xz, py.xz).rgb * weight.y;
		ny = textureGrad(detail_normal, p.xz, px.xz, py.xz).xy * 2.0 - 1.0;
		ny += (textureGrad(detail_normal, p.xz * 0.19, px.xz * 0.19, py.xz * 0.19).xy * 2.0 - 1.0) * 0.8;
		broad += textureGrad(detail_arh, p.xz * 0.19, px.xz * 0.19, py.xz * 0.19).b * weight.y;
	}
	if (weight.z > 0.0) {
		fine += textureGrad(detail_albedo, p.xy, px.xy, py.xy).rgb * weight.z;
		arh += textureGrad(detail_arh, p.xy, px.xy, py.xy).rgb * weight.z;
		nz = textureGrad(detail_normal, p.xy, px.xy, py.xy).xy * 2.0 - 1.0;
		nz += (textureGrad(detail_normal, p.xy * 0.19, px.xy * 0.19, py.xy * 0.19).xy * 2.0 - 1.0) * 1.3;
		broad += textureGrad(detail_arh, p.xy * 0.19, px.xy * 0.19, py.xy * 0.19).b * weight.z;
	}
	float light = dot(fine, vec3(0.35, 0.5, 0.15));

	// Камень: серый с оттенком стиля, крупные пятна выветривания, светлые рёбра.
	float spots = texture(snow_normal, world_point.xz * 0.031 + world_point.y * 0.043).x;
	vec3 color = mix(vec3(light), fine, 0.3) * 1.0 * tint * stone.rgb;
	color *= mix(0.72, 1.22, smoothstep(0.3, 0.7, spots));
	color *= crisp(detail_albedo, (weight.y > 0.5 ? p.xz : weight.x > weight.z ? p.zy : p.xy) * 3.7, length(VERTEX));
	// Слои породы идут по высоте, в пустыне они ярче.
	// Толщина у слоёв разная, а тянутся они неровно: ровные полосы выглядят нарисованными.
	float along = (world_point.x + world_point.z) * 0.0021;
	float layer = world_point.y * 0.017 + (spots - 0.5) * 0.045;
	float band = texture(snow_normal, vec2(along, layer)).x * 0.6 + texture(snow_normal, vec2(along * 2.7 + 0.4, layer * 3.7)).y * 0.4;
	band = smoothstep(0.38, 0.62, band);
	color *= mix(vec3(1.0), mix(vec3(0.68, 0.56, 0.5), vec3(1.22, 1.13, 1.0), band), 0.12 + stone.a * 0.6);
	// В трещинах темнее, на открытых рёбрах светлее.
	color *= mix(0.42, 1.1, smoothstep(0.1, 0.9, shade)) * mix(0.72, 1.22, broad) * mix(0.8, 1.25, ridge);
	// Подтёки: дождь смывает пыль вниз.
	color *= 1.0 - 0.22 * (1.0 - abs(up.y)) * smoothstep(0.52, 0.66, texture(snow_normal, vec2(world_point.x + world_point.z, world_point.y * 0.12) * 0.23).y);

	// Снег, песок или мох лежат на уступах рваным краем.
	vec3 lumps = texture(snow_normal, world_point.xz * 0.21 + world_point.y * 0.07).xyz * 2.0 - 1.0;
	float height = up.y + lumps.x * 0.5 + (arh.b - 0.5) * 0.4 - (1.0 - shade) * 0.15;
	float cover = smoothstep(0.66, 0.82, height - (1.0 - style.a) * 0.75) * snow;
	vec3 white = vec3(0.0);
	vec2 flat_x = dFdx(world_point.xz) / 5.0;
	vec2 flat_y = dFdy(world_point.xz) / 5.0;
	if (cover > 0.004) {
		float own_soil = 1.0 - mix(style_extra_a.g, style_extra_b.g, part);
		white = own_soil > 0.5 ? style_ledge_grad(world_point.xz, flat_x * 5.0, flat_y * 5.0, part) : textureGrad(snow_albedo, world_point.xz / 5.0, flat_x, flat_y).rgb * vec3(0.96, 1.02, 1.12) * style.rgb;
	}
	white *= 0.82 + 0.3 * light;

	float rough = clamp(0.62 + arh.g * 0.35, 0.3, 1.0);
	rain_wet(world_point, up.y, 1.0, color, rough);
	ALBEDO = mix(color, white, cover);
	vec3 side = sign(up);
	vec3 push = vec3(0.0, nx.y, nx.x) * weight.x + vec3(ny.x, 0.0, -ny.y) * weight.y + vec3(nz.x, nz.y, 0.0) * weight.z;
	vec3 world_normal = normalize(up + push * mix(0.75, 0.25, cover));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	AO = mix(shade * mix(1.0, arh.r, 0.6), 1.0, cover * 0.5);
	AO_LIGHT_AFFECT = 0.45;
	// Подножие подсвечено лавой или грибницей.
	vec4 veins = mix(style_glow_a, style_glow_b, part);
	EMISSION = veins.rgb * veins.a * smoothstep(1.3, 0.0, world_point.y + lumps.x) * (0.25 + light) * 0.3 * snow;
	ROUGHNESS = mix(rough, 0.82, cover);
	SPECULAR = 0.35;
}
