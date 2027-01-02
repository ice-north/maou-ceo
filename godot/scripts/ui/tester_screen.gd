extends Control
# ダンジョンのテスター（dungeon-tester.js の書き写し）。scenes/tester.tscn か、起動の引数 --tester で開く。
# 物語・経営・セーブをとばして「中を作る」と「1か月うごかす（巡回観察）」だけを試せる。
# ゲームのセーブには何も書かない（saveReady を false にする）。テスト中のダンジョンは user://dungeon_tester.json（セーブとは別）に残す。
# 冒険者のLvとお題は、G.testerLevel・Core.testerTheme でテスターの中だけ差しかえる（とじるともどす）。

signal to_title

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const JsMath = preload("res://scripts/core/js_math.gd")
const Story = preload("res://scripts/story/story.gd")
const Rooms = preload("res://scripts/ui/rooms_editor.gd")
const Patrol = preload("res://scripts/ui/patrol_view.gd")

const TESTER_PATH := "user://dungeon_tester.json"
const TESTER_RACES := ["大スライム", "ゴブリン", "鬼族", "死霊族", "竜族"]
const TESTER_VISITORS := [0, 10, 20, 40, 80]  # 0＝ゲームと同じ計算
const TESTER_LEVELS := [0, 1, 2, 3, 4, 5, 6, 8, 10]
const TESTER_ISSUES := {"defeated": "倒れすぎ", "stressed": "ストレスで帰った", "bored": "ものたりなくて帰った", "deadEnd": "行き止まりでがっかり", "trap": "ワナ・落とし穴にかかった", "bossDown": "ボスがたおされた", "guarded": "ボスが守る宝箱", "lonelyChest": "だれも来ない宝箱", "unseen": "だれも来なかった"}
const COL_W := 310.0

var level := 0
var theme_id := "auto"
var visitors := 0
var run_n := 0
var result = null
var months := 3
var share_text := ""
var note := ""

var scroll: ScrollContainer
var overlay: Control = null
var confirm: Control = null
var share: TextEdit

func _ready() -> void:
	G.saveReady = false
	company()
	build("cave", 1)
	var saved = _load_saved()
	if saved != null:
		import_data(saved)
	_apply_overrides()
	G.prepareCompany()
	render()

func _exit_tree() -> void:
	G.testerLevel = 0
	Core.testerTheme = ""

func _apply_overrides() -> void:
	G.testerLevel = level
	Core.testerTheme = "" if theme_id == "auto" else theme_id

func dungeon():
	return G.state.dungeons[0] if G.state.dungeons.size() else null

func boss() -> Dictionary:
	return G.state.people[0]

# 物語をとばし、すべてのパーツ・資格・しかけを使える会社にする
func company() -> void:
	G.state = G.initialState(7)
	var s: Dictionary = G.state
	s.introSeen = true
	for t in Story.talks():
		if not s.talksSeen.has(t.id):
			s.talksSeen.append(t.id)
	for id in Story.RANK_TALKS + ["improve", "whySpring", "whySign"]:
		if not s.talksSeen.has(id):
			s.talksSeen.append(id)
	for st in Core.PART_STEPS:
		s.unlocks[st.id] = 1
	# 総務部の資格を全部持つ係を1人置く
	s.general = []
	for all in [Core.LICENSE_IDS.filter(func(id): return not Core.LICENSES[id].has("place"))]:
		var clerk := {"id": "person-%d" % int(s.nextId), "name": "係", "race": "ゴブリン", "level": 1, "xp": 0, "injury": 0, "absence": 0, "wage": 0, "stats": {"str": 5, "wis": 5, "cha": 5, "dex": 5, "agi": 5}, "licenses": all, "examTurn": 0, "likes": "boss", "path": "", "storyTurn": 0, "trainTurn": 0, "gain": Core.emptyGain(), "tries": {}, "career": {}}
		s.nextId = int(s.nextId) + 1
		s.people.append(clerk)
		s.general.append(clerk.id)
	# 社員の道の道具も全部ためせるように、道をえらんだ係を（道ごとに）置く
	for who in Core.PATH_IDS:
		for path in Core.PATHS[who].paths:
			var p := Core.makePerson(s, {"name": "係", "who": Core.PATHS[who].person, "race": Core.PATHS[who].race, "level": 5, "wage": 0})
			p.path = path
			s.people.append(p)
	s.maka = 99999
	s.material = 99999
	for k in s.tutorial:
		if typeof(s.tutorial[k]) == TYPE_BOOL:
			s.tutorial[k] = true

