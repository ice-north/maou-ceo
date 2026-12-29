extends ScrollContainer
# 長い中身のスクロール：棒は出さず、ホイールかドラッグで動かす（画面の決まり）。
# 下に続きがあるときだけ、下のふちに「▼ つづき」を出す

const UI = preload("res://scripts/ui/ui.gd")
const START := 8.0  # これだけ動かしたらドラッグとみなす

var _mark: Label
var _from := -1.0  # ドラッグを始めた所の y（−1＝していない）
var _base := 0
var _moving := false
var _held: BaseButton = null  # この上から押しはじめたボタン（動かしたら、押したことにしない）

func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	vertical_scroll_mode = SCROLL_MODE_SHOW_NEVER
	_mark = Label.new()
	_mark.text = "▼ 続き"
	_mark.add_theme_font_size_override("font_size", 13)
	_mark.add_theme_color_override("font_color", UI.GOLD)
	var sb := UI.box(Color(0.1, 0.06, 0.16, 0.95), UI.LINE, 1, 8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	_mark.add_theme_stylebox_override("normal", sb)
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.visible = false
	get_parent().add_child.call_deferred(_mark)
	var bar := get_v_scroll_bar()
	bar.value_changed.connect(func(_v): _update_mark())
	bar.changed.connect(_update_mark)

func has_more() -> bool:
	var bar := get_v_scroll_bar()
	return bar.max_value - bar.page - bar.value > 6

func _update_mark() -> void:
	_mark.visible = has_more()
	_mark.reset_size()
	_mark.position = position + Vector2((size.x - _mark.size.x) / 2, size.y - _mark.size.y)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var b := event as InputEventMouseButton
	if b != null and b.button_index == MOUSE_BUTTON_LEFT:
		if not b.pressed:
			if _moving and _held == null:
				get_viewport().set_input_as_handled()
			_held = null
			_from = -1.0
			_moving = false
		else:
			# 文字の入力の上からは始めない（ボタンの上からは動かせる。一覧はボタンでうまるため）。上に別の画面が出ているときも動かさない
			var on := get_viewport().gui_get_hovered_control()
			if on != null and (on == self or is_ancestor_of(on)) and not (on is LineEdit or on is Range):
				_held = on as BaseButton
				_from = b.position.y
				_base = scroll_vertical
		return
	var m := event as InputEventMouseMotion
	if m != null and _from >= 0:
		if absf(m.position.y - _from) > START:
			if not _moving and _held != null and is_instance_valid(_held):
				_held.notification(NOTIFICATION_SCROLL_BEGIN)  # 押しかけを取り消す
			_moving = true
		if _moving:
			scroll_vertical = _base - int(m.position.y - _from)
			get_viewport().set_input_as_handled()
