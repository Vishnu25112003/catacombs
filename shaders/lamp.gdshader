shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;
// A wall candle's flame and the glow around it, one square per lamp.

uniform sampler2D body : source_color, filter_linear_mipmap;
uniform sampler2D core : source_color, filter_linear_mipmap;
const float FRAMES = 12.0;
varying flat float lamp;

void vertex() {
	lamp = float(INSTANCE_ID);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float flicker = 1.0 + 0.2 * sin(TIME * 7.0 + lamp) * sin(TIME * 2.9 + lamp * 2.0);
	float glow = pow(clamp(1.0 - length(p), 0.0, 1.0), 1.6) * 0.38 * flicker;
	// The flame fills a small window whose foot is at the square's centre.
	vec2 f = (p - vec2(-0.036, -0.112)) / vec2(0.072, 0.120);
	float shown = step(0.0, f.x) * step(f.x, 1.0) * step(0.0, f.y) * step(f.y, 1.0);
	vec2 cell = vec2((clamp(f.x, 0.02, 0.98) + mod(floor(TIME * 16.0) + lamp * 5.0, FRAMES)) / FRAMES, f.y);
	vec4 b = textureLod(body, cell, 0.0);
	vec4 c = textureLod(core, cell, 0.0);
	vec3 fire = mix(b.rgb * b.a * vec3(1.0, 0.44, 0.05), c.rgb, c.a) * shown;
	ALBEDO = pow(vec3(1.0, 0.62, 0.27) * glow, vec3(2.2)) + fire;
}
