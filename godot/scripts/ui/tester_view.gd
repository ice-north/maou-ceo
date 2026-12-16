extends Control
# ダンジョンのテスターの板（dungeon-tester.js の testerHTML・testerClick の書き写し）。
# 物語・経営・セーブをとばして、「中を作る」と「1か月うごかす（巡回観察）」だけを試せる。ゲームのセーブは変わらない。
# 入口：タイトルの「ダンジョンのテスター」か、起動の引数 -- --tester。

signal to_title

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const T = preload("res://scripts/core/tester_core.gd")
const Rooms = preload("res://scripts/ui/rooms_editor.gd")
const Patrol = preload("res://scripts/ui/patrol_view.gd")

var board: Control
var overlay: Control = null
var ask_box: Control = null
var share: TextEdit = null
var share_text := ""
var note := ""

func _ready() -> void:
	T.testerStart()
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = size
	add_child(bg)
	board = Control.new()
	board.size = size
	add_child(board)
	testerRender()

func _exit_tree() -> void:
	T.testerStop()

func d() -> Dictionary:
	return T.testerDungeon()

# ===== 部品 =====
func _section(r: Rect2, title: String) -> Panel:
	var p := UI.panel(board, r, UI.box(UI.PANEL, UI.DIM_LINE, 1, 6))
	UI.label(p, title, Vector2(12, 6), 17, UI.GOLD)
	return p

func _head(p: Control, text: String, y: float) -> void:
	UI.label(p, text, Vector2(12, y), 13, UI.MUTED)

# えらぶボタンの列（えらんでいるものは金色）。次の行の y を返す
func _choices(p: Control, name: String, list: Array, value, y: float, w := 90.0, per_row := 3) -> float:
	for i in list.size():
		var v = list[i][0]
		var b := UI.button(p, list[i][1], Rect2(12 + (i % per_row) * (w + 4), y + (i / per_row) * 32, w, 28), testerClick.bind(name, v), 13)
		b.set_meta("t", name)
		b.set_meta("v", v)
		if str(v) == str(value):
			UI.primary(b)
			b.set_meta("on", true)
	return y + ((list.size() + per_row - 1) / per_row) * 32

