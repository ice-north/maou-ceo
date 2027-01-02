shader_type canvas_item;
// 斜めの床と壁（iso_ground.gd）：絵の明るさを「でこぼこ」とみなし、近くの火の向きで 石の角を光らせ、みぞを沈める。
// 明るい所・暗い所そのもの（頂点の色）は変えない。火のゆらぎは lamp.w に入ってくる。
render_mode unshaded;
const int MAX = 24;
uniform int count = 0;
uniform vec4 lamp[24];        // xy＝場所（ground の中の座標）、z＝とどく はなれ、w＝強さ（ゆらぎ込み）
uniform vec3 lamp_color[24];
uniform float relief = 2.0;
uniform float warm = 0.16;
varying vec2 at;
varying vec4 base;

uniform float clock = 0.0;

float dot_at(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float mist(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dot_at(i), dot_at(i + vec2(1.0, 0.0)), f.x), mix(dot_at(i + vec2(0.0, 1.0)), dot_at(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = VERTEX;
	base = COLOR;
}

float gray(sampler2D tex, vec2 uv, vec2 lo, vec2 hi) {
	return dot(texture(tex, clamp(uv, lo, hi)).rgb, vec3(0.3, 0.55, 0.15));
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec2 px = UV * vec2(384.0, 256.0);
	if (px.x > 256.0 && px.y > 192.0) {  // 影・ふちの線は そのまま
		COLOR = t * base;
	} else {
		// となりの絵（床・上の面・横の面）を ひろわないように
		vec2 lo = px.x < 256.0 ? vec2(0.5) : px.y < 128.0 ? vec2(256.5, 0.5) : vec2(256.5, 128.5);
		vec2 hi = px.x < 256.0 ? vec2(255.5) : px.y < 128.0 ? vec2(383.5, 127.5) : vec2(383.5, 191.5);
		lo /= vec2(384.0, 256.0);
		hi /= vec2(384.0, 256.0);
		vec2 ux = dFdx(UV) / max(abs(dFdx(at.x)), 0.0001);
		vec2 uy = dFdy(UV) / max(abs(dFdy(at.y)), 0.0001);
		vec2 g = vec2(gray(TEXTURE, UV + ux, lo, hi) - gray(TEXTURE, UV - ux, lo, hi), gray(TEXTURE, UV + uy, lo, hi) - gray(TEXTURE, UV - uy, lo, hi));
		float rel = 0.0;
		vec3 add = vec3(0.0);
		for (int i = 0; i < count; i++) {
			vec2 d = (lamp[i].xy - at) * vec2(1.0, 1.7);
			float a = clamp(1.0 - length(d) / lamp[i].z, 0.0, 1.0);
			a = a * a * (3.0 - 2.0 * a) * lamp[i].w;
			rel += a * dot(normalize(d + vec2(0.001)), -g);
			add += lamp_color[i] * a;
		}
		float open = smoothstep(0.12, 0.8, max(base.r, max(base.g, base.b)));  // 岩の中までは 光らせない
		vec3 c = t.rgb * base.rgb * (1.0 + clamp(rel * relief * 2.0, -0.55, 1.1) * open);
		c += t.rgb * add * warm * open;
		// 床の低い所を、うすい霧が ゆっくり ながれる（明るい所では見えない）
		float f = mist(at * vec2(0.011, 0.022) + vec2(clock * 0.035, clock * 0.012)) * 0.6 + mist(at * vec2(0.027, 0.054) - vec2(clock * 0.05, 0.0)) * 0.4;
		c += vec3(0.30, 0.27, 0.46) * smoothstep(0.45, 0.85, f) * 0.20 * smoothstep(0.2, 0.45, max(base.r, base.b)) * (1.0 - smoothstep(0.75, 1.15, base.r));
		COLOR = vec4(c, t.a * base.a);
	}
}
