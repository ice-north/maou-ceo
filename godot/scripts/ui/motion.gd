extends Control
# 地図の画面の「動き」：月が進むときの空の色（夕方→夜→朝）と こよみ、上の帯のお金の数え上げ。
# 動くのは、何かが変わったときだけ。ゲームの状態は先に決まっていて、ここは見せるだけ（結果は変えない）。
# この層そのものは、街と店の夜の明かりを描く（地図のすぐ上、上下の帯より下に置く）。

const UI = preload("res://scripts/ui/ui.gd")
const Core = preload("res://scripts/core/company_core.gd")
const DUSK := 0.45      # 月末：昼 → 夜
const DAWN := 0.55      # 月末を終えた：夜 → 朝
const CYCLE := 0.9      # しずかな月：ひとまわり
const COUNT := 0.6      # お金を数える秒
const FLOAT_TIME := 1.3 # 「+120」が出ている秒
const NIGHT := 0.5      # 空の時こく（0＝昼、0.5＝夜、1＝つぎの昼）
const SKY := [[0.0, Color.WHITE], [0.24, Color(1.0, 0.76, 0.58)], [0.45, Color(0.5, 0.5, 0.82)], [0.55, Color(0.5, 0.5, 0.82)], [0.78, Color(1.0, 0.84, 0.84)], [1.0, Color.WHITE]]

static var reduced := false  # メニューの「動き：すくなめ」。まとめて止める

var map: Control
var bar: Control            # 上の帯の、お金の箱の上に重ねる所
var veil: Control           # 夜になるまでの間、クリックを受けてとばす
var paused := false         # 上の帯が見えていない間は、数えない
var sky := 0.0
var _tween: Tween
var _waiting: Control       # 夜になってから出す小窓
var _last_turn := -1
var _was_closing := false
var _shown := {}            # いま見せている数（"vita"・"maka"・"gold"）
var _count := {}            # 数えている途中 {key: {from, to, t}}
var _labels := {}           # 数の字と、箱のまん中の x
static var _glow: GradientTexture2D

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD  # 光は足し算

# ===== 月が進む =====
# 描き直しのたびに呼ぶ。前とくらべて、月末に入った・終わった・しずかに進んだ を見分ける。
# 月末に入ったときは true（けっかの小窓は、夜になってから出す）
func month(turn: int, closing: bool, hidden: bool) -> bool:
	var first := _last_turn < 0
	var moved := not first and turn != _last_turn
	var was := _was_closing
	_last_turn = turn
	_was_closing = closing
	if first or reduced or hidden:
		if first or moved or closing != was or reduced:
			_stop()
			_set_sky(NIGHT if closing else 0.0)
		return false
	if closing and not was:
		_go(0.0, NIGHT, DUSK)
		return true
	if was and not closing:
		_go(NIGHT, 1.0, DAWN)
	elif moved and not closing:
		_go(0.0, 1.0, CYCLE)
	return false

func busy() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()

func _stop() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_show_waiting()

func _go(from: float, to: float, sec: float) -> void:
	_stop()
	_set_sky(from)
	_tween = create_tween()
	_tween.tween_method(_set_sky, from, to, sec)
	_tween.tween_callback(_show_waiting)

# 小窓を、夜になってから ふわっと出す。待つ間のクリックは、待ち時間をとばす
func reveal_after(window: Control) -> void:
	_waiting = window
	window.modulate.a = 0.0
	veil = Control.new()
	veil.size = Vector2(1280, 720)
	veil.z_index = 60
	veil.set_meta("pad_click", true)
	veil.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			skip())
	get_parent().add_child(veil)

func skip() -> void:
	if _waiting != null:
		_stop()
		_set_sky(NIGHT)

func _show_waiting() -> void:
	if veil != null:
		veil.queue_free()
		veil = null
	if _waiting != null and is_instance_valid(_waiting):
		var w := _waiting
		w.create_tween().tween_property(w, "modulate:a", 1.0, 0.15)
	_waiting = null

func _set_sky(v: float) -> void:
	sky = 0.0 if v >= 1.0 else v
	var c: Color = SKY[-1][1]
	for i in SKY.size() - 1:
		if v < SKY[i + 1][0]:
			c = (SKY[i][1] as Color).lerp(SKY[i + 1][1], inverse_lerp(SKY[i][0], SKY[i + 1][0], v))
			break
	map.modulate = c
	map.top_fx.modulate = Color(1 / c.r, 1 / c.g, 1 / c.b)  # 名札は、夜でも同じ明るさで読める
	queue_redraw()

# 夜の濃さ（明かりの強さ）
func _dark() -> float:
	return clampf(1.0 - absf(sky - NIGHT) / 0.26, 0, 1)

