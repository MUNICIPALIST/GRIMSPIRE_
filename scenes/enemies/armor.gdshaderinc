// Общая броня врагов: листы внахлёст, заклёпки, сколы на рёбрах, царапины, потёки, пыль.
// Подключают boss_armor.gdshader и carrier_metal.gdshader. Перед ним нужен map_style.gdshaderinc.

float cell_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973) + 0.17);
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Угловатый камуфляж: пространство режут три набора косых плоскостей.
vec3 splinter_paint(vec3 q, vec3 a, vec3 b, vec3 c, float share_b, float share_c) {
	vec3 cut = floor(vec3(dot(q, vec3(0.86, 0.42, 0.28)), dot(q, vec3(-0.35, 0.8, 0.49)) * 1.3, dot(q, vec3(0.31, -0.47, 0.83)) * 0.8) + 0.37);
	float lot = cell_hash(cut);
	return mix(mix(a, b, step(1.0 - share_b, lot)), c, 1.0 - step(share_c, lot));
}

// Точка на плоскости листа. Оси листа отдаёт в along_u и along_v.
vec2 lay_flat(vec3 p, vec3 side, out vec3 along_u, out vec3 along_v) {
	if (side.y > max(side.x, side.z)) {
		along_u = vec3(1.0, 0.0, 0.0);
		along_v = vec3(0.0, 0.0, 1.0);
		return p.xz;
	}
	along_v = vec3(0.0, 1.0, 0.0);
	if (side.x > side.z) {
		along_u = vec3(0.0, 0.0, 1.0);
		return p.zy;
	}
	along_u = vec3(1.0, 0.0, 0.0);
	return p.xy;
}

// color — цвет до износа, paint — краска листа, coat — где она есть, cavity — тень щелей (1 — светло),
// bend — кривизна на метр, wall — 0 на горизонтальных листах, up — насколько грань смотрит в небо.
// Возвращает наклон поверхности вдоль осей листа.
vec2 wear_armor(inout vec3 color, inout float rough, inout float metal, vec3 paint, vec2 flat_point, vec2 sheet,
		float coat, float cavity, float bend, float wall, float up, float away, float wear, float dirt) {
	float blot = grain_noise(flat_point * 0.9 + 1.7);
	// Узор мельче точки экрана сводим к ровному тону, иначе издали он рябит.
	vec2 step_size = fwidth(flat_point);
	float pixel = max(step_size.x, step_size.y);
	float patches = mix(grain_noise(flat_point * 7.0 + 5.0), 0.5, smoothstep(0.05, 0.12, pixel));
	float specks = mix(grain_noise(flat_point * 36.0), 0.5, smoothstep(0.01, 0.025, pixel));
	// Мелкие детали и трубы — один лист, без стыков.
	float jointed = step(max(sheet.x, sheet.y), 4.0);

	// Листы внахлёст, как кирпичи. Издали стыки гаснут: иначе рябят.
	float sharp = smoothstep(0.035, 0.012, pixel) * coat * jointed;
	vec2 tile = flat_point / sheet;
	tile.x += floor(mod(tile.y, 2.0)) * 0.5;
	vec2 id = floor(tile);
	vec2 inside = (fract(tile) - 0.5) * sheet;
	vec2 to_edge = sheet * 0.5 - abs(inside);
	float edge = min(to_edge.x, to_edge.y);
	float seam = (1.0 - smoothstep(0.008, 0.02, edge)) * sharp;
	float slope = (1.0 - smoothstep(0.018, 0.04, edge)) * sharp;
	vec2 lean = to_edge.x < to_edge.y ? vec2(sign(inside.x), 0.0) : vec2(0.0, sign(inside.y));
	// Каждый лист чуть своего оттенка: их меняли по одному.
	float plate = cell_hash(vec3(id, 3.0));
	// Краска выгорела неровно: ровный цвет выглядит пластмассой.
	color = mix(color, paint * (0.8 + plate * 0.26) * (0.72 + blot * 0.36 + patches * 0.24), coat);

	// Заклёпки вдоль края.
	vec2 knot = abs(fract(flat_point / 0.17) - 0.5) * 0.17;
	vec2 bolt_at = to_edge.x < to_edge.y ? vec2(to_edge.x - 0.065, knot.y) : vec2(knot.x, to_edge.y - 0.065);
	float bolt_far = length(bolt_at);
	float bolted = smoothstep(0.012, 0.005, pixel) * coat * jointed * step(0.35, plate);
	float bolt = (1.0 - smoothstep(0.013, 0.018, bolt_far)) * bolted;
	float bolt_rim = (1.0 - smoothstep(0.018, 0.028, bolt_far)) * (1.0 - bolt) * bolted;

	// Голая сталь на рёбрах и пятнами.
	float worn = smoothstep(6.0, 22.0, bend) * smoothstep(0.018, 0.007, pixel);
	float chip = smoothstep(0.76, 0.80, patches * 0.55 + specks * 0.45 + worn * 0.18 + (1.0 - smoothstep(0.02, 0.09, edge)) * 0.13 * jointed);
	// Сколы собраны кучками и по краям: рассыпанные ровно, они похожи на конфетти.
	chip *= max(smoothstep(0.52, 0.66, blot), max(worn, (1.0 - smoothstep(0.03, 0.1, edge)) * jointed) * 0.8);
	chip = clamp(chip * wear * coat, 0.0, 1.0);
	color = mix(color, vec3(0.27, 0.262, 0.255), chip * 0.85);
	rough = mix(rough, 0.33, chip);
	metal = mix(metal, 0.9, chip);
	// Длинные царапины от осколков.
	float scratch = smoothstep(0.86, 0.93, grain_noise(vec2(flat_point.x * 1.1 + flat_point.y * 0.5, flat_point.y * 34.0 - flat_point.x * 9.0))) * smoothstep(0.5, 0.7, blot) * coat * wear * smoothstep(0.02, 0.008, pixel);
	color = mix(color, color * 1.7 + 0.03, scratch * 0.6);

	color = mix(color, vec3(0.012), seam * 0.85);
	color = mix(color, color * 1.25 + 0.01, bolt);
	color *= 1.0 - bolt_rim * 0.6;
	rough = mix(rough, 0.9, seam);

	// Потёки вниз от стыков и грязь в тенях.
	float run = smoothstep(0.55, 0.85, grain_noise(vec2(flat_point.x * 6.0, flat_point.y * 0.55))) * wall;
	float grime = clamp(((1.0 - cavity) * 0.6 + run * 0.4 + smoothstep(0.55, 0.85, blot) * 0.25) * dirt, 0.0, 0.75) * (1.0 - chip);
	color = mix(color, vec3(0.045, 0.038, 0.03), grime * 0.7);
	rough = mix(rough, 0.92, grime * 0.7);
	// Пыль места, по которому он идёт.
	float top = smoothstep(0.5, 0.95, up) * dirt * (0.25 + 0.5 * blot);
	color = mix(color, style_ground_a.rgb * 0.85 + 0.04, top * 0.4);
	rough = mix(rough, 0.92, top * 0.5);
	metal *= 1.0 - max(grime, top) * 0.6;
	return lean * slope * 0.55;
}
