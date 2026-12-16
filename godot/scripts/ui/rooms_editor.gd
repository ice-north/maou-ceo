extends Control
# 中を作る画面（rooms-view.js の書き写し）。本物のダンジョンの方眼紙を Core.placeRoom で書きかえる。
# 左にパーツ、まん中に方眼紙、右に「つくる→ためす→みつける→なおす」と予想（40人）。
# ひと操作ごとに前の形とそのときの予想を覚え、「さっきの形とくらべると」と「元にもどす」（素材も返す）を出す。
# 「人の流れ」「いごこち」で方眼紙を色分けし、ためしに営業のあとは課題の番号の札が立つ（札を押すとそのマスへ飛び、直すのに向いたパーツを持つ）。

signal closed
signal changed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const GridView = preload("res://scripts/grid_view.gd")
const Sound = preload("res://scripts/ui/sound.gd")

const TRIAL_WALKERS := 10
const ROOM_HISTORY := 30
const TOOL_GROUPS := [["掘る", ["path", "entrance", ""]], ["置く", ["treasure", "boss", "torch"]], ["魔物", ["lair", "guard", "tunnel"]],
	["いごこち", ["spring", "bench", "decor", "sign"]], ["しかけ", ["trap", "pit", "secret", "key", "door"]]]
const GRID_BOX := Vector2(632, 616)
const TOOL_ROW := 38
const SIDE_W := 304.0
const PDCA := ["つくる", "ためす", "みつける", "なおす"]
const COMFORT_LEGEND := "[color=#3cc850]■[/color]落ちつく [color=#d0a050]■[/color]ふつう [color=#fa3c50]■[/color]ストレス大　白い点＝広い通路　[color=#ffd35a]▲[/color]＝死角（不意打ち）"

var dungeon_id := ""
var tool := "path"
var grid: Control
var left: Panel
var right: Panel
var side: VBoxContainer  # 右の、下へつづく所（予想・評価・課題の札）
var top: Control  # 右の、いつも見えている所（すすめ方・ためしに営業）
var hint: Label
var legend: RichTextLabel
var title: Label
var trial_btn: Button
var undo_btn: Button
var flow_btn: Button
var comfort_btn: Button
var issue_buttons: Array = []
var history: Array = []  # {rooms, spent, summary}
var stroke = null  # 置く前：{rooms, material, summary}
var forecast := {}  # いまの形の {comfort, stats, ready, f, rating, summary}
var compare = null  # ひとつ前の形の予想（くらべる用）
var issues = null  # ためしたあとの課題：{list, stale, satisfaction}
var result = null  # ためしている間の、あとで出す課題
var trial_on := false
var view_flow := false
var view_comfort := false
var focus := -1

func d() -> Dictionary:
	return Core.find_dungeon(G.state, dungeon_id)

func locked() -> bool:
	return Core.locked(G.state)

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = size
	add_child(bg)
	var dn := d()
	# 開いたら「中を作ってみよう」の案内は終わり（rooms-view.js の openRoomsEditor と同じ）
	G.state.tutorial.rooms = true
	left = UI.panel(self, Rect2(8, 8, 236, 704))
	var mid := UI.panel(self, Rect2(252, 8, 664, 704), UI.box(UI.PANEL_DARK, UI.LINE, 2, 6))
	title = UI.label(mid, "", Vector2(16, 8), 18, UI.GOLD)
	title.clip_text = true
	title.size = Vector2(410, 26)
	flow_btn = UI.button(mid, "人の流れ", Rect2(436, 6, 104, 28), _toggle_view.bind("flow"), 13)
	comfort_btn = UI.button(mid, "いごこち", Rect2(544, 6, 104, 28), _toggle_view.bind("comfort"), 13)
	for b in [flow_btn, comfort_btn]:
		b.toggle_mode = true
	flow_btn.tooltip_text = "冒険者がよく通る道と、帰った所を色で見る"
	comfort_btn.tooltip_text = "1歩ごとのストレスを色で見る（緑＝落ちつく、赤＝ストレス大）"
	var area := Core.roomArea(dn)
	var cell: int = floori(minf(GRID_BOX.x / area.cols, GRID_BOX.y / area.rows))
	grid = GridView.new()
	grid.CELL = cell
	grid.cols = area.cols
	grid.rows = area.rows
	grid.kind = dn.kind
	grid.rocks = dn.rocks
	grid.rooms = dn.rooms
	grid.cursor = maxi(0, Core.entranceOf(dn.rooms))
	grid.position = Vector2(16 + (GRID_BOX.x - cell * area.cols) / 2.0, 40 + (GRID_BOX.y - cell * area.rows) / 2.0)
	grid.size = Vector2(cell * area.cols, cell * area.rows)
	mid.add_child(grid)
	grid.stroke_started.connect(_stroke_start)
	grid.paint_cell.connect(_paint)
	grid.painted.connect(_stroke_end)
	grid.hovered.connect(_hover)
	grid.trial_stopped.connect(_on_trial_stopped)
	legend = UI.rich(mid, Rect2(16, 658, 632, 20), 12)
	legend.scroll_active = false
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint = UI.label(mid, "", Vector2(16, 679), 13, UI.MUTED)
	hint.clip_text = true
	hint.size = Vector2(632, 20)
	right = UI.panel(self, Rect2(924, 8, 348, 704))
	UI.button(right, "とじる", Rect2(240, 10, 94, 32), func(): closed.emit(), 15)
	top = Control.new()
	top.position = Vector2(14, 10)
	top.size = Vector2(320, 128)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(top)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(14, 142)
	scroll.size = Vector2(324, 552)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	side = VBoxContainer.new()
	side.custom_minimum_size = Vector2(SIDE_W, 0)
	side.add_theme_constant_override("separation", 6)
	scroll.add_child(side)
	# 入口がまだなら、まず入口を持つ
	_pick("entrance" if Core.entranceOf(dn.rooms) < 0 and dn.kind != "ruin" else "path")
	_refresh()

