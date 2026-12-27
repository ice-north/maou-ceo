extends Control
# 中を変えた効き目（月の報告）：同じ客10人のうち、ボスの部屋まで来た人を、前の形といまの形で ならべる。
# 数は G.reachChange（d.last.reachWas・reachNow。%）。来た人は明るく、来なかった人は影だけ
const UI = preload("res://scripts/ui/ui.gd")
const PS = preload("res://scripts/pixel_sprites.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")
const WHO := ["adv_explorer", "adv_warrior", "adv_thief", "adv_mage", "adv_priest"]
const STEP := 25.0
const FACE := 32.0

var was := 0  # 10人のうち何人か
var now := 0

static func people(rate) -> int:
	return clampi(roundi(float(rate) / 10.0), 0, 10)

func _init(w := 0, n := 0) -> void:
	was = people(w)
	now = people(n)
	custom_minimum_size = Vector2(784, 60)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var f: Font = UI.theme().default_font
	draw_string(f, Vector2(0, 16), "中を変えた効き目", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Ledger.HEAD)
	draw_string(f, Vector2(136, 16), "同じ客10人のうち、ボスの部屋まで来る人", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ledger.INK)
	_group(f, 0, "前", was, Ledger.SUB)
	var mid := Vector2(384, 42)
	draw_colored_polygon(PackedVector2Array([mid + Vector2(-6, -7), mid + Vector2(7, 0), mid + Vector2(-6, 7)]), Ledger.HEAD)
	_group(f, 408, "いま", now, Ledger.INK if now >= was else Ledger.RED)

func _group(f: Font, x: float, title: String, n: int, color: Color) -> void:
	draw_string(f, Vector2(x, 48), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
	for i in 10:
		draw_texture_rect(PS.texture(WHO[i % WHO.size()], "right", 0), Rect2(x + 32 + i * STEP, 24, FACE, FACE), false, Color.WHITE if i < n else Color(0, 0, 0, 0.22))
	draw_string(f, Vector2(x + 292, 50), "%d人" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, color)
