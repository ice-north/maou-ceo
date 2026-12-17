extends Control
# せりふの文字（story-view.js の fadeTextHTML の書き写し）。1文字ずつフェードで出し、ふりがな（ルビ）は漢字の上に小さく。
# 行は文節（Story.phrases）の切れ目でだけ折り返す。台本の「／」は改行。文字には影をつけて読みやすくする。

const Story = preload("res://scripts/story/story.gd")
const UI = preload("res://scripts/ui/ui.gd")

# 1文字ずつの間と、1文字が出きるまでの時間（実機で重く感じたので速くした → 軽くなったので少しゆっくりにもどした）
const FADE_STEP := 0.025
const FADE_TIME := 0.2

var font_size := 22
var color := UI.TEXT
var shadow := true
var _chars: Array = []  # {base, ruby, pos, w, i}
var _count := 0
var _time := 0.0
var text := "":
	set(v):
		text = v
		_time = 0.0
		_layout()
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)

func done() -> bool:
	return _time >= _count * FADE_STEP + FADE_TIME

# 出している途中なら全部を出す（押したときに先へ進まない）。出しきっていれば false
func finish() -> bool:
	if done():
		return false
	_time = 1e6
	queue_redraw()
	return true

func _process(delta: float) -> void:
	if not done():
		_time += delta
		queue_redraw()

func _width(t: String, s: int) -> float:
	return UI.theme().default_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x

# 次に出す文の字を先に用意しておく（はじめて使う字は、出すときに少し時間がかかるため）
func warm(t: String) -> void:
	var ruby_size := int(font_size * 0.5)
	for ph in Story.phrases(t):
		if ph is String:
			continue
		for p in ph:
			var r := Story.rubyParts(p)
			_width(r.base, font_size)
			if r.ruby != "":
				_width(r.ruby, ruby_size)

func _layout() -> void:
	_chars = []
	_count = 0
	var line_h := font_size * 1.85
	var ruby_size := int(font_size * 0.5)
	var x := 0.0
	var y := font_size * 0.6 + 2
	for ph in Story.phrases(text):
		if ph is String:
			x = 0
			y += line_h
			continue
		var items: Array = []
		var w := 0.0
		for p in ph:
			var r := Story.rubyParts(p)
			var bw := _width(r.base, font_size)
			var cw := maxf(bw, _width(r.ruby, ruby_size) if r.ruby != "" else 0.0)
			items.append({"base": r.base, "ruby": r.ruby, "w": cw, "bw": bw})
			w += cw
		if x > 0 and x + w > size.x:
			x = 0
			y += line_h
		for it in items:
			it.pos = Vector2(x, y)
			it.i = _count
			_count += 1
			_chars.append(it)
			x += it.w

# いまの文が何行になるか（台本のせりふが枠におさまるかを story_test がたしかめる）
func line_count() -> int:
	if _chars.is_empty():
		return 0
	var line_h := font_size * 1.85
	return int(roundf((_chars[_chars.size() - 1].pos.y - _chars[0].pos.y) / line_h)) + 1

func _draw() -> void:
	var font: Font = UI.theme().default_font
	var ruby_size := int(font_size * 0.5)
	for c in _chars:
		var a := clampf((_time - c.i * FADE_STEP) / FADE_TIME, 0, 1)
		if a <= 0:
			continue
		var base_y: float = c.pos.y + font_size
		var bx: float = c.pos.x + (c.w - c.bw) / 2
		if shadow:
			draw_string(font, Vector2(bx + 1.5, base_y + 2), c.base, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.75 * a))
		draw_string(font, Vector2(bx, base_y), c.base, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, a))
		if c.ruby != "":
			var rw := _width(c.ruby, ruby_size)
			var rx: float = c.pos.x + (c.w - rw) / 2
			var ry: float = base_y - font_size * 0.98
			if shadow:
				draw_string(font, Vector2(rx + 1, ry + 1.5), c.ruby, HORIZONTAL_ALIGNMENT_LEFT, -1, ruby_size, Color(0, 0, 0, 0.7 * a))
			draw_string(font, Vector2(rx, ry), c.ruby, HORIZONTAL_ALIGNMENT_LEFT, -1, ruby_size, Color(color, a))
