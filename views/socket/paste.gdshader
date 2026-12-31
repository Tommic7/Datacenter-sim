shader_type canvas_item;
// Paste from its heights on a small grid: smooth between the squares, round at its edge, and shiny where it bulges.
uniform sampler2D heights : filter_nearest;
uniform vec4 colour : source_color;
uniform float shine = 0.4;
uniform vec2 light = vec2(-0.45, -0.8);

float cell(ivec2 at, ivec2 n) { return (any(lessThan(at, ivec2(0))) || any(greaterThanEqual(at, n))) ? 0.0 : texelFetch(heights, at, 0).r; }
vec4 weights(float t) { float s = 1.0 - t; return vec4(s * s * s, 3.0 * t * t * t - 6.0 * t * t + 4.0, 3.0 * s * s * s - 6.0 * s * s + 4.0, t * t * t) / 6.0; }
float height(vec2 at, ivec2 n) {
	vec2 p = at * vec2(n) - 0.5;
	ivec2 i = ivec2(floor(p));
	vec4 wx = weights(fract(p.x));
	vec4 wy = weights(fract(p.y));
	float sum = 0.0;
	for (int y = 0; y < 4; y++) for (int x = 0; x < 4; x++) sum += cell(i + ivec2(x - 1, y - 1), n) * wx[x] * wy[y];
	return sum;
}
void fragment() {
	ivec2 n = textureSize(heights, 0);
	float h = height(UV, n);
	vec2 e = 0.35 / vec2(n);
	vec2 slope = vec2(height(UV + vec2(e.x, 0.0), n) - h, height(UV + vec2(0.0, e.y), n) - h);
	float lit = clamp(dot(slope, -light) * 3.2, -0.4, 0.5);
	float edge = max(fwidth(h), 0.004);
	float gleam = pow(clamp(1.0 - length(slope - vec2(-0.03, -0.05)) * 9.0, 0.0, 1.0), 6.0) * smoothstep(0.12, 0.5, h);
	COLOR = vec4(colour.rgb * (1.0 + lit) + gleam * shine, smoothstep(0.022 - edge, 0.022 + edge, h) * (0.72 + 0.28 * smoothstep(0.03, 0.09, h)));
}
