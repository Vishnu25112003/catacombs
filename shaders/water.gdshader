shader_type canvas_item;
// Still crypt water: bent stone below, drifting light, a bright lip at the surface.

uniform sampler2D stone : repeat_enable, filter_linear;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform vec2 size = vec2(600.0, 98.0);

void fragment() {
	vec2 p = UV * size;
	float top = 8.0 + sin(p.x * 0.03 + TIME * 2.0) * 3.0 + sin(p.x * 0.071 - TIME * 1.3) * 1.6;
	float deep = p.y - top;
	float a = texture(noise, p / vec2(420.0, 170.0) + vec2(TIME * 0.030, TIME * 0.012)).r;
	float b = texture(noise, p / vec2(300.0, 130.0) - vec2(TIME * 0.024, TIME * 0.010)).r;
	float s = texture(stone, (p + vec2(a - 0.5, b - 0.5) * 46.0) / 512.0).r;
	float fade = clamp(deep / 80.0, 0.0, 1.0);
	float web = pow(1.0 - abs(a - b), 14.0) * (1.0 - fade);
	vec3 c = mix(vec3(0.09, 0.30, 0.30), vec3(0.01, 0.07, 0.09), fade) * (0.45 + 1.1 * s);
	c += vec3(0.30, 0.46, 0.36) * web * 0.55;
	float lip = smoothstep(4.0, 0.0, abs(deep - 1.5)) * (0.45 + 0.75 * b);
	c += vec3(0.62, 0.80, 0.70) * lip;
	COLOR = vec4(c, smoothstep(-1.0, 1.0, deep) * mix(0.62, 0.9, fade));
}
