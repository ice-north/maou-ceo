extends Control
# 称号が上がった場面のはじめ：古い称号の札が裏返って、新しい称号が金色で出る。終わると会話がはじまる。
# 押せばすぐ終わる。「動き：すくなめ」では、使う側（talk_view.gd）が出さない
signal done

const UI = preload("res://scripts/ui/ui.gd")
const Core = preload("res://scripts/core/company_core.gd")
const HOLD := 0.55    # 古い札を見せる秒
const TURN := 0.4     # 裏返る秒
const SHINE := 0.8    # 光がひろがる秒
const STAY := 1.3     # 新しい札を読む秒
const FADE := 0.3
const CARD := Vector2(400, 190)

var rank := 1
var t := 0.0
var over := false
var icons: Array = []  # 前と いまの絵（描く途中で読むと白くなるので、先に持っておく）

func _init(n := 1) -> void:
	rank = clampi(n, 1, Core.ranks.size() - 1)
	size = Vector2(1280, 720)
	icons = [UI.icon(UI.rank_icon(rank - 1)), UI.icon(UI.rank_icon(rank))]
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = UI.SMOOTH

func total() -> float:
	return HOLD + TURN + STAY + FADE

func finish() -> void:
	if over:
		return
	over = true
	done.emit()
	queue_free()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		accept_event()
		finish()

func _process(dt: float) -> void:
	t += minf(dt, 0.05)
	if t >= total():
		finish()
	queue_redraw()

func _draw() -> void:
	var out := clampf((total() - t) / FADE, 0, 1)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.01, 0.06, 0.62 * out))
	var turn := clampf((t - HOLD) / TURN, 0, 1)
	var fresh := turn >= 0.5
	var mid := Vector2(640, 330)
	var lit := clampf((t - HOLD - TURN) / SHINE, 0, 1)
	if fresh and turn >= 1.0:  # 裏返った所で、1度だけ光がひろがる
		for i in 16:
			var a := i / 16.0 * TAU + 0.1
			var dir := Vector2(cos(a), sin(a) * 0.62)
			var r0 := 170.0 + 90.0 * sqrt(lit)
			draw_line(mid + dir * r0, mid + dir * (r0 + 70.0 * (1 - lit) + 6), Color(1, 0.84, 0.45, (1 - lit) * out), 4.0 - 2.0 * (i % 2), true)
	draw_set_transform(mid, 0, Vector2(maxf(0.01, absf(cos(turn * PI))), 1))
	var box := UI.box(Color(0.2, 0.11, 0.3, out) if fresh else Color(0.12, 0.1, 0.16, out), Color(UI.GOLD, out) if fresh else Color(0.5, 0.47, 0.56, out), 3, 10)
	draw_style_box(box, Rect2(-CARD / 2, CARD))
	var ink := Color("#ffe9a8") if fresh else Color("#a9a2b4")
	var n := rank if fresh else rank - 1
	var icon: Texture2D = icons[1 if fresh else 0]
	if icon != null:
		draw_texture_rect(icon, Rect2(-48, -84, 96, 96), false, Color(1, 1, 1, out) if fresh else Color(0.6, 0.58, 0.66, out))
	var f := UI.theme().default_font
	draw_string(f, Vector2(-CARD.x / 2, 58), Core.ranks[n].name, HORIZONTAL_ALIGNMENT_CENTER, CARD.x, 34, Color(ink, out))
	draw_set_transform(Vector2.ZERO)
