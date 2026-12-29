extends Control
# 月のけっかの「絵で見る まとめ」（ユーザー指示 2026-12-30：分かりやすく、数字がふえ、はんこも押される形で）。
# 上から：来た冒険者（人の絵がならび、倒れた人は炎になる）→ 入ったお金と使ったお金の棒 → ヴィータ・口コミ・現金 → もうけ → はんこ。
# 数は月の計算が終わったもの。ここは見せるだけ。押すと、すぐ全部出る
const UI = preload("res://scripts/ui/ui.gd")
const PS = preload("res://scripts/pixel_sprites.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")
const WHO := ["adv_explorer", "adv_warrior", "adv_thief", "adv_mage", "adv_priest"]
const W := 784.0
const PEOPLE_H := 46.0
const MONEY_H := 93.0
const TILE_H := 57.0
const FACES := 40       # ならべる人の絵は、ここまで（多い月は、1つが何人ぶんかを書く）
const BAR_X := 70.0
const BAR_W := 330.0
# 動きの時間わり（秒）
const T_COME := [0.0, 0.7]
const T_FALL := [0.7, 0.95]
const T_IN := [0.9, 1.35]
const T_OUT := [1.35, 1.8]
const T_TILES := [0.9, 1.8]
const T_PROFIT := [1.8, 2.3]
const T_STAMP := 2.35
const C_VITA := Color("#4f86b8")
const C_GOLD := Color("#c98f1c")
const C_MONSTER := Color("#7d4a9c")
const C_TREASURE := Color("#b5622a")
const C_KEEP := Color("#8d7b5e")

var shops := false      # 営業した店があるか（なければ、人とお金の段は出さない）
var came := 0
var fell := 0
var incomes: Array = [] # [[名前, 数, 色]]
var costs: Array = []
var profit := 0.0
var tiles: Array = []   # [{icon, title, value, prefix, suffix, is_float, sub, sub_bad, stars}]
var t := 0.0
var speed := 1.0
var finished := false
var stamp: Control
var _seen := false      # 前に見た月（はんこは、もう押してある）
var _tex := {}

# 会社ぜんぶの店の記録と、部署の給料から組み立てる
func load_month(reports: Array, dept_wage: float) -> void:
	shops = reports.size() > 0
	var sum := func(k: String) -> float: return reports.reduce(func(n, r): return n + float(Core.or0(r.get(k))), 0.0)
	came = int(sum.call("visitors"))
	fell = int(sum.call("souls"))
	profit = sum.call("profit") - dept_wage
	var vita: float = sum.call("revenue")
	var cost: float = sum.call("cost")
	var monsters: float = sum.call("monsterCost")
	var treasure: float = sum.call("treasureCost")
	incomes = [["ヴィータ", vita, C_VITA], ["落とし物など", sum.call("profit") + cost - vita, C_GOLD]]
	costs = [["魔物", monsters, C_MONSTER], ["宝", treasure, C_TREASURE], ["維持費・給料など", cost - monsters - treasure + dept_wage, C_KEEP]]

static func total(parts: Array) -> float:
	return parts.reduce(func(n, p): return n + float(p[1]), 0.0)

func _ready() -> void:
	custom_minimum_size = Vector2(W, (PEOPLE_H + MONEY_H if shops else 0.0) + TILE_H)
	for i in WHO.size():
		_tex[i] = PS.texture(WHO[i], "right", 0)
	_tex["vita"] = UI.icon(UI.ICON_VITA)
	_tex["star"] = UI.icon("ui_star_small")
	for x in tiles:
		_tex[x.icon] = UI.icon(x.icon)
	if shops:
		stamp = Ledger.Stamp.new()
		var even := roundi(profit) == 0
		stamp.text = "とんとん" if even else "黒字" if profit > 0 else "赤字"
		stamp.color = Color("#2a1d14") if profit > 0 or even else Ledger.RED
		stamp.r = 42.0
		stamp.fs = 18 if even else 29
		stamp.size = Vector2(92, 92)
		stamp.position = Vector2(W - 104, PEOPLE_H + 2)
		stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(stamp)
	_seen = finished
	_show_stamp()

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not finished:
		accept_event()
		skip()

func skip() -> void:
	finished = true
	_show_stamp()
	queue_redraw()

func _process(dt: float) -> void:
	if finished:
		return
	t += minf(dt, 0.05) * speed
	finished = t >= T_STAMP
	_show_stamp()
	queue_redraw()

func _show_stamp() -> void:
	if stamp == null:
		return
	if finished and not stamp.visible and not _seen and is_inside_tree():
		stamp.press()
	stamp.visible = finished

func _k(span: Array) -> float:  # その段が どこまで進んだか（はじめ速く、おわりゆっくり）
	return 1.0 if finished else 1.0 - pow(1.0 - clampf(inverse_lerp(span[0], span[1], t), 0, 1), 2)

static func num(v: float) -> String:
	return Core.js_str(int(round(v)))