# ===== パーツの欄 =====
# まだ使えないパーツ（ミルカとの会話でふえる）は、すすめない。「けす」はいつでも
func roomsToolOpen(id: String) -> bool:
	return id == "" or Core.partUnlocked(G.state, id)

# まだ使えないパーツの名前が入った言葉は出さない（形の評価のヒントなど）
func roomsLockedWords(text: String) -> bool:
	for id in Core.roomParts:
		if not Core.partUnlocked(G.state, id) and text.contains(Core.roomParts[id].name):
			return true
	return false

static func tool_name(id: String) -> String:
	return "けす" if id == "" else "掘る" if id == "path" else str(Core.roomParts[id].name)

static func tool_hint(id: String) -> String:
	return "けす：岩にもどす（右クリックでも）" if id == "" else "%s：%s" % [tool_name(id), Core.roomParts[id].hint]

func _tools() -> void:
	UI.clear(left)
	var s: Dictionary = G.state
	var dn := d()
	var lock := locked()
	UI.label(left, "パーツ　素材 %s" % Core.js_str(s.material), Vector2(14, 10), 16, UI.GOLD)
	var y := 36
	if lock:
		UI.label(left, "月末の確認中は変えられません。", Vector2(14, y), 12, UI.BAD, 208)
		y += 36
	var ruin: bool = dn.kind == "ruin"
	var need_license := false
	for g in TOOL_GROUPS:
		# 廃墟は壁がこわせないので「けす」を出さない
		var shown: Array = g[1].filter(func(id): return (id == "" and not ruin) or (id != "" and Core.partKnown(s, id)))
		if shown.is_empty():
			continue
		UI.label(left, g[0], Vector2(14, y), 12, UI.MUTED)
		y += 18
		for i in shown.size():
			var id: String = shown[i]
			var part: Dictionary = Core.roomParts.get(id, {})
			var ok: bool = roomsToolOpen(id)
			var cost: int = part.get("cost", 0)
			var b := UI.button(left, tool_name(id), Rect2(14 + (i % 2) * 104, y + (i / 2) * TOOL_ROW, 100, TOOL_ROW - 4), _pick.bind(id), 11)
			b.clip_text = false
			b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			b.toggle_mode = true
			b.button_pressed = tool == id
			b.disabled = not ok
			b.tooltip_text = tool_hint(id) if ok else "総務部に「%s」を持つ魔族がいると置ける" % Core.LICENSES[Core.partLicense(id)].name
			need_license = need_license or not ok
			var art = UI.PART_ART.get(id, "room_floor_" + dn.kind if id == "path" else "")
			if art != "":
				b.icon = UI.tex(art)
				b.expand_icon = true
				b.add_theme_constant_override("icon_max_width", 22)
			# 素材の数（右下）と、資格の要るパーツの札（右上）
			if not ok:
				var tag := UI.label(b, "資格", Vector2(72, TOOL_ROW - 20), 10, Color("#e0a070"))
				tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			elif cost:
				var num := UI.label(b, str(cost), Vector2(78, TOOL_ROW - 20), 10, UI.GOLD)
				num.size = Vector2(18, 14)
				num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		y += ((shown.size() + 1) / 2) * TOOL_ROW + 2
	if need_license:
		UI.label(left, "「資格」の札は、総務部に資格を持つ魔族がいると置けます。", Vector2(14, y), 10, UI.MUTED, 208)
		y += 32
	y += 4
	var dug: bool = dn.rooms.any(func(v): return v != "")
	# おてほん・全部うめる・入口を広げる（素材の数は右下）
	var cmds := [["simple", "一本道", Core.SIMPLE_TEMPLATE_COST, "一本道のおてほん：入口→宝の部屋→ボスの部屋（今の形は消える）"], ["loop", "回り道", Core.TEMPLATE_COST, "バイパスつきおてほん：ぐるっと回れる道と宝箱2個（今の形は消える）"], ["reset", "全部うめる", 0, "真っ黒な方眼紙にもどす（使った素材はもどらない）"], ["wide", "入口を広げる", Core.ENTRANCE_COST, "入口が広いと、入る時のストレスがなく、来る人もへらない"]]
	if not ruin:
		UI.label(left, "おてほん", Vector2(14, y), 12, UI.MUTED)
		y += 18
	var n := 0
	for c in cmds:
		if ruin and c[0] != "wide":
			continue
		if c[0] == "wide" and Core.truthy(dn.entranceWide):
			continue
		var b := UI.button(left, c[1], Rect2(14 + (n % 2) * 104, y + (n / 2) * 34, 100, 30), _command.bind(c[0]), 10 if c[0] == "wide" else 11)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = lock or s.material < c[2] or (c[0] == "reset" and not dug)
		b.tooltip_text = c[3]
		if c[2]:
			var num := UI.label(b, str(c[2]), Vector2(74, 14), 10, UI.GOLD)
			num.size = Vector2(22, 14)
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n += 1

func _pick(id: String) -> void:
	tool = id
	grid.tool = id
	_tools()
	hint.text = tool_hint(id)
	grid.queue_redraw()