# 街から行けて、冒険者が来る場所をさがす
func spot() -> Dictionary:
	var city: Dictionary = G.state.map.cities[0]
	for r in range(40, 241, 20):
		for a in 12:
			var x := int(G.js_round(city.x + JsMath.js_cos(a / 12.0 * PI * 2) * r))
			var y := int(G.js_round(city.y + JsMath.js_sin(a / 12.0 * PI * 2) * r))
			if G.terrainAt(x, y) != "sea" and G.cityAccess(x, y) != null:
				return {"x": x, "y": y}
	return {"x": city.x, "y": city.y}

# 新しいダンジョン（作り方・大きさ）。ボス・魔物・宝は前のままうつす
func build(kind: String, size_id: int) -> void:
	var s: Dictionary = G.state
	var old = dungeon()
	var at := spot()
	var ruin = s.map.ruins[0] if kind == "ruin" else null
	var chest := Core.emptyChest()
	chest.coins = 10
	chest.potion = 4
	var d := G.newDungeon({
		"id": "dungeon-test", "name": "テストダンジョン", "x": at.x, "y": at.y, "terrain": G.terrainAt(at.x, at.y),
		"size": int(ruin.size) if ruin != null else size_id, "kind": kind, "ruinId": ruin.id if ruin != null else null, "investedMaterials": 0,
		"rooms": Core.ruinRooms() if ruin != null else Core.emptyRooms(),
		"bossId": boss().id, "opened": true, "awareness": 70, "operatingMonths": months,
		"garrison": old.garrison.duplicate() if old != null else {"slime:lv1": 10},
		"chest": old.chest.duplicate() if old != null else chest,
	})
	if Core.truthy(Core.dungeonKinds[kind].get("rocks")):
		d.rocks = Core.makeRocks(d)
	s.dungeons = [d]
	result = null

func _load_saved():
	if not FileAccess.file_exists(TESTER_PATH):
		return null
	var f := FileAccess.open(TESTER_PATH, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())

func save() -> void:
	var f := FileAccess.open(TESTER_PATH, FileAccess.WRITE)
	if f != null:  # 保存できなくても試せる
		f.store_string(JSON.stringify(export_data()))

func export_data() -> Dictionary:
	var d: Dictionary = dungeon()
	var b := boss()
	var rooms := []
	for i in d.rooms.size():
		if Core.truthy(d.rooms[i]):
			rooms.append([i, d.rooms[i]])
	return {"kind": d.kind, "size": d.size, "rooms": rooms, "rocks": d.rocks, "entranceWide": d.entranceWide, "trapRate": d.trapRate, "trapKinds": d.get("trapKinds", {}), "garrison": d.garrison, "chest": d.chest, "boss": {"race": b.race, "level": b.level}, "forge": G.state.forge, "months": months}

# JSON の数は小数で来るので、整数のときだけ整数にする（ちがえば null）
static func _int(v) -> Variant:
	if typeof(v) == TYPE_INT:
		return v
	if typeof(v) == TYPE_FLOAT and is_finite(v) and floor(v) == v and absf(v) <= 9007199254740991.0:
		return int(v)
	return null

