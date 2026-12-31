shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;
// A wall candle's flame, one small square per lamp.

uniform sampler2D body : source_color, filter_linear_mipmap;
uniform sampler2D core : source_color, filter_linear_mipmap;
const float FRAMES = 12.0;
varying flat float lamp;

void vertex() {
	lamp = float(INSTANCE_ID);
}

void fragment() {
	vec2 cell = vec2((clamp(UV.x, 0.02, 0.98) + mod(floor(TIME * 16.0) + lamp * 5.0, FRAMES)) / FRAMES, UV.y);
	vec4 b = textureLod(body, cell, 0.0);
	vec4 c = textureLod(core, cell, 0.0);
	ALBEDO = mix(b.rgb * b.a * vec3(1.0, 0.44, 0.05), c.rgb, c.a);
}
