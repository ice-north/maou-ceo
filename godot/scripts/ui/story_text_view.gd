extends Control
# せりふの文字（story-view.js の fadeTextHTML の書き写し）。1文字ずつフェードで出し、ふりがな（ルビ）は漢字の上に小さく。
# 行は文節（Story.phrases）の切れ目でだけ折り返す。台本の「／」は改行。文字には影をつけて読みやすくする。

const Story = preload("res://scripts/story/story.gd")
const UI = preload("res://scripts/ui/ui.gd")

# 1文字ずつの間と、1文字が出きるまでの時間（設定で変更可能：instant/fast/normal/slow）
const SPEED_PRESETS := {"instant": [0.0, 0.001], "fast": [0.01, 0.08], "normal": [0.022, 0.16], "slow": [0.042, 0.24]}
static var speed_mode := "normal"

static func step_sec() -> float:
	return float(SPEED_PRESETS.get(speed_mode, [0.022, 0.16])[0])

static func fade_sec() -> float:
	return float(SPEED_PRESETS.get(speed_mode, [0.022, 0.16])[1])

var font_size := 22
var color := UI.TEXT
var shadow := true
var pace := 1.0  # 文字を出すおそさ（2なら、1文字の間が2倍）
var voice := 0.0  # 文字を出す音の高さ（0＝鳴らさない）
const TYPE_GAP := 0.07  # 「ポ」と「ポ」の間（秒）。1文字ごとだと細かすぎて、音がつながる
const SILENT := " 　、。…！？!?「」（）・ー"
var _typed := 0  # 音を見おわった文字の数
var _type_at := 0.0  # 次に鳴らせる時刻
var centered := false  # 行ごとに まん中にそろえる（はじまりの語り opening_view.gd）
var _chars: Array = []  # {base, ruby, pos, w, i}
var _count := 0
var _time := 0.0
var text := "":
	set(v):
		text = v
		_time = 1e6 if speed_mode == "instant" else 0.0
		_typed = 0
		_type_at = 0.0
		_layout()
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)

func _step() -> float:
	return step_sec() * pace

func done() -> bool:
	return _time >= _count * _step() + fade_sec()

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
		_sound()
		queue_redraw()

# 新しく出た字に合わせて「ポ」。読点や「……」では鳴らさないので、せりふの間も聞こえる
func _sound() -> void:
	if voice <= 0.0:
		return
	var upto := mini(_count, int(_time / maxf(0.0001, _step())) + 1)
	var spoke := false
	while _typed < upto:
		spoke = spoke or not SILENT.contains(str(_chars[_typed].base))
		_typed += 1
	if spoke and _time >= _type_at:
		_type_at = _time + TYPE_GAP
		UI.AudioMgr.play_type(self, voice * (1.0 + 0.03 * ((_typed * 7) % 3 - 1)))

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
			if items[0].base == " ":  # 区切りの空きで折り返したら、行の頭には空きを出さない
				items[0].w = 0.0
		for it in items:
			it.pos = Vector2(x, y)
			it.i = _count
			_count += 1
			_chars.append(it)
			x += it.w
	if centered:
		var ends := {}  # 行の高さ → 右のはし
		for c in _chars:
			ends[c.pos.y] = c.pos.x + c.w
		for c in _chars:
			c.pos.x += (size.x - ends[c.pos.y]) / 2.0

# いまの文が何行になるか（台本のせりふが枠におさまるかを story_test がたしかめる）
func line_count() -> int:
	if _chars.is_empty():
		return 0
	var line_h := font_size * 1.85
	return int(roundf((_chars[_chars.size() - 1].pos.y - _chars[0].pos.y) / line_h)) + 1

func _draw() -> void:
	var font: Font = UI.theme().default_font
	var ruby_size := int(font_size * 0.5)
	var st := _step()
	var ft := fade_sec()
	for c in _chars:
		var a := 1.0 if st <= 0.0 else clampf((_time - c.i * st) / ft, 0, 1)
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
