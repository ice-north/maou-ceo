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
var issues_stale := false
var base_text := ""
var lens := ""  # "" / "comfort" / "flow"
var flow_btn: Button
var comfort_btn: Button
var legend: RichTextLabel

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
	grid.overlays = true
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
	hint = UI.label(mid, "", Vector2(16, 678), 14, UI.MUTED)
	hint.size = Vector2(632, 22)
	hint.clip_text = true
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	legend = UI.rich(mid, Rect2(16, 678, 632, 24), 13)
	legend.scroll_active = false
	legend.visible = false
	# 色分け：人の流れ・いごこち（どちらか1つ）
	flow_btn = UI.button(mid, "人の流れ", Rect2(436, 6, 104, 30), _toggle_lens.bind("flow"), 14)
	comfort_btn = UI.button(mid, "いごこち", Rect2(546, 6, 104, 30), _toggle_lens.bind("comfort"), 14)
	flow_btn.toggle_mode = true
	comfort_btn.toggle_mode = true
	var right := UI.panel(self, Rect2(924, 8, 348, 704))
	UI.button(right, "とじる", Rect2(240, 10, 94, 36), func(): closed.emit(), 16)
	UI.label(right, "予想とためしに営業", Vector2(14, 16), 17, UI.GOLD)
	trial_btn = UI.primary(UI.button(right, "ためしに営業（%d人）" % TRIAL_WALKERS, Rect2(14, 56, 320, 46), _trial, 17))
	undo_btn = UI.button(right, "元にもどす（Ctrl+Z）", Rect2(14, 108, 320, 36), _undo, 15)
	info = UI.rich(right, Rect2(14, 152, 320, 540), 14)
	info.meta_clicked.connect(_issue_clicked)
	info.meta_underlined = false
	_tools()
	_pick("path")
	_sync_lens()
	_refresh()

# ===== パーツの欄 =====
func _toggle_lens(id: String) -> void:
	lens = "" if lens == id else id
	_sync_lens()
	_refresh()

const COMFORT_LEGEND := "[color=#3cc850]■落ちつく[/color] [color=#d0a050]■ふつう[/color] [color=#fa3c50]■ストレス大[/color]　白い点＝広い通路（見通しがよい）　[color=#ffd35a]▲[/color]＝死角（不意打ち）"
const FLOW_LEGEND := "赤いほど人がよく通る道。印は帰った所：[color=#38b071]●満足[/color] [color=#e09a2e]●ピンチ[/color] [color=#b070f0]●ストレス[/color] [color=#a8b2c4]●ものたりない[/color] [color=#e8503c]●倒れた[/color]"

func _sync_lens() -> void:
	flow_btn.set_pressed_no_signal(lens == "flow")
	comfort_btn.set_pressed_no_signal(lens == "comfort")
	legend.visible = lens != ""
	hint.visible = lens == ""
	legend.text = COMFORT_LEGEND if lens == "comfort" else FLOW_LEGEND if lens == "flow" else ""
	grid.lens = lens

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
	issues_stale = issues.size() > 0
	grid.focus = -1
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
	var comfort := Core.roomComfort(dn)
	grid.comfort = comfort
	var area := Core.roomArea(dn)
	grid.links = Sim.teamLinks({"rooms": dn.rooms, "cols": area.cols, "rows": area.rows})
	grid.posts = Core.postMonsters(dn)
	grid.flow = {}
	grid.issues = issues
	grid.issues_stale = issues_stale
	grid.queue_redraw()
	forecast = {"comfort": comfort}
	title.text = "%sの中を作る（%s・%s）" % [dn.name, Core.dungeonKinds[dn.kind].name, Core.dungeonSizes[Core.js_str(dn.size)].name]
	undo_btn.disabled = history.is_empty()
	var stats := Core.roomStats(dn)
	trial_btn.disabled = not stats.ok
	if not stats.ok:
		base_text = "[color=#f3dca0][b]まだ営業できません[/b][/color]\n%s\n" % stats.problem
		info.text = base_text + _issues_text()
		return
	var f := G.forecastBattle(dn)
	forecast.result = f.sim
	if lens == "flow" and f.sim.adventurers.size():
		grid.flow = Sim.flow(f.sim)
		grid.flow_n = f.sim.adventurers.size()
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
	base_text = text
	info.text = base_text + _issues_text()

# ためしに営業で見つかった課題。押すとそのマスに印をつけ、直すのに向いたパーツを持つ
func _issues_text() -> String:
	if issues.is_empty():
		return ""
	var text := "\n[color=#f3dca0][b]ためしに営業で見つかった課題[/b][/color]%s\n" % ("（前の結果。もう一度ためそう）" if issues_stale else "（押すとその場所へ）")
	for i in issues.size():
		var info2 := _issue_info(issues[i])
		text += "[url=%d][color=#%s]%d.[/color] %s[/url]\n[color=#c8b8a0]　%s[/color]\n" % [i, GridView.ISSUE_COLORS.get(issues[i].kind, Color.WHITE).to_html(false), i + 1, UI.esc(info2.title), UI.esc(info2.hint)]
	return text

