extends Control
# うわさの広がり：今月・来月・再来月に広まる分の棒（種類ごとの色）と、そのときの認知度。決まりは company_works.gd の BUZZ_*
const UI = preload("res://scripts/ui/ui.gd")
const Core = preload("res://scripts/core/company_core.gd")
const NAMES := ["今月", "来月", "再来月"]
var dungeon := {}
var extra: Array = []  # ためしに足して見せる分（噂を流す前の見こみ）

# 3か月ぶんの {種類: 数}
static func months(d: Dictionary) -> Array:
	return [d.buzz.last] + Core.buzzAhead(d)

static func any(d: Dictionary) -> bool:
	return months(d).any(func(m): return Core.buzzSum(m) > 0)

func _draw() -> void:
	var f: Font = UI.font if UI.font != null else UI.theme().default_font
	var list := months(dungeon)
	var one := size.x / 3.0
	var floor_y := size.y - 42.0
	var tall := floor_y - 24.0
	var top := 14.0
	for m in list:
		top = maxf(top, float(Core.buzzSum(m)))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.25))
	var aw := float(dungeon.awareness)
	var line := PackedVector2Array()
	for i in 3:
		var sum := Core.buzzSum(list[i])
		var x := i * one + one * 0.24
		var y := floor_y
		for k in Core.BUZZ_KINDS:
			var n := int(list[i].get(k, 0))
			if n:
				var h := tall * n / top
				y -= h
				var c := Color(Core.BUZZ_KINDS[k].color)
				draw_rect(Rect2(x, y, one * 0.52, h - 1), c if i == 0 else Color(c, 0.72))
		line.append(Vector2(x + one * 0.26, y))
		draw_string(f, Vector2(i * one, y - 5), "+%d" % sum, HORIZONTAL_ALIGNMENT_CENTER, one, 16, UI.GOLD if sum else UI.MUTED)
		if i:
			aw = clampf(aw - 2 + sum, 0, 100)
		draw_string(f, Vector2(i * one, floor_y + 17), NAMES[i], HORIZONTAL_ALIGNMENT_CENTER, one, 14, UI.TEXT)
		draw_string(f, Vector2(i * one, floor_y + 35), "%s%d" % ["認知度 " if i == 0 else "→ 約", int(Core.js_round(aw))], HORIZONTAL_ALIGNMENT_CENTER, one, 14, UI.MUTED)
	draw_line(Vector2(6, floor_y), Vector2(size.x - 6, floor_y), UI.LINE, 1.0)

# 色の見出し（使っている種類だけ）
static func legend(d: Dictionary) -> String:
	var out: Array = []
	for k in Core.BUZZ_KINDS:
		if months(d).any(func(m): return int(m.get(k, 0)) > 0):
			out.append("[color=%s]■[/color]%s" % [Core.BUZZ_KINDS[k].color, Core.BUZZ_KINDS[k].name])
	return "　".join(out)