func _draw() -> void:
	var a := _dark()
	if a <= 0 or not map.map_ready:
		return
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		g.colors = PackedColorArray([Color(1, 0.86, 0.5, 0.75), Color(1, 0.7, 0.3, 0.32), Color(1, 0.6, 0.2, 0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	var open: bool = map._is_open()
	var spots: Array = []
	for c in _state().map.cities:
		if open or not Core.truthy(c.get("outer")):
			spots.append([c, 105.0 if Core.truthy(c.get("capital")) else 78.0, 22.0])
	for d in _state().dungeons:
		if d.opened:
			spots.append([d, 70.0, 24.0])
	for s in spots:
		var at: Vector2 = map.to_screen(Vector2(s[0].x, map.screen_y(s[0].y) - s[2]))
		var r: float = s[1] * map.fit() * float(_state().view.scale)
		draw_texture_rect(_glow, Rect2(at - Vector2(r, r * 0.8), Vector2(r * 2, r * 1.6)), false, Color(1, 1, 1, a))

func _state() -> Dictionary:
	return map.G.state

# こよみの紙が1枚めくれる（前の月の紙が、上のとじ目を残して持ち上がる）
func flip_page(r: Rect2, text: String) -> void:
	if reduced:
		return
	var page := Page.new()
	page.text = text
	page.position = r.position
	page.size = r.size
	bar.add_child(page)

class Page extends Control:
	const TIME := 0.42
	var text := ""
	var t := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(dt: float) -> void:
		t += minf(dt, 0.05)
		if t >= TIME:
			queue_free()
		queue_redraw()
	func _draw() -> void:
		var k := clampf(t / TIME, 0, 1)
		var h := cos(k * k * PI / 2)  # はじめはゆっくり、だんだん速く
		var bend := size.x * 0.06 * sin(k * PI)
		var low := size.y * h
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x + bend, low), Vector2(bend, low)]), Color("#f1e3c2").darkened(k * 0.35))
		draw_rect(Rect2(0, 0, size.x, 3), Color("#a8241a"))
		if h > 0.15:
			draw_set_transform(Vector2.ZERO, 0, Vector2(1, h))
			var f := get_theme_default_font()
			draw_string(f, Vector2(0, size.y * 0.72), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 21, Color("#2a1a08"))

# ===== お金が動く =====
# 上の帯を作り直すたびに呼ぶ。数が変わっていたら、前の数から数えはじめる
func money(key: String, value: float, label: Label, center_x: float) -> void:
	_labels[key] = {"label": label, "x": center_x}
	if not _shown.has(key) or reduced:
		_shown[key] = value
		_count.erase(key)
		return
	var goal: float = _count[key].to if _count.has(key) else _shown[key]
	if goal != value:
		_count[key] = {"from": _shown[key], "to": value, "t": 0.0, "popped": false}
	_write(key)

func _write(key: String) -> void:
	var l = _labels[key].label
	if is_instance_valid(l):
		l.text = Core.js_str(_shown[key] if _count.has(key) else snappedf(_shown[key], 0.01))

func _process(dt: float) -> void:
	if _dark() > 0:
		queue_redraw()  # 地図をうごかしても、明かりがずれない
	if paused:
		return
	for key in _count.keys():
		var c: Dictionary = _count[key]
		if not c.popped:
			c.popped = true
			_pop(key, c.to - c.from)
		c.t += dt / COUNT
		if c.t >= 1.0:
			_shown[key] = c.to
			_count.erase(key)
		else:
			_shown[key] = float(roundi(lerpf(c.from, c.to, 1.0 - pow(1.0 - c.t, 3))))
		_write(key)

# 「+120」：ふえた分は緑で帯へのぼり、つかった分は白で下へおちる
func _pop(key: String, diff: float) -> void:
	if absf(diff) < 0.5:
		return
	for old in bar.get_children():
		if old.get_meta("key", "") == key:
			old.queue_free()
	var l := UI.label(bar, "%s%d" % ["+" if diff > 0 else "−", absi(roundi(diff))], Vector2(_labels[key].x - 60, 66), 20, UI.GOOD if diff > 0 else UI.TEXT)
	l.size.x = 120
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.1, 0.95))
	l.add_theme_constant_override("outline_size", 7)
	l.set_meta("key", key)
	var from := 76.0 if diff > 0 else 64.0
	l.position.y = from
	var t := l.create_tween()
	t.tween_property(l, "position:y", 140.0 - from, FLOAT_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(l, "modulate:a", 0.0, 0.4).set_delay(FLOAT_TIME - 0.4)
	t.tween_callback(l.queue_free)