# ===== 方眼紙の操作 =====
# さっきとくらべる用：いまの形の予想を短くまとめる（rooms-view.js の roomsSummary）
func _summary() -> Dictionary:
	return forecast.get("summary", {"ready": false, "satisfaction": null, "defeated": null, "stressed": null, "score": null})

func _stroke_start() -> void:
	stroke = {"rooms": Core.roomsOf(d()).duplicate(), "material": G.state.material, "summary": _summary()}

# 1マスに今のパーツを置く。なぞっている途中の入口・岩・廃墟の壁は、とばして なぞり続けられる
func _paint(c: int, erase: bool) -> void:
	var part := "" if erase else tool
	var dn := d()
	var r: Dictionary = G.coreOp("placeRoom", [dungeon_id, c, part])
	if not r.ok:
		if grid.painting and (dn.rooms[c] == "entrance" or dn.rocks.has(c) or dn.rocks.has(float(c)) or (dn.kind == "ruin" and (dn.rooms[c] == "" or part == ""))):
			return
		hint.text = r.message
		grid.painting = false
		return
	if r.get("changed", false):
		grid.changed = true
		grid.rooms = d().rooms
		# 入口を置いたら、そのまま通路を掘れるようにする
		if part == "entrance":
			_pick("path")
		grid.queue_redraw()

func _stroke_end() -> void:
	if stroke == null:
		return
	var before: Dictionary = stroke
	stroke = null
	if Core.roomsOf(d()) == before.rooms:
		return
	_commit(before)
	_after_change()

# 形が変わった：前の形を覚え、課題の札は「前の結果」にする（rooms-view.js の roomsCommit）
func _commit(before: Dictionary) -> void:
	history.append({"rooms": before.rooms, "spent": maxi(0, int(before.material - G.state.material)), "summary": before.summary})
	if history.size() > ROOM_HISTORY:
		history.pop_front()
	compare = before.summary
	if issues != null:
		issues.stale = true
	focus = -1

func _command(id: String) -> void:
	var before := {"rooms": Core.roomsOf(d()).duplicate(), "material": G.state.material, "summary": _summary()}
	var r: Dictionary
	match id:
		"simple", "loop": r = G.coreOp("templateRooms", [dungeon_id, id])
		"reset": r = G.coreOp("resetRooms", [dungeon_id])
		"wide": r = G.coreOp("widenEntrance", [dungeon_id])
	hint.text = r.message
	G.addLog(r.message)
	if not r.ok:
		return
	if id != "wide":
		_commit(before)
	_after_change()

func _undo() -> void:
	if history.is_empty() or locked():
		return
	var h: Dictionary = history.pop_back()
	var r: Dictionary = G.coreOp("undoRooms", [dungeon_id, h.rooms, h.spent])
	hint.text = r.message
	G.addLog(r.message)
	if not r.ok:
		history = []
		compare = null
	else:
		if issues != null:
			issues.stale = true
		compare = history[history.size() - 1].summary if history.size() else null
	focus = -1
	_after_change()

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or not is_visible_in_tree():
		return
	# キーボード：矢印でマスをえらび、Enter・スペースで置く
	var move = {KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1)}.get(k.keycode)
	if move != null:
		key_move(move.x, move.y)
	elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE:
		key_place()
	elif k.keycode == KEY_Z and (k.ctrl_pressed or k.meta_pressed):
		_undo()
	elif k.keycode == KEY_ESCAPE:
		closed.emit()
	else:
		return
	get_viewport().set_input_as_handled()

func key_move(dx: int, dy: int) -> void:
	grid.move_cursor(dx, dy)
	_hover(grid.cursor)

func key_place() -> void:
	grid.keyboard = true
	if trial_on:
		grid.stop_trial(true)
		return
	if locked():
		return
	_stroke_start()
	_paint(grid.cursor, false)
	_stroke_end()
	grid.queue_redraw()

func _after_change() -> void:
	_tools()
	_refresh()
	changed.emit()

func _hover(c: int) -> void:
	if c < 0 or not forecast.has("comfort") or trial_on:
		return
	var v: String = d().rooms[c]
	var st = forecast.comfort.stress[c]
	var text := "（%d, %d）%s" % [c % Core.GRID_W, c / Core.GRID_W, Core.roomParts[v].name if v != "" else "岩"]
	if st != null and v != "":
		text += "　1歩のストレス %.2f" % st
		if forecast.comfort.blind[c]:
			text += "　死角"
		if forecast.comfort.easy[c]:
			text += "　広い所"
	if view_flow and forecast.has("flow"):
		text += "　通った人 %d人" % int(forecast.flow.pass[c])
	hint.text = text

func _toggle_view(which: String) -> void:
	if which == "flow":
		view_flow = not view_flow
		if view_flow:
			view_comfort = false
	else:
		view_comfort = not view_comfort
		if view_comfort:
			view_flow = false
	_views()

# 色分け（人の流れ・いごこち）のボタンと、方眼紙の下の色の説明
func _views() -> void:
	flow_btn.set_pressed_no_signal(view_flow)
	comfort_btn.set_pressed_no_signal(view_comfort)
	grid.view_mode = "flow" if view_flow else "comfort" if view_comfort else ""
	if trial_on:
		pass
	elif view_comfort:
		legend.text = COMFORT_LEGEND
	elif view_flow:
		var text := "赤いほど人がよく通る道。印は帰った所："
		for k in Sim.OUTCOMES:
			text += "[color=#%s]●[/color]%s " % [GridView.FLOW_COLORS[k].to_html(false), {"satisfied": "満足", "pinch": "ピンチ", "stressed": "ストレス", "bored": "ものたりない", "defeated": "倒れた"}[k]]
		legend.text = text
	else:
		legend.text = ""
	grid.queue_redraw()

