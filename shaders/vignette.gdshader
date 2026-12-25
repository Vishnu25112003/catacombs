shader_type canvas_item;
// Darkens the corners in a match, and flushes the edges red when you are hurt.

uniform float hurt = 0.0;
uniform vec3 wine : source_color = vec3(0.62, 0.12, 0.22);

void fragment() {
	vec2 v = UV - 0.5;
	float edge = smoothstep(0.16, 0.5, dot(v, v));
	COLOR = vec4(mix(vec3(0.02, 0.05, 0.06), wine, hurt), edge * mix(0.6, 0.85, hurt));
}