# 書き出した形を読みこむ（まちがっていたら何も変えない）
func import_data(data) -> bool:
	if not data is Dictionary or not (data.get("kind") is String) or not Core.dungeonKinds.has(data.kind):
		return false
	var size_id = _int(data.get("size"))
	if size_id == null or not Core.dungeonSizes.has(str(size_id)) or not data.get("rooms") is Array:
		return false
	var rooms := Core.emptyRooms()
	var pairs := []
	for e in data.rooms:
		if not e is Array or e.size() != 2:
			return false
		var i = _int(e[0])
		if i == null or i < 0 or i >= rooms.size() or not (e[1] is String) or not Core.roomParts.has(e[1]):
			return false
		rooms[i] = e[1]
		pairs.append([i, e[1]])
	var chest := Core.emptyChest()
	var c = data.get("chest")
	if c is Dictionary:
		for k in c:
			var n = _int(c[k])
			if chest.has(k) and n != null and n >= 0:
				chest[k] = n
	var garrison := {}
	var g = data.get("garrison")
	var key_re := RegEx.create_from_string("^[a-z]+:lv\\d$")
	if g is Dictionary:
		for k in g:
			var n = _int(g[k])
			if k is String and key_re.search(k) != null and n != null and n >= 0:
				garrison[k] = n
	var bd = data.get("boss")
	var b := boss()
	if bd is Dictionary:
		if TESTER_RACES.has(bd.get("race")):
			b.race = bd.race
		var lv = _int(bd.get("level"))
		if lv != null:
			b.level = clampi(lv, 1, 10)
	b.stats = Core.rollStats(b.race, null)
	var m = _int(data.get("months"))
	if m != null:
		months = clampi(m, 0, 12)
	build(data.kind, size_id)
	var d: Dictionary = dungeon()
	if d.kind != "ruin":
		d.rooms = rooms
		if data.get("rocks") is Array:
			var rocks := []
			for r in data.rocks:
				var ri = _int(r)
				if ri != null and ri >= 0 and ri < rooms.size() and not Core.truthy(rooms[ri]):
					rocks.append(ri)
			d.rocks = rocks
	else:
		for p in pairs:  # 廃墟は掘ったマスの中身だけ
			if Core.truthy(d.rooms[p[0]]):
				d.rooms[p[0]] = p[1]
	d.entranceWide = Core.truthy(data.get("entranceWide"))
	var tr = data.get("trapRate")
	if tr is Dictionary:  # JSON の数は小数なので、整数にもどしてから たしかめる
		var fixed := {}
		for k in tr:
			fixed[k] = int(tr[k]) if (tr[k] is float or tr[k] is int) else tr[k]
		d.trapRate = fixed if Core.validTrapRate(fixed) else Core.emptyTrapRate()
	var tk = data.get("trapKinds")
	d.trapKinds = tk.duplicate() if Core.validTrapKinds(tk) else {}
	Core.pruneTrapKinds(d)
	d.garrison = garrison
	d.chest = chest
	var fg = data.get("forge")
	for id in G.state.forge:
		var n = _int(fg.get(id)) if fg is Dictionary else null
		if n != null:
			G.state.forge[id] = clampi(n, 0, Core.FORGE_MAX)
	return true

