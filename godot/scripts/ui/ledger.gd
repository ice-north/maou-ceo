extends StyleBox
# 月末の報告・決算書・決算発表会の「帳簿」の見た目（ユーザー指示 2026-12-27。どの画面も同じ紫の板にしない）。
# 革の表紙に紙のページ。黒い字で書き、マイナスは赤いインクで書く（赤字）。表示だけで、状態は変えない。
# この StyleBox が ページの下じき、Stamp が はんこ、on_paper が 中身の色を紙の上の色に直す。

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
