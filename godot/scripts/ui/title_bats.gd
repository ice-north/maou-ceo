extends Control
# タイトルの「はじめる」を押したときの、真っ黒で大きなコウモリの大群（HTML 版の titleLeave）。
# ふちのないコウモリが飛び出して画面をうめ、黒くなって、1.25秒で done を呼ぶ。音もゆれもなし。

signal done

const COUNT := 110
const FLY := 1.5
const DONE_AT := 1.25
const FADE := 0.7

var bats: Array = []
var t := 0.0
var fired := false
static var wing_l := PackedVector2Array()
static var wing_r := PackedVector2Array()
static var body := PackedVector2Array()

static func _cubic(a: Vector2, b: Vector2, c: Vector2, d: Vector2, out: PackedVector2Array) -> void:
	for i in range(1, 7):
		var u := i / 6.0
		var v := 1.0 - u
		out.append(a * v * v * v + b * 3 * v * v * u + c * 3 * v * u * u + d * u * u * u)

static func _shapes() -> void:
	if wing_l.size():
		return
	var p := PackedVector2Array([Vector2(-3, -2)])
	_cubic(Vector2(-3, -2), Vector2(-10, -12), Vector2(-22, -12), Vector2(-31, -4), p)
	_cubic(Vector2(-31, -4), Vector2(-24, -5), Vector2(-20, -1), Vector2(-19, 4), p)
	_cubic(Vector2(-19, 4), Vector2(-15, 0), Vector2(-10, 0), Vector2(-7, 4), p)
	_cubic(Vector2(-7, 4), Vector2(-6, 0), Vector2(-4, -1), Vector2(-3, 0), p)
	p.remove_at(p.size() - 1)
	wing_l = p
	wing_r = PackedVector2Array()
	for i in range(p.size() - 1, -1, -1):
		wing_r.append(Vector2(-p[i].x, p[i].y))
	var b := PackedVector2Array([Vector2(0, -8), Vector2(-2.5, -11), Vector2(-2.5, -5)])
	_cubic(Vector2(-2.5, -5), Vector2(-4, -3), Vector2(-4, 3), Vector2(0, 7), b)
	_cubic(Vector2(0, 7), Vector2(4, 3), Vector2(4, -3), Vector2(2.5, -5), b)
	b.append(Vector2(2.5, -11))
	body = b

func _ready() -> void:
	_shapes()
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# HTML 版と同じ乱数（seed*16807 % 2147483647）
	# ラムダは値を写しとるので、種は配列に入れて更新する
	var seed := [11]
	var rnd := func() -> float:
		seed[0] = (seed[0] * 16807) % 2147483647
		return seed[0] / 2147483647.0
	for i in COUNT:
		var a: float = -PI * (0.05 + 0.9 * rnd.call())
		var dist: float = 200 + rnd.call() * 600
		var dx := roundf(cos(a) * dist)
		var dy := roundf(sin(a) * dist * 0.6)
		var s: float = 6 + rnd.call() * 12
		var d: float = i * 0.006 + rnd.call() * 0.08
		var f: float = 0.09 + rnd.call() * 0.06
		var x: float = (8 + rnd.call() * 84) / 100.0 * 1280
		var y: float = (25 + rnd.call() * 70) / 100.0 * 720
		bats.append({"o": Vector2(x, y), "d": Vector2(dx, dy), "r": deg_to_rad(roundf(dx / 60)), "s": s, "delay": d, "flap": f})

func _process(delta: float) -> void:
	t += delta
	if not fired and t >= DONE_AT:
		fired = true
		done.emit()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	if t >= DONE_AT + FADE:
		queue_free()
		return
	queue_redraw()

static func _ease(x: float) -> float:
	# cubic-bezier(.35,.05,.6,1) に近い形
	return x * x * (3 - 2 * x)

func _flap(poly: PackedVector2Array, sy: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(Vector2(p.x, -5.6 + (p.y + 5.6) * sy))
	return out

func _draw() -> void:
	var fade := 1.0
	if t > DONE_AT:
		fade = clampf(1.0 - (t - DONE_AT) / FADE, 0, 1)
	var dark := clampf((t - 0.65) / 0.7, 0, 1)
	dark = dark * dark
	if dark > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, dark * fade))
	for b in bats:
		var lt: float = (t - b.delay) / FLY
		if lt <= 0:
			continue
		lt = minf(lt, 1.0)
		var k := _ease(lt)
		var alpha := minf(lt / 0.1, 1.0) * fade
		var sc: float = lerpf(0.4, b.s, k) * 2.0
		# 羽ばたき：scaleY 1 → -0.55 を行き来する
		var ph: float = fmod(t / b.flap, 2.0)
		var q := ph if ph < 1.0 else 2.0 - ph
		q = q * q * (3 - 2 * q)
		var sy := lerpf(1.0, -0.55, q)
		if absf(sy) < 0.08:
			sy = 0.08 if sy >= 0 else -0.08
		draw_set_transform(b.o + b.d * k, b.r * k, Vector2(sc, sc))
		var c := Color(0, 0, 0, alpha)
		draw_colored_polygon(_flap(wing_l, sy), c)
		draw_colored_polygon(_flap(wing_r, sy), c)
		draw_colored_polygon(body, c)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
