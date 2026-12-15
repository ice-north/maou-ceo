extends Control
# 中を作る画面（rooms-view.js の書き写し）。本物のダンジョンの方眼紙を Core.placeRoom で書きかえる。
# 左にパーツ、まん中に方眼紙、右に予想（40人）と「ためしに営業」。ひと操作ごとに前の形を覚え、「元にもどす」で素材も返す。

signal closed
signal changed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const GridView = preload("res://scripts/grid_view.gd")

const TRIAL_WALKERS := 10
const TOOL_GROUPS := [["掘る", ["path", "entrance", ""]], ["置く", ["treasure", "boss", "torch"]], ["魔物", ["lair", "guard", "tunnel"]],
	["いごこち", ["spring", "bench", "decor", "sign"]], ["しかけ", ["trap", "pit", "secret", "key", "door"]]]
const GRID_BOX := Vector2(632, 632)

var dungeon_id := ""
var tool := "path"
var grid: Control
var left: Panel
var info: RichTextLabel
var hint: Label
var title: Label
var trial_btn: Button
var undo_btn: Button
var history: Array = []  # {rooms, spent, before}
var stroke = null  # ドラッグ中：{rooms, material}
var forecast := {}
var before = null  # ひとつ前の形の予想（くらべる用）
var issues: Array = []

func d() -> Dictionary:
	return Core.find_dungeon(G.state, dungeon_id)

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = size
	add_child(bg)
	var dn := d()
	left = UI.panel(self, Rect2(8, 8, 236, 704))
	var mid := UI.panel(self, Rect2(252, 8, 664, 704), UI.box(UI.PANEL_DARK, UI.LINE, 2, 6))
	title = UI.label(mid, "", Vector2(16, 8), 18, UI.GOLD)
	var area := Core.roomArea(dn)
	var cell: int = floori(minf(GRID_BOX.x / area.cols, GRID_BOX.y / area.rows))
	grid = GridView.new()
	grid.external = true
	grid.CELL = cell
	grid.cols = area.cols
	grid.rows = area.rows
	grid.kind = dn.kind
	grid.rocks = dn.rocks
	grid.position = Vector2(16 + (GRID_BOX.x - cell * area.cols) / 2.0, 40 + (GRID_BOX.y - cell * area.rows) / 2.0)
	grid.size = Vector2(cell * area.cols, cell * area.rows)
	mid.add_child(grid)
	grid.stroke_started.connect(_stroke_start)
	grid.paint_cell.connect(_paint)
	grid.painted.connect(_stroke_end)
	grid.hovered.connect(_hover)
	hint = UI.label(mid, "", Vector2(16, 676), 14, UI.MUTED, 632)
	var right := UI.panel(self, Rect2(924, 8, 348, 704))
	UI.button(right, "とじる", Rect2(240, 10, 94, 36), func(): closed.emit(), 16)
	UI.label(right, "予想とためしに営業", Vector2(14, 16), 17, UI.GOLD)
	trial_btn = UI.primary(UI.button(right, "ためしに営業（%d人）" % TRIAL_WALKERS, Rect2(14, 56, 320, 46), _trial, 17))
	undo_btn = UI.button(right, "元にもどす（Ctrl+Z）", Rect2(14, 108, 320, 36), _undo, 15)
	info = UI.rich(right, Rect2(14, 152, 320, 540), 14)
	_tools()
	_pick("path")
	_refresh()

