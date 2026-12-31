shader_type canvas_item;
render_mode unshaded;
// Rings of radio that travel outward and fade as the real signal does, or a map of how good the Wi-Fi is.
uniform vec2 size;
uniform sampler2D near : filter_linear;
uniform sampler2D far : filter_linear;
uniform vec4 at[8]; // x, y, metres from crest to crest, 1 for Wi-Fi
uniform vec4 colour[8];
uniform int count;
uniform float beat;
uniform bool cover;
uniform vec4 good : source_color;
uniform vec4 poor : source_color;

vec4 soft(sampler2D map, vec2 uv) { // real shadows of radio have soft edges, so the map is smeared over about 40 cm
	vec4 sum = texture(map, uv) * 2.0;
	for (int i = 0; i < 6; i++) { float a = float(i) * 1.0472; vec2 d = vec2(cos(a), sin(a)) / size; sum += texture(map, uv + d * 0.17) + texture(map, uv + vec2(-d.y, d.x) * 0.34) * 0.5; }
	return sum / 11.0;
}
void fragment() {
	vec2 p = UV * size;
	vec4 levels[2];
	levels[0] = soft(near, UV) * 90.0 - 110.0;
	levels[1] = count > 4 ? soft(far, UV) * 90.0 - 110.0 : vec4(-110.0);
	if (cover) {
		float best = -110.0;
		for (int k = 0; k < count; k++) if (at[k].w > 0.5) best = max(best, levels[k / 4][k % 4]);
		float quality = smoothstep(-80.0, -52.0, best);
		COLOR = vec4(mix(poor.rgb, good.rgb, smoothstep(0.15, 0.6, quality)), 0.6 * smoothstep(-82.0, -78.5, best));
	} else {
		vec3 sum = vec3(0.0);
		float all = 0.0;
		for (int k = 0; k < count; k++) {
			float level = levels[k / 4][k % 4];
			float strong = smoothstep(-84.0, -34.0, level);
			float wave = 0.5 + 0.5 * cos((distance(p, at[k].xy) / at[k].z - beat) * 6.283185);
			float a = strong * (0.14 + 0.72 * wave * wave);
			sum += colour[k].rgb * a;
			all += a;
		}
		COLOR = all > 0.001 ? vec4(sum / all, min(0.8, all)) : vec4(0.0);
	}
}
