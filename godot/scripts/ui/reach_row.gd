extends Control
# 中を変えた効き目（月の報告）：同じ客10人のうち、ボスの部屋まで来た人を、前の形といまの形で ならべる。
# 数は G.reachChange（d.last.reachWas・reachNow。%）。来た人は明るく、来なかった人は影だけ
const UI = preload("res://scripts/ui/ui.gd")
const PS = preload("res://scripts/pixel_sprites.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")
const WHO := ["adv_explorer", "adv_warrior", "adv_thief", "adv_mage", "adv_priest"]
const STEP := 25.0
const FACE := 32.0

var was := 0  # 10人のうち何人か
var now := 0
# 動き：はじめは前と同じ人数。上の表（after）を書きおわると、ちがう人だけが1人ずつ色づく（へった月は、1人ずつ影になる）
const WAIT := 0.25   # 表を書きおわってから
const EACH := 0.24   # 1人の間（人数が多いときは、ぜんぶで ALL 秒におさめる）
const ALL := 0.9
const HOP := 0.3
var after = null     # ReportBoard。null＝もう見た月（はじめから いまの形）
var t := -1.0        # -1＝動かない
var lit := 0         # いま色づいている人数

static func people(rate) -> int:
	return clampi(roundi(float(rate) / 10.0), 0, 10)

func _init(w := 0, n := 0) -> void:
	was = people(w)
	now = people(n)
	custom_minimum_size = Vector2(784, 60)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	lit = now
	if after != null and not Motion.reduced and was != now:
		lit = was
		t = 0.0
	set_process(t >= 0)

func _gap() -> float:
	return minf(EACH, ALL / maxi(1, absi(now - was)))

func _process(dt: float) -> void:
	if t < 0:
		return
	if after != null and is_instance_valid(after) and not after.finished:
		return
	t += minf(dt, 0.05)
	var n := clampi(int((t - WAIT) / _gap()) + 1, 0, absi(now - was)) if t >= WAIT else 0
	lit = was + n * signi(now - was)
	if lit == now and t > WAIT + _gap() * n + HOP:
		t = -1.0
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var f: Font = UI.theme().default_font
	draw_string(f, Vector2(0, 16), "中を変えた効き目", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Ledger.HEAD)
	draw_string(f, Vector2(136, 16), "同じ冒険者10人のうち、ボスの部屋まで来る人", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ledger.INK)
	_group(f, 0, "前", was, Ledger.SUB)
	var mid := Vector2(384, 42)
	draw_colored_polygon(PackedVector2Array([mid + Vector2(-6, -7), mid + Vector2(7, 0), mid + Vector2(-6, 7)]), Ledger.HEAD)
	_group(f, 408, "今", lit, Ledger.INK if now >= was else Ledger.RED)

func _group(f: Font, x: float, title: String, n: int, color: Color) -> void:
	draw_string(f, Vector2(x, 48), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
	for i in 10:
		var up := 0.0
		if t >= 0 and x > 0 and i >= mini(was, now) and i < maxi(was, now):  # 変わったばかりの人は、ぴょんとはねて光る
			var k := (t - WAIT - _gap() * (i - was if now > was else was - 1 - i)) / HOP
			if k > 0 and k < 1 and now > was:
				up = sin(k * PI) * 9.0
				draw_arc(Vector2(x + 32 + i * STEP + FACE / 2, 42), 9 + 11 * k, 0, TAU, 28, Color(0.8, 0.52, 0.1, 0.9 * (1 - k)), 2.5, true)
		draw_texture_rect(PS.texture(WHO[i % WHO.size()], "right", 0), Rect2(x + 32 + i * STEP, 24 - up, FACE, FACE), false, Color.WHITE if i < n else Color(0, 0, 0, 0.22))
	draw_string(f, Vector2(x + 292, 50), "%d人" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, color)