# ===== パーツの欄 =====
func _tools() -> void:
	UI.clear(left)
	var s: Dictionary = G.state
	var dn := d()
	UI.label(left, "パーツ　素材 %s" % Core.js_str(s.material), Vector2(14, 10), 16, UI.GOLD)
	var groups := []
	var rows2 := 0
	for g in TOOL_GROUPS:
		var shown: Array = g[1].filter(func(id): return id == "" or Core.partKnown(s, id))
		if not shown.is_empty():
			groups.append([g[0], shown])
			rows2 += (shown.size() + 1) / 2
	# パーツがふえて欄に入りきらないときは、3列の小さいボタンにする
	var cols := 2 if 40 + groups.size() * 26 + rows2 * 50 + 4 * 38 <= 696 else 3
	var bw := 100 if cols == 2 else 68
	var bh := 46 if cols == 2 else 50
	var y := 40
	for g in groups:
		var shown: Array = g[1]
		UI.label(left, g[0], Vector2(14, y), 13, UI.MUTED)
		y += 20
		for i in shown.size():
			var id: String = shown[i]
			var part: Dictionary = Core.roomParts.get(id, {})
			var name: String = "けす" if id == "" else ("掘る" if id == "path" else part.name)
			if cols == 3 and name.length() > 5:
				name = name.right(3)  # 3列のときは短く（魔物の抜け道→抜け道）
			var ok: bool = id == "" or Core.partUnlocked(s, id)
			var cost: int = part.get("cost", 0)
			var label := name + ("" if ok else "\n資格") + ("\n%d" % cost if ok and cost else "")
			var b := UI.button(left, label, Rect2(14 + (i % cols) * (bw + 4), y + (i / cols) * (bh + 4), bw, bh), _pick.bind(id), 12 if cols == 2 else 11)
			b.clip_text = false
			if cols == 2:
				b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			else:  # 3列：絵を上に、名前を下に（文字で大きさが変わらないように）
				b.add_theme_font_size_override("font_size", 10)
				b.clip_text = true
				b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
				b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.toggle_mode = true
			b.button_pressed = tool == id
			b.disabled = not ok
			b.tooltip_text = "けす：岩にもどす（右クリックでも）" if id == "" else part.hint
			var art = GridView.PART_ART.get(id, "room_floor_" + dn.kind if id == "path" else "")
			if art != "":
				b.icon = UI.tex(art)
				b.expand_icon = true
				b.add_theme_constant_override("icon_max_width", 28 if cols == 2 else 18)
		y += ((shown.size() + cols - 1) / cols) * (bh + 4) + 6
	y += 4
	var ruin: bool = dn.kind == "ruin"
	var cmds := [["simple", "おてほん 一本道（素材%d）" % Core.SIMPLE_TEMPLATE_COST], ["loop", "おてほん 回り道（素材%d）" % Core.TEMPLATE_COST], ["reset", "全部うめる"], ["wide", "入口を広げる（素材%d）" % Core.ENTRANCE_COST]]
	for c in cmds:
		if ruin and c[0] != "wide":
			continue
		if c[0] == "wide" and Core.truthy(dn.entranceWide):
			continue
		UI.button(left, c[1], Rect2(14, y, 208, 34 if cols == 2 else 30), _command.bind(c[0]), 12)
		y += 38 if cols == 2 else 34

func _pick(id: String) -> void:
	tool = id
	grid.tool = id
	for b in left.get_children():
		if b is Button and b.toggle_mode:
			b.button_pressed = false
	_tools()
	var part: Dictionary = Core.roomParts.get(id, {})
	hint.text = "けす：岩にもどす（右クリックでも）" if id == "" else "%s：%s" % ["掘る" if id == "path" else part.name, part.hint]

# ===== 方眼紙の操作 =====
func _stroke_start() -> void:
	stroke = {"rooms": Core.roomsOf(d()).duplicate(), "material": G.state.material, "before": forecast.get("summary")}

func _paint(c: int, erase: bool) -> void:
	var part := "" if erase else tool
	var r := Core.placeRoom(G.state, dungeon_id, c, part)
	if not r.ok:
		hint.text = r.message
		return
	if r.get("changed", false):
		grid.changed = true
		grid.rooms = d().rooms
		grid.queue_redraw()

func _stroke_end() -> void:
	if stroke == null:
		return
	_remember(stroke.rooms, int(stroke.material - G.state.material))
	stroke = null
	_after_change()

func _remember(rooms: Array, spent: int) -> void:
	history.append({"rooms": rooms, "spent": maxi(0, spent), "before": forecast.get("summary")})
	if history.size() > 40:
		history.pop_front()

func _command(id: String) -> void:
	var prev: Array = Core.roomsOf(d()).duplicate()
	var mat: int = G.state.material
	var r: Dictionary
	match id:
		"simple", "loop": r = Core.templateRooms(G.state, dungeon_id, id)
		"reset": r = Core.resetRooms(G.state, dungeon_id)
		"wide": r = Core.widenEntrance(G.state, dungeon_id)
	hint.text = r.message
	if not r.ok:
		return
	if id != "wide":
		_remember(prev, mat - G.state.material)
	else:
		G.addLog(r.message)
	_after_change()

func _undo() -> void:
	if history.is_empty():
		return
	var h: Dictionary = history.pop_back()
	var r := Core.undoRooms(G.state, dungeon_id, h.rooms, h.spent)
	hint.text = r.message
	_after_change()

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode == KEY_Z and k.ctrl_pressed:
		_undo()
	elif k != null and k.pressed and k.keycode == KEY_ESCAPE:
		closed.emit()

func _after_change() -> void:
	before = history[history.size() - 1].before if history.size() else null
	_tools()
	_refresh()
	changed.emit()

func _hover(c: int) -> void:
	if c < 0 or not forecast.has("comfort"):
		return
	var v: String = d().rooms[c]
	var st = forecast.comfort.stress[c]
	hint.text = "（%d, %d）%s%s" % [c % Core.GRID_W, c / Core.GRID_W, Core.roomParts[v].name if v != "" else "岩", "　1歩のストレス %.2f" % st if st != null else ""]

