shader_type canvas_item;
// The app icon in a round frame, brought to life: its flame flickers, its light breathes and its eyes blink.
// Places are fractions of icon.png; measure them again if the icon changes.

uniform float time = 0.0;
uniform float open = 1.0;  // the eyes

const vec2 WICK = vec2(0.501, 0.205);
const vec2 EYES[2] = { vec2(0.4336, 0.4395), vec2(0.567, 0.4395) };
const vec2 LID = vec2(0.036, 0.072);

void fragment() {
	vec2 uv = UV;
	float in_flame = smoothstep(WICK.y, 0.08, UV.y) * smoothstep(0.0, 0.05, UV.y) * smoothstep(0.10, 0.03, abs(UV.x - WICK.x));
	uv.x += (sin(time * 7.0 + UV.y * 38.0) * 0.6 + sin(time * 11.3 + UV.y * 61.0) * 0.4) * 0.011 * in_flame;
	uv.y += sin(time * 6.1) * sin(time * 2.3) * 0.014 * in_flame;
	for (int i = 0; i < 2; i++) {
		vec2 d = UV - EYES[i];
		if (abs(d.x) < LID.x && abs(d.y) < LID.y) {
			uv.y = EYES[i].y + clamp(d.y / max(open, 0.08), -LID.y, LID.y);
		}
	}
	vec3 c = texture(TEXTURE, uv).rgb;
	c *= 1.0 + 0.14 * sin(time * 7.0) * sin(time * 2.9) * smoothstep(0.8, 0.0, distance(UV, WICK));
	float r = distance(UV, vec2(0.5)) * 2.0;
	c *= 1.0 - 0.6 * smoothstep(0.84, 1.0, r);  // the ring's shadow
	COLOR = vec4(c, COLOR.a * smoothstep(1.0, 1.0 - 2.0 * fwidth(r), r));
}
