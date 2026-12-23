extends Control
# 体力の線：予想の冒険者の体力が、行き（入口→奥）と帰り（奥→入口）で どうへるかのグラフ（中を作る画面）。
#   太い線＝平均、うすい帯＝下から2割〜8割の人、点線＝ピンチ（ふつうの人が逃げる3割）、灰色の線＝直す前。数字は Sim.hpCurve
const UI = preload("res://scripts/ui/ui.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const TOP := 24.0
const BOTTOM := 22.0
const LEFT := 6.0

var curve := {}
var old := {}
var note := ""

func show_curve(c: Dictionary, before: Dictionary, text: String) -> void:
	curve = c
	old = before
	note = text
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS

func _at(i: int, v: float) -> Vector2:
	var w := size.x - LEFT * 2
	return Vector2(LEFT + w * i / (Sim.HP_POINTS * 2 - 1), TOP + (size.y - TOP - BOTTOM) * (1 - v))

static func tint(v: float) -> Color:
	return Color("#7fd38a") if v >= 0.6 else Color("#ffd35a") if v >= 0.35 else Color("#ef7a6a")

func _text(p: Vector2, t: String, col: Color, fs := 12, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var f: Font = UI.font if UI.font != null else get_theme_default_font()
	draw_string(f, p, t, align, w, fs, col)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#1a1126"))
	draw_rect(Rect2(Vector2.ZERO, size), UI.DIM_LINE, false, 1.0)
	_text(Vector2(LEFT, 16), "体力の線", UI.GOLD, 14)
	_text(Vector2(LEFT + 66, 16), note, Color("#d8c8b0"), 12, size.x - LEFT * 2 - 66, HORIZONTAL_ALIGNMENT_RIGHT)
	if curve.is_empty() or int(curve.n) == 0:
		return
	var n: int = Sim.HP_POINTS * 2
	var mid := (_at(Sim.HP_POINTS - 1, 0).x + _at(Sim.HP_POINTS, 0).x) / 2
	draw_rect(Rect2(mid, TOP, size.x - LEFT - mid, size.y - TOP - BOTTOM), Color(0.45, 0.6, 1.0, 0.09))  # 帰りは青っぽく
	draw_line(Vector2(mid, TOP), Vector2(mid, size.y - BOTTOM), Color(1, 1, 1, 0.25), 1.0)
	var band := PackedVector2Array()
	for i in n:
		band.append(_at(i, curve.hi[i]))
	for i in range(n - 1, -1, -1):
		band.append(_at(i, curve.lo[i] - 0.004))
	for i in n - 1:  # 帯は四角ずつ（重なりのある形でも くずれないように）
		draw_colored_polygon(PackedVector2Array([band[i], band[i + 1], band[2 * n - 2 - i], band[2 * n - 1 - i]]), Color(1, 0.9, 0.7, 0.12))
	draw_dashed_line(_at(0, Sim.PINCH), _at(n - 1, Sim.PINCH), Color("#e0784a"), 1.0, 4.0)
	_text(_at(0, Sim.PINCH) + Vector2(2, -3), "ピンチ", Color("#e0986a"), 11)
	if old.has("avg") and int(old.n) > 0:
		for i in n - 1:
			draw_line(_at(i, old.avg[i]), _at(i + 1, old.avg[i + 1]), Color(0.8, 0.78, 0.9, 0.8), 1.5)
	for i in n - 1:
		draw_line(_at(i, curve.avg[i]), _at(i + 1, curve.avg[i + 1]), tint((curve.avg[i] + curve.avg[i + 1]) / 2), 3.0)
	var y := size.y - 6
	_text(Vector2(LEFT, y), "入口", Color("#a89cc0"), 12)
	_text(Vector2(LEFT, y), "行き", Color("#a89cc0"), 12, mid - LEFT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(mid - 30, y), "奥", UI.GOLD, 12, 60, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(mid, y), "帰り", Color("#9fb8f0"), 12, size.x - LEFT - mid, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(mid, y), "入口", Color("#a89cc0"), 12, size.x - LEFT - mid, HORIZONTAL_ALIGNMENT_RIGHT)