func _issue_clicked(meta) -> void:
	var k := int(str(meta))
	if k < 0 or k >= issues.size():
		return
	var it: Dictionary = issues[k]
	grid.focus = int(it.cell)
	var info2 := _issue_info(it)
	if info2.tool != null:
		_pick(info2.tool)
	hint.text = info2.hint
	grid.queue_redraw()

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
	issues_stale = false
	grid.issues = issues
	grid.issues_stale = false
	grid.focus = -1
	info.text = base_text + (_issues_text() if issues.size() else "\n[color=#f3dca0][b]ためしに営業で見つかった課題[/b][/color]\n大きな課題はありません。\n")
	hint.text = "方眼紙を押すと終わります"
	G.state.tutorial.rooms = true

# rooms-view.js の issueText：まだ使えないパーツはすすめない（使えるものの中から、いちばん向いたものを持つ）
func _open(id) -> bool:
	return id == null or id == "" or Core.partUnlocked(G.state, id)

func _pick_opt(options: Array) -> Array:
	for o in options:
		if _open(o[0]):
			return o
	return [null, ""]

func _issue_info(it: Dictionary) -> Dictionary:
	var n := Core.js_str(it.count)
	var of := "%s人中%s人" % [Core.js_str(it.get("visitors", 0)), n]
	var by_d = it.get("by")
	var top := ""
	if by_d is Dictionary:
		var best := -1
		for k in by_d:
			if by_d[k] > best:
				best = by_d[k]
				top = k
	elif by_d is String:
		top = by_d
	var by := "ボス" if top == "boss" else "ワナ" if top == "trap" or top == "pit" else "魔物"
	var dark: bool = not Core.roomComfort(d()).lit[int(it.cell)]
	match it.kind:
		"defeated":
			if by == "ワナ":
				return {"title": "%sが、ここで倒れた（ワナ）" % of, "hint": "倒しすぎ。ワナをへらすか、奥に移そう。", "tool": null}
			var p := _pick_opt([["spring", "倒しすぎ。手前に回復の泉や休けい所を置くか、魔物をへらそう。"], [null, "倒しすぎ。魔物の数をへらすか、ボスを奥に置こう。"]])
			return {"title": "%sが、ここで倒れた（%s）" % [of, by], "hint": p[1], "tool": p[0]}
		"stressed":
			var opts := [["torch", "ここは暗くてこわいみたい。たいまつで明るくしよう。"]] if dark else []
			opts += [["bench", "細い道を2マス幅にするか、休けい所やかざりを近くに置こう。"], ["torch", "細い道を2マス幅にするか、たいまつで明るくしよう。"], ["path", "細い道がつづいて つかれたみたい。床を2マス幅に広げて、部屋を作ろう。"]]
			var p := _pick_opt(opts)
			return {"title": "%sが、ここでストレスで帰った" % of, "hint": p[1], "tool": p[0]}
		"bored":
			return {"title": "%sが、ここで「ものたりない」と帰った" % of, "hint": "この先に見どころを。宝箱・魔物の巣・新しい部屋を足そう。" if _open("lair") else "この先に見どころを。宝箱や新しい部屋を足そう。", "tool": "treasure"}
		"deadEnd":
			var p := _pick_opt([["sign", "道しるべを置くか、ぐるっと回れる道につなげよう。"], ["path", "行き止まりの先を、ほかの道とつなげて ぐるっと回れるようにしよう。"]])
			return {"title": "%sが、行き止まりでがっかり" % of, "hint": p[1], "tool": p[0]}
		"trap":
			return {"title": "%sが、ワナにかかった" % of, "hint": "ワナはドキドキするけど、多いとストレス。ちょうどよい数に。", "tool": null}
		"bossDown":
			var p := _pick_opt([["guard", "ボスの近くに魔物の巣や見張りを置くと、ボス戦に助けに来ます。"], ["boss", "ボスを入口から遠い奥に置こう。魔物の数をふやすのも手です。"]])
			return {"title": "ボスがたおされた（%s人に負けた）" % n, "hint": p[1], "tool": p[0]}
	var p := _pick_opt([["sign", "入口から遠いか、行き止まりの先。道しるべや宝箱でさそおう。"], ["treasure", "入口から遠いか、行き止まりの先。宝箱を置いて さそおう。"]])
	return {"title": "%sマスに、だれも来なかった" % n, "hint": p[1], "tool": p[0]}
