extends "res://scripts/ui/dialog_view.gd"
# 製作部の小窓（workshop-view.js の書き写し）。担当の魔族をえらび、宝を自作する（形・こめる魂・色）と、しかけをきたえる。
# 作れる物は担当の種族とレベルで決まる（Core.craftSkill・canCraft・canForge）。性能と作る処理は Core（craftItem・fillChest・forgePart）。

signal open_admin(page: String)

const Depts = preload("res://scripts/ui/depts_view.gd")
const PS = preload("res://scripts/pixel_sprites.gd")
const QTYS := [1, 3, 5]
const SOUL_GLOW := {"none": Color(0, 0, 0, 0), "normal": Color("#9fb8d8"), "silver": Color("#e0e6f0"), "gold": Color("#f3c84a"), "rainbow": Color("#d78cff")}
const FORGE_ART := {"trap": "icons/trap_poison_arrow", "pit": "icons/forge_pit", "secret": "room_secret"}

var shape := "ring"
var soul := "none"
var color := "black"
var target = null
var qty := 1
var pick := ""   # 担当えらび（dept_pick と同じ名前）

class Glow extends Control:
	var glow := Color(0, 0, 0, 0)
	func _draw() -> void:
		if glow.a > 0:
			var c := size / 2
			draw_circle(c, size.x * 0.46, Color(glow, 0.22))
			draw_arc(c, size.x * 0.46, 0, TAU, 32, Color(glow, 0.6), 2)

# 宝の絵（ドット絵が作れないときの、形ごとの簡単な絵）
class TreasureIcon extends Control:
	var shape := "ring"
	var color := Color.WHITE
	var glow := Color(0, 0, 0, 0)
	func _draw() -> void:
		var s := size.x
		var c := Vector2(s / 2, s / 2)
		if glow.a > 0:
			draw_circle(c, s * 0.46, Color(glow, 0.25))
			draw_arc(c, s * 0.46, 0, TAU, 32, Color(glow, 0.7), 2)
		var dark := color.darkened(0.45)
		var light := color.lightened(0.35)
		match shape:
			"ring":
				draw_arc(c + Vector2(0, s * 0.06), s * 0.24, 0, TAU, 32, dark, s * 0.11)
				draw_arc(c + Vector2(0, s * 0.06), s * 0.24, 0, TAU, 32, color, s * 0.07)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.34), c + Vector2(s * 0.1, -s * 0.2), c + Vector2(0, -s * 0.1), c + Vector2(-s * 0.1, -s * 0.2)]), light)
			"sword":
				var a := c + Vector2(-s * 0.26, s * 0.26)
				var b := c + Vector2(s * 0.28, -s * 0.28)
				draw_line(a, b, dark, s * 0.13)
				draw_line(a, b, light, s * 0.07)
				draw_line(c + Vector2(-s * 0.3, s * 0.06), c + Vector2(-s * 0.06, s * 0.3), color, s * 0.08)
				draw_line(c + Vector2(-s * 0.3, s * 0.3), c + Vector2(-s * 0.2, s * 0.2), dark, s * 0.1)
			"staff":
				draw_line(c + Vector2(-s * 0.2, s * 0.36), c + Vector2(s * 0.12, -s * 0.16), dark, s * 0.08)
				draw_line(c + Vector2(-s * 0.2, s * 0.36), c + Vector2(s * 0.12, -s * 0.16), color, s * 0.04)
				draw_circle(c + Vector2(s * 0.17, -s * 0.22), s * 0.13, dark)
				draw_circle(c + Vector2(s * 0.17, -s * 0.22), s * 0.09, light)
			"crown":
				var pts := PackedVector2Array([c + Vector2(-s * 0.32, s * 0.2), c + Vector2(-s * 0.32, -s * 0.18), c + Vector2(-s * 0.16, s * 0.0), c + Vector2(0, -s * 0.26), c + Vector2(s * 0.16, 0), c + Vector2(s * 0.32, -s * 0.18), c + Vector2(s * 0.32, s * 0.2)])
				draw_colored_polygon(pts, color)
				draw_polyline(pts + PackedVector2Array([pts[0]]), dark, 2)
				draw_rect(Rect2(c + Vector2(-s * 0.32, s * 0.12), Vector2(s * 0.64, s * 0.1)), dark)
				draw_circle(c + Vector2(0, s * 0.05), s * 0.05, light)

