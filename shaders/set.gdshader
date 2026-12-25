shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled;
// The crypt's set. Its light is already in the picture; vertex colour deepens the alcoves.

uniform sampler2D skin : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	ALBEDO = texture(skin, UV).rgb * COLOR.r;
}
