extends Control
# 公開する前に、店の看板へ名前を書く（ユーザー指示 2026-12-30「ダンジョン名も付けられるように」）。
# 文字を打つほか、「名前の案」で名前の案をえらべる（ゲームパッドでも名前を付けられるように）。

signal named(text: String)
signal closed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")

const BOARD := Rect2(290, 210, 700, 250)

var dungeon: Dictionary
var edit: LineEdit
var _ideas: Array = []
var _at := -1
var _warn: Label

func _ready() -> void:
	size = Vector2(1280, 720)
	z_index = 40
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ideas = G.nameIdeas(dungeon)
	UI.label(self, "看板に 名前を書こう", Vector2(0, 104), 26, UI.GOLD, 1280).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit = LineEdit.new()
	edit.text = dungeon.name
	edit.max_length = G.NAME_MAX
	edit.position = BOARD.position + Vector2(50, 62)
	edit.size = Vector2(BOARD.size.x - 100, 72)
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_size_override("font_size", 34)
	edit.add_theme_color_override("font_color", Color("#2f1c0e"))
	edit.add_theme_color_override("caret_color", Color("#2f1c0e"))
	edit.add_theme_color_override("font_selected_color", Color("#2f1c0e"))
	edit.add_theme_color_override("selection_color", Color(0.85, 0.6, 0.25, 0.6))
	for k in ["normal", "focus"]:
		edit.add_theme_stylebox_override(k, UI.box(Color("#e9d3a4"), Color("#6b4423") if k == "normal" else Color("#c98a2e"), 3, 4))
	add_child(edit)
	edit.text_submitted.connect(func(_t): _done())
	edit.text_changed.connect(func(_t): _warn.text = "")
	UI.button(self, "名前の案", Rect2(560, BOARD.position.y + 164, 160, 46), _next_idea, 17)
	_warn = UI.label(self, "", Vector2(0, 482), 17, UI.BAD, 1280)
	_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button(self, "やめる", Rect2(410, 530, 160, 56), func(): closed.emit(), 18)
	var ok := UI.primary(UI.button(self, "この名前で公開する", Rect2(600, 530, 270, 56), _done, 19))
	ok.set_meta("pad_default", true)
	ok.grab_focus.call_deferred()

func _next_idea() -> void:
	_at = (_at + 1) % _ideas.size()
	edit.text = _ideas[_at]
	_warn.text = ""

func _done() -> void:
	if not G.nameOk(edit.text):
		_warn.text = "名前は 1〜%d文字で、記号（< > \" &）は使えません。" % G.NAME_MAX
		return
	named.emit(edit.text.strip_edges())

# 木の看板：くさりで つるした板3枚（絵のファイルは使わない）
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.82))
	for x in [BOARD.position.x + 90, BOARD.end.x - 90]:
		for i in 5:
			draw_arc(Vector2(x, BOARD.position.y - 62 + i * 15), 8 if i % 2 == 0 else 5, 0, TAU, 20, Color("#8f8794"), 3, true)
	draw_rect(Rect2(BOARD.position + Vector2(6, 10), BOARD.size), Color(0, 0, 0, 0.45))
	var h := BOARD.size.y / 3
	for i in 3:
		var r := Rect2(BOARD.position + Vector2([0, 8, 3][i], i * h), Vector2(BOARD.size.x - [6, 10, 0][i], h - 3))
		draw_rect(r, [Color("#7a4e2a"), Color("#6e4524"), Color("#754a28")][i])
		draw_line(r.position, Vector2(r.end.x, r.position.y), Color("#a8743f"), 2)
		for k in 3:  # 木目
			var y := r.position.y + 18 + k * 21
			draw_line(Vector2(r.position.x + 24 + k * 40, y), Vector2(r.end.x - 60 + k * 14, y + 3), Color(0.25, 0.14, 0.07, 0.4), 1.5, true)
		for x in [r.position.x + 18, r.end.x - 18]:  # くぎ
			draw_circle(Vector2(x, r.get_center().y), 5, Color("#c9a14f"))
