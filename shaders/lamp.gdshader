shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;
// The glow around a wall candle. It covers much of the screen, so it does as little as it can for each pixel;
// the flame itself is lamp_fire.gdshader.

const float RADIUS = 200.0;
varying flat vec3 tint;
varying vec2 at;

void vertex() {
	float lamp = float(INSTANCE_ID);
	float flicker = 1.0 + 0.2 * sin(TIME * 7.0 + lamp) * sin(TIME * 2.9 + lamp * 2.0);
	tint = pow(vec3(1.0, 0.62, 0.27) * 0.38 * flicker, vec3(2.2));
	at = VERTEX.xy / RADIUS;
}

void fragment() {
	ALBEDO = tint * pow(max(1.0 - length(at), 0.0), 3.52);
}
