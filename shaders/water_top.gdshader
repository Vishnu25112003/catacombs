shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;
// The well's surface seen from above, running back to the wall. shaders/water.gdshader is its front.

uniform sampler2D noise : repeat_enable, filter_linear;
varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float a = texture(noise, at / vec2(420.0, 300.0) + vec2(TIME * 0.030, TIME * 0.012)).r;
	float b = texture(noise, at / vec2(300.0, 220.0) - vec2(TIME * 0.024, TIME * 0.010)).r;
	float web = pow(1.0 - abs(a - b), 16.0);
	float back = clamp(-at.y / 300.0, 0.0, 1.0);
	ALBEDO = mix(vec3(0.030, 0.125, 0.125), vec3(0.006, 0.035, 0.042), back) + vec3(0.10, 0.20, 0.15) * web * (1.0 - back * 0.7);
	ALPHA = 0.9;
}
