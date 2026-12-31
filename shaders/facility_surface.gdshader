shader_type spatial;

// Процедурная поверхность помещения: бетон / плитка / металл / кирпич / ковёр.
// Работает в мировых координатах (triplanar по доминирующей оси нормали),
// поэтому текстура не растягивается на стенах любого размера.

uniform int pattern : hint_range(0, 4) = 0;  // 0 бетон, 1 плитка, 2 металл, 3 кирпич, 4 ковёр
uniform vec4 color_a : source_color = vec4(0.40, 0.40, 0.42, 1.0);
uniform vec4 color_b : source_color = vec4(0.25, 0.25, 0.27, 1.0);
uniform vec4 grime_color : source_color = vec4(0.03, 0.03, 0.03, 1.0);
uniform float tile_size = 1.0;                // размер одного «модуля» в метрах
uniform float grime_amount : hint_range(0.0, 1.0) = 0.5;
uniform float base_roughness : hint_range(0.0, 1.0) = 0.8;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;  // влажные блестящие пятна

varying vec3 w_pos;
varying vec3 w_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(w_nrm);
	vec2 uv;
	float up = 0.0;
	if (n.y > n.x && n.y > n.z) {
		uv = w_pos.xz;
		up = 1.0;
	} else if (n.x > n.z) {
		uv = w_pos.zy;
	} else {
		uv = w_pos.xy;
	}
	uv /= tile_size;

	float large = fbm(uv * 0.35 + 3.7);
	float mid = fbm(uv * 1.7);
	float fine = vnoise(uv * 24.0);

	vec3 col = mix(color_a.rgb, color_b.rgb, large);
	float rough = base_roughness;
	float metal = metallic_amount;
	float seam = 0.0;

	if (pattern == 0) {
		// Бетон: стыки плит, мелкие поры, разводы
		vec2 g = fract(uv);
		vec2 d = min(g, 1.0 - g);
		seam = 1.0 - smoothstep(0.0, 0.012, min(d.x, d.y));
		col *= 0.9 + 0.2 * mid;
		col *= 0.92 + 0.12 * fine;
		float pit = smoothstep(0.78, 0.9, vnoise(uv * 11.0));
		col *= 1.0 - pit * 0.25;
	} else if (pattern == 1) {
		// Плитка 0.5 м с тёмной затиркой
		vec2 tuv = uv * 2.0;
		vec2 id = floor(tuv);
		vec2 g = fract(tuv);
		vec2 d = min(g, 1.0 - g);
		float grout = 1.0 - smoothstep(0.015, 0.035, min(d.x, d.y));
		float tint = hash21(id);
		col = mix(color_a.rgb, color_b.rgb, tint * 0.6 + large * 0.4);
		col *= 0.95 + 0.1 * fine;
		seam = grout;
		rough = mix(0.25, 0.6, mid);
	} else if (pattern == 2) {
		// Металлические панели с заклёпками и шлифовкой
		vec2 g = fract(uv);
		vec2 d = min(g, 1.0 - g);
		seam = 1.0 - smoothstep(0.0, 0.015, min(d.x, d.y));
		float rivet = 1.0 - smoothstep(0.012, 0.018, length(d - vec2(0.06)));
		float brushed = vnoise(vec2(uv.x * 4.0, uv.y * 90.0));
		col *= 0.9 + 0.2 * brushed;
		col = mix(col, col * 1.4, rivet);
		rough = mix(0.35, 0.7, mid);
		metal = max(metal, 0.7);
	} else if (pattern == 3) {
		// Кирпичная кладка 0.5 x 0.2 м
		vec2 buv = vec2(uv.x * 2.0, uv.y * 5.0);
		float row = floor(buv.y);
		buv.x += mod(row, 2.0) * 0.5;
		vec2 id = vec2(floor(buv.x), row);
		vec2 g = fract(buv);
		vec2 d = min(g, 1.0 - g);
		float mortar = 1.0 - smoothstep(0.010, 0.016, min(d.x * 0.5, d.y * 0.2));
		float tint = hash21(id);
		col = mix(color_a.rgb, color_b.rgb, tint);
		col *= 0.85 + 0.3 * mid;
		col = mix(col, grime_color.rgb * 2.0 + vec3(0.08), mortar);
		rough = 0.9;
	} else {
		// Ковёр: ворс
		float fibre = vnoise(uv * 60.0) * 0.6 + vnoise(uv * 140.0) * 0.4;
		col = mix(color_a.rgb, color_b.rgb, large * 0.7 + 0.15);
		col *= 0.8 + 0.4 * fibre;
		rough = 1.0;
	}

	// Грязь: внизу стен, под потолком, разводы и швы
	float low = (1.0 - smoothstep(0.0, 1.6, w_pos.y)) * (1.0 - up);
	float high = smoothstep(3.2, 4.5, w_pos.y) * (1.0 - up);
	float stains = smoothstep(0.55, 0.85, fbm(uv * 0.8 + 11.0));
	float g_amt = clamp((low * 0.7 + high * 0.5 + stains * 0.8 + seam * 0.9) * grime_amount, 0.0, 1.0);
	col = mix(col, grime_color.rgb, g_amt * 0.75);
	rough = mix(rough, 0.95, g_amt);
	// Влажные блестящие участки
	rough = mix(rough, 0.12, wetness * smoothstep(0.35, 0.8, large) * (1.0 - g_amt * 0.5));

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = metal * (1.0 - g_amt * 0.5);
}
