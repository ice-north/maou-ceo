extends RefCounted
# 立ち絵が息をする動き：1枚の絵を、場所ごとに ほんの少しずらして描く（シェーダー）。絵は足さない。
# 話している人だけが動く。顔はゆがめない（頭は、胸の上下にのって そのままの形で動く）。足もとは動かない。
# 表にない人物は、これまでどおり止まった絵。数は、絵の幅・高さに対する割合（同じ人物は、どの表情も同じ場所に描いてある）。

const Motion = preload("res://scripts/ui/motion.gd")
const EASE := 0.35  # 話しはじめ・話し終わりに、動きが ふえる・おさまる秒

# breath＝胸が上がる高さ, chest＝[ここから上は同じだけ動く, ここから下は動かない], period＝ひと息の秒
# sway＝ゆれる所（3つまで）：box＝はんい, line＝[根もとx, y, 先x, y]（先ほど大きくゆれる）, move＝[横, 縦], period, phase
# jelly＝[のびちぢみ, 横ゆれ, 底のy, まん中のx]（ポヨンだけ）
const PARTS := {
	"secretary": {"breath": 0.0042, "chest": [0.33, 0.6], "period": 3.4, "sway": [
		{"box": [0.67, 0.22, 1.05, 0.76], "line": [0.67, 0.40, 0.96, 0.56], "move": [0.003, 0.008], "period": 3.4, "phase": 0.9},  # 羽
		{"box": [0.62, 0.20, 0.74, 0.60], "line": [0.64, 0.20, 0.65, 0.55], "move": [0.007, 0.0], "period": 4.1, "phase": 0.0},     # うしろの髪
		{"box": [0.60, 0.70, 0.82, 0.99], "line": [0.62, 0.70, 0.70, 0.94], "move": [0.012, 0.003], "period": 2.9, "phase": 2.0}]},  # しっぽ
	"lord": {"breath": 0.0038, "chest": [0.36, 0.68], "period": 3.8, "sway": [  # 3つの姿とも、体の場所は同じ
		{"box": [0.74, 0.40, 1.10, 1.10], "line": [0.70, 0.42, 0.95, 0.95], "move": [0.010, 0.0], "period": 4.6, "phase": 0.0},    # マントの右
		{"box": [-0.10, 0.48, 0.25, 0.89], "line": [0.25, 0.45, 0.08, 0.85], "move": [0.008, 0.002], "period": 4.6, "phase": 1.2},  # マントの左
		{"box": [0.04, 0.88, 0.34, 1.10], "line": [0.34, 0.94, 0.10, 0.90], "move": [0.002, 0.009], "period": 3.0, "phase": 2.0}]}, # しっぽ
	"slime": {"jelly": [0.016, 0.006, 0.77, 0.51], "period": 2.1},
}

const CODE := "shader_type canvas_item;
uniform float power = 0.0;
uniform float breath = 0.0;
uniform vec2 chest = vec2(0.3, 0.6);
uniform float period = 3.5;
uniform vec4 jelly = vec4(0.0);
uniform vec4 box[3];
uniform vec4 line[3];
uniform vec4 move[3];
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 uv = UV;
	vec2 d = vec2(0.0);
	float t = TIME * TAU;
	// 息：すうときは早く、はくときは ゆっくり
	float w = t / period;
	d.y -= breath * (0.5 + 0.5 * sin(w + 0.35 * sin(w))) * (1.0 - smoothstep(chest.x, chest.y, uv.y));
	for (int i = 0; i < 3; i++) {
		if (move[i].z <= 0.0) { continue; }
		vec2 a = smoothstep(box[i].xy, box[i].xy + 0.04, uv) * (1.0 - smoothstep(box[i].zw - 0.04, box[i].zw, uv));
		vec2 v = line[i].zw - line[i].xy;
		float k = clamp(dot(uv - line[i].xy, v) / dot(v, v), 0.0, 1.2);
		d += move[i].xy * a.x * a.y * k * k * sin(t / move[i].z + move[i].w - k * 0.9);
	}
	if (jelly.x > 0.0) {
		float h = clamp((jelly.z - uv.y) / 0.55, 0.0, 1.0);
		float s = sin(w);
		d.y -= jelly.x * s * h;
		d.x += (uv.x - jelly.w) * -jelly.x * 1.6 * s * sin(h * PI) + jelly.y * h * h * sin(w * 0.5 + 0.6);
	}
	uv -= d * power;
	COLOR = texture(TEXTURE, uv) * tint;
}"
static var _shader: Shader

# art＝絵のファイル名のはじめ（"secretary" など）。talking＝いま話しているか
static func apply(t: TextureRect, art: String, talking: bool) -> void:
	if not PARTS.has(art) or t.texture == null or Motion.reduced:
		t.material = null
		t.remove_meta("breath")
		return
	if t.get_meta("breath", "") != art:
		t.set_meta("breath", art)
		t.material = _material(PARTS[art])
	var m := t.material as ShaderMaterial
	var to := 1.0 if talking else 0.0
	if t.has_meta("breath_tween"):
		var old = t.get_meta("breath_tween")
		if old is Tween and old.is_valid():
			old.kill()
	if m.get_shader_parameter("power") == to:
		return
	var tw := t.create_tween()
	tw.tween_property(m, "shader_parameter/power", to, EASE)
	t.set_meta("breath_tween", tw)

static func _material(p: Dictionary) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("power", 0.0)
	m.set_shader_parameter("period", p.period)
	m.set_shader_parameter("breath", p.get("breath", 0.0))
	var c: Array = p.get("chest", [0.3, 0.6])
	m.set_shader_parameter("chest", Vector2(c[0], c[1]))
	var j: Array = p.get("jelly", [0, 0, 0, 0])
	m.set_shader_parameter("jelly", Vector4(j[0], j[1], j[2], j[3]))
	var boxes := PackedVector4Array()
	var lines := PackedVector4Array()
	var moves := PackedVector4Array()
	var sway: Array = p.get("sway", [])
	for i in 3:
		var s: Dictionary = sway[i] if i < sway.size() else {"box": [0, 0, 0, 0], "line": [0, 0, 1, 1], "move": [0, 0], "period": 0, "phase": 0}
		boxes.append(Vector4(s.box[0], s.box[1], s.box[2], s.box[3]))
		lines.append(Vector4(s.line[0], s.line[1], s.line[2], s.line[3]))
		moves.append(Vector4(s.move[0], s.move[1], s.period, s.phase))
	m.set_shader_parameter("box", boxes)
	m.set_shader_parameter("line", lines)
	m.set_shader_parameter("move", moves)
	return m
