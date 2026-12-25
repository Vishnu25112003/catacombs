shader_type canvas_item;
// The rendered wall behind the menus, with low drifting fog and a soft vignette.

uniform sampler2D noise : repeat_enable, filter_linear;
uniform sampler2D depth : hint_default_black, filter_linear;
uniform vec2 sway = vec2(0.0);
uniform vec2 size = vec2(1280.0, 720.0);

void fragment() {
	vec2 p = SCREEN_UV * size;
	// Near parts slide against far ones; the picture's own edges stay put.
	vec2 rim = smoothstep(vec2(0.0), vec2(0.05), min(UV, 1.0 - UV));
	vec2 from = UV;
	for (int i = 0; i < 3; i++) {
		from = UV + sway * rim * (texture(depth, from).r - 0.5);
	}
	vec3 c = texture(TEXTURE, from).rgb;
	float a = texture(noise, p / 1100.0 + vec2(TIME * 0.010, 0.0)).r;
	float b = texture(noise, p / 700.0 - vec2(TIME * 0.016, TIME * 0.004)).r;
	c += vec3(0.16, 0.27, 0.27) * a * b * smoothstep(0.35, 1.05, SCREEN_UV.y) * 0.8;
	vec2 v = SCREEN_UV - 0.5;
	COLOR = vec4(c * (1.0 - dot(v, v) * 0.9), COLOR.a);  // so it can fade
}
