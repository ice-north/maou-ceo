extends Control
# レートのグラフ（FXのように）：この8か月の線と、点線の「いつものねだん」。
# next があれば来月の見通しを点線と白い丸で。management.js の rateSvgHTML の書き写し。

const UI = preload("res://scripts/ui/ui.gd")

const RATE_MONTHS := 8
const W := 140.0
const H := 44.0
const BG := Color(6 / 255.0, 3 / 255.0, 12 / 255.0, 0.55)
const BASE := Color(214 / 255.0, 178 / 255.0, 106 / 255.0, 0.5)
const LINE := Color("#8fb6e0")
const NOW := Color("#f3dca0")
const NOW_RING := Color("#1a1129")
const AHEAD := Color("#e8e2d0")
const SOUL_UP := "#8fd8a2"
const SOUL_DOWN := "#f09a8c"
const MK_UP := "#d9826e"
const MK_DOWN := "#8fc3a0"

var values: Array = []
var base := 1.0
var next = null
var first_month := 0  # 左はしの点が何か月目か（0 なら横じくを出さない）
const AXIS_H := 18.0
const AXIS_W := 46.0  # 右はしの「か月目」

# h は、横じくの分を入れない高さ
static func make(vals: Array, base_value: float, next_value = null, w := 220.0, h := 70.0, from_month := 0) -> Control:
	var c = load("res://scripts/ui/rate_chart.gd").new()
	c.values = vals
	c.base = base_value
	c.next = next_value
	c.first_month = from_month
	c.custom_minimum_size = Vector2(w, h + (AXIS_H if from_month else 0.0))
	return c

# いまの値が いつもより高いか（[種類, ことば]）
static func level(vals: Array, base_value: float) -> Array:
	var v: float = vals[vals.size() - 1]
	return ["high", "いつもより高い"] if v >= base_value * 1.04 else ["low", "いつもより安い"] if v <= base_value * 0.96 else ["usual", "いつもくらい"]

# ヴィータは高い＝緑、魔物の仕入れは高い＝赤
static func level_bb(vals: Array, base_value: float, buying := false) -> String:
	var l := level(vals, base_value)
	var color := "#b9aacd"
	if l[0] == "high":
		color = MK_UP if buying else SOUL_UP
	elif l[0] == "low":
		color = MK_DOWN if buying else SOUL_DOWN
	return "[color=%s]%s[/color]" % [color, l[1]]

static func months_until(now: int) -> Array:
	var out := []
	for m in range(maxi(1, now - RATE_MONTHS + 1), now + 1):
		out.append(m)
	return out

# 横じく：1目もりが1か月。今月の数だけ金色、まだ来ていない月は うすく（ユーザー指示 2026-12-30）
func _axis(slots: int, area: Vector2) -> void:
	var f: Font = UI.font if UI.font != null else UI.theme().default_font
	var last := values.size() - 1
	var one: float = area.x / slots
	var wide := f.get_string_size(str(first_month + slots - 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 5
	var skip := int(ceil(wide / one))  # せまい所では、数字を1つおきに
	for k in slots:
		var x: float = (6.0 + k * (W - 12.0) / (slots - 1)) * area.x / W
		draw_line(Vector2(x, 0), Vector2(x, area.y), Color(1, 1, 1, 0.07), 1.0)
		if (last - k) % skip:
			continue
		var c := UI.GOLD if k == last else UI.MUTED if k < last else Color(UI.MUTED, 0.45)
		draw_string(f, Vector2(x - 20, area.y + 14), str(first_month + k), HORIZONTAL_ALIGNMENT_CENTER, 40, 13, c)
	draw_string(f, Vector2(area.x, area.y + 14), "か月目", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.MUTED)

func _draw() -> void:
	if values.is_empty():
		return
	var all: Array = values.duplicate()
	if next != null:
		all.append(next)
	var lo: float = base
	var hi: float = base
	for v in all:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var span := maxf(hi - lo, base * 0.05)
	var area := size - (Vector2(AXIS_W, AXIS_H) if first_month else Vector2.ZERO)
	var sx := area.x / W
	var sy := area.y / H
	var slots := RATE_MONTHS + (0 if next == null else 1)
	var X := func(k: int) -> float: return (6.0 + k * (W - 12.0) / (slots - 1) if all.size() > 1 or first_month else W - 6.0) * sx
	var Y := func(v: float) -> float: return (5.0 + (hi - v) / span * (H - 10.0)) * sy
	var dot := minf(sx, sy)  # 横に引きのばした板でも、点を大きくしない
	draw_style_box(UI.box(BG, Color(0, 0, 0, 0), 0, 4), Rect2(Vector2.ZERO, Vector2(size.x, area.y)))
	if first_month:
		_axis(slots, area)
	var by: float = Y.call(base)
	draw_dashed_line(Vector2(2 * sx, by), Vector2(size.x - 2 * sx, by), BASE, 1.5, 5.0)
	var pts := PackedVector2Array()
	for k in values.size():
		pts.append(Vector2(X.call(k), Y.call(values[k])))
	if pts.size() > 1:
		draw_polyline(pts, LINE, 2.0, true)
	var last := values.size() - 1
	if next != null:
		var a := Vector2(X.call(last), Y.call(values[last]))
		var b := Vector2(X.call(last + 1), Y.call(next))
		draw_dashed_line(a, b, AHEAD, 1.5, 4.0)
		draw_circle(b, 2.6 * dot, AHEAD)
	for k in values.size():
		if k == last:
			draw_circle(pts[k], 3.2 * dot + 1.2, NOW_RING)
			draw_circle(pts[k], 3.2 * dot, NOW)
		else:
			draw_circle(pts[k], 1.6 * dot, LINE)
