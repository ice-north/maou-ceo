extends RefCounted
# 絵のワイプ：左から右へ、新しい絵が ふちをぼかしながら あらわれる（ユーザー指示 2026-12-29）。
# オープニングの語り（opening_view.gd）と、会話の名場面の絵（talk_view.gd）で使う。

const TIME := 0.8
const SOFT := 0.16  # ぼかすはば（画面のはばを1として）
const CODE := """shader_type canvas_item;
uniform float at = 1.2;
uniform float soft = 0.16;
uniform float wide = 1280.0;
varying float x;
void vertex() { x = VERTEX.x / wide; }
void fragment() { COLOR.a *= 1.0 - smoothstep(at - soft, at, x); }
"""
static var _shader: Shader

# items（同じ大きさの絵）を、まとめて左から右へ出す。終わったら done。返すのは動き（とちゅうで止めるときに kill する）
static func run(host: Node, items: Array, done := Callable()) -> Tween:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("soft", SOFT)
	m.set_shader_parameter("at", 0.0)
	for t in items:
		m.set_shader_parameter("wide", t.size.x)
		t.material = m
	var tw := host.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("at", v), 0.0, 1.0 + SOFT, TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		for t in items:
			if is_instance_valid(t):
				t.material = null
		if done.is_valid():
			done.call())
	return tw