# ===== 予想 =====
func _refresh() -> void:
	var dn := d()
	if trial_on:
		grid.stop_trial(false)
	var s: Dictionary = G.state
	var comfort := Core.roomComfort(dn)
	var stats := Core.roomStats(dn)
	var ready: bool = stats.ok and G.totalGarrison(dn) > 0
	var f := G.forecastBattle(dn)
	var rating := Core.roomRating(dn)
	var n: float = maxf(1, f.sim.visitors)
	forecast = {"comfort": comfort, "stats": stats, "ready": ready, "f": f, "rating": rating,
		"summary": {"ready": ready, "satisfaction": f.satisfaction if ready else null, "defeated": int(Core.js_round(f.counts.defeated / n * 100)) if ready else null,
			"stressed": int(Core.js_round(f.counts.stressed / n * 100)) if ready else null, "score": rating.score if stats.ok else null}}
	if stats.ok and f.sim.adventurers.size():
		forecast.flow = Sim.flow(f.sim)
	var area := Core.roomArea(dn)
	grid.rooms = dn.rooms
	grid.rocks = dn.rocks
	grid.comfort = comfort
	grid.locked = locked()
	grid.flow = forecast.get("flow", {})
	grid.flow_visitors = f.sim.adventurers.size()
	grid.links = Sim.teamLinks({"rooms": dn.rooms, "cols": area.cols, "rows": area.rows})
	grid.posts = Core.postMonsters(dn)
	grid.issues = issues.list if issues != null else []
	grid.issues_stale = issues != null and issues.stale
	grid.focus = focus
	title.text = "%sの中を作る（%s・%s）" % [dn.name, Core.dungeonKinds[dn.kind].name, Core.dungeonSizes[Core.js_str(dn.size)].name]
	_views()
	_side()

# すすめ方の段階：0 つくる・1 ためす・2 みつける・3 なおす
func roomsStage() -> int:
	if trial_on:
		return 1
	if issues != null:
		return 3 if issues.stale else 2
	return 0

# 冒険者を歩かせた予想から、次に何をすればよいかを一言で返す（rooms-view.js の roomsAdvice）
func roomsAdvice() -> Dictionary:
	var stats: Dictionary = forecast.stats
	var f: Dictionary = forecast.f
	var dn := d()
	if stats.entrance < 0:
		return {"tone": "info", "text": "まずは入口から。方眼紙のふちに入口を置き、「掘る」でボスまで道をつなげよう（広く掘れば部屋になる）。宝箱も置こう。"}
	if not stats.ok:
		return {"tone": "bad", "text": stats.problem + "。道は上下左右にとなりあったマスでつながります。"}
	if not G.totalGarrison(dn):
		return {"tone": "info", "text": "形はOK。魔物を置くと、冒険者が歩いて戦います。"}
	if f.mood.cause == "defeated":
		return {"tone": "bad", "text": "こわすぎ！ 魔物の巣かワナを減らすか、奥に置こう。"}
	if f.mood.score < 70 and f.mood.cause == "stressed":
		return {"tone": "warn", "text": "ストレスで帰る人が多い。「人の流れ」で引き返した所を見て、%s細い通路を2マス幅にする%s%s。「いごこち」で赤い所が見えます。" % ["" if stats.entranceWide else "入口を広げる・", "・たいまつで明るくする" if roomsToolOpen("torch") else "", "・休けい所を置く" if roomsToolOpen("bench") else ""]}
	if f.mood.score < 70 and f.mood.cause == "bored":
		return {"tone": "warn", "text": "ものたりない人が多い。%s見る所（部屋）をふやそう。" % ("魔物の巣を足すか、" if roomsToolOpen("lair") else "宝箱を足すか、")}
	if f.mood.score < 70:
		return {"tone": "warn", "text": "もう少し。帰り方のバランスを見て直そう。"}
	if f.sim.bossDown:
		return {"tone": "warn", "text": "ボスまで強い冒険者がたどり着いて、ボスが倒されそう。ボスを奥に置くか、魔物をふやそう。倒されると、しばらくお休みです。"}
	return {"tone": "good", "text": "ちょうどいい！ 来月の様子を「ためしに営業」で確かめよう。"}

# 作り方ごとの説明：洞くつ＝岩と暗さ、塔＝自由で明るく豪華、廃墟＝形は決まっていて内装だけ
func roomsLead() -> String:
	var dn := d()
	var tricks: Array = ["secret", "pit", "key", "guard"].filter(roomsToolOpen).map(func(id): return Core.roomParts[id].name)
	var common := "冒険者は入口から流れこみ、まだ見ていない所と宝箱を目ざして歩きます。%sぐるっと回れる道（バイパス）・たくさんの宝箱%sは評価が上がり、長すぎる通路や広すぎる部屋は下がります。" % ["%sで、冒険者の歩き方を変えられます。" % "・".join(tricks) if tricks.size() else "", "・明るい道" if roomsToolOpen("torch") else ""]
	if dn.kind == "ruin":
		return "廃墟は壁がこわせないので、新しく掘ることはできません。床の上のパーツだけ置きかえられます。" + common
	if dn.kind == "tower":
		return "塔は岩がなく、好きな形に組めます。中はぜんぶ明るく、豪華なので冒険者が見て回るのを楽しみます。入口からボスの部屋までつなげて、宝箱も置こう（ドラッグでまとめて作れる）。" + common
	return "洞くつは暗いので、%s灰色のかたい岩は掘れないので、よけて「掘る」で道を作ろう。1マス幅は通路、広く掘れば部屋になる（ドラッグでまとめて掘れる）。入口からボスの部屋までつなげて、宝箱も置こう。%s" % ["たいまつで明るくしよう。" if roomsToolOpen("torch") else "暗いと冒険者はストレスを感じます。", common]

