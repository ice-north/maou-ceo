extends StyleBox
# 月末の報告・決算書・決算発表会の「帳簿」の見た目（ユーザー指示 2026-12-27。どの画面も同じ紫の板にしない）。
# 革の表紙に紙のページ。黒い字で書き、マイナスは赤いインクで書く（赤字）。表示だけで、状態は変えない。
# この StyleBox が ページの下じき、Rows が 罫線の表、on_paper が 中身の色を紙の上の色に直す。

const Motion = preload("res://scripts/ui/motion.gd")
const UI = preload("res://scripts/ui/ui.gd")
const Core = preload("res://scripts/core/company_core.gd")
const PAPER := Color("#ecdfc0")
const LIGHT := Color("#f5ebd3")
const INK := Color("#2a1d14")
const SUB := Color("#6b5440")
const RULE := Color("#a58d68")
const HEAD := Color("#74430f")
const RED := Color("#a8241a")
const GREEN := Color("#2c6433")
# 暗い板の上の色 → 紙の上の色
const INKS := {"#b9aacd": SUB, "#f3dca0": HEAD, "#ffd98a": HEAD, "#ffd36e": HEAD, "#f3c070": HEAD, "#7fd38a": GREEN, "#ef7a6a": RED, "#ffb08a": RED, "#8ec8ff": Color("#24507f"), "#8fd8a2": GREEN, "#f09a8c": RED}

func _draw(ci: RID, r: Rect2) -> void:
	var rs := RenderingServer
	rs.canvas_item_add_rect(ci, r.grow(5), Color(0, 0, 0, 0.35))
	rs.canvas_item_add_rect(ci, r, Color("#4a2a1c"))  # 革の表紙
	rs.canvas_item_add_rect(ci, r.grow(-3), Color("#6a4029"))
	rs.canvas_item_add_rect(ci, r.grow(-5), Color("#4a2a1c"))
	var page := Rect2(r.position + Vector2(8, 7), r.size - Vector2(16, 14))
	for i in 3:  # 下に重なったページのはし
		rs.canvas_item_add_rect(ci, Rect2(page.position, page.size - Vector2(i * 2, i * 2)), Color("#b9a377") if i % 2 == 0 else Color("#dccba2"))
	page.size -= Vector2(5, 5)
	rs.canvas_item_add_rect(ci, page, PAPER)
	for i in 6:  # とじ目に向かって、少し暗くなる
		rs.canvas_item_add_rect(ci, Rect2(page.position, Vector2(12 - i * 2, page.size.y)), Color(0.25, 0.15, 0.05, 0.05))

static func ink(bb: String) -> String:
	for k in INKS:
		bb = bb.replace(k, "#" + INKS[k].to_html(false))
	return bb