# 1か月うごかす：ゲームの月の営業と同じ計算で、毎回ちがう日の冒険者を歩かせ、巡回観察で見る
func run() -> void:
	var d: Dictionary = dungeon()
	var f := G.forecastMonth(d)
	var lv := G.adventurerLevel(d)
	var vis: int = visitors if visitors else int(f.visitors)
	if not vis:
		var problem = Core.roomStats(d).get("problem")
		result = {"closed": true, "why": problem if Core.truthy(problem) else G.forecastBattle(d).warning}
		render()
		return
	run_n += 1
	var sim := Sim.run(G.simInput(d, vis, lv, "tester|%d|%d" % [run_n, Time.get_ticks_msec()]))
	var souls: int = sim.counts.defeated
	var report := {"forecast": true, "visitors": vis, "souls": souls, "escaped": vis - souls, "bossReached": sim.bossReached, "bossDown": 1 if Core.truthy(sim.bossDown) else 0, "satisfied": sim.counts.satisfied, "pinch": sim.counts.pinch, "stressed": sim.counts.stressed, "bored": sim.counts.bored, "avgLevel": lv, "treasureTaken": sim.treasureTaken, "taken": sim.taken, "monsterLoss": 0, "goodsLeft": Core.goodsServings(sim.chestLeft), "walk": Sim.sample(sim)}
	var vm := Core.vitaFromSim(sim)
	report.vita = int(G.js_round(float(vm.hurt) + float(vm.kill)))
	result = {"sim": sim, "report": report, "level": lv, "mood": Sim.mood(sim.counts), "issues": Sim.issues(sim, d.rooms), "visitors": vis}
	render()
	_open_patrol("テストの巡回：%d回目（冒険者Lv%d・%d人）" % [run_n, lv, vis], d, report)

func _open_patrol(title: String, d: Dictionary, report: Dictionary) -> void:
	_close_overlay()
	var p := Patrol.new()
	p.input = G.patrolInput(d, report, report.walk)
	p.title = title
	p.size = size
	p.closed.connect(_close_overlay)
	overlay = p
	add_child(p)

func _open_rooms() -> void:
	_close_overlay()
	var r := Rooms.new()
	r.dungeon_id = dungeon().id
	r.size = size
	# とじたら、テスターの表示を新しくする（素材はへらさない）
	r.closed.connect(func():
		_close_overlay()
		G.state.material = 99999
		G.state.maka = 99999
		G.prepareCompany()
		render())
	overlay = r
	add_child(r)

func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null

# ===== 操作 =====
func _dug() -> bool:
	var d: Dictionary = dungeon()
	return d.kind != "ruin" and d.rooms.any(func(v): return Core.truthy(v))

# 掘ってあれば、まっさらにしてよいかを聞いてから
func _rebuild(kind: String, size_id: int) -> void:
	if not _dug():
		build(kind, size_id)
		_changed()
		return
	_ask("中をまっさらにして 作りなおします。よいですか？", func(): build(kind, size_id); _changed())

func _changed() -> void:
	_apply_overrides()
	G.prepareCompany()
	render()

func _ask(text: String, on_yes: Callable) -> void:
	_close_confirm()
	confirm = ColorRect.new()
	(confirm as ColorRect).color = Color(0, 0, 0, 0.55)
	confirm.size = size
	add_child(confirm)
	var p := UI.panel(confirm, Rect2(340, 240, 600, 200))
	UI.label(p, text, Vector2(24, 26), 18, UI.TEXT, 552)
	UI.button(p, "やめる", Rect2(330, 132, 120, 46), _close_confirm, 17)
	UI.primary(UI.button(p, "はい", Rect2(460, 132, 120, 46), func(): _close_confirm(); on_yes.call(), 17))

func _close_confirm() -> void:
	if confirm != null:
		confirm.queue_free()
		confirm = null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and confirm != null:
		_close_confirm()
		get_viewport().set_input_as_handled()

# ===== 画面 =====
func render() -> void:
	var top := 0
	if scroll != null:
		top = scroll.scroll_vertical
	if share != null:
		share_text = share.text
	for c in get_children():
		if c != overlay and c != confirm:
			remove_child(c)
			c.queue_free()
	var bg := ColorRect.new()
	bg.color = Color("#140c22")
	bg.size = size
	add_child(bg)
	move_child(bg, 0)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(16, 10)
	scroll.size = size - Vector2(32, 20)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	move_child(scroll, 1)
	var page := VBoxContainer.new()
	page.custom_minimum_size = Vector2(scroll.size.x - 4, 0)
	page.add_theme_constant_override("separation", 10)
	scroll.add_child(page)
	_head(page)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	page.add_child(cols)
	_dungeon_col(_section(cols, "ダンジョン"))
	_boss_col(_section(cols, "ボスと魔物"))
	_chest_col(_section(cols, "宝箱の中身"))
	_adventurer_col(_section(cols, "冒険者"))
	_result_section(_section(page, "動かした結果%s" % ("（%d回目）" % run_n if result != null and not result.get("closed", false) else ""), true))
	_share_section(_section(page, "形の書き出し・読みこみ", true))
	scroll.set_deferred("scroll_vertical", top)
	save()