# 見つかった課題のことばと、直すのに向いたパーツ（rooms-view.js の issueText）。まだ使えないパーツはすすめない
func issueText(issue: Dictionary) -> Dictionary:
	var n := Core.js_str(issue.count)
	var of := "%s人中%s人" % [Core.js_str(issue.visitors), n]
	var by := "ボス" if issue.by == "boss" else "ワナ" if (issue.by == "trap" or issue.by == "pit") else "魔物"
	var dark: bool = forecast.has("comfort") and not forecast.comfort.lit[int(issue.cell)]
	var pick := func(options: Array) -> Array:
		for o in options:
			if o[0] == null or roomsToolOpen(o[0]):
				return o
		return [null, ""]
	match issue.kind:
		"defeated":
			if by == "ワナ":
				return {"title": "%sが、ここで倒れた（ワナ）" % of, "hint": "倒しすぎ。ワナをへらすか、奥に移そう。", "tool": null}
			var p: Array = pick.call([["spring", "倒しすぎ。手前に回復の泉や休けい所を置くか、魔物をへらそう。"], [null, "倒しすぎ。魔物の数をへらすか、ボスを奥に置こう。"]])
			return {"title": "%sが、ここで倒れた（%s）" % [of, by], "hint": p[1], "tool": p[0]}
		"stressed":
			var options: Array = [["torch", "ここは暗くてこわいみたい。たいまつで明るくしよう。"]] if dark else []
			options.append_array([["bench", "細い道を2マス幅にするか、休けい所やかざりを近くに置こう。"], ["torch", "細い道を2マス幅にするか、たいまつで明るくしよう。"], ["path", "細い道がつづいて つかれたみたい。床を2マス幅に広げて、部屋を作ろう。"]])
			var p: Array = pick.call(options)
			return {"title": "%sが、ここでストレスで帰った" % of, "hint": p[1], "tool": p[0]}
		"bored":
			return {"title": "%sが、ここで「ものたりない」と帰った" % of, "hint": "この先に見どころを。宝箱・魔物の巣・新しい部屋を足そう。" if roomsToolOpen("lair") else "この先に見どころを。宝箱や新しい部屋を足そう。", "tool": "treasure"}
		"deadEnd":
			var p: Array = pick.call([["sign", "道しるべを置くか、ぐるっと回れる道につなげよう。"], ["path", "行き止まりの先を、ほかの道とつなげて ぐるっと回れるようにしよう。"]])
			return {"title": "%sが、行き止まりでがっかり" % of, "hint": p[1], "tool": p[0]}
		"trap":
			return {"title": "%sが、ワナにかかった" % of, "hint": "ワナはドキドキするけど、多いとストレス。ちょうどよい数に。", "tool": null}
		"bossDown":
			var p: Array = pick.call([["guard", "ボスの近くに魔物の巣や見張りを置くと、ボス戦に助けに来ます。"], ["boss", "ボスを入口から遠い奥に置こう。魔物の数をふやすのも手です。"]])
			return {"title": "ボスがたおされた（%s人に負けた）" % n, "hint": p[1], "tool": p[0]}
	var q: Array = pick.call([["sign", "入口から遠いか、行き止まりの先。道しるべや宝箱でさそおう。"], ["treasure", "入口から遠いか、行き止まりの先。宝箱を置いて さそおう。"]])
	return {"title": "%sマスに、だれも来なかった" % n, "hint": q[1], "tool": q[0]}

# ===== 右の欄 =====
func _rt(text: String, fs := 13) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.custom_minimum_size = Vector2(SIDE_W, 0)
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	t.add_theme_font_size_override("normal_font_size", fs)
	t.add_theme_font_size_override("bold_font_size", fs)
	t.text = text
	side.add_child(t)
	return t

static func _head(text: String, extra := "") -> String:
	return "[color=#f3dca0][b]%s[/b][/color]%s" % [text, "　" + extra if extra != "" else ""]

# 点数の横棒（形の評価・むずかしさ・お客さんの好み）
func _meter(label: String, rate: float, value: String, color: Color, tip := "") -> void:
	var row := Control.new()
	row.custom_minimum_size = Vector2(SIDE_W, 20)
	row.tooltip_text = tip
	UI.label(row, label, Vector2(0, 0), 12, UI.TEXT)
	var back := ColorRect.new()
	back.color = Color("#1d1528")
	back.position = Vector2(150, 7)
	back.size = Vector2(96, 8)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(back)
	var fill := ColorRect.new()
	fill.color = color
	fill.position = Vector2(150, 7)
	fill.size = Vector2(96 * clampf(rate, 0, 1), 8)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(fill)
	UI.label(row, value, Vector2(252, 0), 12, UI.GOLD)
	side.add_child(row)

