// Круг задания на полу: обод с делениями, дуга, которая заполняется по мере работы,
// встречные пунктирные кольца и луч-развёртка. Вещи его закрывают: внутри здания так понятнее.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, blend_mix;

uniform vec3 color : source_color = vec3(1.0, 0.8, 0.25);
// Сколько сделано, от 0 до 1.
uniform float progress = 0.0;

float band(float r, float at, float width, float soft) {
	return smoothstep(at - width - soft, at - width, r) * (1.0 - smoothstep(at + width, at + width + soft, r));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float soft = max(fwidth(r) * 1.5, 0.004);
	// Угол от 0 до 1, отсчёт сверху по часовой стрелке.
	float turn = fract(atan(p.x, -p.y) / TAU + 1.0);
	float rim = band(r, 0.985, 0.006, soft);
	// Деления по ободу: каждое шестое длиннее.
	float cell = fract(turn * 48.0);
	float tick = step(abs(cell - 0.5), 0.06) * band(r, 0.93, mix(0.012, 0.03, step(fract(turn * 8.0 + 0.01), 0.125)), soft);
	// Дуга хода работы и её яркая голова.
	float done = step(turn, progress);
	float arc = band(r, 0.86, 0.035, soft) * done;
	float head = band(r, 0.86, 0.05, soft) * smoothstep(0.03, 0.0, abs(turn - progress)) * step(0.001, progress) * step(progress, 0.999);
	float track = band(r, 0.86, 0.035, soft) * 0.12;
	// Два пунктирных кольца крутятся навстречу друг другу, с работой — быстрее.
	float speed = 0.05 + progress * 0.25;
	float dash_a = step(fract(turn * 12.0 + TIME * speed), 0.55) * band(r, 0.7, 0.008, soft);
	float dash_b = step(fract(turn * 5.0 - TIME * speed * 1.7), 0.35) * band(r, 0.52, 0.014, soft);
	// Луч-развёртка: виден, пока идёт работа.
	float sweep = fract(turn - TIME * 0.45);
	float beam = pow(sweep, 6.0) * step(r, 0.84) * smoothstep(0.0, 0.2, r) * 0.35 * step(0.001, progress);
	// Волны к центру и мягкая заливка.
	float wave = (0.5 + 0.5 * sin(r * 26.0 + TIME * 3.0)) * step(r, 0.84) * 0.04 * (0.4 + progress);
	float fill = step(r, 0.84) * (0.03 + 0.07 * progress * progress);
	float glow = rim * 0.9 + tick * 0.7 + arc + head * 1.4 + track + dash_a * 0.6 + dash_b * 0.5 + beam + wave + fill;
	ALBEDO = mix(color, vec3(1.0), clamp(head + arc * 0.25, 0.0, 1.0));
	ALPHA = clamp(glow, 0.0, 1.0) * step(r, 1.0);
}