func _head(page: VBoxContainer) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	page.add_child(h)
	var t := Label.new()
	t.text = "ダンジョンのテスター"
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", UI.GOLD)
	h.add_child(t)
	var p := Label.new()
	p.text = "物語・経営・セーブを とばして、中を作ることと、冒険者を 歩かせることだけを 試せます。ゲームのセーブは 変わりません。"
	p.add_theme_font_size_override("font_size", 13)
	p.add_theme_color_override("font_color", UI.MUTED)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(p)
	var b := Button.new()
	b.text = "タイトルへ"
	b.custom_minimum_size = Vector2(110, 34)
	b.pressed.connect(func(): to_title.emit())
	h.add_child(b)

func _section(parent: Control, title: String, wide := false) -> VBoxContainer:
	var card := PanelContainer.new()
	var st := UI.box(Color(30 / 255.0, 20 / 255.0, 48 / 255.0, 0.85), Color(214 / 255.0, 178 / 255.0, 106 / 255.0, 0.5), 1, 6)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 8
	st.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", st)
	if not wide:
		card.custom_minimum_size = Vector2(COL_W - 7.5, 0)
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", UI.GOLD)
	v.add_child(l)
	var line := ColorRect.new()
	line.color = Color(214 / 255.0, 178 / 255.0, 106 / 255.0, 0.45)
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	return v

func _h3(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color("#cdbfe6"))
	box.add_child(l)

func _text(box: Control, bb: String, size_px := 13, width := COL_W - 32) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.texture_filter = UI.SMOOTH  # アイコンをなめらかに
	UI.hook_tips(t)  # アイコンにマウスを乗せると説明
	t.fit_content = true
	t.scroll_active = false
	t.custom_minimum_size = Vector2(width, 0)
	t.add_theme_font_size_override("normal_font_size", size_px)
	t.add_theme_font_size_override("bold_font_size", size_px)
	t.text = bb
	box.add_child(t)
	return t

func _hint(box: Control, text: String, width := COL_W - 32) -> void:
	_text(box, "[color=#a99cbc]%s[/color]" % text, 12, width)

func _button(parent: Control, text: String, on_press: Callable, w := 0, h := 26, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(on_press)
	parent.add_child(b)
	if primary:
		UI.primary(b)
	return b

# えらぶボタンのならび（えらんだものは金色）
func _choices(box: Control, list: Array, value, on_pick: Callable) -> void:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 4)
	r.add_theme_constant_override("v_separation", 4)
	box.add_child(r)
	for e in list:
		var v = e[0]
		var b := _button(r, e[1], func(): on_pick.call(v))
		b.toggle_mode = true
		b.button_pressed = str(v) == str(value)

# −　値　＋（値の幅は決めておく。数字が変わっても動かない）
func _stepper(parent: Control, label: String, on_step: Callable) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)
	_button(h, "−", func(): on_step.call(-1), 28)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(64, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 14)
	h.add_child(l)
	_button(h, "＋", func(): on_step.call(1), 28)

func _list_row(box: Control, name: String, label: String, on_step: Callable) -> void:
	var h := HBoxContainer.new()
	box.add_child(h)
	var l := Label.new()
	l.text = name
	l.add_theme_font_size_override("font_size", 13)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	_stepper(h, label, on_step)