func _side() -> void:
	var dn := d()
	var s: Dictionary = G.state
	var stats: Dictionary = forecast.stats
	var f: Dictionary = forecast.f
	var ready: bool = forecast.ready
	var lock := locked()
	var stage := roomsStage()
	# --- いつも見えている所：すすめ方（つくる→ためす→みつける→なおす）と ためしに営業 ---
	UI.clear(top)
	for i in PDCA.size():
		var on: bool = i == stage
		var step := Label.new()
		step.text = PDCA[i]
		step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		step.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		step.clip_text = true
		step.position = Vector2(i * 56, 0)
		step.size = Vector2(54, 30)
		step.add_theme_font_size_override("font_size", 11)
		step.add_theme_color_override("font_color", Color("#2a1a08") if on else UI.GOLD if i < stage else UI.MUTED)
		step.add_theme_stylebox_override("normal", UI.box(Color("#c9a24f") if on else Color("#3a2c1c") if i < stage else Color("#1d1528"), UI.GOLD if on else UI.DIM_LINE, 1, 3))
		top.add_child(step)
	if trial_on:
		UI.primary(UI.button(top, "結果を見る", Rect2(0, 40, 190, 40), func(): grid.stop_trial(true), 16))
		UI.button(top, "はやさ ×%d" % int(grid.trial_speed), Rect2(196, 40, 124, 40), _trial_speed, 14)
		trial_btn = null
	else:
		trial_btn = UI.primary(UI.button(top, "もう一度ためす" if issues != null else "ためしに営業（%d人）" % TRIAL_WALKERS, Rect2(0, 40, 320, 40), _trial, 16))
		trial_btn.disabled = not ready
	undo_btn = UI.button(top, "元にもどす（Ctrl+Z）", Rect2(0, 86, 320, 30), _undo, 13)
	undo_btn.disabled = lock or history.is_empty()
	# --- 下へつづく所 ---
	UI.clear(side)
	issue_buttons = []
	var lead := "冒険者が歩いています。どこで困っているか見てみよう。" if trial_on else "" if not ready else "直したら、もう一度ためして くらべよう。" if (issues != null and issues.stale) else "札を押すと、そのマスへ飛びます。" if issues != null else "形ができたら、冒険者を歩かせてみよう。"
	if lead != "":
		_rt("[color=#b9aacd]%s[/color]" % lead, 12)
	if issues != null and not trial_on:
		_rt(_head("見つかった課題", "[color=#b9aacd]%s[/color]" % ("形を変えたので、前の結果です" if issues.stale else "満足度 %s" % Core.js_str(issues.satisfaction))))
		if issues.list.is_empty():
			_rt("[color=#7fd38a]大きな課題はありません！[/color]")
		for k in issues.list.size():
			_issue_card(k, issues.list[k])
	var advice := roomsAdvice()
	if not ((trial_on or (issues != null and not issues.stale)) and advice.tone == "good"):
		_rt("[color=%s]%s[/color]" % [{"good": "#7fd38a", "warn": "#f3c070", "bad": "#ef7a6a", "info": "#efe4ff"}[advice.tone], UI.esc(advice.text)], 14)
	# まだ何も掘っていないときだけ、一本道のおてほんをすぐ置けるボタンを出す
	if dn.kind != "ruin" and not dn.rooms.any(func(v): return v != ""):
		_rt("[color=#b9aacd]はじめてなら、入口→宝の部屋→ボスの部屋の小さな一本道がおすすめ。開店したばかりのダンジョンには、Lv1の初心者がやって来ます。[/color]", 12)
		var b := Button.new()
		b.text = "一本道のおてほんを置く 素材%d" % Core.SIMPLE_TEMPLATE_COST
		b.custom_minimum_size = Vector2(SIDE_W, 34)
		b.add_theme_font_size_override("font_size", 13)
		b.disabled = lock or s.material < Core.SIMPLE_TEMPLATE_COST
		b.pressed.connect(_command.bind("simple"))
		side.add_child(b)
	# さっき（ひとつ前の形）とくらべて、よくなった・悪くなったを矢印で見せる
	var delta := roomsDelta()
	if delta != "":
		_rt(_head("さっきの形とくらべると") + "\n" + delta)
	if stats.ok:
		var rating: Dictionary = forecast.rating
		_rt(_head("形の評価", "[color=#f0c75e]%s[/color][color=#5a4c6a]%s[/color]　%s点・来る人×%.2f" % ["★".repeat(rating.stars), "★".repeat(5 - rating.stars), Core.js_str(rating.score), rating.visitorFactor]))
		for p in rating.parts:
			_meter(p.label, float(p.points) / p.max, "%s/%s" % [Core.js_str(p.points), Core.js_str(p.max)], Color("#c9a24f"), str(p.get("detail", "")))
		var tips: Array = rating.tips.filter(func(t): return not roomsLockedWords(t))
		_rt("[color=#b9aacd]%s[/color]" % (UI.esc("。".join(tips.slice(0, 2)) + "。") if tips.size() else "すばらしい形！"), 12)
		# むずかしさ：やさしい＝人がたくさん来て満足しやすい。むずかしい＝強い冒険者が来て、いい魂がとれやすい
		var danger := Core.roomDanger(dn)
		_rt(_head("むずかしさ", "[b]%s[/b]　%s点" % [danger.label, Core.js_str(danger.score)]))
		for p in danger.parts:
			_meter(p.label, float(p.points) / p.max, "%s/%s" % [Core.js_str(p.points), Core.js_str(p.max)], Color("#b0584a"))
		var effect := ""
		if danger.levelBonus:
			effect = "強い冒険者がLv+%s で来て、銀・金・虹の魂がとれやすい。こわがって来る人は×%.2f。" % [Core.js_str(danger.levelBonus), danger.visitorFactor]
		else:
			effect = "あと%s点でむずかしくなり、強い冒険者（Lv+1）が来るようになる。" % Core.js_str(Core.DANGER_STEPS[0] - danger.score)
		_rt("[color=#b9aacd]%sやさしくするとお客さんが満足しやすく、むずかしくすると強い冒険者を狩れる。どちらにするかは社長しだい。[/color]" % effect, 12)
	if ready:
		var text := _head("予想", "%s人・Lv%s　満足度 [b]%s[/b]（%s）" % [Core.js_str(f.sim.adventurers.size()), Core.js_str(f.level), Core.js_str(f.satisfaction), f.mood.label])
		_rt(text)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(SIDE_W, 12)
		side.add_child(bar)
		UI.outcome_bar(bar, Rect2(0, 0, SIDE_W, 12), f.counts)
		var counts := ""
		for k in Sim.OUTCOMES:
			counts += "[color=#%s]■[/color]%s %s人　" % [UI.OUT_COLORS[k].to_html(false), Sim.LABELS[k], Core.js_str(f.counts[k])]
		_rt(counts, 12)
		# 冒険者のタイプごとに、満足して帰った割合
		var theme := Core.monthTheme(s)
		_rt(_head("お客さんの好み", "[color=#b9aacd]満足して帰った割合[/color]"))
		for t in Sim.TYPE_IDS:
			var c: Dictionary = f.sim.byType[t]
			var total := 0.0
			for k in Sim.OUTCOMES:
				total += float(c[k])
			var pct := int(Core.js_round(c.satisfied / total * 100)) if total else 0
			_meter(Sim.TYPES[t].name + ("（今月のお題）" if theme.id == t else ""), pct / 100.0, "%d%%" % pct if total else "―", Color("#6fc27a"))
		_rt("[color=#b9aacd]%s[/color]" % ("今月のお題「%s」：%s。" % [theme.name, theme.hint] if theme.get("mix") != null else "宝さがし＝宝箱と中身、腕だめし＝魔物の巣、探検ずき＝広い道とバイパス（行き止まりが大きらい）が好き。"), 12)
	if stats.ok:
		_comfort_check(stats)
	var facts := [
		["予想満足度", "%s（%s）" % [Core.js_str(f.satisfaction), f.mood.label] if ready else "―"],
		["1マスのストレス", "%.1f" % stats.stressPerStep if stats.ok else "―"],
		["掘ったマス・くらいマス", "%s・%s" % [Core.js_str(stats.cells), Core.js_str(stats.dark)]],
		["入口", "広い" if stats.entranceWide else "せまい"],
		["ボスまで・宝箱まで", "%s・%sマス" % [Core.js_str(stats.bossDist), Core.js_str(stats.treasureDist)] if stats.ok else "―"],
		["宝箱・ボスまで来た人", "%s個・%s/%s人" % [Core.js_str(stats.chests), Core.js_str(f.sim.bossReached), Core.js_str(f.sim.visitors)] if ready else "%s個・―" % Core.js_str(stats.chests)],
		["部屋・魔物の巣・見張り", "%s・%s・%s" % [Core.js_str(stats.rooms), Core.js_str(stats.lairs), Core.js_str(stats.guards)]],
		["魔物の抜け道", "%sマス" % Core.js_str(stats.tunnels)],
		["ワナ・落とし穴", "%s・%s" % [Core.js_str(stats.traps), Core.js_str(stats.pits)]],
		["隠し扉・鍵・鍵の扉", "%s・%s・%s" % [Core.js_str(stats.secrets), Core.js_str(stats.keys), Core.js_str(stats.doors)]],
	]
	var table := _head("いまの形") + "\n[table=2]"
	for row in facts:
		table += "[cell][color=#b9aacd]%s　[/color][/cell][cell]%s[/cell]" % row
	_rt(table + "[/table]", 12)
	_rt("[color=#b9aacd]大きさ「%s」%s×%sマス。広げると右と下に増えます。素材 %s\n%s[/color]" % [Core.dungeonSizes[Core.js_str(dn.size)].name, Core.js_str(stats.cols), Core.js_str(stats.rows), Core.js_str(s.material), roomsLead()], 12)