static func _btn_box(bg: Color, line: Color) -> StyleBoxFlat:
	var sb := UI.box(bg, line, 1, 4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	return sb

# 中身を紙の上の色に直す（くみ立てたあとに1回。金のボタンはそのまま）
static func on_paper(n: Node) -> void:
	for c in n.get_children():
		if c is Rows:
			continue
		if c is RichTextLabel:
			c.text = ink(c.text)
			c.add_theme_color_override("default_color", INK)
			c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		elif c is Label:
			var was: Color = c.get_theme_color("font_color")
			if was.get_luminance() > 0.42:  # もとから濃い字は、そのまま
				c.add_theme_color_override("font_color", INKS.get("#" + was.to_html(false), INK))
			c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		elif c is Button:
			if not c.has_theme_stylebox_override("normal"):
				c.add_theme_stylebox_override("normal", _btn_box(Color("#d8c496"), Color("#7d6340")))
				c.add_theme_stylebox_override("hover", _btn_box(LIGHT, Color("#5a3d1e")))
				c.add_theme_stylebox_override("pressed", _btn_box(Color("#c7b07e"), Color("#5a3d1e")))
				c.add_theme_stylebox_override("disabled", _btn_box(Color("#dfd2b2"), Color("#b8a680")))
				for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
					c.add_theme_color_override(k, INK)
				if c.toggle_mode:  # えらんでいる見出し：こい色のふせん
					for k in ["pressed", "hover_pressed"]:
						c.add_theme_stylebox_override(k, _btn_box(HEAD, Color("#4a2a1c")))
					for k in ["font_pressed_color", "font_hover_pressed_color"]:
						c.add_theme_color_override(k, LIGHT)
				c.add_theme_color_override("font_disabled_color", Color("#8d7b5e"))
				c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		elif (c is PanelContainer or c is Panel) and c.has_theme_stylebox_override("panel"):
			var sb = c.get_theme_stylebox("panel")
			if sb is StyleBoxFlat:
				var l: Color = sb.border_color
				var bad: bool = l.r > l.g * 1.5
				sb.bg_color = LIGHT
				sb.border_color = RULE
				if bad or l.g > l.r * 1.3:  # わけの札：箱をやめて、下の罫線だけ。悪い数は赤いインク
					sb.bg_color = Color(0, 0, 0, 0)
					sb.set_border_width_all(0)
					sb.border_width_bottom = 1
					sb.set_corner_radius_all(0)
					sb.content_margin_top = 2
					sb.content_margin_bottom = 4
					on_paper(c)
					c.find_children("*", "RichTextLabel", true, false)[0].add_theme_color_override("default_color", RED if bad else GREEN)
					continue
		on_paper(c)

# 罫線の表：現金・もうけ・ヴィータ・口コミ。上から順に数え上げる。押すと すぐ全部出る
class Rows extends Control:
	const W := 784.0
	const ROW_H := 29.0
	const COLS := [150.0, 210.0]  # 項目・数 のはば（のこりがメモ）
	const STEP_DUR := 0.55
	var items: Array = []  # [{title, target, prefix, suffix, is_float, sub, bad, se}]
	var stamp := ""  # はんこの字（黒字・赤字）。stamp_at 行めを数え終わったら押す
	var stamp_at := 1
	var step_idx := 0
	var step_t := 0.0
	var speed_mul := 1.0
	var finished := false
	var _nums: Array = []
	var _subs: Array = []
	var _stamp: Control
	var _quiet := false

	func _ready() -> void:
		custom_minimum_size = Vector2(W, ROW_H * items.size() + 4)
		for i in items.size():
			var y := i * ROW_H + 2
			var name_l := _cell(Rect2(12, y, COLS[0] - 16, ROW_H), 16)
			name_l.text = items[i].title
			var num := _cell(Rect2(COLS[0], y - 1, COLS[1] - 14, ROW_H), 20)
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_nums.append(num)
			var sub := _cell(Rect2(COLS[0] + COLS[1] + 14, y, W - COLS[0] - COLS[1] - 20, ROW_H), 14)
			_subs.append(sub)
		if stamp != "":
			_stamp = Stamp.new()
			_stamp.text = stamp
			_stamp.color = Color("#2a1d14") if stamp == "黒字" else Color("#a8241a")
			_stamp.position = Vector2(W - 92, ROW_H * items.size() / 2 - 32)
			_stamp.size = Vector2(70, 70)
			_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(_stamp)
		if finished:
			step_idx = items.size()
		if _stamp != null:
			_stamp.visible = false
		_quiet = finished  # 前に見た月は、もう押してある
		_render(0)

	func _cell(r: Rect2, fs: int) -> RichTextLabel:
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.texture_filter = UI.SMOOTH
		UI.hook_tips(t)
		t.scroll_active = false
		t.mouse_filter = Control.MOUSE_FILTER_PASS
		t.position = r.position
		t.size = r.size
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t.autowrap_mode = TextServer.AUTOWRAP_OFF
		t.add_theme_font_size_override("normal_font_size", fs)
		t.add_theme_color_override("default_color", Color("#2a1d14"))
		t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		add_child(t)
		return t

	func _draw() -> void:
		var h := ROW_H * items.size()
		var rule := Color("#a58d68")
		draw_rect(Rect2(0, 0, W, h + 4), Color("#f5ebd3"))
		for i in range(1, items.size()):
			draw_line(Vector2(0, i * ROW_H + 2), Vector2(W, i * ROW_H + 2), rule, 1)
		for y in [0.0, 3.0, h + 1, h + 4]:  # 上と下は二重線
			draw_line(Vector2(0, y), Vector2(W, y), Color("#7d6340"), 1)
		for x in [COLS[0], COLS[0] + COLS[1]]:
			draw_line(Vector2(x, 3), Vector2(x, h + 1), Color("#b5615a"), 1)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not finished:
			accept_event()
			skip()

	func skip() -> void:
		finished = true
		step_idx = items.size()
		_render(0)

	func _process(delta: float) -> void:
		if finished:
			return
		step_t += delta * speed_mul
		var from := step_idx
		if step_t >= STEP_DUR:
			UI.AudioMgr.play_se(self, str(items[step_idx].get("se", "month")))
			step_idx += 1
			step_t = 0.0
			finished = step_idx >= items.size()
		_render(from)

	func _render(from: int) -> void:
		for i in range(from, items.size()):
			var it: Dictionary = items[i]
			var num := ""  # まだ書いていない行は、空らん
			if i <= step_idx:
				var ratio := 1.0 if i < step_idx or finished else clampf(step_t / STEP_DUR, 0.0, 1.0)
				var val: float = float(it.target) * ratio
				num = ("%.1f" % val) if it.get("is_float", false) else Core.js_str(it.target) if ratio >= 1.0 else "%d" % int(round(val))
				num = "%s%s%s" % [it.get("prefix", ""), num, it.get("suffix", "")]
			_nums[i].text = "[color=#a8241a]%s[/color]" % num if it.get("bad", false) else num
			_subs[i].text = it.sub if i < step_idx or finished else ""
		if _stamp != null:
			var on := finished or step_idx > stamp_at
			if on and not _stamp.visible and is_inside_tree() and not _quiet:
				_stamp.press()
			_stamp.visible = on

# はんこ：少しかたむいた丸いはん。press() で、上からポンと押す（はじめは濃いインクで、少しにじんで落ちつく）
class Stamp extends Control:
	var text := ""
	var color := Color.BLACK
	var r := 32.0
	var fs := 22
	const FALL := 0.13
	const DRY := 0.7
	var t := -1.0  # 押しはじめてからの秒（-1＝もう押してある）
	func press() -> void:
		if not Motion.reduced:
			t = 0.0
		queue_redraw()
	func _process(dt: float) -> void:
		if t < 0:
			return
		t += minf(dt, 0.04)
		if t > FALL + DRY:
			t = -1.0
		queue_redraw()
	func _draw() -> void:
		var c := Color(color, 0.72)
		if t >= 0 and t < FALL:  # おりてくる
			var k := t / FALL
			c.a = 0.35 * k
			draw_set_transform(size / 2, -0.16 - 0.12 * (1 - k), Vector2.ONE * lerpf(1.7, 1.0, k * k))
		elif t >= FALL:  # 押したあと：インクがにじんで、かわく
			var k := (t - FALL) / DRY
			c.a = lerpf(1.0, 0.72, k)
			draw_set_transform(size / 2, -0.16)
			var ink := Color(color, 0.3 * (1 - k))
			draw_arc(Vector2.ZERO, r * (1.04 + 0.1 * sqrt(k)), 0, TAU, 64, ink, r * 0.12, true)
			for i in 9:  # はねたインク（場所は決まっている）
				var a := i * 2.4
				var far := r * (1.1 + 0.05 * (i * 5 % 7))
				draw_circle(Vector2(cos(a), sin(a)) * far, r * (0.025 + 0.012 * (i % 3)), Color(color, 0.6 * (1 - k)))
		else:
			draw_set_transform(size / 2, -0.16)
		draw_arc(Vector2.ZERO, r, 0, TAU, 64, c, r * 0.09, true)
		draw_arc(Vector2.ZERO, r * 0.85, 0, TAU, 64, c, maxf(1, r * 0.03), true)
		var f := get_theme_default_font()
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(-w / 2, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
