extends Control
# ニューゲームのはじめの語り（台本の legend）。背景の絵と、まん中の文字だけ（枠・人物・名前は出さない。ユーザー指示 2026-12-28）。
# 読みおわるころに、ひとりでに次の文へ進む（押す数をへらす、2026-12-31）。文は1文字ずつでなく、まるごと ふわっと浮かび上がる（ユーザー指示 2027-01-01）。押すと、すぐ次の文へ。浮かび上がる途中なら、出しきる。最後まで読むか「スキップ」で closed。

signal closed
signal sound  # 曲を鳴らしはじめるとき

const UI = preload("res://scripts/ui/ui.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const Wipe = preload("res://scripts/ui/wipe.gd")
const Story = preload("res://scripts/story/story.gd")
const TextView = preload("res://scripts/ui/story_text_view.gd")

# 背景は、ゆっくり寄る・引くをくり返す（ユーザー指示 2026-12-29。語りの画面だけ）。動きをへらす設定では止まる
const ZOOM := 0.12  # いちばん寄ったとき、もとの絵より何割大きいか
const ZOOM_TIME := 16.0  # 寄りきるまでの秒数（読むのがおそくても、そこで止まるだけ）

# はじまり：まっ暗のまま間を置く → 曲がだんだん大きくなる → 絵と文字（ユーザー指示 2026-12-30）。押すと、すぐ文字が始まる
const DARK := 1.0
const SOUND_LEAD := 1.6

var started := false
var _sounded := false
var _skip: Button
var lines: Array = []
var index := 0
var _art: TextureRect
var _old: TextureRect
var _text: Control
var _next: Label
var _tween: Tween
var _shots := 0  # 何枚目の絵か（1枚ごとに、寄ると引くを入れかえる）
var _zoom: Tween

func _ready() -> void:
	size = Vector2(1280, 720)
	z_index = 50
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta("pad_click", true)
	set_meta("pad_default", true)
	set_meta("pad_plain", true)  # 画面ぜんたいなので、えらんでいるわくは出さない
	add_to_group("pad_first")
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = size
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	_old = _picture()
	_art = _picture()
	# 文字のうしろだけ、ふわっと暗く
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.62))
	g.set_color(1, Color(0, 0, 0, 0.25))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	shade.texture = gt
	shade.size = size
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_text = TextView.new()
	_text.size = Vector2(1080, 200)
	_text.font_size = 34
	_text.centered = true
	add_child(_text)
	_next = UI.label(self, "▽", Vector2(620, 610), 22, UI.GOLD, 40)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip = UI.button(self, "スキップ", Rect2(1140, 24, 116, 40), func(): closed.emit(), 16)
	_next.visible = false
	_skip.visible = false
	_begin()

func _begin() -> void:
	for i in 2:  # 画面を作った直後の、長い1コマを間に数えない
		await get_tree().process_frame
	var tw := create_tween()
	tw.tween_interval(DARK)
	tw.tween_callback(_sound)
	tw.tween_interval(SOUND_LEAD)
	tw.tween_callback(func(): if not started: _show())

func _sound() -> void:
	if not _sounded:
		_sounded = true
		sound.emit()

func _picture() -> TextureRect:
	var t := TextureRect.new()
	t.size = size
	t.pivot_offset = size / 2
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.texture_filter = UI.SMOOTH
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t

func _show() -> void:
	started = true
	_skip.visible = true
	_sound()
	var line: Dictionary = lines[index]
	var tex: Texture2D = load(Story.bgPath(str(line.bg)))
	if tex != _art.texture:
		_old.texture = _art.texture
		_old.scale = _art.scale  # 前の絵は、止まった大きさのまま、新しい絵にかくれていく
		_art.texture = tex
		if _tween != null:
			_tween.kill()
		_art.material = null
		if not Motion.reduced:
			_tween = Wipe.run(self, [_art])
			var from := 1.0 if _shots % 2 == 0 else 1.0 + ZOOM
			_art.scale = Vector2(from, from)
			var to := 2.0 + ZOOM - from
			if _zoom != null:
				_zoom.kill()
			_zoom = create_tween()
			_zoom.tween_property(_art, "scale", Vector2(to, to), ZOOM_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_shots += 1
	_next.visible = false
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	if _text.text != "":  # 前の文は、先に すっと消える
		_fade.tween_property(_text, "modulate:a", 0.0, FADE_OUT)
	_fade.tween_callback(_put.bind(str(line.text)))
	_fade.tween_property(_text, "modulate:a", 1.0, FADE_IN).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _text.text == "":
		_text.modulate.a = 0.0
		_put(str(line.text))

const FADE_OUT := 0.35
const FADE_IN := 1.2
var _fade: Tween

func _put(t: String) -> void:
	_text.text = t
	_text.finish()
	var h: float = _text.line_count() * _text.font_size * 1.85
	_text.position = Vector2(100, 350 - h / 2)

# 文を出しきる。もう出ていたら false
func finish() -> bool:
	if _fade == null or not _fade.is_running():
		return false
	_fade.kill()
	_put(str(lines[index].text))
	_text.modulate.a = 1.0
	return true

const READ_BASE := 1.6  # 文が出きってから、次へ進むまでの秒（これに、1文字ごとの分を足す）
const READ_CHAR := 0.13  # ふりがなは数えない
var _rest := 0.0

func _process(delta: float) -> void:
	_next.visible = started and not (_fade != null and _fade.is_running())
	_rest = _rest + delta if _next.visible else 0.0
	if _next.visible and _rest >= READ_BASE + READ_CHAR * _text._count:
		_rest = 0.0
		next()

func next() -> void:
	if not started:
		_show()
		return
	if finish():
		return
	if index >= lines.size() - 1:
		closed.emit()
		return
	index += 1
	_show()

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		next()

func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if event.is_action_pressed("ui_accept") or (k != null and k.pressed and not k.echo and k.keycode in [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER, KEY_RIGHT]):
		get_viewport().set_input_as_handled()
		next()