# さっきの形とくらべる（rooms-view.js の roomsDeltaHTML）。good：1＝ふえるとよい、-1＝へるとよい、0＝どちらともいえない
func roomsDelta() -> String:
	if compare == null:
		return ""
	var now := _summary()
	var out := ""
	for row in [["満足度", "satisfaction", 1, ""], ["形の評価", "score", 1, "点"], ["倒れる人", "defeated", 0, "%"], ["ストレスで帰る人", "stressed", -1, "%"]]:
		if compare[row[1]] == null or now[row[1]] == null:
			continue
		var diff: float = float(now[row[1]]) - float(compare[row[1]])
		var color := "#b9aacd" if diff == 0 else "#f3dca0" if row[2] == 0 else "#7fd38a" if diff * row[2] > 0 else "#ef7a6a"
		out += "%s [color=%s][b]%s%s[/b][/color]　" % [row[0], color, "▲" if diff > 0 else "▼" if diff < 0 else "→", Core.js_str(absf(diff)) + row[3] if diff != 0 else ""]
	return out

# 住みごこちチェック：人が家を快適と感じるものを、ダンジョンの形から数える（rooms-view.js の roomsComfortHTML）
func roomsComfortRows(stats: Dictionary) -> Array:
	var f: Dictionary = forecast.comfort.factors
	return [
		[float(f.wide) / f.thin >= 0.3 if f.thin else false, "広い通路（2マス幅）", "%s/%sマス" % [Core.js_str(f.wide), Core.js_str(f.thin)] if f.thin else "―", "通路を2マス幅にすると歩きやすく、ワナや魔物もよけやすい"],
		[not f.cramped, "せまい所", "%sマス" % Core.js_str(f.cramped), "たいまつや宝箱のまわりを2×2より広く掘ると、きゅうくつでない"],
		[f.corners <= 4, "死角（細道のまがり角）", "%sマス" % Core.js_str(f.corners), "見通しが悪く、物かげから魔物が不意打ちしてくる。広い通路やまっすぐな道は見通しがよい"],
		[stats.dark <= stats.cells * 0.3, "くらいマス", "%sマス" % Core.js_str(stats.dark), "たいまつで明るく"],
		[f.noisy <= 6, "うるさい所（魔物の近く）", "%sマス" % Core.js_str(f.noisy), "魔物の巣や見張りのまわり2マスは落ちつかない"],
		[f.calm > 0, "やすらぐ所（泉・かざりの近く）", "%sマス" % Core.js_str(f.calm), "回復の泉やかざりのまわりはほっとする"],
		[stats.benches + stats.decors + stats.signs > 0, "休けい所・かざり・道しるべ", "%s・%s・%s" % [Core.js_str(stats.benches), Core.js_str(stats.decors), Core.js_str(stats.signs)], "長い道に休けい所、分かれ道に道しるべ"],
	]

