// Земля карты: снег, песок, грязь или асфальт, а на дорогах виден бетон.
// Где дороги, говорит картинка lanes: белое — расчищено.
shader_type spatial;
#include "map_style.gdshaderinc"

uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Снежное поле с высоты: крупные пятна и заструги.
uniform sampler2D snow_field : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Красный — тени в порах, зелёный — шероховатость, синий — высота.
uniform sampler2D road_arh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lanes : filter_linear, repeat_disable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
// Прямоугольник карты в мире: левый верхний угол и размер.
uniform vec4 area = vec4(-36.5, -52.5, 73.0, 105.0);
// Разметка вокруг реактора: радиус кольца, ноль — без разметки.
uniform float ring = 0.0;
// До какого расстояния от базы идут колеи и стрелки.
uniform float road_end = 41.0;
// Сколько на дорогах замёрзших луж: зависит от качества картинки.
uniform float wet : hint_range(0.0, 1.0) = 0.5;

varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

float spark(vec2 p) {
	vec2 cell = floor(p);
	vec3 h = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)))) * 43758.5453);
	return step(0.985, h.x) * smoothstep(0.35, 0.05, length(fract(p) - 0.25 - h.yz * 0.5));
}

void fragment() {
	vec2 p = world_point.xz;
	float part = style_part(p);
	vec4 cover = mix(style_cover_a, style_cover_b, part);
	vec4 earth = mix(style_ground_a, style_ground_b, part);
	vec4 extra = mix(style_extra_a, style_extra_b, part);
	vec4 veins = mix(style_glow_a, style_glow_b, part);
	float sand = mix(style_stone_a.a, style_stone_b.a, part);
	float lane = texture(lanes, (p - area.xy) / area.zw).r;
	float broad = texture(noise_texture, p * 0.021 + 0.3).r;
	float middle = texture(noise_texture, p * 0.09).r;
	float small = texture(noise_texture, p * 0.41).r;
	float patches = middle * 0.65 + small * 0.35;
	// Свой грунт есть у всех стилей, кроме снега: у снега искры, extra.g.
	float soil = 1.0 - extra.g;
	// Шаг картинок считаем заранее: внутри веток движок сам его посчитать не может.
	vec2 px = dFdx(p);
	vec2 py = dFdy(p);
	float far = length(VERTEX);
	// Плиты дорог 4 на 4 метра, у каждой своя судьба: cell — жребий плиты.
	vec3 cell = rain_hash(floor(p / 4.0) + 17.0);
	vec2 slab = abs(fract(p / 4.0) - 0.5);
	// Метры до края плиты.
	float rim = (0.5 - max(slab.x, slab.y)) * 4.0;
	vec4 dust = vec4(0.0);
	vec4 relief = vec4(0.5, 0.5, 0.9, 1.0);
	if (soil > 0.01) {
		style_soil(p, part, dust, relief);
		// Крупные пятна: где-то суше и светлее, где-то темнее.
		dust.rgb *= mix(vec3(0.66, 0.68, 0.7), vec3(1.18, 1.14, 1.08), smoothstep(0.28, 0.72, broad * 0.7 + middle * 0.3));
	}
	float bare = lane * 0.75 + (patches - 0.5) * 1.1 + 0.08;
	// Снег держится в ямках бетона, а с бугорков его сдувает.
	// Кое-где плиту выломали: видна земля, по краям крошка. Вокруг базы и колец всё цело.
	float lost = step(0.93, cell.x) * smoothstep(0.02, 0.3, rim - small * 0.35) * step(ring + 2.0, length(p));
	float ready = bare + earth.a * 1.6 - lost * 0.6;
	// Далеко от дороги бетон не читаем вовсе: его там не видно.
	bool has_road = ready > 0.14;
	vec3 arh = vec3(1.0, 0.7, mix(0.5, dust.a, soil));
	if (has_road) {
		arh = textureGrad(road_arh, p / 5.0, px / 5.0, py / 5.0).rgb;
	}
	// Высота для луж под дождём: у дороги плавно переходит от грунта к бетону.
	float pit = mix(mix(0.5, dust.a, soil), arh.b, smoothstep(0.14, 0.3, ready));
	float cast = bare + (arh.b - 0.5) * 0.16 + earth.a * 1.6 - (dust.a - 0.45) * 0.3 * soil - lost * 0.6;
	float road = smoothstep(0.47, 0.53, cast);
	// Тень под кромкой бетона: он лежит слоем, а не нарисован.
	float brink = smoothstep(0.36, 0.48, cast) * (1.0 - road);
	// Между бетоном и чистым снегом — серая каша, раскатанная машинами.
	float slush = smoothstep(0.2, 0.5, bare) * (1.0 - road);

	// Наметённые гребни: свет ложится на них полосами.
	float wave = p.x * 0.55 + p.y * 1.5 + middle * 9.0 + broad * 14.0;
	float drift = sin(wave) * 0.5 + 0.5;
	vec2 slope = vec2(0.34, 0.94) * cos(wave) * 0.2 * (1.0 - road) * (1.0 - slush) * (1.0 - soil * 0.75);

	// Песок: крупные гребни пологие, по ним мелкая рябь от ветра.
	float ripple = p.x * 5.2 + p.y * 9.4 + middle * 24.0 + small * 5.0;
	slope = slope * (1.0 + sand * 0.4) + vec2(0.48, 0.87) * cos(ripple) * 0.2 * sand * (1.0 - road) * (1.0 - soil * 0.7) * (1.0 - smoothstep(16.0, 45.0, far));

	vec3 snow = vec3(0.0);
	float bald = 0.0;
	// Снег нужен только снежной базе: у остальных свой грунт, лишнего не считаем.
	if (soil < 0.99) {
		// Два размера вместе прячут повторы рисунка.
		snow = mix(textureGrad(snow_albedo, p / 5.0, px / 5.0, py / 5.0).rgb, textureGrad(snow_albedo, p / 17.0, px / 17.0, py / 17.0).rgb, 0.4);
		snow *= 0.82 + 0.36 * textureGrad(snow_field, p / 31.0, px / 31.0, py / 31.0).g;
		vec3 shade = mix(vec3(0.74, 0.84, 1.02), vec3(1.0, 1.03, 1.08), smoothstep(0.25, 0.7, broad * 0.55 + drift * 0.45));
		snow *= mix(shade, vec3(dot(shade, vec3(0.33))) * vec3(1.0, 0.94, 0.88), sand) * cover.rgb;
		// Где покрова мало, видна земля: камешки, комья, тёмные сырые пятна.
		vec3 dirt_a = textureGrad(road_albedo, p / 2.7, px / 2.7, py / 2.7).rgb;
		vec3 dirt = earth.rgb * (0.45 + dot(dirt_a, vec3(0.5, 0.9, 0.2))) * mix(0.62, 1.25, smoothstep(0.3, 0.68, broad * 0.5 + small * 0.5));
		bald = (1.0 - smoothstep(cover.a - 0.09, cover.a + 0.07, 1.0 - clamp((patches - 0.3) * 2.5, 0.0, 1.0) - (dirt_a.g - 0.3) * 0.25)) ;
		bald = (1.0 - bald) * step(cover.a, 0.98) * (1.0 - road);
		snow = mix(snow, dirt, bald);
		snow = mix(snow, earth.rgb * (0.7 + small * 0.6), slush * 0.8);
	}

	// Под колёсами земля утоптана и темнее.
	snow = mix(snow, dust.rgb * mix(1.0, 0.74, slush), soil);
	bald *= 1.0 - soil;

	// Колеи: машины ездят по дорогам от базы к воротам.
	float rut = 0.0;
	if (ring > 0.0 && dot(p, p) < road_end * road_end) {
		float r0 = length(p);
		float a0 = atan(p.y, p.x);
		float across = (fract(a0 / 1.0471976) - 0.5) * 1.0471976 * r0 + sin(r0 * 0.21) * 0.35;
		float wheel = smoothstep(0.24, 0.17, abs(abs(across) - 1.35));
		float tread = smoothstep(0.2, 0.5, abs(fract(r0 * 3.2 + abs(fract(across * 4.0) - 0.5)) - 0.5));
		rut = wheel * smoothstep(ring + 1.0, ring + 4.0, r0) * smoothstep(road_end, road_end - 5.0, r0) * smoothstep(0.3, 0.55, broad * 0.4 + patches * 0.6 + 0.1);
		snow = mix(snow, mix(earth.rgb * 0.9, dust.rgb * 0.6, soil) * (0.75 + tread * 0.5), rut * 0.7);
	}
	vec3 asphalt = vec3(0.0);
	float joint = 0.0;
	float split = 0.0;
	if (road > 0.004) {
		vec3 stone = textureGrad(road_albedo, p / 5.0, px / 5.0, py / 5.0).rgb;
		asphalt = mix(vec3(dot(stone, vec3(0.3, 0.6, 0.1))), stone, 0.4) * mix(vec3(0.7, 0.73, 0.8), vec3(1.2, 1.22, 1.27), smoothstep(0.3, 0.7, broad));
		asphalt *= extra.b;
		// Плиты лили в разное время: у каждой свой тон, свежие заплаты темнее.
		asphalt *= mix(0.7, 1.22, cell.y) * mix(1.0, 0.55, step(0.86, cell.z));
		// Мелкий камень в бетоне вблизи.
		// Мельче точки экрана рисунок рябит, поэтому гаснет.
		float pixel = max(length(px), length(py));
		float gravel = (1.0 - smoothstep(5.0, 16.0, far)) * (1.0 - smoothstep(0.3, 0.8, pixel * 46.0));
		if (gravel > 0.0) {
			float pebble = grain_noise(p * 46.0);
			asphalt *= 1.0 + (smoothstep(0.62, 0.86, pebble) * 0.5 - (1.0 - smoothstep(0.1, 0.35, pebble)) * 0.3) * gravel;
		}
		// Песок наметает и на дороги.
		vec3 sweep = mix(cover.rgb * 0.62, dust.rgb, soil);
		asphalt = mix(asphalt, sweep, sand * smoothstep(0.42, 0.66, small * 0.5 + broad * 0.5) * 0.75);
		// Влажные следы шин на бетоне.
		asphalt *= 1.0 - rut * 0.35;
		// Стык: щель с отколотыми краями, в ней земля. Дальше щель тоньше точки экрана — гаснет.
		float chip = 0.018 + smoothstep(0.5, 0.78, small) * 0.14 * step(0.3, cell.y);
		joint = (1.0 - smoothstep(chip, chip + 0.02, rim)) * (1.0 - smoothstep(50.0, 110.0, far) * 0.7);
		// Трещины: у части плит, каждая по своему рисунку.
		if (cell.z < 0.62 && far < 70.0) {
			float vein = textureLod(noise_texture, p * 0.13 + cell.xy * 3.0, 1.0).r + (small - 0.5) * 0.22;
			split = (1.0 - smoothstep(0.005, 0.016, abs(vein - 0.5))) * (1.0 - smoothstep(0.03, 0.12, pixel));
		}
		vec3 filling = mix(asphalt * 0.4, min(sweep * 0.5, asphalt * 0.75), soil);
		asphalt = mix(asphalt, filling, max(joint, split * 0.85));
		// Сколотая кромка светлее старого верха, у самого края плиты натоптано.
		asphalt *= 1.0 + smoothstep(0.75, 0.95, road) * (1.0 - smoothstep(0.95, 1.0, road)) * 0.5;
		asphalt *= mix(0.8, 1.0, smoothstep(0.0, 0.5, rim));
		// Масло: мягкие пятна с тёмной серединой, а не ровные кляксы.
		float oil = textureGrad(noise_texture, p * 0.17 + 0.61, px * 0.17, py * 0.17).r;
		asphalt *= mix(1.0, 0.5, smoothstep(0.62, 0.86, oil + (small - 0.5) * 0.12));
	}
	if (ring > 0.0 && road > 0.004) {
		float r = length(p);
		float angle = atan(p.y, p.x);
		float worn = smoothstep(0.32, 0.5, small * 0.6 + arh.g * 0.4);
		// Предупреждающее кольцо: косые жёлтые полосы.
		float band = step(abs(r - ring), 0.42);
		float hatch = step(0.5, fract(angle * ring * 0.8 + r * 0.9));
		asphalt = mix(asphalt, mix(vec3(0.03), vec3(0.72, 0.42, 0.05), hatch), band * worn * 0.85);
		// Стрелки к воротам на шести дорогах.
		float turn = (fract(angle / 1.0471976) - 0.5) * 1.0471976 * r;
		float along = fract(r / 7.0) * 7.0 - 2.0;
		float arrow = step(abs(turn), 0.95) * step(abs(along - abs(turn) * 0.9), 0.24) * step(ring + 3.0, r) * step(r, road_end - 3.0);
		asphalt = mix(asphalt, vec3(0.62, 0.64, 0.66), arrow * worn * 0.7);
	}

	ALBEDO = mix(snow, asphalt, road) ;
	float detail = 1.0 - soil * (1.0 - road);
	if (detail > 0.01) {
		vec2 fine = p * 0.93;
		ALBEDO *= mix(1.0, crisp_grad(road_albedo, fine, px * 0.93, py * 0.93, far * 1.3), detail);
	}
	ALBEDO *= 1.0 - brink * 0.45;
	vec3 normal = vec3(relief.xy, 1.0);
	if (soil < 0.99) {
		normal = mix(textureGrad(snow_normal, p / 5.0, px / 5.0, py / 5.0).rgb, normal, soil);
	}
	if (road > 0.004) {
		normal = mix(normal, textureGrad(road_normal, p / 5.0, px / 5.0, py / 5.0).rgb, road);
	}
	if (bald > 0.01) {
		normal = mix(normal, textureGrad(road_normal, p / 2.7, px / 2.7, py / 2.7).rgb, bald);
	}
	normal.xy += slope;
	// Плиты просели по-разному: каждая ловит свет под своим углом.
	normal.xy += (cell.yz - 0.5) * 0.1 * road * (1.0 - joint);
	// Местами на бетоне лёд, он блестит.
	float puddle = wet * extra.r;
	float pool = middle * 0.85 + small * 0.15 + (0.5 - arh.b) * 0.05;
	float shore = 0.6 - puddle * 0.1;
	float frozen = road * step(0.01, extra.r);
	float ice = smoothstep(shore, shore + 0.012, pool) * frozen;
	// Берег лужи резкий: на плавном солнце рисовало белую обводку.
	float water = smoothstep(0.45, 0.6, ice);
	// Вокруг лужи бетон сырой: темнеет постепенно и не блестит.
	float damp = 0.7 * smoothstep(shore - 0.05, shore, pool) * frozen;
	// Дождь: лужи растут, вода собирается в ямках бетона и в колеях.
	float close = 1.0 - smoothstep(14.0, 30.0, far);
	float film = 0.0;
	if (style_wet > 0.01) {
		float low = middle * 0.7 + small * 0.2 + (0.5 - pit) * 0.22 + rut * 0.1 + joint * road * 0.05;
		float edge = 0.62 - style_wet * 0.13;
		float shape = smoothstep(edge, edge + 0.018, low);
		ice = max(ice, shape * style_wet * (1.0 - sand));
		water = max(water, smoothstep(0.45, 0.6, shape) * style_wet * (1.0 - sand));
		film = style_wet * (1.0 - ice);
		// Под дождём сырое всё: отдельной каймы у луж нет.
		damp *= 1.0 - film;
	}
	// Лёд ровный: неровности бетона под ним не видны, а сам он темнее.
	normal = mix(normal, vec3(0.5, 0.5, 1.0), max(water * 0.95, film * 0.35 * road));
	if (style_rain > 0.01 && close > 0.0) {
		// Круги от капель: в лужах чёткие, на мокром бетоне едва видны.
		vec2 rings = rain_rings(p) * close;
		normal.xy += vec2(rings.x, -rings.y) * (ice * 0.3 + film * 0.07);
	}
	ALBEDO *= mix(vec3(1.0), vec3(0.6, 0.61, 0.63), damp);
	ALBEDO *= mix(vec3(1.0), vec3(0.62, 0.7, 0.78), ice);
	ALBEDO *= 1.0 - film * 0.38;
	AO = mix(mix(1.0, relief.a, soil), arh.r, road * (1.0 - ice));
	AO = mix(AO, 1.0, ice);
	AO *= 1.0 - max(max(joint, split) * 0.6 * road, brink * 0.4);
	AO_LIGHT_AFFECT = 0.4 * soil;
	NORMAL_MAP = normal;
	NORMAL_MAP_DEPTH = 1.3;
	// Мокрый асфальт блестит и между лужами.
	ROUGHNESS = mix(mix(mix(mix(0.82, 0.45, slush * (1.0 - sand)), relief.b, soil), arh.g * (1.0 - earth.a * 0.45), road), 0.07, water);
	ROUGHNESS = mix(ROUGHNESS, mix(0.42, 0.2 + arh.g * 0.16, road), film);
	SPECULAR = mix(mix(0.4, 0.55, max(ice, film) * style_wet), 0.2, damp * (1.0 - water));
	// Искры на чистом снегу, только вблизи.
	float near = 1.0 - smoothstep(6.0, 20.0, far);
	EMISSION = vec3(0.8, 0.9, 1.0) * spark(p * 26.0 + floor(VIEW.xz * 3.0)) * near * (1.0 - road) * (1.0 - slush) * (1.0 - bald) * 0.8 * extra.g;
	if (veins.a > 0.01) {
		vec2 crack = style_cracks(noise_texture, p) * (1.0 - road * 0.9) * veins.a;
		// Вокруг трещины спёкшаяся тёмная корка.
		ALBEDO *= 1.0 - crack.y * 0.75;
		EMISSION += veins.rgb * (crack.x * 3.2 + crack.y * crack.y * 0.35);
	}
	EMISSION += style_rim(p);
}
