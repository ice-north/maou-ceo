extends Control
# レートのグラフ（FXのように）：この8か月の線と、点線の「いつものねだん」。いまの月は大きな点。
# ahead があれば、来月の見通しを点線と白い丸で（management.js の rateSvgHTML と同じ形）。
# 魂は高い＝うれしい（金色）、魔物の仕入れは安い＝うれしい（buying=true で 安い＝緑・高い＝赤）。

const RATE_MONTHS := 8
const W := 140.0
const H := 44.0

var values: Array = []
var base := 1.0
var ahead = null  # 来月の見通し（なければ null）
var buying := false

static func make(vals: Array, base_price: float, next = null, is_buying := false, chart_size := Vector2(196, 62)) -> Control:
	var c: Control = load("res://scripts/ui/rate_chart.gd").new()
	c.values = vals
	c.base = base_price
	c.ahead = next
	c.buying = is_buying
	c.custom_minimum_size = chart_size
	c.size = chart_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

# いまのねだんが、いつもとくらべてどうか：["high"|"low"|"usual", ことば]
static func rateLevel(vals: Array, base_price: float) -> Array:
	if vals.is_empty():
		return ["usual", "いつもくらい"]
	var v: float = vals[vals.size() - 1]
	if v >= base_price * 1.04:
		return ["high", "いつもより高い"]
	if v <= base_price * 0.96:
		return ["low", "いつもより安い"]
	return ["usual", "いつもくらい"]

# ことばの色（魂：高い＝金・安い＝青み。仕入れ：高い＝赤・安い＝緑）
static func levelColor(level: String, is_buying := false) -> Color:
	if level == "usual":
		return Color("#b9aacd")
	if is_buying:
		return Color("#c77a6a") if level == "high" else Color("#8fbf8a")
	return Color("#e7c66b") if level == "high" else Color("#8aa9c9")

# グラフの点の場所（140×44 の中）。テストでも使う
func chartPoints() -> Dictionary:
	var all: Array = values.duplicate()
	if ahead != null:
		all.append(ahead)
	var lo := base
	var hi := base
	for v in all:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var span := maxf(hi - lo, base * 0.05)
	var slots := RATE_MONTHS + (0 if ahead == null else 1)
	var pts: Array = []
	for k in all.size():
		var x := 6.0 + k * (W - 12.0) / (slots - 1) if all.size() > 1 else W - 6.0
		pts.append(Vector2(x, 5.0 + (hi - all[k]) / span * (H - 10.0)))
	return {"points": pts, "baseY": 5.0 + (hi - base) / span * (H - 10.0)}

func _draw() -> void:
	if values.is_empty():
		return
	var sx := size.x / W
	var sy := size.y / H
	var to := func(p: Vector2) -> Vector2: return Vector2(p.x * sx, p.y * sy)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.09, 0.55))
	var c: Dictionary = chartPoints()
	var pts: Array = c.points
	var last := values.size() - 1
	var level: String = rateLevel(values, base)[0]
	var line_color := levelColor(level, buying) if level != "usual" else Color("#d8c9a0")
	# 点線：いつものねだん
	draw_dashed_line(Vector2(2 * sx, c.baseY * sy), Vector2((W - 2) * sx, c.baseY * sy), Color(0.72, 0.66, 0.8, 0.7), 1.0, 4.0)
	if last > 0:
		var poly := PackedVector2Array()
		for k in last + 1:
			poly.append(to.call(pts[k]))
		draw_polyline(poly, line_color, 2.0, true)
	if ahead != null:
		draw_dashed_line(to.call(pts[last]), to.call(pts[last + 1]), Color(1, 1, 1, 0.75), 1.5, 3.0)
		draw_circle(to.call(pts[last + 1]), 4.0, Color(0.1, 0.07, 0.15))
		draw_circle(to.call(pts[last + 1]), 3.0, Color.WHITE)
	for k in last + 1:
		if k == last:
			draw_circle(to.call(pts[k]), 5.0, Color(0.1, 0.07, 0.15))
			draw_circle(to.call(pts[k]), 4.0, line_color)
		else:
			draw_circle(to.call(pts[k]), 2.0, line_color.darkened(0.15))