func _comfort_check(stats: Dictionary) -> void:
	_rt(_head("住みごこちチェック"))
	var table := "[table=3]"
	for row in roomsComfortRows(stats):
		# まだ使えないパーツの話（泉・かざり・休けい所など）は出さない
		if roomsLockedWords(row[1]) and roomsLockedWords(row[3]):
			continue
		table += "[cell][color=%s]%s [/color][/cell][cell][hint=%s]%s[/hint]　[/cell][cell][color=#f3dca0]%s[/color][/cell]" % ["#7fd38a" if row[0] else "#f3c070", "○" if row[0] else "△", row[3], row[1], row[2]]
	_rt(table + "[/table]", 12)
	_rt("[color=#b9aacd]△の所を直すと、ストレスで帰る人がへります。「いごこち」で方眼紙の色を見よう。[/color]", 12)

# 課題の札：押すとそのマスへ飛び、直すのに向いたパーツを持つ
func _issue_card(k: int, issue: Dictionary) -> void:
	var x := issueText(issue)
	var b := Button.new()
	b.text = "　　%s\n%s" % [x.title, x.hint]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	b.add_theme_font_size_override("font_size", 12)
	var lines := 0
	for line in b.text.split("\n"):
		lines += maxi(1, ceili(UI.theme().default_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x / (SIDE_W - 24)))
	b.custom_minimum_size = Vector2(SIDE_W, lines * 17 + 14)
	b.modulate = Color(1, 1, 1, 0.6) if issues.stale else Color.WHITE
	b.pressed.connect(_issue_pressed.bind(k))
	var badge := Label.new()
	badge.text = str(k + 1)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.position = Vector2(8, 6)
	badge.size = Vector2(20, 20)
	badge.add_theme_font_size_override("font_size", 12)
	badge.add_theme_color_override("font_color", Color("#1a1220"))
	badge.add_theme_stylebox_override("normal", UI.box(GridView.ISSUE_COLORS[issue.kind], Color("#1a1220"), 1, 10))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(badge)
	side.add_child(b)
	issue_buttons.append(b)

func _issue_pressed(k: int) -> void:
	if issues == null or k >= issues.list.size():
		return
	var issue: Dictionary = issues.list[k]
	var t = issueText(issue).tool
	focus = int(issue.cell)
	grid.focus = focus
	grid.cursor = focus
	if t != null:
		_pick(t)
	hint.text = "（%d, %d）%s" % [focus % Core.GRID_W, focus / Core.GRID_W, issueText(issue).title]
	grid.queue_redraw()

# ===== ためしに営業 =====
# 予想の40人から、帰り方の割合を保って10人を歩かせる。終わると、40人がつまずいたマスに番号の札が立つ
func _trial() -> void:
	if not forecast.get("ready", false):
		return
	var f: Dictionary = forecast.f
	if f.sim.adventurers.is_empty():
		return
	if trial_on:
		grid.stop_trial(false)
	# 記録の形（[マス, できごと, 体力%, ストレス%]）を方眼紙の歩く形に直す
	var list: Array = []
	for w in Sim.sample(f.sim, TRIAL_WALKERS):
		var steps: Array = []
		for st in w.steps:
			steps.append({"cell": int(st[0]), "event": st[1], "hp": st[2]})
		list.append({"type": w.type, "hpMax": 100.0, "outcome": w.outcome, "steps": steps, "back": w.back})
	result = {"list": Sim.issues(f.sim, d().rooms), "stale": false, "satisfaction": f.satisfaction}
	issues = null
	focus = -1
	grid.issues = []
	grid.focus = -1
	trial_on = true
	Sound.playSound("pop")
	grid.start_trial(list)
	hint.text = "方眼紙を押すか「結果を見る」で終わります"
	set_process(true)
	_side()

func _trial_speed() -> void:
	grid.trial_speed = 2.0 if grid.trial_speed == 1.0 else 4.0 if grid.trial_speed == 2.0 else 1.0
	_side()

func _process(_delta: float) -> void:
	if trial_on:
		legend.text = "[color=#f3dca0]%s[/color]" % UI.esc(grid.trial_log())

# show：最後まで見た（または「結果を見る」）なら課題の札を立てる
func _on_trial_stopped(show: bool) -> void:
	trial_on = false
	if show and result != null:
		issues = result
		Sound.playSound("pop" if result.list.size() else "coin")
	result = null
	grid.issues = issues.list if issues != null else []
	grid.issues_stale = issues != null and issues.stale
	hint.text = tool_hint(tool)
	_views()
	_side()
