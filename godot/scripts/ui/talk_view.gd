extends Control
# 会話の画面（story-view.js の storyStageHTML と renderTalk の書き写し）。
#   scene = true ：全画面の場面（背景・左右に最後に話した人・見出し・スキップ・下のセリフ枠）。はじまりの物語もこれ
#   scene = false：地図の下の案内（話す人の側に胸から上、セリフ枠の後ろに少し入りこませる）
# 押すと：文字を出している途中なら全部出す。出しきっていれば次へ。最後か「とじる」「スキップ」で closed。
# 進めるときは背景と人物を作り直さず、絵と文字だけを差しかえる（画面がゆれないように）。

signal closed

const UI = preload("res://scripts/ui/ui.gd")
const Story = preload("res://scripts/story/story.gd")
const TextView = preload("res://scripts/ui/story_text_view.gd")

var lines: Array = []
var scene := true
var chapter := ""
var done_label := "経営をつづける"
var state: Dictionary = {}
var index := 0

var _bg_name = null
var _bg: Control
var _actors := {}  # side → TextureRect
var _box: Control
var _name_tag: Label
var _text: Control
var _count: Label
var _back: Button
var _next: Button
var _bust: Control
var _bust_art: TextureRect
var _hold := {}  # 読みこんだ絵（パス→絵。会話のあいだ持っておく）
var _warmed := -1  # 次の行の用意をすませた行の番号

func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP if scene else Control.MOUSE_FILTER_IGNORE
	if scene:
		_build_scene()
	else:
		_build_bust()
	_show()

# 文字を出しきって読んでいるあいだに、次の行の字と絵を用意しておく（押したときに待たないように）。
# 裏のスレッドでは読まない（機械によっては読みこみが止まってしまうため）
func _process(_delta: float) -> void:
	if _warmed == index or not _text.done():
		return
	_warmed = index
	if index + 1 >= lines.size():
		return
	var line: Dictionary = lines[index + 1]
	_text.warm(line.text)
	var who: String = line.get("who", "")
	if who != "" and not Story.CAST[who].get("hidden", false):
		var p := portrait_path(who, line.get("face", "normal"))
		if p != "":
			_tex_path(p)
	if scene and str(line.get("bg", "")) != "":
		var bp := "res://art/bg_%s.png" % line.bg
		if ResourceLoader.exists(bp):
			_tex_path(bp)

# ===== 絵 =====
func lordStage() -> int:
	var rank := int(state.get("lord", {}).get("rank", 0))
	return 3 if rank >= 4 else 2 if rank >= 2 else 1

func portrait(who: String, face: String) -> Texture2D:
	var p := portrait_path(who, face)
	return null if p == "" else _tex_path(p)

func _tex_path(p: String) -> Texture2D:
	if not _hold.has(p):
		_hold[p] = load(p) as Texture2D
	return _hold[p]

func portrait_path(who: String, face: String) -> String:
	var names: Array = []
	if who == "lord":
		for stage in range(lordStage(), 0, -1):
			names.append("lord%d_%s" % [stage, face])
			names.append("lord%d_normal" % stage)
		names.append_array(["lord_" + face, "lord_normal", "lord"])
	else:
		names.append_array([who + "_" + face, who + "_normal", who])
	for n in names:
		var p := "res://art/%s.png" % n
		if ResourceLoader.exists(p):
			return p
	return ""

# 9スライスの枠（art/frame_talk.png：424px の絵のふちから96px を、画面では48px で。まわり6px は外にはみ出す）
# 絵の中は半分すけている。back は下にしく暗さ：地図の下の案内は 1（うしろの地図や文字がすけないように）、
# 全画面の場面は うすく（ユーザー指示：会話の枠を半透明に）
static func frame(parent: Control, r: Rect2, back_alpha := 1.0) -> void:
	var back := Panel.new()
	back.position = r.position + Vector2(4, 4)
	back.size = r.size - Vector2(8, 8)
	back.add_theme_stylebox_override("panel", UI.box(Color(0.06, 0.035, 0.1, back_alpha), Color(0, 0, 0, 0), 0, 6))
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(back)
	var tex := UI.tex("frame_talk")
	if tex == null:
		var p := UI.panel(parent, r, UI.box(Color(0.08, 0.05, 0.14, 0.96), UI.LINE, 2, 6))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	var n := NinePatchRect.new()
	n.texture = tex
	n.patch_margin_left = 96
	n.patch_margin_right = 96
	n.patch_margin_top = 96
	n.patch_margin_bottom = 96
	n.position = r.position - Vector2(6, 6)
	n.size = (r.size + Vector2(12, 12)) * 2
	n.scale = Vector2(0.5, 0.5)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent.add_child(n)