func icon(parent: Control, shp: String, sl: String, col: String, s := 64) -> Control:
	var tex: Texture2D = PS.treasure_texture(shp, Core.craftColors[col].hex, sl)
	if tex:
		# ドット絵（PixelSprites.treasure）。こめた魂の光を後ろに出す
		var holder := Glow.new()
		holder.glow = SOUL_GLOW.get(sl, Color(0, 0, 0, 0))
		holder.custom_minimum_size = Vector2(s, s)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var img := TextureRect.new()
		img.texture = tex
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(img)
		parent.add_child(holder)
		return holder
	var t := TreasureIcon.new()
	t.shape = shp
	t.color = Color(Core.craftColors[col].hex)
	t.glow = SOUL_GLOW.get(sl, Color(0, 0, 0, 0))
	t.custom_minimum_size = Vector2(s, s)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

# 前に作った宝・担当の得意から、はじめの選びを決める（openWorkshop）
func setup(target_id = null) -> void:
	var s: Dictionary = G.state
	tab = "treasure"
	var last = Core.craftItem(s.crafted[0]) if s.crafted.size() else null
	var head = Core.craftHead(s)
	var skill: Dictionary = Core.craftSkill(head.race if head != null else null)
	shape = last.shape if last != null and skill.shapes.has(last.shape) else skill.shapes[skill.shapes.size() - 1]
	soul = last.soul if last != null else "none"
	color = last.color if last != null else "black"
	target = target_id if target_id != null else (s.dungeons[0].id if s.dungeons.size() else null)

func before_build() -> void:
	title = "製作部"
	var picking := pick != "" or Core.craftHead(G.state) == null
	tabs = [] if picking else [["treasure", "宝を自作する"], ["forge", "しかけをきたえる"]]
	if not G.state.dungeons.any(func(d): return d.id == target):
		target = G.state.dungeons[0].id if G.state.dungeons.size() else null

func build(box: VBoxContainer) -> void:
	Depts.dept_head(self, box, "craft")
	if pick != "" or Core.craftHead(G.state) == null:
		Depts.dept_pick(self, box, "craft")
		return
	var s: Dictionary = G.state
	var stock := " ".join(s.soulLots.map(func(l): return "%s[b]%s[/b]" % [l.quality, Core.js_str(l.count)]))
	text(box, "素材 [b]%s[/b]　魂 %s" % [Core.js_str(s.material), stock])
	if tab == "forge":
		_forge(box)
	else:
		_treasure(box)

func _assign_dept(id, dept: String) -> void:
	var r = G.coreOp("assign", [id, null, dept])
	if r.ok:
		pick = ""
		var k: Dictionary = Core.craftSkill(Core.craftHead(G.state).race)
		if not k.shapes.has(shape):
			shape = k.shapes[0]
	act(r)

func soul_count(id: String) -> int:
	for l in G.state.soulLots:
		if l.id == id:
			return int(l.count)
	return 0

func _limit(item: Dictionary) -> int:
	var by_soul := 999 if item.soul == "none" else soul_count(item.soul)
	return mini(mini(999, int(floor(G.state.material / item.material))), by_soul)

func _stat(box: Control, label: String, value: float, max_v: float, base: float) -> void:
	var r := hbox(box, 8)
	var l := small(r, label, 14, UI.MUTED)
	l.custom_minimum_size = Vector2(60, 0)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(240, 14)
	r.add_child(holder)
	bar(holder, value, max_v, 240)
	var mark := ColorRect.new()
	mark.color = Color("#efe4ff")
	mark.size = Vector2(2, 14)
	mark.position = Vector2(240 * clampf(base / max_v, 0, 1), 0)
	holder.add_child(mark)
	small(r, Core.js_str(value), 15)