# − 数 ＋
func _stepper(p: Control, name: String, text: String, pos: Vector2, w := 56.0) -> void:
	var minus := UI.button(p, "−", Rect2(pos.x, pos.y, 34, 26), testerClick.bind(name, -1), 15)
	minus.clip_text = false
	minus.set_meta("t", name)
	minus.set_meta("v", -1)
	var l := UI.label(p, text, pos + Vector2(36, 1), 14, UI.TEXT)
	l.size = Vector2(w, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := UI.button(p, "＋", Rect2(pos.x + 38 + w, pos.y, 34, 26), testerClick.bind(name, 1), 15)
	plus.clip_text = false
	plus.set_meta("t", name)
	plus.set_meta("v", 1)

func _line(p: Control, name: String, step: String, value: String, y: float) -> void:
	UI.label(p, name, Vector2(12, y + 2), 14, UI.TEXT)
	_stepper(p, step, value, Vector2(p.size.x - 144, y))

# data-t・data-v が同じボタンをさがす（テストで本当に押すため）
func testerButton(name: String, v = null) -> Button:
	return _find(self, name, v)

func _find(node: Node, name: String, v) -> Button:
	for c in node.get_children():
		if c is Button and c.has_meta("t") and c.get_meta("t") == name and (v == null or str(c.get_meta("v")) == str(v)):
			return c
		var b := _find(c, name, v)
		if b != null:
			return b
	return null

# ===== 板を描く =====
func testerRender() -> void:
	if share != null:
		share_text = share.text
	UI.clear(board)
	G.prepareCompany()
	var s: Dictionary = G.state
	var dn := d()
	var b := T.testerBoss()
	var tester: Dictionary = T.tester
	var f: Dictionary = G.forecastBattle(dn)
	var stats: Dictionary = Core.roomStats(dn)
	var rating: Dictionary = Core.roomRating(dn)
	var danger: Dictionary = Core.roomDanger(dn)

	UI.label(board, "ダンジョンのテスター", Vector2(20, 8), 24, UI.GOLD)
	UI.label(board, "物語・経営・セーブをとばして、中を作ることと、冒険者を歩かせることだけを試せます。ゲームのセーブは変わりません。", Vector2(290, 18), 13, UI.MUTED)
	var back := UI.button(board, "タイトルへ", Rect2(1156, 8, 108, 34), func(): to_title.emit(), 14)
	back.set_meta("t", "title")
	back.set_meta("v", "")

	# ダンジョン
	var p := _section(Rect2(12, 50, 306, 430), "ダンジョン")
	_head(p, "作り方", 34)
	var kinds: Array = []
	for id in Core.dungeonKinds:
		kinds.append([id, Core.dungeonKinds[id].name])
	var y := _choices(p, "kind", kinds, dn.kind, 54)
	_head(p, "大きさ", y + 4)
	if dn.kind == "ruin":
		UI.label(p, "廃墟の大きさは決まっています（%s）" % Core.dungeonSizes[str(int(dn.size))].name, Vector2(12, y + 26), 12, UI.MUTED, 282)
		y += 58
	else:
		var sizes: Array = []
		for id in Core.dungeonSizes:
			sizes.append([int(id), "%s %d×%d" % [Core.dungeonSizes[id].name, int(Core.dungeonSizes[id].cells), int(Core.dungeonSizes[id].cells)]])
		y = _choices(p, "size", sizes, int(dn.size), y + 24)
	UI.label(p, "作り方や大きさを変えると、中はまっさらになります。", Vector2(12, y + 2), 12, UI.MUTED, 282)
	_head(p, "開店して何か月目", y + 44)
	_stepper(p, "months", "%dか月目" % (int(tester.months) + 1), Vector2(12, y + 64), 80)
	UI.label(p, "はじめの3か月は、冒険者のLvに上限があり、ボスはたおされません。", Vector2(12, y + 94), 12, UI.MUTED, 282)
	var edit := UI.primary(UI.button(p, "中を作る", Rect2(12, y + 140, 136, 40), testerClick.bind("edit", ""), 17))
	edit.set_meta("t", "edit")
	edit.set_meta("v", "")
	var clr := UI.button(p, "まっさらにする", Rect2(154, y + 140, 140, 40), testerClick.bind("clear", ""), 13)
	clr.set_meta("t", "clear")
	clr.set_meta("v", "")
	var st_text := ("○ 営業できる形" if stats.ok else "× %s" % stats.problem) + "\n形の評価 ★%d・むずかしさ %s" % [int(rating.stars), Core.js_str(danger.score)]
	UI.label(p, st_text, Vector2(12, y + 190), 14, UI.GOLD, 282)

	# ボスと魔物
	p = _section(Rect2(326, 50, 306, 430), "ボスと魔物")
	_head(p, "ボス", 34)
	var races: Array = []
	for r in T.TESTER_RACES:
		races.append([r, r])
	y = _choices(p, "race", races, b.race, 54)
	_line(p, "ボスのLv", "bossLv", "Lv%d" % int(b.level), y + 2)
	_head(p, "魔物（Lv1。5匹ずつ）", y + 34)
	y += 54
	for m in G.MONSTERS:
		_line(p, m.name, "mon:" + m.id, Core.js_str(dn.garrison.get("%s:lv1" % m.id, 0)), y)
		y += 28

	# 宝箱としかけ
	p = _section(Rect2(640, 50, 306, 430), "宝箱の中身")
	y = 36
	for id in Core.CHEST_IDS:
		_line(p, Core.chestItems[id].name, "chest:" + id, Core.js_str(dn.chest.get(id, 0)), y)
		y += 28
	UI.label(p, "しかけのきたえ", Vector2(12, y + 10), 17, UI.GOLD)
	y += 40
	for id in s.forge:
		_line(p, Core.forgeParts[id].name, "forge:" + id, "%d段" % int(s.forge[id]), y)
		y += 28

	# 冒険者
	p = _section(Rect2(954, 50, 314, 430), "冒険者")
	_head(p, "Lv", 34)
	y = _choices(p, "level", [[0, "ゲームと同じ"]], int(tester.level), 54, 290, 1)
	var levels: Array = []
	for n in T.TESTER_LEVELS:
		if n:
			levels.append([n, "Lv%d" % n])
	y = _choices(p, "level", levels, int(tester.level), y, 69.5, 4)
	_head(p, "今月のお題", y + 2)
	y = _choices(p, "theme", [["auto", "ゲームと同じ"]], tester.theme, y + 22, 290, 1)
	var themes: Array = []
	for id in Core.MONTH_THEMES:
		themes.append([id, Core.MONTH_THEMES[id].name])
	y = _choices(p, "theme", themes, tester.theme, y, 143, 2)
	_head(p, "来る人数", y + 2)
	y = _choices(p, "visitors", [[0, "ゲームと同じ"]], int(tester.visitors), y + 22, 290, 1)
	var vis: Array = []
	for n in T.TESTER_VISITORS:
		if n:
			vis.append([n, "%d人" % n])
	y = _choices(p, "visitors", vis, int(tester.visitors), y, 69.5, 4)
	var run := UI.primary(UI.button(p, "1か月うごかす", Rect2(12, 378, 290, 42), testerClick.bind("run", ""), 18))
	run.set_meta("t", "run")
	run.set_meta("v", "")

	# うごかした結果
	var r = tester.result
	p = _section(Rect2(12, 488, 780, 220), "うごかした結果" + ("（%d回目）" % int(tester.run) if r != null and not r.closed else ""))
	if r == null:
		UI.label(p, "「1か月うごかす」を押すと、ここに結果が出ます。", Vector2(12, 40), 14, UI.MUTED)
	elif r.closed:
		UI.label(p, "営業できません：%s" % r.why, Vector2(12, 40), 15, UI.BAD, 750)
	else:
		var text := "来た人 %d人（Lv%d）・満足度 %s（%s）・倒れた（魂） %s・宝の持ち帰り %s・ボスまで %s人%s" % [int(r.visitors), int(r.level), Core.js_str(r.mood.score), r.mood.label,
			Core.js_str(r.report.souls), Core.js_str(r.report.treasureTaken), Core.js_str(r.report.bossReached), "・ボスがたおされた" if r.report.bossDown else ""]
		UI.label(p, text, Vector2(12, 36), 15, UI.TEXT, 756)
		UI.outcome_bar(p, Rect2(12, 86, 756, 16), r.sim.counts)
		var legend := ""
		for k in UI.OUT_COLORS:
			legend += "[color=#%s]■[/color]%s %s人  " % [UI.OUT_COLORS[k].to_html(false), T.Sim.LABELS[k], Core.js_str(r.sim.counts[k])]
		var lg := UI.rich(p, Rect2(12, 106, 756, 22), 12)
		lg.scroll_active = false
		lg.text = legend
		var issues := ""
		for i in r.issues.size():
			var it: Dictionary = r.issues[i]
			issues += "%d. %s（%s人）　" % [i + 1, T.TESTER_ISSUES.get(it.kind, str(it.kind)), Core.js_str(it.count)]
		UI.label(p, issues if issues != "" else "大きな課題はありません。", Vector2(12, 134), 14, UI.GOLD if issues != "" else UI.MUTED, 756)
		var again := UI.button(p, "もう一度 巡回を見る", Rect2(596, 176, 172, 34), _open_patrol_again, 13)
		again.set_meta("t", "watch")
		again.set_meta("v", "")

	UI.label(p, "いまの予想（40人）：満足度 %s（%s）・Lv%s　%s" % [Core.js_str(f.satisfaction), f.mood.label, Core.js_str(f.level), f.warning], Vector2(12, 172), 12, UI.MUTED, 570)

	# 形の書き出し・読みこみ
	p = _section(Rect2(800, 488, 468, 220), "形の書き出し・読みこみ")
	share = TextEdit.new()
	share.position = Vector2(12, 36)
	share.size = Vector2(444, 96)
	share.placeholder_text = "「書き出す」を押すと、ここに形が出ます。ほかの人の形をはりつけて「読みこむ」こともできます。"
	share.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	share.add_theme_font_size_override("font_size", 12)
	share.text = share_text
	p.add_child(share)
	var ex := UI.button(p, "書き出す", Rect2(12, 140, 110, 34), testerClick.bind("export", ""), 14)
	ex.set_meta("t", "export")
	ex.set_meta("v", "")
	var im := UI.button(p, "読みこむ", Rect2(128, 140, 110, 34), testerClick.bind("import", ""), 14)
	im.set_meta("t", "import")
	im.set_meta("v", "")
	UI.label(p, note, Vector2(12, 180), 12, UI.MUTED, 444)
	T.testerSave()

# ===== 押したとき =====
func _dug() -> bool:
	var dn := d()
	return dn.kind != "ruin" and dn.rooms.any(func(v): return v != "")

# 掘ってあるときは、まっさらにしてよいかを聞いてから
func _ask(go: Callable) -> void:
	if not _dug():
		go.call()
		return
	_close_ask()
	ask_box = Control.new()
	ask_box.size = size
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.size = size
	ask_box.add_child(shade)
	var p := UI.panel(ask_box, Rect2(390, 270, 500, 170))
	UI.label(p, "中をまっさらにして作りなおします。よいですか？", Vector2(24, 30), 17, UI.TEXT, 452)
	var yes := UI.primary(UI.button(p, "まっさらにする", Rect2(60, 104, 180, 42), func(): _close_ask(); go.call(), 16))
	yes.set_meta("t", "askYes")
	yes.set_meta("v", "")
	var no := UI.button(p, "やめる", Rect2(260, 104, 180, 42), _close_ask, 16)
	no.set_meta("t", "askNo")
	no.set_meta("v", "")
	add_child(ask_box)

func _close_ask() -> void:
	if ask_box != null:
		remove_child(ask_box)
		ask_box.queue_free()
		ask_box = null

func _rebuild(kind: String, size_id: int) -> void:
	T.testerBuild(kind, size_id)
	note = ""
	testerRender()

func testerClick(t: String, v) -> void:
	var s: Dictionary = G.state
	var dn := d()
	var b := T.testerBoss()
	var tester: Dictionary = T.tester
	note = ""
	if t == "kind":
		if str(v) != dn.kind:
			_ask(_rebuild.bind(str(v), int(dn.size)))
		return
	if t == "size":
		if int(v) != int(dn.size):
			_ask(_rebuild.bind(dn.kind, int(v)))
		return
	if t == "clear":
		_ask(_rebuild.bind(dn.kind, int(dn.size)))
		return
	if t == "months":
		tester.months = clampi(int(tester.months) + int(v), 0, 12)
		dn.operatingMonths = tester.months
	elif t == "race":
		b.race = v
		b.stats = Core.rollStats(v, null)
	elif t == "bossLv":
		b.level = clampi(int(b.level) + int(v), 1, 10)
	elif t.begins_with("mon:"):
		var key := "%s:lv1" % t.substr(4)
		var n := clampi(int(dn.garrison.get(key, 0)) + int(v) * 5, 0, 99)
		if n > 0:
			dn.garrison[key] = n
		else:
			dn.garrison.erase(key)
	elif t.begins_with("chest:"):
		var id := t.substr(6)
		dn.chest[id] = clampi(int(dn.chest.get(id, 0)) + int(v), 0, 99)
	elif t.begins_with("forge:"):
		var id := t.substr(6)
		s.forge[id] = clampi(int(s.forge[id]) + int(v), 0, Core.FORGE_MAX)
	elif t == "level":
		tester.level = int(v)
	elif t == "theme":
		tester.theme = str(v)
	elif t == "visitors":
		tester.visitors = int(v)
	elif t == "edit":
		_open_rooms()
		return
	elif t == "run":
		var out := T.testerRun()
		testerRender()
		if not out.is_empty():
			_open_patrol(out)
		return
	elif t == "export":
		share.text = T.testerExportText()
		if DisplayServer.get_name() != "headless":
			DisplayServer.clipboard_set(share.text)
		note = "書き出しました。この文字をコピーして残せます。"
		testerRender()
		return
	elif t == "import":
		if not T.testerImportText(share.text):
			note = "読みこめませんでした。書き出した文字をそのまま、はりつけてください。"
			testerRender()
			return
		note = "読みこみました。"
	T.testerSync()
	testerRender()

# ===== 中を作る・巡回観察（板の上に重ねる） =====
func _close_overlay() -> void:
	if overlay != null:
		remove_child(overlay)
		overlay.queue_free()
		overlay = null

func _open_rooms() -> void:
	_close_overlay()
	T.testerSync()
	G.prepareCompany()
	var r := Rooms.new()
	r.dungeon_id = d().id
	r.size = size
	# 中を作る画面をとじたら、テスターの表示を新しくする（素材はへらさない）
	r.closed.connect(func():
		_close_overlay()
		T.testerRefill()
		T.tester.result = null
		testerRender())
	r.changed.connect(func():
		T.testerRefill()
		T.testerSave())
	overlay = r
	add_child(r)

var last_patrol := {}

func _open_patrol(out: Dictionary) -> void:
	_close_overlay()
	last_patrol = out
	var p := Patrol.new()
	p.input = out.input
	p.title = out.title
	p.size = size
	# 巡回は、はじめから斜めで見る（斜めの表示ができていれば）
	if "patrolMode" in p:
		p.patrolMode = "iso"
	p.closed.connect(_close_overlay)
	overlay = p
	add_child(p)

func _open_patrol_again() -> void:
	if not last_patrol.is_empty():
		_open_patrol(last_patrol)