func _name_label(parent: Control, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", UI.GOLD)
	var sb := UI.box(Color("#261a38"), UI.LINE, 1, 3)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0.05, 0.03, 0.09, 0.9)
	sb.shadow_size = 3
	l.add_theme_stylebox_override("normal", sb)
	parent.add_child(l)
	return l

# ===== 全画面の場面 =====
func _build_scene() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = size
	add_child(black)
	_bg = Control.new()
	_bg.size = size
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.05))
	g.set_color(1, Color(0, 0, 0, 0.6))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.35)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.size = size
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	for side in ["left", "right"]:
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		t.size = Vector2(480, 720)
		t.position = Vector2(90 if side == "left" else 1280 - 90 - 480, 30)
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if side == "right":
			t.flip_h = false
		add_child(t)
		_actors[side] = t
	if chapter != "":
		var c := UI.label(self, chapter, Vector2(40, 30), 24, UI.GOLD)
		c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		c.add_theme_constant_override("shadow_offset_x", 2)
		c.add_theme_constant_override("shadow_offset_y", 2)
	UI.button(self, "スキップ", Rect2(1140, 24, 116, 40), func(): closed.emit(), 16)
	_box = Control.new()
	_box.position = Vector2(160, 488)
	_box.size = Vector2(960, 212)
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_box.gui_input.connect(_on_box_input)
	add_child(_box)
	frame(_box, Rect2(Vector2.ZERO, _box.size), 0.1)
	_name_tag = _name_label(_box, Vector2(44, -17))
	_text = TextView.new()
	_text.position = Vector2(38, 22)
	_text.size = Vector2(884, 140)  # 3行まで（台本のせりふは3行におさめる。story_test が確かめる）
	_text.font_size = 25
	_box.add_child(_text)
	_count = UI.label(_box, "", Vector2(40, 170), 14, UI.MUTED)
	_back = UI.button(_box, "もどる", Rect2(620, 162, 120, 38), _go_back, 16)
	_next = UI.primary(UI.button(_box, "つぎへ", Rect2(750, 162, 180, 38), _go_next, 16))

func _set_bg(name) -> void:
	if _bg_name != null and _bg_name == name:
		return
	_bg_name = name
	UI.clear(_bg)
	var bp := "res://art/bg_%s.png" % name
	var tex: Texture2D = _tex_path(bp) if str(name) != "" and ResourceLoader.exists(bp) else null
	if tex != null:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.size = size
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.add_child(t)
	else:
		var night := NightSky.new()
		night.size = size
		_bg.add_child(night)

# 夜の風景（台本に背景を書かない場面・「夜」）
class NightSky extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var steps := 24
		for i in steps:
			var c := Color("#0b0f24").lerp(Color("#2a1d40"), float(i) / steps)
			draw_rect(Rect2(0, size.y * i / steps, size.x, size.y / steps + 1), c)
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for i in 90:
			var p := Vector2(rng.randf() * size.x, rng.randf() * size.y * 0.6)
			draw_circle(p, rng.randf_range(0.6, 1.6), Color(1, 1, 0.9, rng.randf_range(0.3, 0.8)))
		draw_circle(Vector2(size.x * 0.78, 120), 46, Color("#efe6c6"))
		draw_circle(Vector2(size.x * 0.78 + 16, 110), 42, Color("#0b0f24").lerp(Color("#2a1d40"), 110.0 / size.y))
		var hills := PackedVector2Array([Vector2(0, size.y)])
		for x in range(0, int(size.x) + 40, 40):
			hills.append(Vector2(x, size.y * 0.72 + sin(x * 0.006) * 40 + sin(x * 0.021) * 12))
		hills.append(Vector2(size.x, size.y))
		draw_colored_polygon(hills, Color("#0a0814"))

