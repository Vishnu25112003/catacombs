shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;
// Things standing inside the set: urns, bones, wall candles and chains.

uniform sampler2D skin : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 c = texture(skin, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