func _treasure(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var item: Dictionary = Core.craftItem(Core.craftId(shape, soul, color))
	var plain: Dictionary = Core.craftItem(Core.craftId(shape, "none", color))
	var d = Core.find_dungeon(s, target) if target != null else null
	var head = Core.craftHead(s)
	var skill: Dictionary = Core.craftSkill(head.race)
	var cols := hbox(box, 20)
	var left := vbox(cols, 600, 8)
	small(left, "１ 形", 16, UI.GOLD)
	var r := row(left, 6)
	for id in Core.craftShapes:
		var f: Dictionary = Core.craftShapes[id]
		var ok: bool = skill.shapes.has(id)
		var b := choice(r, "%s\n%s" % [f.name, "素材%s" % Core.js_str(f.cost) if ok else "担当は作れない"], shape == id, func(): shape = id; rebuild(), 140, 96, 13)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		var ic := icon(b, id, "none", color, 40)
		ic.position = Vector2(50, 6)
		b.text = "\n\n" + b.text
		if not ok:
			b.modulate = Color(1, 1, 1, 0.55)
	small(left, "２ こめる魂　いい魂ほど強い宝になる（魂は1個につき1つ使う）", 14, UI.GOLD)
	r = row(left, 6)
	for id in Core.craftSouls:
		var p: Dictionary = Core.craftSouls[id]
		var need: int = int(Core.CRAFT_SOUL_LEVELS[id])
		var ok: bool = head.level >= need
		var note := "担当Lv%dから" % need if not ok else "魂を使わない" if id == "none" else "×%s　手持ち%d" % [Core.js_str(p.power), soul_count(id)]
		var b := UI.set_icon(choice(r, "%s\n%s" % [p.name, note], soul == id, func(): soul = id; rebuild(), 140, 56, 13), UI.ICON_SOULS.get(id, ""), 28)
		if not ok:
			b.modulate = Color(1, 1, 1, 0.55)
	small(left, "３ 色　見た目と名前だけ", 14, UI.GOLD)
	r = row(left, 6)
	for id in Core.craftColors:
		var c: Dictionary = Core.craftColors[id]
		var b := choice(r, str(c.name).trim_suffix("色の").trim_suffix("い"), color == id, func(): color = id; rebuild(), 90, 40, 14)
		b.add_theme_color_override("font_color", Color(c.hex).lightened(0.3))
	if s.crafted.size():
		var rr := row(left, 6)
		small(rr, "前に作った宝", 13, UI.MUTED)
		for id in s.crafted:
			var t: Dictionary = Core.craftItem(id)
			var b := btn(rr, "", func(): shape = t.shape; soul = t.soul; color = t.color; rebuild(), 44, 44)
			b.tooltip_text = t.name
			icon(b, t.shape, t.soul, t.color, 40).position = Vector2(2, 2)
	# 右：できあがり
	var right := vbox(cols, 480, 8)
	var show := Panel.new()
	show.custom_minimum_size = Vector2(110, 110)
	show.add_theme_stylebox_override("panel", UI.box(Color("#120b1b"), UI.DIM_LINE, 1, 8))
	right.add_child(show)
	icon(show, shape, soul, color, 100).position = Vector2(5, 5)
	small(right, item.name, 20, UI.GOLD)
	small(right, "自作の宝%s" % ("・体力が少しもどる" if item.get("heal") else ""), 13, UI.MUTED)
	_stat(right, "呼ぶ力", item.lure, 60, plain.lure)
	_stat(right, "楽しさ", item.joy, 50, plain.joy)
	_stat(right, "評判", item.fame, 20, plain.fame)
	var can: Dictionary = Core.canCraft(s, shape, soul)
	text(right, item.hint if can.ok else can.message, 14, 470)
	var tr := row(right, 6)
	small(tr, "入れる宝箱", 13, UI.MUTED)
	for x in s.dungeons:
		choice(tr, x.name, target == x.id, func(): target = x.id; rebuild(), 0, 34)
	if not s.dungeons.size():
		hint(right, "まだダンジョンがありません")
	var qr := row(right, 6)
	for n in QTYS:
		choice(qr, "%d個" % n, qty == n, func(): qty = n; rebuild(), 70, 34)
	var limit := _limit(item)
	text(right, "素材 %s（手持ち%s）%s" % [Core.js_str(item.material * qty), Core.js_str(s.material), "" if item.soul == "none" else "・%s %d個（手持ち%d）" % [Core.craftSouls[item.soul].name, qty, soul_count(item.soul)]], 14, 470)
	var why := ""
	if locked():
		why = "月末を終えてから作ろう"
	elif not can.ok:
		why = "担当がLv%sになると作れる" % Core.js_str(Core.CRAFT_SOUL_LEVELS[soul]) if skill.shapes.has(shape) else "担当の魔族では作れない"
	elif d == null:
		why = "入れるダンジョンをえらぼう"
	elif limit < qty:
		why = "%sが足りない" % Core.craftSouls[item.soul].name if item.soul != "none" and soul_count(item.soul) < qty else "素材が足りない"
	var make := UI.primary(btn(right, why if why != "" else "作って%sの宝箱に入れる" % (d.name if d != null else ""), _make, 470, 46, 16))
	make.disabled = why != ""

func _make() -> void:
	var r = G.coreOp("fillChest", [target, Core.craftId(shape, soul, color), qty])
	if r.ok:
		G.state.tutorial.treasure = true
	act(r)

func _forge(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	text(box, "きたえると、会社のすべてのダンジョンの しかけが強くなります。強いワナは倒れる人をふやしますが、倒しすぎると満足度が下がるので気をつけよう。")
	var cols := hbox(box, 14)
	for id in Core.forgeParts:
		var info: Dictionary = Core.forgeParts[id]
		var lv: int = int(s.forge[id])
		var open: bool = Core.partUnlocked(s, id)
		var cost = Core.forgeQuote(s, id)
		var able: Dictionary = Core.canForge(s, id)
		var c := card(cols, 350, not (open and able.ok))
		var head := hbox(c, 10)
		var art := UI.tex(FORGE_ART.get(id, ""))
		if art != null:
			var tr := TextureRect.new()
			tr.texture = art
			if str(FORGE_ART.get(id, "")).begins_with("icons/"):
				tr.texture_filter = UI.SMOOTH
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.custom_minimum_size = Vector2(48, 48)
			head.add_child(tr)
		small(head, info.name, 19, UI.GOLD)
		var pips := hbox(c, 6)
		for i in Core.FORGE_MAX:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(36, 10)
			pip.color = UI.LINE if i < lv else Color(0, 0, 0, 0.45)
			pips.add_child(pip)
		text(c, "いま：%s" % info.steps[lv - 1] if lv else "まだ きたえていない", 14, 320)
		if cost != null and open:
			text(c, "次：%s" % info.steps[lv], 14, 320)
		hint(c, info.hint, 320)
		var cap_need = Core.forgeLicenseNeed(id, lv + 1) if cost != null and lv >= Core.forgeLicenseMax(s, id) else null
		if not open:
			hint(c, "総務部に「%s」を持つ魔族がいると、置けて きたえられるよ" % Core.LICENSES[Core.partLicense(id)].name if Core.partKnown(s, id) else "%sを知ったら、きたえられるよ" % info.name, 320)
		elif not able.ok:
			text(c, "[color=#ef7a6a]%s[/color]" % able.message, 14, 320)
		elif cost == null:
			text(c, "[color=#7fd38a][b]いちばん強い！[/b][/color]", 15, 320)
		elif cap_need != null:
			text(c, "[color=#ef7a6a]%d段目には、総務部に「%s」を持つ魔族が必要[/color]" % [lv + 1, Core.LICENSES[cap_need].name], 14, 320)
		else:
			var enough: bool = s.material >= cost.material and soul_count(cost.soul) >= cost.souls
			text(c, "素材 %s・%s %s個" % [Core.js_str(cost.material), Core.craftSouls[cost.soul].name, Core.js_str(cost.souls)], 14, 320)
			UI.primary(btn(c, "月末を終えてから" if locked() else "段階%dにきたえる" % (lv + 1) if enough else "素材か魂が足りない", func(): act(G.coreOp("forgePart", [id])), 0, 42)).disabled = locked() or not enough
