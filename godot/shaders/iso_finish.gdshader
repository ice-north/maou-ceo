shader_type canvas_item;
// 斜めの画面の仕上げ（patrol_view.gd）：明るい所の にじみ・色の深み・まわりの暗さ・上下のはしの ぼかし。
// 文字・体力の線・吹き出しは、この上に描くので ぼけない。
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float bloom = 0.6;
uniform float blur = 1.0;   // 上下のはしの ぼかし（0＝なし）
uniform float grade = 1.0;

vec3 pick(vec2 uv, float lod, vec2 lo, vec2 hi) {
	return textureLod(screen, clamp(uv, lo, hi), lod).rgb;
}
vec3 soft(vec2 uv, float lod, vec2 px, vec2 lo, vec2 hi) {
	vec2 s = px * exp2(lod) * 0.75;
	return (pick(uv + s, lod, lo, hi) + pick(uv - s, lod, lo, hi) + pick(uv + vec2(s.x, -s.y), lod, lo, hi) + pick(uv + vec2(-s.x, s.y), lod, lo, hi)) * 0.25;
}
vec3 hot(vec3 c) {
	float l = max(c.r, max(c.g, c.b));
	return c * smoothstep(0.42, 0.95, l);
}

void fragment() {
	vec2 k = vec2(dFdx(SCREEN_UV.x) / dFdx(UV.x), dFdy(SCREEN_UV.y) / dFdy(UV.y));
	vec2 a = SCREEN_UV - UV * k;
	vec2 b = a + k;
	vec2 m = SCREEN_PIXEL_SIZE * 2.0;
	vec2 lo = min(a, b) + m;
	vec2 hi = max(a, b) - m;
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float off = smoothstep(0.38, 0.54, abs(UV.y - 0.5)) * blur;
	if (off > 0.01) {
		c = mix(c, soft(SCREEN_UV, 0.6 + off * 1.1, SCREEN_PIXEL_SIZE, lo, hi), min(1.0, off * 1.6));
	}
	vec3 h = hot(soft(SCREEN_UV, 2.0, SCREEN_PIXEL_SIZE, lo, hi)) * 0.35 + hot(soft(SCREEN_UV, 3.0, SCREEN_PIXEL_SIZE, lo, hi)) * 0.35
		+ hot(soft(SCREEN_UV, 4.0, SCREEN_PIXEL_SIZE, lo, hi)) * 0.3 + hot(soft(SCREEN_UV, 5.0, SCREEN_PIXEL_SIZE, lo, hi)) * 0.25;
	c += h * bloom * vec3(1.0, 0.86, 0.7);
	// 色：暗い所は青むらさき、明るい所は あたたかく
	float m0 = max(c.r, max(c.g, c.b));  // 明るすぎる所は、色あいを変えずに おさえる
	if (m0 > 0.72) {
		c *= (0.72 + 0.28 * (1.0 - exp(-(m0 - 0.72) / 0.45))) / m0;
	}
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 g = c * mix(vec3(0.86, 0.94, 1.22), vec3(1.07, 1.0, 0.92), smoothstep(0.03, 0.45, l));
	g = clamp(mix(vec3(l), g, 0.88), 0.0, 1.0);
	g = mix(g, g * g * (3.0 - 2.0 * g), 0.28);
	c = mix(c, g, grade);
	vec2 v = (UV - 0.5) * vec2(1.0, 1.05);
	c *= 1.0 - smoothstep(0.38, 0.78, length(v)) * 0.55;
	COLOR = vec4(c, 1.0);
}
