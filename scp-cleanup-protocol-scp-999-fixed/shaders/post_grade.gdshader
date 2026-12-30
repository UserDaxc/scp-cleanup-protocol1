shader_type canvas_item;

// Кинематографичная пост-обработка поверх 3D: виньетка, плёночное зерно,
// слабая хроматическая аберрация по краям кадра.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette_strength : hint_range(0.0, 1.5) = 0.7;
uniform float grain_amount : hint_range(0.0, 0.2) = 0.03;
uniform float aberration : hint_range(0.0, 0.01) = 0.0016;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - vec2(0.5);
	float r2 = dot(dir, dir);

	vec2 off = dir * aberration * (r2 * 4.0);
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;

	col *= tint;

	float vig = pow(clamp(length(dir) * 1.45, 0.0, 1.0), 2.3);
	col *= 1.0 - vignette_strength * vig;

	float n = hash(uv * vec2(1920.0, 1080.0) + vec2(fract(TIME) * 97.0)) - 0.5;
	col += n * grain_amount;

	COLOR = vec4(col, 1.0);
}
