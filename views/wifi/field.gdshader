shader_type canvas_item;
render_mode blend_disabled, unshaded;
// How strong four transmitters arrive at every spot, one in each colour channel. The same sum as rules/wifi.gd, worked out
// once after a change. Stored as (dBm + 110) / 90.
uniform vec2 size;
uniform vec4 from[4]; // x, y, dBm at one metre, 1 when it exists
uniform vec4 walls[96];
uniform vec4 loss[96]; // dB, for each of the four
uniform int count;

float side(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }
bool crosses(vec2 a, vec2 r, vec4 w) {
	vec2 s = w.zw - w.xy;
	float d = side(r, s);
	if (abs(d) < 1e-6) return false;
	float t = side(w.xy - a, s) / d;
	float u = side(w.xy - a, r) / d;
	return t > 0.0 && t < 1.0 && u >= 0.0 && u <= 1.0;
}
void fragment() {
	vec2 p = UV * size;
	vec4 sum = vec4(0.0);
	for (int k = 0; k < 4; k++) {
		if (from[k].w < 0.5) continue;
		float level = from[k].z - 22.0 * log(max(0.5, distance(p, from[k].xy))) / 2.302585;
		vec2 r = p - from[k].xy;
		for (int i = 0; i < count; i++) if (crosses(from[k].xy, r, walls[i])) level -= loss[i][k];
		sum[k] = clamp((level + 110.0) / 90.0, 0.0, 1.0);
	}
	COLOR = sum;
}