func _dungeon_col(box: VBoxContainer) -> void:
	var d: Dictionary = dungeon()
	_h3(box, "作り方")
	var kinds := []
	for id in ["cave", "tower", "ruin"]:
		kinds.append([id, Core.dungeonKinds[id].name])
	_choices(box, kinds, d.kind, func(v):
		if v != d.kind:
			_rebuild(v, int(d.size)))
	_h3(box, "大きさ")
	if d.kind == "ruin":
		_hint(box, "廃墟の大きさは決まっています（%s）" % Core.dungeonSizes[str(d.size)].name)
	else:
		var sizes := []
		for id in Core.dungeonSizes:
			var sz: Dictionary = Core.dungeonSizes[id]
			sizes.append([id, "%s（%s×%s）" % [sz.name, Core.js_str(sz.cells), Core.js_str(sz.cells)]])
		_choices(box, sizes, d.size, func(v):
			if int(v) != int(d.size):
				_rebuild(d.kind, int(v)))
	_hint(box, "作り方や大きさを 変えると、中はまっさらになります。")
	_h3(box, "公開して何か月目")
	_stepper(box, "%dか月目" % (months + 1), func(n): months = clampi(months + n, 0, 12); dungeon().operatingMonths = months; _changed())
	_hint(box, "初めの3か月は、冒険者のLvに 上限があり、ボスはたおされません。")
	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 8)
	box.add_child(acts)
	_button(acts, "中を作る", _open_rooms, 0, 32, true)
	_button(acts, "中をまっさらにする", func(): _rebuild(d.kind, int(d.size)), 0, 32)
	var stats := Core.roomStats(d)
	var rating := Core.roomRating(d)
	var danger := Core.roomDanger(d)
	_text(box, "[color=#f3dca0]%s・形の評価 ★%s・難しさ %s[/color]" % ["○ 営業できる形" if stats.ok else "× %s" % stats.problem, Core.js_str(rating.stars), Core.js_str(danger.score)], 13)

func _boss_col(box: VBoxContainer) -> void:
	var d: Dictionary = dungeon()
	var b := boss()
	_h3(box, "ボス")
	var races := []
	for r in TESTER_RACES:
		races.append([r, r])
	_choices(box, races, b.race, func(v): b.race = v; b.stats = Core.rollStats(v, null); _changed())
	var lv := HBoxContainer.new()
	box.add_child(lv)
	var l := Label.new()
	l.text = "Lv"
	l.add_theme_font_size_override("font_size", 13)
	lv.add_child(l)
	_stepper(lv, Core.js_str(b.level), func(n): b.level = clampi(int(b.level) + n, 1, 10); _changed())
	_h3(box, "魔物（Lv1）")
	for m in G.MONSTERS:
		var key := "%s:lv1" % m.id
		_list_row(box, m.name, Core.js_str(d.garrison.get(key, 0)), func(n):
			var v := clampi(int(d.garrison.get(key, 0)) + n * 5, 0, 99)
			if v:
				d.garrison[key] = v
			else:
				d.garrison.erase(key)
			_changed())

func _chest_col(box: VBoxContainer) -> void:
	var d: Dictionary = dungeon()
	for id in Core.CHEST_IDS:
		_list_row(box, Core.chestItems[id].name, Core.js_str(d.chest.get(id, 0)), func(n): d.chest[id] = clampi(int(d.chest.get(id, 0)) + n, 0, 99); _changed())
	_h3(box, "しかけのきたえ")
	var forge: Dictionary = G.state.forge
	for id in forge:
		_list_row(box, Core.forgeParts[id].name, "%s段" % Core.js_str(forge[id]), func(n): forge[id] = clampi(int(forge[id]) + n, 0, Core.FORGE_MAX); _changed())