# ===== 地図の下の案内 =====
func _build_bust() -> void:
	var panel := Control.new()
	panel.position = Vector2(104, 516)
	panel.size = Vector2(1072, 204)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	# 胸から上が見えるように、枠より上まで出す（HTML 版の .talkBust：300×342、下に12はみ出す）
	_bust = Control.new()
	_bust.size = Vector2(300, 342)
	_bust.position.y = 204 + 12 - 342
	_bust.clip_contents = true
	_bust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_bust)
	_bust_art = TextureRect.new()
	_bust_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bust_art.stretch_mode = TextureRect.STRETCH_SCALE
	_bust_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bust_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bust.add_child(_bust_art)
	_box = Control.new()
	_box.position = Vector2(206, 20)
	_box.size = Vector2(660, 178)
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_box.gui_input.connect(_on_box_input)
	panel.add_child(_box)
	frame(_box, Rect2(Vector2.ZERO, _box.size))
	_name_tag = _name_label(_box, Vector2(44, -17))
	_text = TextView.new()
	_text.position = Vector2(26, 18)
	_text.size = Vector2(608, 108)
	_text.font_size = 19
	_box.add_child(_text)
	_back = UI.button(_box, "とじる", Rect2(388, 132, 110, 34), func(): closed.emit(), 15)
	_next = UI.primary(UI.button(_box, "つぎへ", Rect2(506, 132, 134, 34), _go_next, 15))

# ===== いまの行を出す =====
func _show() -> void:
	index = clampi(index, 0, lines.size() - 1)
	var line: Dictionary = lines[index]
	var who: String = line.get("who", "")
	var speaker = Story.CAST.get(who) if who != "" else null
	var end := index == lines.size() - 1
	_text.text = line.text
	_text.color = Color("#e4dcff") if speaker == null else UI.TEXT
	_name_tag.visible = speaker != null
	if speaker != null:
		_name_tag.text = Story.speakerName(who, state)
		_name_tag.reset_size()
		_name_tag.position.x = 44 if speaker.side == "left" or not scene else _box.size.x - 44 - _name_tag.size.x
	if scene:
		_set_bg(line.get("bg", ""))
		_count.text = "%d / %d" % [index + 1, lines.size()]
		_back.visible = index > 0
		_next.text = done_label if end else "つぎへ"
		# 左と右に、それぞれ いちばん最後に話した人（正体をかくした声は姿を出さず、その側の人も消える）
		for side in ["left", "right"]:
			var t: TextureRect = _actors[side]
			var last = null
			for i in range(index, -1, -1):
				var w: String = lines[i].get("who", "")
				if w != "" and Story.CAST[w].side == side:
					last = lines[i]
					break
			if last == null or Story.CAST[last.who].get("hidden", false):
				t.texture = null
				continue
			t.texture = portrait(last.who, last.get("face", "normal"))
			t.modulate = Color.WHITE if last.who == who else Color(0.55, 0.55, 0.62)
	else:
		_next.text = "わかった" if end else "つぎへ"
		var art: Texture2D = null
		if speaker != null and not speaker.get("hidden", false):
			art = portrait(who, line.get("face", "normal"))
		_bust_art.texture = art
		if art != null:
			var bust: Array = speaker.get("bust", [0.5, 0.05])
			var w := 480.0
			var h := w * art.get_height() / art.get_width()
			_bust_art.size = Vector2(w, h)
			_bust_art.position = Vector2(150 - w * bust[0], 10 - h * bust[1])
		_bust.position.x = 0 if speaker == null or speaker.side == "left" else 772
		_box.position.x = 206 if speaker != null and speaker.side == "left" else 106 if speaker != null else 206

# 全画面の場面では、枠の外（背景や人物）を押しても 全文を出す・次へ進む
func _gui_input(event: InputEvent) -> void:
	if scene:
		_on_box_input(event)

func _on_box_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_go_next()

func _go_next() -> void:
	if _text.finish():
		return
	if index >= lines.size() - 1:
		closed.emit()
		return
	index += 1
	_show()

func _go_back() -> void:
	if index > 0:
		index -= 1
		_show()

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_SPACE or k.keycode == KEY_KP_ENTER):
		get_viewport().set_input_as_handled()
		_go_next()
