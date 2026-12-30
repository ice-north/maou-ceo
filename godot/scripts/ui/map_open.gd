extends ColorRect
# はじまりの物語 → 地図（場所えらび）の切りかえ（ユーザー指示 2026-12-30）。
# 物語の絵が ゆっくり暗くなり、地図が 巻物をひらくように、まん中から左右へあらわれる。押すと、すぐ終わる。

signal dark    # まっ暗になった（物語の画面をかたづける）
signal done

const DARKEN := 0.7
const HOLD := 0.35
const OPEN := 1.3
const WAIT_MAX := 4.0  # 地図がまだ描けていないとき、暗いまま待つ いちばん長い秒
const CODE := """shader_type canvas_item;
uniform float shade = 0.0;
uniform float at = 0.0;
uniform float soft = 0.22;
void fragment() {
	float d = abs(UV.x - 0.5) * 2.0;
	COLOR = vec4(0.0, 0.0, 0.0, shade * smoothstep(at - soft, at, d));
}
"""

var map: Control
var _tw: Tween
var _mat := ShaderMaterial.new()
var _is_dark := false
var _over := false

func _ready() -> void:
	size = Vector2(1280, 720)
	z_index = 60
	mouse_filter = Control.MOUSE_FILTER_STOP
	for m in ["pad_click", "pad_default", "pad_plain"]:
		set_meta(m, true)
	add_to_group("pad_first")
	var sh := Shader.new()
	sh.code = CODE
	_mat.shader = sh
	_put("shade", 0.0)
	_put("at", 0.0)
	material = _mat
	_tw = create_tween()
	_tw.tween_method(func(v: float): _put("shade", v), 0.0, 1.0, DARKEN)
	_tw.tween_callback(_now_dark)
	_tw.tween_interval(HOLD)
	_tw.tween_callback(_open)

func _put(key: String, v: float) -> void:
	_mat.set_shader_parameter(key, v)

func _now_dark() -> void:
	if not _is_dark:
		_is_dark = true
		dark.emit()

func _open() -> void:
	var t0 := Time.get_ticks_msec()
	while not _over and map != null and not map.map_ready and Time.get_ticks_msec() - t0 < WAIT_MAX * 1000:
		await get_tree().process_frame
	if _over:
		return
	_tw = create_tween()
	_tw.tween_method(func(v: float): _put("at", v), 0.0, 1.22, OPEN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_callback(finish)

func finish() -> void:
	if _over:
		return
	_over = true
	if _tw != null:
		_tw.kill()
	_now_dark()
	done.emit()

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		finish()