func _adventurer_col(box: VBoxContainer) -> void:
	var d: Dictionary = dungeon()
	_h3(box, "Lv")
	var levels := []
	for n in TESTER_LEVELS:
		levels.append([n, "Lv%d" % n if n else "ゲームと同じ"])
	_choices(box, levels, level, func(v): level = int(v); _changed())
	_h3(box, "今月のお題")
	var themes := [["auto", "ゲームと同じ"]]
	for id in Core.MONTH_THEMES:
		themes.append([id, Core.MONTH_THEMES[id].name])
	_choices(box, themes, theme_id, func(v): theme_id = v; _changed())
	_h3(box, "来る人数")
	var vis := []
	for n in TESTER_VISITORS:
		vis.append([n, "%d人" % n if n else "ゲームと同じ"])
	_choices(box, vis, visitors, func(v): visitors = int(v); _changed())
	var f := G.forecastBattle(d)
	_hint(box, "今の予想（40人）：満足度 %s（%s）・Lv%s\n%s" % [Core.js_str(f.satisfaction), f.mood.label, Core.js_str(f.level), f.warning])
	_button(box, "1か月動かす", run, 0, 34, true).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

func _result_section(box: VBoxContainer) -> void:
	var w := size.x - 72
	if result == null:
		_hint(box, "「1か月動かす」を押すと、ここに結果が出ます。", w)
		return
	if result.get("closed", false):
		_text(box, "[color=#ff9c8a]営業できません：%s[/color]" % result.why, 14, w)
		return
	var r: Dictionary = result.report
	_text(box, "来た人 [b]%d人[/b]（Lv%d）・満足度 [b]%s[/b]（%s）・倒れた [b]%s[/b]・ヴィータ [b]%s[/b]・宝の持ち帰り [b]%s[/b]・ボスまで [b]%s人[/b]%s" % [result.visitors, result.level, Core.js_str(result.mood.score), result.mood.label, Core.js_str(r.souls), Core.js_str(r.get("vita", 0)), Core.js_str(r.treasureTaken), Core.js_str(r.bossReached), "・[color=#ff9c8a][b]ボスがたおされた[/b][/color]" if r.bossDown else ""], 14, w)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(w, 14)
	box.add_child(bar)
	UI.outcome_bar(bar, Rect2(0, 0, w, 14), result.sim.counts)
	if result.issues.size():
		var parts := []
		for i in result.issues.size():
			var x: Dictionary = result.issues[i]
			parts.append("%d. %s（%s人）" % [i + 1, TESTER_ISSUES.get(x.kind, x.kind), Core.js_str(x.count)])
		_text(box, "　　".join(parts), 13, w)

func _share_section(box: VBoxContainer) -> void:
	share = TextEdit.new()
	share.custom_minimum_size = Vector2(size.x - 72, 64)
	share.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	share.placeholder_text = "「書き出す」を押すと、ここに形が出ます。ほかの人の形を はりつけて「読みこむ」こともできます。"
	share.add_theme_font_size_override("font_size", 12)
	share.text = share_text
	box.add_child(share)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 8)
	box.add_child(acts)
	_button(acts, "書き出す", func():
		share.text = JSON.stringify(export_data())
		share_text = share.text
		DisplayServer.clipboard_set(share.text)
		_set_note("書き出しました（コピーもしました）。この文字を残せます。"), 0, 30)
	_button(acts, "読みこむ", func():
		share_text = share.text
		if not import_data(JSON.parse_string(share.text) if share.text.strip_edges() != "" else null):
			_set_note("読みこめませんでした。書き出した文字を そのまま、はりつけてください。")
			return
		note = "読みこみました。"
		_changed(), 0, 30)
	var n := Label.new()
	n.name = "Note"
	n.text = note
	n.add_theme_font_size_override("font_size", 12)
	n.add_theme_color_override("font_color", Color("#a99cbc"))
	acts.add_child(n)
	note = ""

func _set_note(text: String) -> void:
	var n = find_child("Note", true, false)
	if n != null:
		n.text = text