# ===== 予想 =====
func _refresh() -> void:
	var dn := d()
	grid.stop_trial()
	grid.rooms = dn.rooms
	issues = []
	var comfort := Core.roomComfort(dn)
	grid.comfort = comfort
	grid.queue_redraw()
	forecast = {"comfort": comfort}
	title.text = "%sの中を作る（%s・%s）" % [dn.name, Core.dungeonKinds[dn.kind].name, Core.dungeonSizes[Core.js_str(dn.size)].name]
	undo_btn.disabled = history.is_empty()
	var stats := Core.roomStats(dn)
	trial_btn.disabled = not stats.ok
	if not stats.ok:
		info.text = "[color=#f3dca0][b]まだ営業できません[/b][/color]\n%s" % stats.problem
		return
	var f := G.forecastBattle(dn)
	forecast.result = f.sim
	var m: Dictionary = Sim.mood(f.sim.counts)
	var rating := Core.roomRating(dn)
	var danger := Core.roomDanger(dn)
	forecast.summary = {"score": m.score, "stars": rating.score, "defeated": f.sim.counts.defeated, "stressed": f.sim.counts.stressed}
	var text := "[color=#f3dca0][b]予想（%d人・Lv%s）[/b][/color]\n満足度 [b]%s[/b]（%s）\n" % [f.sim.adventurers.size(), Core.js_str(f.level), Core.js_str(m.score), m.label]
	for k in Sim.OUTCOMES:
		text += "[color=#%s]■[/color] %s　%s人\n" % [UI.OUT_COLORS[k].to_html(false), Sim.LABELS[k], Core.js_str(f.sim.counts[k])]
	if f.warning != "":
		text += "[color=#f3c070]%s[/color]\n" % UI.esc(f.warning)
	if before != null:
		text += "\n[color=#f3dca0][b]さっきの形とくらべると[/b][/color]\n"
		text += _cmp("満足度", m.score - before.score, true) + _cmp("形の評価", rating.score - before.stars, true) + _cmp("倒れる人", f.sim.counts.defeated - before.defeated, false) + _cmp("ストレスで帰る人", f.sim.counts.stressed - before.stressed, false)
	text += "\n[color=#f3dca0][b]形の評価[/b][/color]　%s（%s点）\n" % ["★".repeat(rating.stars) + "☆".repeat(5 - rating.stars), Core.js_str(rating.score)]
	for tip in rating.tips.slice(0, 3):
		text += "・%s\n" % UI.esc(tip)
	text += "[color=#f3dca0][b]むずかしさ[/b][/color]　%s点（%s）\n" % [Core.js_str(danger.score), danger.label]
	if issues.size():
		text += "\n[color=#f3dca0][b]見つかった課題[/b][/color]\n"
	info.text = text

static func _cmp(name: String, diff, up_good: bool) -> String:
	if diff == 0:
		return "%s　かわらない\n" % name
	var good: bool = (diff > 0) == up_good
	return "%s　[color=%s]%s%s[/color]\n" % [name, "#7fd38a" if good else "#ef7a6a", "▲" if diff > 0 else "▼", Core.js_str(absf(diff))]

func _trial() -> void:
	if not forecast.has("result"):
		return
	# 帰り方の割合を保った10人。記録の形（[マス, できごと, 体力%, ストレス%]）を方眼紙の歩く形に直す
	var list: Array = []
	for w in Sim.sample(forecast.result, TRIAL_WALKERS):
		var steps: Array = []
		for st in w.steps:
			steps.append({"cell": int(st[0]), "event": st[1], "hp": st[2]})
		list.append({"type": w.type, "hpMax": 100.0, "outcome": w.outcome, "steps": steps, "back": w.back})
	grid.start_trial(list)
	issues = Sim.issues(forecast.result, d().rooms)
	var text := info.text + "\n[color=#f3dca0][b]ためしに営業で見つかった課題[/b][/color]\n"
	if issues.is_empty():
		text += "大きな課題はありません。\n"
	for i in issues.size():
		var it: Dictionary = issues[i]
		text += "%d. （%d, %d）%s\n" % [i + 1, int(it.cell) % Core.GRID_W, int(it.cell) / Core.GRID_W, _issue_text(it)]
	info.text = text
	hint.text = "方眼紙を押すと終わります"
	G.state.tutorial.rooms = true

static func _issue_text(it: Dictionary) -> String:
	match it.kind:
		"defeated": return "ここで%s人倒れた。魔物を減らすか、手前に回復の泉を" % Core.js_str(it.count)
		"stressed": return "ここでストレスがたまって%s人帰った。道を広げるか明るく" % Core.js_str(it.count)
		"bored": return "ここでものたりなくて%s人帰った。宝や見どころを" % Core.js_str(it.count)
		"deadEnd": return "行き止まりでがっかり（%s人）" % Core.js_str(it.count)
		"trap": return "ワナで%s人がけがをした" % Core.js_str(it.count)
		"bossDown": return "ここでボスがたおされた。ボスの前を守ろう"
		"unseen": return "だれも来なかった場所（%s マス）" % Core.js_str(it.count)
	return "%s（%s人）" % [str(it.kind), Core.js_str(it.count)]