func _text(at: Vector2, text: String, fs: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(UI.theme().default_font, at, text, align, width, fs, color)

func _wide(text: String, fs: int) -> float:
	return UI.theme().default_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

func _draw() -> void:
	draw_rect(Rect2(0, 0, W, custom_minimum_size.y), Ledger.LIGHT)
	for y in [0.0, custom_minimum_size.y]:
		draw_line(Vector2(0, y), Vector2(W, y), Color("#7d6340"), 2)
	var top := 0.0
	if shops:
		_people()
		draw_line(Vector2(0, PEOPLE_H), Vector2(W, PEOPLE_H), Ledger.RULE, 1)
		_money(PEOPLE_H)
		top = PEOPLE_H + MONEY_H
		draw_line(Vector2(0, top), Vector2(W, top), Ledger.RULE, 1)
	_tiles(top)

func _people() -> void:
	var here := int(round(came * _k(T_COME)))
	_text(Vector2(12, 28), "冒険者", 15, Ledger.HEAD)
	_text(Vector2(66, 31), "%d人" % here, 22, Ledger.INK)
	var each := maxi(1, int(ceil(came / float(FACES))))
	var n := int(ceil(came / float(each)))
	var down := 0 if fell == 0 else clampi(int(round(fell / float(each))), 1, n)
	var step := minf(20.0, 440.0 / maxi(1, n))
	var fall := _k(T_FALL)
	for i in int(ceil(n * _k(T_COME))):
		var at := Vector2(138 + i * step, 8)
		if i >= n - down:  # 倒れた人は、うすくなって ヴィータの炎に
			draw_texture_rect(_tex[i % WHO.size()], Rect2(at, Vector2(30, 30)), false, Color(1, 1, 1, 1.0 - fall))
			if fall > 0 and _tex.vita != null:
				draw_texture_rect(_tex.vita, Rect2(at + Vector2(5, 7 - 4 * fall), Vector2(20, 20)), false, Color(1, 1, 1, fall))
		else:
			draw_texture_rect(_tex[i % WHO.size()], Rect2(at, Vector2(30, 30)), false)
	if each > 1:
		_text(Vector2(12, 42), "1つで %d人" % each, 11, Ledger.SUB)
	var f := _k(T_FALL)
	_text(Vector2(606, 29), "帰った %d人" % int(round((came - fell) * f)), 15, Ledger.GREEN)
	_text(Vector2(700, 29), "倒れた %d人" % int(round(fell * f)), 15, Ledger.INK)

func _money(top: float) -> void:
	var most := maxf(1.0, maxf(total(incomes), total(costs)))
	_bar(top + 8, "入った", incomes, _k(T_IN), most, Ledger.GREEN)
	_bar(top + 52, "使った", costs, _k(T_OUT), most, Ledger.RED)
	var k := _k(T_PROFIT)
	_text(Vector2(524, top + 28), "もうけ", 15, Ledger.HEAD)
	if finished or t >= T_PROFIT[0]:
		var v := profit * k
		var c := Ledger.RED if profit < 0 else Ledger.INK
		var text := "%s%s" % ["+" if profit > 0 else "", num(v)]
		_text(Vector2(524, top + 66), text, 34, c)
		_text(Vector2(528 + _wide(text, 34), top + 66), "魔貨", 15, c)

func _bar(y: float, name_: String, parts: Array, k: float, most: float, color: Color) -> void:
	_text(Vector2(12, y + 17), name_, 15, Ledger.HEAD)
	var x := BAR_X
	var end := BAR_X + BAR_W * total(parts) / most * k  # 棒は左から順にのびる
	var tag := BAR_X
	for p in parts:
		var v := float(p[1])
		if v <= 0:
			continue
		var w := BAR_W * v / most
		if end > x:
			draw_rect(Rect2(x, y, maxf(1.0, minf(w, end - x) - 1), 22), p[2])
			draw_rect(Rect2(x, y, maxf(1.0, minf(w, end - x) - 1), 5), Color(1, 1, 1, 0.18))
		x += w
		if k > 0:  # 棒の下に、色の名前と数
			var label := "%s %s" % [p[0], num(v)]
			draw_rect(Rect2(tag, y + 28, 9, 9), Color(p[2], k))
			_text(Vector2(tag + 13, y + 37), label, 12, Color(Ledger.SUB, k))
			tag += 25 + _wide(label, 12)
	_text(Vector2(end + 8, y + 18), num(total(parts) * k), 20, color)

func _tiles(top: float) -> void:
	var one := W / tiles.size()
	var k := _k(T_TILES)
	for i in tiles.size():
		var d: Dictionary = tiles[i]
		var x := i * one
		if i:
			draw_line(Vector2(x, top + 8), Vector2(x, top + TILE_H - 8), Ledger.RULE, 1)
		if _tex.get(d.icon) != null:
			draw_texture_rect(_tex[d.icon], Rect2(x + 10, top + 12, 34, 34), false)
		_text(Vector2(x + 52, top + 24), d.title, 14, Ledger.HEAD)
		var v: float = d.value * k
		var text := "%s%s%s" % [d.get("prefix", ""), "%.1f" % v if d.get("is_float", false) else num(v), d.get("suffix", "")]
		var c: Color = Ledger.RED if d.get("bad", false) else Ledger.INK
		_text(Vector2(x + one - 172, top + 27), text, 21, c, HORIZONTAL_ALIGNMENT_RIGHT, 160)
		if d.has("stars"):  # 口コミは、星がうまっていく
			for j in 5:
				var full := clampf(v - j, 0, 1)
				var r := Rect2(x + 52 + j * 19, top + 32, 18, 18)
				draw_texture_rect(_tex.star, r, false, Color(0, 0, 0, 0.16))
				if full > 0:
					var size_ := Vector2(_tex.star.get_size())
					draw_texture_rect_region(_tex.star, Rect2(r.position, Vector2(18 * full, 18)), Rect2(Vector2.ZERO, Vector2(size_.x * full, size_.y)))
			_text(Vector2(x + one - 110, top + 47), d.sub, 12, Color(Ledger.SUB, k), HORIZONTAL_ALIGNMENT_RIGHT, 98)
		else:
			_text(Vector2(x + 52, top + 47), d.sub, 13, Color(Ledger.RED if d.get("sub_bad", false) else Ledger.SUB, k))
