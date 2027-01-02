extends Control
# 中を作る画面（rooms-view.js の書き写し）。本物のダンジョンの方眼紙を Core.placeRoom で書きかえる。
# 左にパーツ、まん中に方眼紙、右に予想（40人）と「シミュレーション」。ひと操作ごとに前の形を覚え、「元にもどす」で素材も返す。

signal closed
signal changed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const GridView = preload("res://scripts/grid_view.gd")
const Pad = preload("res://scripts/ui/pad.gd")
const HpLine = preload("res://scripts/ui/hp_line.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")
const Story = preload("res://scripts/story/story.gd")
const PatrolCore = preload("res://scripts/patrol_core.gd")
const PatrolView = preload("res://scripts/ui/patrol_view.gd")
const Tricks = preload("res://scripts/ui/tricks_view.gd")

const TRIAL_WALKERS := 10
const TRIAL_NAME := "シミュレーション（%d人）" % TRIAL_WALKERS
const TOOL_GROUPS := [["掘る", ["path", "entrance", "move", ""]], ["置く", ["treasure", "boss", "torch", "stairs"]], ["魔物", ["lair", "guard", "ambush", "tunnel"]],
	["いごこち", ["spring", "bench", "decor", "sign", "paidspring", "photo", "stall"]], ["しかけ", ["trap", "backtrap", "pit", "secret", "key", "door", "scare", "bell", "gate_r", "fadelight"]],
	["社員の技", ["sticky", "plaza", "wind_r", "stage", "mirage", "warp"]]]
const GRID_BOX := Vector2(632, 632)

var dungeon_id := ""
var board: Control
var fit_cell := 16
const ZOOMS := [16, 24, 32, 48]
var tool := "path"
var wind := "wind_r"  # 風の道の、いまの向き
var gate := "gate_r"  # 一方通行の扉の、いまの向き
# 置くワナの種類（Core.TRAP_KINDS）
var trap_kind: String = Core.TRAP_BASE
var grid: Control
var left: Panel
var right_panel: Panel
var info: RichTextLabel
var hp_line: Control  # 体力の線（営業できる形になったら出る）
var card_icon: TextureRect
var card_text: RichTextLabel
var hint: Label
var title: Label
var trial_btn: Button
var undo_btn: Button
var sim_view: Control  # シミュレーションを見ているあいだの画面（3D。2Dにも切りかえられる）
var trial_round := 0  # 何回目か（押すたびに、ちがう人が来る）
var moods := {}  # シミュレーションで見えた気持ち {id: 人数}
var history: Array = []  # {rooms, spent, before}
var stroke = null  # ドラッグ中：{rooms, material}
var forecast := {}
var before = null  # ひとつ前の形の予想（くらべる用）
var issues: Array = []
var issues_stale := false
var pending_issues: Array = []
var tried := false  # シミュレーションを見た（気づいた所の札がある）
var pdca_labels: Array = []
const PDCA := ["つくる", "ためす", "みつける", "なおす"]
var lens := ""  # "" / "comfort" / "flow"
# 右の欄のページ（ユーザー指示 2027-01-01：1本の長い文だと、開く・動かすたびに全部ずれて 分かりにくい）。
# 見出しのボタンは いつも同じ所。ページは自分でえらんだときだけかわる（例外：シミュレーションのあと＝気づき、ワナを持つ＝ワナ）
const PAGE_FROM := {"comfort": 2, "taste": 2, "chain": 4, "danger": 4, "trap": 4}  # この月から見せる見出し（はじめは「予想・気づき・形」だけ。C-2）
const PAGE_NEWS := {"comfort": "右に「いごこち」と「好み」が増えた。つかれる所と、だれが喜ぶ形かが分かるよ", "chain": "右に「連携」と「難しさ」が増えた。部品を置く順番で、効き目が変わるよ"}
static var told_pages := {}  # 見せた知らせ：会社の種＋見出し（1回だけ。遊んでいる間だけ おぼえる）
const PAGES := [["guess", "予想"], ["found", "気づき"], ["shape", "形"], ["comfort", "いごこち"], ["taste", "好み"], ["chain", "連携"], ["danger", "難しさ"], ["trap", "ワナ"]]  # ふえる順（あいだが あかない）
const PAGE_TOP := 318.0
var page := "guess"
var page_back := "guess"  # ワナを置きおわったら、もどるページ
var pages := {}  # ページ → 文
var page_btns := {}
var move_box: RichTextLabel  # 「予想」のいちばん上：次の一手（ミルカの案内）
var flow_btn: Button
var floor_btns: Array = []
var comfort_btn: Button
var legend: RichTextLabel
var treasure_moved := false  # 最初の15分：宝を動かしたら「シミュレーション」を光らせる

func d() -> Dictionary:
	return Core.find_dungeon(G.state, dungeon_id)

func _ready() -> void:
	add_to_group("pad_own_keys")  # 矢印キーと Enter は方眼紙のカーソルに使う（pad.gd はキーボードをまかせる）
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = size
	add_child(bg)
	var dn := d()
	# 開いたら「中を作ってみよう」の案内は終わり（rooms-view.js の openRoomsEditor と同じ）
	G.state.tutorial.rooms = true
	left = UI.panel(self, Rect2(8, 8, 236, 704), UI.plain_panel_style())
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
	# 方眼紙は窓（board）の中。拡大するとはみ出した分は窓で切る
	board = Control.new()
	board.position = Vector2(16, 40)
	board.size = GRID_BOX
	board.clip_contents = true
	mid.add_child(board)
	fit_cell = cell
	board.add_child(grid)
	_set_cell(cell)
	grid.zoom_request.connect(func(step: int, at: Vector2): _zoom(step, at))
	grid.pan_request.connect(func(rel: Vector2): _pan(rel))
	grid.stroke_started.connect(_stroke_start)
	grid.paint_cell.connect(_paint)
	grid.painted.connect(_stroke_end)
	grid.let_go.connect(_let_go)
	grid.hovered.connect(_hover)
	grid.set_meta("pad_grid", true)
	grid.set_meta("pad_default", true)
	grid.set_meta("pad_keys", _pad_keys)
	add_to_group("pad_words")
	hint = UI.label(mid, "", Vector2(16, 678), 14, UI.MUTED)
	hint.size = Vector2(632, 22)
	hint.clip_text = true
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	legend = UI.rich(mid, Rect2(16, 678, 632, 24), 13)
	legend.scroll_active = false
	legend.visible = false
	# 色分け：人の流れ・いごこち（どちらか1つ）
	# 拡大・縮小・全体はアイコンだけ（説明は ふきだし）、人の流れ・いごこちはアイコンと字
	var tools := [["btn_zoom_in", func(): _zoom(1), "大きく（ホイールでも）"], ["btn_zoom_out", func(): _zoom(-1), "小さく"], ["view_all", func(): _set_cell(fit_cell), "全体を見る（まん中ボタンのドラッグで動かす）"]]
	for i in tools.size():
		var tb := UI.tight(UI.set_icon(UI.button(mid, "", Rect2(356 + i * 34, 6, 32, 30), tools[i][1], 16), tools[i][0], 22))
		tb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.tooltip_text = tools[i][2]
	# 階の切りかえ（階をふやした店だけ）
	for i in Core.FLOOR_MAX:
		var fb := UI.tight(UI.button(mid, "", Rect2(196, 6, 76, 30), show_floor.bind(i), 13))
		fb.tooltip_text = Core.floorName(dn, i)
		fb.toggle_mode = true
		floor_btns.append(fb)
	flow_btn = UI.tight(UI.set_icon(UI.button(mid, "人の流れ", Rect2(462, 6, 96, 30), _toggle_lens.bind("flow"), 13), "view_flow", 20))
	comfort_btn = UI.tight(UI.set_icon(UI.button(mid, "いごこち", Rect2(560, 6, 96, 30), _toggle_lens.bind("comfort"), 13), "view_comfort", 20))
	flow_btn.toggle_mode = true
	comfort_btn.toggle_mode = true
	right_panel = UI.panel(self, Rect2(924, 8, 348, 704), UI.plain_panel_style())
	var right := right_panel
	UI.button(right, "とじる", Rect2(240, 10, 94, 36), func(): closed.emit(), 16)
	# すすめ方：つくる→ためす→みつける→なおす
	for i in PDCA.size():
		UI.icon_rect(right, UI.ICON_PDCA[i], 24, Vector2(26 + i * 56, 4))  # 絵を上に、字を下に
		var l := UI.label(right, PDCA[i], Vector2(10 + i * 56, 28), 11, UI.MUTED)
		l.size = Vector2(56, 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pdca_labels.append(l)
	trial_btn = UI.primary(UI.button(right, TRIAL_NAME, Rect2(14, 56, 320, 46), _trial, 17))
	_key_cap(trial_btn, "R", Vector2(10, 11))
	undo_btn = UI.button(right, "元にもどす" if Pad.by_pad else "元にもどす（Ctrl+Z）", Rect2(14, 108, 196, 36), _undo, 15)
	UI.button(right, "しくみを見る", Rect2(216, 108, 118, 36), open_tricks, 15).tooltip_text = "どうすると、何が起きるかの早見表"
	# いまえらんでいるパーツ：絵・名前・ねだん・みじかい説明（くわしい説明は ふきだし）
	var card := UI.panel(right, Rect2(14, 152, 320, 92), UI.box(Color("#2d1f42"), UI.DIM_LINE, 1, 4))
	card_icon = TextureRect.new()
	card_icon.position = Vector2(8, 10)
	card_icon.size = Vector2(44, 44)
	card_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.add_child(card_icon)
	card_text = UI.rich(card, Rect2(60, 6, 254, 82), 14)
	card_text.scroll_active = false
	hp_line = HpLine.new()
	hp_line.position = Vector2(14, 386)
	hp_line.size = Vector2(320, 132)
	hp_line.tooltip_text = "予想の冒険者の体力。左半分が行き、右半分が帰り。奥まで元気に歩かせ、奥と帰り道で 赤い所の近くまで へらすと、ヴィータが たくさん集まる。灰色の線は直す前"
	right.add_child(hp_line)
	for i in PAGES.size():
		var b := UI.button(right, PAGES[i][1], Rect2(14 + (i % 4) * 81, 252 + (i / 4) * 31, 77, 28), _open_page.bind(PAGES[i][0]), 14)
		b.toggle_mode = true
		page_btns[PAGES[i][0]] = b
	move_box = UI.rich(right, Rect2(14, PAGE_TOP, 320, 66), 14)
	move_box.scroll_active = false
	info = UI.rich(right, Rect2(14, PAGE_TOP, 320, 694 - PAGE_TOP), 14)
	info.meta_clicked.connect(_issue_clicked)
	info.meta_underlined = false
	info.set_meta("pad_links", true)
	_tools()
	_pick("path")
	_sync_lens()
	_refresh()
	mend = G.mendOn(d())
	if mend:
		_pick("move")
	_sync_lesson()
	_sync_mend()
	if step == "dig" and d().rooms.filter(func(v): return v != "").size() == 1:
		_say("digIntro")
	_page_news()

# まだ見せない見出しか
func _page_wait(id: String) -> bool:
	return int(G.state.turn) < int(PAGE_FROM.get(id, 0)) and not (id == "trap" and (tool in TRAP_TOOLS or d().rooms.any(func(v): return v in TRAP_TOOLS)))  # 持っている・置いてあるなら、いつでも

# 見出しが増えた月に はじめて開いたら、何ができるかを1回だけ言い、その見出しを光らせる
func _page_news() -> void:
	for id in PAGE_NEWS:
		var key := "%s|%s" % [str(G.state.get("seed", "")), id]
		if int(G.state.turn) == PAGE_FROM[id] and step == "" and not mend and page_btns[id].visible and not told_pages.has(key):
			told_pages[key] = true
			hint.text = PAGE_NEWS[id]
			for k in PAGE_FROM:
				if PAGE_FROM[k] == PAGE_FROM[id] and page_btns[k].visible:
					page_btns[k].modulate = Color(1.35, 1.25, 0.95)

# 早見表「しくみ」を、この画面の上に開く（とじると、もとの所から続けられる）
func open_tricks() -> void:
	if sim_view != null:
		return
	var v := Tricks.new()
	v.closed.connect(func():
		v.queue_free()
		sim_view = null
		add_to_group("pad_own_keys"))
	sim_view = v
	remove_from_group("pad_own_keys")
	add_child(v)

# ===== 1つめのダンジョンを、ミルカと掘る（Core.lessonStep。ユーザー指示 2026-12-29）=====
# 右の欄に、いますること を1つだけ出す。左のパーツも、要るものだけにする
var step := ""
var talk: Control = null
var lesson_box: Control
var dug := false  # 1つめのダンジョンを掘りおわって とじる（地図の画面が、そのまま仕入れを開く）
const LESSON_LINES := {"dig": "digPath", "chest": "digChest", "lair": "digLair", "boss": "digBoss"}
const LESSON_PARTS := {"dig": "path", "chest": "treasure", "lair": "lair", "boss": "boss"}
const LESSON_NAMES := ["道を掘る", "宝箱を置く", "魔物の巣を置く", "ボスの部屋を置く"]

func _sync_lesson() -> void:
	var was := step
	step = Core.lessonStep(G.state, d())
	if step == "" and was == "":
		return
	grid.guide = Core.lessonGuide(d()) if step in ["dig", "chest", "lair"] else []
	grid.queue_redraw()
	if step != was:
		_tools()
		_refresh()
	_draw_lesson()
	if step in ["lair", "talk"] and not G.state.talksSeen.has("whyChest"):  # はじめて宝箱を置いた（まかせたときは、ボスの話の前）
		_say("whyChest")
	elif step == "talk":
		_say("firstBoss")
	elif step == "" and Core.roomStats(d()).ok:
		_say("digDone")

# ===== はじめて中を直す：手前の宝箱を、奥の光る床へ（会話 chestDeep のあと。ユーザー指示 2026-12-30）=====
var mend := false

func _sync_mend() -> void:
	if not mend:
		return
	if lesson_box != null:
		lesson_box.queue_free()
		lesson_box = null
	mend = G.mendOn(d())
	_place_info()
	grid.guide_floor = mend
	grid.guide = [] if not mend else Core.mendSpots(d()) if grid.carry >= 0 else Core.mendChests(d())
	grid.queue_redraw()
	if not mend:
		if not G.chestShallow(d()):
			_say("mendDone")
		return
	_lesson_face()
	var said := UI.rich(lesson_box, Rect2(92, 2, 228, 136), 16)
	said.scroll_active = false
	said.text = str(Story.storyLines("mendMove")[0].text)
	UI.button(lesson_box, "ミルカに まかせる", Rect2(0, 150, 320, 42), _mend_auto, 16).tooltip_text = "手前の宝箱を、奥のボスの近くへ動かす"
	UI.button(lesson_box, "自分で 好きに直す", Rect2(0, 200, 320, 42), _mend_skip, 16).tooltip_text = "案内をしまって、いつもの画面にする"

func _mend_auto() -> void:
	var prev: Array = Core.roomsOf(d()).duplicate()
	if G.coreOp("mendRooms", [dungeon_id]).ok:
		grid.carry = -1
		_remember(prev, 0)
		_after_change()

func _mend_skip() -> void:
	mend = false
	lesson_box.queue_free()
	lesson_box = null
	_place_info()
	grid.guide = []
	grid.guide_floor = false
	grid.queue_redraw()
	_refresh()

# 右の欄の、ミルカの顔と、することの入れ物
func _lesson_face() -> void:
	lesson_box = Control.new()
	lesson_box.position = Vector2(14, 256)
	lesson_box.size = Vector2(320, 440)
	info.get_parent().add_child(lesson_box)
	var face := TextureRect.new()
	face.texture = UI.tex("face_secretary_normal")
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = UI.SMOOTH
	face.size = Vector2(84, 84)
	lesson_box.add_child(face)

func _draw_lesson() -> void:
	if lesson_box != null:
		lesson_box.queue_free()
		lesson_box = null
	_place_info()
	for b in [flow_btn, comfort_btn]:  # 掘りおわるまでは使わない
		b.visible = step == ""
	if step == "":
		return
	_lesson_face()
	var ids: Array = LESSON_PARTS.keys()
	var at := ids.find(step) if step != "talk" else 3
	if LESSON_LINES.has(step):
		var said := UI.rich(lesson_box, Rect2(92, 2, 228, 136), 16)
		said.scroll_active = false
		said.text = str(Story.storyLines(LESSON_LINES[step])[0].text)
	for i in LESSON_NAMES.size():
		var l := UI.label(lesson_box, "%s　%s" % ["✓" if i < at else str(i + 1), LESSON_NAMES[i]], Vector2(12, 150 + i * 34), 17, UI.GOLD if i == at else Color("#8fbf8a") if i < at else UI.MUTED)
		l.size.x = 300
	if step == "boss" and d().rooms.has("boss"):
		UI.label(lesson_box, "ボスの部屋まで、道をつなげよう", Vector2(12, 294), 15, Color("#f3c070"))
	if at < 3:
		UI.button(lesson_box, "ミルカに まかせる", Rect2(0, 330, 320, 42), _lesson_auto, 16).tooltip_text = "光っている形に掘って、宝箱と魔物の巣も置く"

func _lesson_auto() -> void:
	var prev: Array = Core.roomsOf(d()).duplicate()
	if G.coreOp("lessonRooms", [dungeon_id]).ok:
		_remember(prev, 0)
		_after_change()

# RPGの「お約束」を はじめて自分で置いたとき、そのわけが分かる短いやりとり（1回だけ。ユーザー指示 2027-01-02）
const WHY_TALKS := {"spring": "whySpring", "sign": "whySign"}

func _why(was: Array) -> void:
	var id := str(WHY_TALKS.get(tool, ""))
	if id != "" and G.state.introSeen and not G.state.talksSeen.has(id) and Core.roomsOf(d()).count(tool) > was.count(tool):
		_say(id)

# 会話を、この画面の上に出す（出ているあいだは、下の方眼紙にさわれない）
func _say(id: String) -> void:
	if talk != null:
		return
	talk = Control.new()
	talk.size = size
	talk.z_index = 40
	talk.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(talk)
	var v := TalkView.new()
	v.state = G.state
	v.scene = id in Story.FULL_TALKS
	v.lines = Story.storyLines(id)
	v.closed.connect(_talk_done.bind(id))
	talk.add_child(v)
	remove_from_group("pad_own_keys")

func _talk_done(id: String) -> void:
	talk.queue_free()
	talk = null
	add_to_group("pad_own_keys")
	if id == "firstBoss":
		Story.finishTalk(G.state, {"id": id, "kind": "op"})
		history.clear()  # ボスの会話より前の形には もどさない
		_after_change()
	elif id == "improve" or id in WHY_TALKS.values():
		Story.finishTalk(G.state, {"id": id, "kind": "op"})
	elif id == "whyChest":
		Story.finishTalk(G.state, {"id": id, "kind": "op"})
		_sync_lesson()
	elif id in ["digDone", "mendDone"]:
		dug = id == "digDone"
		closed.emit()

# 見せる階をかえる
func show_floor(i: int) -> void:
	grid.floor_i = clampi(i, 0, Core.floorsOf(d()) - 1)
	grid.cursor = -1
	grid.hover = -1
	_sync_floor()
	grid.queue_redraw()

func _sync_floor() -> void:
	var n := Core.floorsOf(d())
	var many := n > 1
	var w := 156 / maxi(2, n)  # ボタンのならぶ はばは、階の数で分ける
	UI.fit_label(title, 176 if many else 336)
	for i in floor_btns.size():
		var name_ := Core.floorName(d(), i)
		floor_btns[i].text = name_ if n < 3 else name_.trim_prefix("地下")
		floor_btns[i].position.x = 196 + i * w
		floor_btns[i].size.x = w - 2
		floor_btns[i].visible = many and i < n
		floor_btns[i].set_pressed_no_signal(i == grid.floor_i)

# ===== パーツの欄 =====
func _toggle_lens(id: String) -> void:
	lens = "" if lens == id else id
	_sync_lens()
	_refresh()

const COMFORT_LEGEND := "[color=#3cc850]■落ちつく[/color] [color=#d0a050]■ふつう[/color] [color=#fa3c50]■ストレス大[/color]　白い点＝広い通路（見通しがよい）　[color=#ffd35a]▲[/color]＝死角（不意打ち）"
const FLOW_LEGEND := "赤＝人が多い　矢印＝分かれ道　？＝迷った　[color=#38b071]●満足[/color] [color=#e09a2e]●ピンチ[/color] [color=#b070f0]●ストレス[/color] [color=#a8b2c4]●ものたりない[/color] [color=#e8503c]●倒れた[/color]"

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
	UI.label(left, "素材 %s　魔貨 %s" % [UI.short_num(s.material), UI.short_num(s.maka)], Vector2(14, 10), 16, UI.GOLD)
	_key_cap(left, "L", Vector2(200, 9))
	var groups := []
	var rows2 := 0
	for g in TOOL_GROUPS:
		var shown: Array = g[1].filter(func(id): return (id in ["", "move"] or Core.partKnown(s, id)) and (step == "" or id in _lesson_parts()))
		if not shown.is_empty():
			groups.append([g[0], shown])
			rows2 += (shown.size() + 1) / 2
	# パーツがふえて欄に入りきらないときは、「掘る」だけいつも出し、のこりは種類のタブで切りかえる（ボタンは小さくしない）
	tabbed = 40 + groups.size() * 26 + rows2 * 50 + 4 * 38 > 696
	var y := 40
	if tabbed:
		var names: Array = groups.slice(1).map(func(g): return g[0]) + [TAB_CMDS]
		if not names.has(tab):
			tab = names[0]
		y = _tool_group(groups[0], y)
		for i in names.size():
			var tb := UI.tight(UI.button(left, names[i], Rect2(14 + (i % 3) * 70, y + (i / 3) * 36, 68, 32), _set_tab.bind(names[i]), 13))
			tb.size = Vector2(68, 32)  # 余白をつめたあとの大きさにもどす
			tb.add_theme_color_override("font_color", UI.GOLD if names[i] == tab else UI.MUTED)
			if names[i] == tab:
				tb.add_theme_stylebox_override("normal", tb.get_theme_stylebox("pressed"))
		y += ((names.size() + 2) / 3) * 36 + 10
		for g in groups.slice(1):
			if g[0] == tab:
				y = _tool_group(g, y)
		if tab == TAB_CMDS:
			_cmd_buttons(y)
	else:
		for g in groups:
			y = _tool_group(g, y)
		_cmd_buttons(y + 4)

const TAB_CMDS := "おてほん"
var tab := ""  # パーツの欄で開いているタブ（タブに分かれているときだけ）
var tabbed := false

func _set_tab(name: String) -> void:
	tab = name
	_tools()

# 見出しと、2列のボタン。次に置く高さを返す
func _tool_group(g: Array, y: int) -> int:
	var s: Dictionary = G.state
	var bw := 100
	var bh := 46
	var shown: Array = g[1].map(func(id): return wind if id == "wind_r" else gate if id == "gate_r" else id)  # 風の道・一方通行の扉は1つのボタンで、いまの向きを出す
	UI.label(left, g[0], Vector2(14, y), 13, UI.MUTED)
	y += 20
	for i in shown.size():
		var id: String = shown[i]
		var part: Dictionary = Core.roomParts.get(id, {})
		var name: String = "けす" if id == "" else "動かす" if id == "move" else ("掘る" if id == "path" else part.name)
		if name.length() > 5 or (name.length() == 5 and part.has("short")):
			name = String(part.get("short", name.right(3)))  # 長い名前は短く（魔物の抜け道→抜け道、記念撮影スポット→写真）
		var ok: bool = id in ["", "move"] or Core.partUnlocked(s, id)
		var cost: int = part.get("cost", 0)
		# 名前だけを1行に、素材の数と「資格」は右上の小さな札に（「たいまつ」が「たいま／つ」と切れて、ボタンが下の行にかぶらないように）
		var badge := "資格" if not ok else "素材%d" % cost if cost else ""
		var b := UI.button(left, name, Rect2(14 + (i % 2) * (bw + 4), y + (i / 2) * (bh + 4), bw, bh), _pick.bind(id), 12)
		b.set_meta("pad_next", grid)  # パッド：パーツをえらんだら、方眼紙にもどる
		if badge != "":
			var tag := Label.new()  # UI.label は14より小さくしないので、ここだけ自分で作る
			tag.text = badge
			tag.add_theme_font_size_override("font_size", 11)
			tag.add_theme_color_override("font_color", UI.GOLD if ok else UI.MUTED)
			tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(tag)
			tag.position = Vector2(0, 0)
			tag.size = Vector2(bw - 5, 14)
		if step != "" and LESSON_PARTS.get(step) == id and tool != id:  # つぎに持つパーツ
			UI.primary(b)
		b.clip_text = false
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.toggle_mode = true
		b.button_pressed = tool == id
		b.disabled = not ok
		b.tooltip_text = "けす：土にもどす（右クリックでも）" if id == "" else MOVE_HINT if id == "move" else part.hint
		var art := "icons/tool_erase" if id == "" else "icons/tool_move" if id == "move" else UI.plan_art(id)
		if art != "":
			b.icon = UI.tex(art)
			if art.begins_with("icons/"):
				b.texture_filter = UI.SMOOTH
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 28)
	return y + ((shown.size() + 1) / 2) * (bh + 4) + 6

# おてほん・全部うめる・入口を広げる
func _cmd_buttons(y: int) -> void:
	if step != "":
		return
	var dn := d()
	var ruin: bool = dn.kind == "ruin"
	var cmds := [["simple", "おてほん一本道（%d魔貨）" % [maxi(0, Core.digCount(Core.roomsOf(dn), Core.simpleRooms()) - Core.freeDigs(G.state, dn)) * Core.DIG_COST]], ["loop", "おてほん回り道（%d魔貨）" % [maxi(0, Core.digCount(Core.roomsOf(dn), Core.defaultRooms()) - Core.freeDigs(G.state, dn)) * Core.DIG_COST]], ["reset", "全部うめる"], ["below", G.workLabel("digBelow", [dungeon_id], "階を増やす（素材%d）" % int(Core.belowQuote(dn) if Core.belowQuote(dn) != null else 0))], ["wide", "入口を広げる（素材%d）" % Core.ENTRANCE_COST]]
	for c in cmds:
		if ruin and c[0] != "wide":
			continue
		if c[0] == "wide" and Core.truthy(dn.entranceWide):
			continue
		if c[0] == "below" and Core.belowQuote(dn) == null:
			continue
		var cb := UI.button(left, c[1], Rect2(14, y, 208, 34), _command.bind(c[0]), 12)
		if c[0] == "below" and not Core.generalLicensed(G.state, Core.floorLicense()):
			cb.disabled = true
			cb.text = "階を増やす（%s）" % Core.LICENSES[Core.floorLicense()].name
		y += 38

# 案内のあいだ、左に出すパーツ（もう使った物と、いま使う物）
func _lesson_parts() -> Array:
	var ids: Array = LESSON_PARTS.keys()
	return [""] + LESSON_PARTS.values().slice(0, (ids.find(step) if step != "talk" else 2) + 1)

const WIND_TURN := {"wind_r": "wind_d", "wind_d": "wind_l", "wind_l": "wind_u", "wind_u": "wind_r",
	"gate_r": "gate_d", "gate_d": "gate_l", "gate_l": "gate_u", "gate_u": "gate_r"}

# コントローラーに持ちかえた・やめたとき（pad.gd）：キーの名前が出る所を書き直す
func pad_words() -> void:
	undo_btn.text = "元にもどす" if Pad.by_pad else "元にもどす（Ctrl+Z）"
	_show_card()

# L・R（パッドもキーボードも）：左のパーツの欄・右の欄へとぶ先（pad.gd の _jump。ユーザー指示 2026-12-29）
func pad_side(side: int) -> Dictionary:
	if sim_view != null or talk != null:
		return {}
	var first: Control = trial_btn
	if side < 0:
		for b in left.get_children():
			if b is Button and b.toggle_mode and b.button_pressed:
				first = b
	return {"panel": left if side < 0 else right_panel, "first": first, "back": grid}

# 欄の角に、とぶキーの印を出す
func _key_cap(parent: Control, text: String, at: Vector2) -> void:
	var cap := UI.panel(parent, Rect2(at, Vector2(24, 24)), UI.box(Color("#efe6d2"), Color("#7a6340"), 1, 5))
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.label(cap, text, Vector2(0, 0), 15, Color("#2a1c10"))
	l.size = Vector2(24, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _pick(id: String) -> void:
	if WIND_TURN.has(id):  # えらんだまま もう一度押すと、向きが右→下→左→上とまわる
		if tool == id:
			id = WIND_TURN[id]
		if id.begins_with("gate"):
			gate = id
		else:
			wind = id
	tool = id
	grid.carry = -1
	for g in TOOL_GROUPS.slice(1):  # 課題からパーツを持ったときも、そのタブを開く
		if g[1].has(id.get_slice("_", 0) + "_r" if WIND_TURN.has(id) else id):
			tab = g[0]
	grid.tool_lv = int(Core.toolLevels(G.state).get("stage", 1))
	grid.tool = id
	for b in left.get_children():
		if b is Button and b.toggle_mode:
			b.button_pressed = false
	_tools()
	var part: Dictionary = Core.roomParts.get(id, {})
	hint.text = MAP_KEY if d().kind != "ruin" else RUIN_KEY
	_show_card()
	if id in TRAP_TOOLS:
		if page != "trap":
			page_back = page
			page = "trap"
		_refresh()
	elif page == "trap":
		page = page_back
		_refresh()
	if id == "trap":
		hint.text = "ワナ（%s）：%s。種類は右の欄で選ぶ" % [Core.TRAP_KINDS[trap_kind].name, Core.TRAP_KINDS[trap_kind].hint]

const RUIN_KEY := "明るい所＝床（パーツを置ける）　こげ茶・灰色の×＝壁（廃墟はこわせない）"
const MAP_KEY := "明るい所＝掘った床　こげ茶＝土（掘れる）　灰色の×＝かたい岩（掘れない）"
const MOVE_HINT := "置いた物を押したまま 動かして、床の上で離す"
const CARD_SHORT := {"move": MOVE_HINT, "path": "押したまま動かして掘る。1マス幅は道、2マス幅より 広いと部屋になる", "": "掘った所を土にもどす。どのパーツのときも、%sでけせる",
	"lair": "まわり6歩を うろついて戦う（赤い所）。出るのは2匹まで、残りは控え", "guard": "魔物が まわり3マスを 見回る（青い所）。宝を持って帰る人を追う", "treasure": "いくつでも置ける。冒険者は宝箱を 目ざして歩く",
	"backtrap": "帰る人にだけ動く。奥で弱った人に、もう一押し", "ambush": "行きは見えない巣。帰る人が 3歩いないを 通るとおそう（緑の所）",
	"entrance": "冒険者が入ってくる所。いちばん外側の マスに1つだけ", "boss": "ボスが待つ所。1つだけ。入口から遠い奥が おすすめ",
	"torch": "まわり3マスを明るくして、ストレスを減らす", "spring": "通った人の体力が 半分もどる。ボスの部屋の手前が おすすめ", "secret": "見つけるまで 壁に見える道。奥に宝をかくそう",
	"pit": "ふむと落ちて、入口まで もどされる。ストレスがたまる", "key": "鍵の扉をあける鍵。扉より入口側に置こう", "door": "鍵を持つ人だけ通れる。冒険者は鍵を探して歩く",
	"bench": "ひと休みして ストレスが減る。長い道のとちゅうに", "decor": "見るとわくわくし、まわり2マスは落ちつく", "sign": "宝箱の場所が分かり、行き止まりでも おこりにくい",
	"tunnel": "魔物だけの道。巣や見張りと ボスの部屋を つなごう", "paidspring": "弱った人が2魔貨はらって、大きく回復する泉", "photo": "帰る人が記念写真をとる。入口の近くに置こう",
	"stall": "店番が回復薬を売る。弱った人ほど 高くても買う。巣から4歩はなそう",
	"stairs": "次の階への階段。元気な冒険者ほど進み、深いほど ヴィータが増える",
	"scare": "そばを通ると急に動く。おどろいた人は、すぐ先のワナに 気づきにくい", "bell": "ふむと鳴り、8歩いないの巣や 見張りから 魔物が集まる。巣の手前に",
	"fadelight": "行きは明るく、帰りは消える。分かれ道に置くと、帰りに迷いやすい",
	"sticky": "足がくっつき、近くの 魔物とかならず戦う。巣の手前に", "plaza": "楽しくてほっとする広場（2つまで）。巣から4歩はなそう",
	"stage": "音楽が きこえた人が 集まってくる。見せたい所に置こう", "mirage": "にせの宝箱。追いかけた人が、がっかりする", "warp": "2つ置くと、片方からもう片方へとばされる"}
func _show_card() -> void:
	var part: Dictionary = Core.roomParts.get(tool, {})
	var full: String = part.get("hint", "")
	var short: String = CARD_SHORT.get(tool, "")
	if short == "":  # 書いていないパーツは、説明のはじめの1文
		short = full.get_slice("。", 0)
	if tool == "":
		short = short % (Pad.key_name("X") if Pad.by_pad else "右クリック")
	if WIND_TURN.has(tool):
		short = ("この向きにだけ通れて、もどれない扉。" if tool.begins_with("gate") else "この向きにだけ進める道。") + "もう一度ボタンを押すと、向きが変わる"
	if tool == "trap":
		short = "%s：%s" % [Core.TRAP_KINDS[trap_kind].name, Core.TRAP_KINDS[trap_kind].hint]
	var free := Core.freeDigs(G.state, d())
	var price := "ただ（あと%dマス）" % free if tool == "path" and free > 0 else "1マス%d魔貨" % Core.DIG_COST if tool == "path" else "素材%d" % part.cost if int(part.get("cost", 0)) else "ただ"
	card_icon.texture = UI.icon("tool_erase") if tool == "" else UI.icon("tool_move") if tool == "move" else UI.tex(UI.plan_art(tool))
	card_text.text = "[color=#f3dca0][b]%s[/b][/color]　[color=#c8b8a0]%s[/color]\n%s" % ["けす" if tool == "" else "動かす" if tool == "move" else "掘る" if tool == "path" else part.name, price, UI.esc(short)]
	card_text.tooltip_text = full

# ===== 方眼紙の操作 =====
func _stroke_start() -> void:
	held = false
	stroke = {"rooms": Core.roomsOf(d()).duplicate(), "kinds": Core.trapKindsOf(d()), "material": G.state.material, "maka": G.state.maka, "before": forecast.get("summary")}

# 「動かす」：置いた物を押して持ち上げ、床の上で離すと そこへうつる（押して、もう一度押しても よい＝パッド・キー）
var held := false  # いまの ひと押しで、もう持ち上げた・置いた

func _move_press(c: int) -> void:
	if held:
		return
	held = true
	if grid.carry >= 0:
		if c == grid.carry:
			grid.carry = -1
			_sync_mend()
		else:
			_drop_at(c)
	elif Core.canMove(d(), c):
		grid.carry = c
		grid.add_fx(c, "put")
		_sync_mend()
	_hover(c)
	grid.queue_redraw()

func _let_go(c: int) -> void:
	if grid.carry >= 0 and c >= 0 and c != grid.carry:
		_drop_at(c)
		_hover(c)

func _drop_at(c: int) -> void:
	var part: String = d().rooms[grid.carry]
	var r: Dictionary = G.coreOp("moveRoom", [dungeon_id, grid.carry, c])
	if not r.ok:
		return
	if part == "treasure":
		treasure_moved = true
	grid.carry = -1
	grid.add_fx(c, "put")
	grid.changed = true
	grid.rooms = d().rooms
	grid.trap_kinds = Core.trapKindsOf(d())
	grid.queue_redraw()

func _paint(c: int, erase: bool) -> void:
	if tool == "move" and not erase:
		_move_press(c)
		return
	grid.carry = -1
	var part := "" if erase else tool
	var r: Dictionary = G.coreOp("placeRoom", [dungeon_id, c, part, trap_kind if part == "trap" else Core.TRAP_BASE])
	if not r.ok:
		hint.text = r.message
		if part == "path" and (d().rocks.has(c) or d().rocks.has(float(c))):
			grid.add_fx(c, "rock")
		return
	if r.get("changed", false):
		grid.add_fx(c, "dig" if r.get("dig", 0) else "fill" if part == "" else "put")
		if part == "treasure" or (stroke != null and stroke.rooms[c] == "treasure"):
			treasure_moved = true
		if r.get("dig", 0):
			# 1回のドラッグで掘ったぶんを、まとめて出す
			var total := int(r.dig)
			if stroke != null:
				stroke["dug"] = int(stroke.get("dug", 0)) + total
				total = stroke.dug
			grid.pop_text(c, "-%d魔貨" % total)
		grid.changed = true
		grid.rooms = d().rooms
		grid.trap_kinds = Core.trapKindsOf(d())
		grid.queue_redraw()

func _stroke_end() -> void:
	if stroke == null:
		return
	_remember(stroke.rooms, int(stroke.material - G.state.material), int(round(stroke.maka - G.state.maka)), stroke.kinds)
	var was: Array = stroke.rooms
	stroke = null
	_after_change()
	_why(was)

func _remember(rooms: Array, spent: int, money := 0, kinds: Dictionary = {}) -> void:
	history.append({"rooms": rooms, "kinds": kinds, "spent": maxi(0, spent), "money": maxi(0, money), "before": forecast.get("summary")})
	if history.size() > 40:
		history.pop_front()

func _command(id: String) -> void:
	var prev: Array = Core.roomsOf(d()).duplicate()
	var prev_kinds := Core.trapKindsOf(d())
	var mat: int = G.state.material
	var maka: float = G.state.maka
	var floors_before := Core.floorsOf(d())
	var r: Dictionary
	match id:
		"simple", "loop": r = G.coreOp("templateRooms", [dungeon_id, id])
		"reset": r = G.coreOp("resetRooms", [dungeon_id])
		"wide": r = G.coreOp("widenEntrance", [dungeon_id])
		"below": r = G.coreOp("digBelow", [dungeon_id])
	hint.text = r.message
	if not r.ok:
		return
	if id == "below" and not Core.floorsOf(d()) > floors_before:  # 工事は2か月。できた月に、階がふえる
		G.addLog(r.message)
		_after_change()
		hint.text = r.message
		return
	if id == "below":
		history.clear()  # 階をふやす前の形には もどせない
		G.addLog(r.message)
		_after_change()
		show_floor(Core.floorsOf(d()) - 2)  # 階段を置く階
		_pick("stairs")
		hint.text = r.message
		return
	if id != "wide":
		_remember(prev, mat - G.state.material, int(round(maka - G.state.maka)), prev_kinds)
	else:
		G.addLog(r.message)
	_after_change()

func _undo() -> void:
	if history.is_empty():
		return
	var h: Dictionary = history.pop_back()
	var r: Dictionary = G.coreOp("undoRooms", [dungeon_id, h.rooms, h.spent, h.get("money", 0), h.get("kinds", {})])
	hint.text = r.message
	_after_change(false)

# 階段まで来た人が、次の階へ進んだか・やめたわけ（階ごとに）
func _down_text(dn: Dictionary, sim: Dictionary) -> String:
	var out := ""
	var came := int(sim.visitors)  # この階まで来た人
	for f in sim.downs.size():
		var downs: Dictionary = sim.downs[f]
		var all := 0
		for k in downs:
			all += int(downs[k])
		var to := Core.floorName(dn, f + 1)
		if all == 0:
			return out + "・%s：[color=#f3c070]だれも階段を見つけていない[/color]\n" % to
		var why: Array = []
		for w in [["hurt", "けが"], ["tired", "つかれ"], ["dull", "つまらない"]]:
			if downs.get(w[0], 0):
				why.append("%s%d人" % [w[1], downs[w[0]]])
		if came > all:
			why.append("階段の前に帰った%d人" % (came - all))
		var go := int(downs.get("go", 0))
		out += "・%sへ：%d人のうち[b]%d人[/b]\n%s" % [to, came, go, "　[color=#c8b8a0]%s[/color]\n" % "・".join(why) if why else ""]
		if go == 0:
			return out
		came = go
	return out

# 拡大・縮小（step：+1 大きく、-1 小さく。at は方眼紙の上の点で、そこが動かないように）
func _zoom(step: int, at = null) -> void:
	var levels: Array = [fit_cell] + ZOOMS.filter(func(z): return z > fit_cell)
	var k := levels.find(grid.CELL)
	if k < 0:
		k = 0
	k = clampi(k + step, 0, levels.size() - 1)
	var anchor: Vector2 = at if at != null else (board.size / 2 - grid.position)
	var cell_pt := anchor / float(grid.CELL)
	_set_cell(levels[k], cell_pt, anchor + grid.position)

func _set_cell(c: int, cell_pt = null, screen = null) -> void:
	grid.CELL = c
	grid.size = Vector2(c * grid.cols, c * grid.rows)
	grid.custom_minimum_size = grid.size
	if cell_pt == null:
		grid.position = (board.size - grid.size) / 2.0
	else:
		grid.position = screen - cell_pt * c
	_pan(Vector2.ZERO)
	grid.queue_redraw()

func _pan(rel: Vector2) -> void:
	var p := grid.position + rel
	for ax in 2:
		if grid.size[ax] <= board.size[ax]:
			p[ax] = (board.size[ax] - grid.size[ax]) / 2.0
		else:
			p[ax] = clampf(p[ax], board.size[ax] - grid.size[ax], 0)
	grid.position = p

# 矢印キーでマスをえらび、Enter（またはスペース）で置く
func _key_cursor(k: InputEventKey) -> bool:
	var dirs := {KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1)}
	if dirs.has(k.keycode):
		grid.pad_step(dirs[k.keycode])
		_hover(grid.cursor)
		grid.queue_redraw()
		return true
	if (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE) and grid.cursor >= 0:
		_stroke_start()
		grid.changed = false
		_paint(grid.cursor, false)
		if grid.changed:
			_stroke_end()
		else:
			stroke = null
		return true
	return false

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if talk != null:
		return
	if sim_view != null:  # 見る画面が上にあるあいだは、方眼紙のキーを使わない
		if k != null and k.pressed and k.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			sim_view.closed.emit()
		return
	if k != null and k.pressed and _key_cursor(k):
		get_viewport().set_input_as_handled()
	elif k != null and k.pressed and k.keycode == KEY_Z and k.ctrl_pressed:
		_undo()
	elif k != null and k.pressed and k.keycode == KEY_ESCAPE:
		closed.emit()

func _after_change(watch := true) -> void:
	before = history[history.size() - 1].before if history.size() else null
	issues_stale = issues.size() > 0
	grid.focus = -1
	grid.marks = []
	_sync_lesson()
	_tools()
	_show_card()
	_refresh()
	_sync_mend()
	_watch_start(watch)
	changed.emit()

# ===== 直した直後の見こみ（因果の改善案 A-2、2027-01-01）=====
# 1回の直しの前と後の形を、同じ客に歩かせてくらべ、変わった数を 上の説明の札に出す。重いので、手が止まってから 1コマに1回ずつ歩かせる
const WATCH_WAIT := 0.35
const WATCH_RUNS := 20
const WATCH_GUESTS := 16
var watch := {}  # {was, now, text, a, b: 足した数, k: 何回目, wait, level, plain: 道だけの直し}

func _watch_start(on: bool) -> void:
	watch = {}
	if not on or history.is_empty() or step != "" or mend or not G.totalGarrison(d()) or not Core.chestGoods(d()):
		return
	var was: Array = history[-1].rooms
	var now: Array = Core.roomsOf(d()).duplicate()
	if was.size() != now.size() or not Core.roomStats(d()).ok or not Core.roomStats(G.shapeShop(d(), was)).ok:
		return
	var list := Core.roomChanges(was, now)
	if list.is_empty():  # ワナの種類だけ
		return
	var parts := list.filter(func(c): return c.part != "path")
	watch = {"was": was, "now": now, "text": "・".join((parts if parts.size() else list).slice(0, 2).map(func(c): return c.text)), "a": {}, "b": {}, "k": 0, "wait": WATCH_WAIT, "level": maxi(1, int(G.adventurerLevel(d()))), "plain": parts.is_empty()}

func _process(dt: float) -> void:
	if watch.is_empty() or stroke != null or grid.carry >= 0 or sim_view != null:
		return
	watch.wait -= dt
	if watch.wait > 0:
		return
	_watch_step()

func _watch_step() -> void:
	var side: String = "a" if watch.k % 2 == 0 else "b"
	var rooms: Array = watch.was if side == "a" else watch.now
	if not watch.has("in_" + side):
		watch["in_" + side] = G.simInput(G.shapeShop(d(), rooms), WATCH_GUESTS, watch.level, "")
	watch["in_" + side].seed = "watch%d" % (watch.k / 2)
	G.addScore(watch[side], rooms, Sim.run(watch["in_" + side]))
	watch.k += 1
	if watch.k >= WATCH_RUNS * 2:
		var w := watch
		watch = {}
		_watch_show(w)

func _watch_show(w: Dictionary) -> void:
	var a := G.closeScore(w.a)
	var b := G.closeScore(w.b)
	var diff := G.scoreDiff(w.a, w.b)
	if diff.is_empty() and w.plain:  # 少し掘っただけなら、いつもの説明のまま
		return
	var words: Array = diff.slice(0, 2).map(func(x): return "[color=%s]%s[/color]" % ["#7fd38a" if x.good else "#ef7a6a", G.scoreWords(x.id, a, b)])
	card_text.text = "[color=#f3dca0][b]%s[/b][/color]\n%s" % [UI.esc(w.text), "\n".join(words) if words.size() else "人の動きは、あまり変わらなさそう"]
	card_text.tooltip_text = "直す前と後の形を、同じ冒険者%d人に歩かせて くらべた見こみ。パーツを選ぶと、いつもの説明にもどる" % (WATCH_RUNS * WATCH_GUESTS)

func _hover(c: int) -> void:
	if lens == "flow":
		var way := _fork_text(c)
		legend.text = FLOW_LEGEND if way == "" else "[b]%s[/b]" % way.strip_edges()
	grid.bad = false
	if c < 0 or not forecast.has("comfort"):
		hint.text = MAP_KEY if d().kind != "ruin" else RUIN_KEY
		return
	var dn := d()
	var v: String = dn.rooms[c]
	var moving := tool == "move"
	var problem := ("" if grid.carry == c else Core.moveProblem(G.state, dungeon_id, grid.carry, c) if grid.carry >= 0 else "" if Core.canMove(dn, c) else "動かしたい物を 押してください。") if moving else Core.placeProblem(G.state, dungeon_id, c, tool, trap_kind if tool == "trap" else Core.TRAP_BASE)
	grid.bad = problem != "" and (not moving or grid.carry >= 0)
	var what := "かたい岩" if dn.rocks.has(c) or dn.rocks.has(float(c)) else ("土" if dn.kind != "ruin" else "壁") if v == "" else String(Core.roomParts[v].name)
	var st = forecast.comfort.stress[c]
	if v != "" and st != null and v != "entrance":
		what += "（%s・%s）" % ["明るい" if forecast.comfort.lit[c] else "暗い", "落ちつく" if st < 0.2 else "ふつう" if st < 0.5 else "ストレス大"]
	var talk = dn.rumors.get(str(c))
	if talk != null and Sim.RUMOR_BAD.has(talk[0]):
		what += "　うわさ：%s" % ("%d%%の広まり" % int(talk[1]) if talk[0] == v else "まだ%sがあると思われている" % Core.roomParts[talk[0]].name)
	what += _fork_text(c)
	var act := ("もとの所にもどす" if grid.carry == c else "ここへ動かす" if grid.carry >= 0 else "持ち上げる") if moving else "けす" if tool == "" else ("掘る（ただ）" if Core.freeDigs(G.state, dn) > 0 else "掘る（%d魔貨）" % Core.DIG_COST) if tool == "path" and v == "" else "%sを置く" % Core.roomParts[tool].name if tool != "path" else "床にもどす"
	hint.text = what + ("" if v == tool and tool != "trap" else "　→　押すと、" + act if problem == "" else "　→　" + problem)

# パッドで手を止めたとき、マスのそばに出すキーの説明（いま押せることだけ）
func _pad_keys() -> Array:
	var c: int = grid.cursor
	if c < 0 or sim_view != null:
		return []
	var v: String = d().rooms[c]
	var out := []
	if tool == "move":
		if grid.carry == c:
			out.append(["A", "もとにもどす"])
		elif grid.carry >= 0:
			if Core.moveProblem(G.state, dungeon_id, grid.carry, c) == "":
				out.append(["A", "ここへ動かす"])
		elif Core.canMove(d(), c):
			out.append(["A", "持ち上げる"])
	elif (v != tool or tool == "trap") and Core.placeProblem(G.state, dungeon_id, c, tool, trap_kind if tool == "trap" else Core.TRAP_BASE) == "":
		out.append(["A", "けす" if tool == "" else "掘る" if tool == "path" and v == "" else "床にもどす" if tool == "path" else "置く"])
	if tool != "" and v != "" and grid.carry < 0 and Core.placeProblem(G.state, dungeon_id, c, "") == "":
		out.append(["X", "けす"])
	return out

# ===== 予想 =====
const TRAP_TOOLS := ["trap", "pit", "backtrap"]
# 「ワナ」のページは、ワナを知っているか、置いてあるときだけ
func _trap_text_wanted() -> bool:
	return tool in TRAP_TOOLS or Core.partKnown(G.state, "trap") or d().rooms.any(func(v): return v in TRAP_TOOLS)

func _refresh() -> void:
	var dn := d()
	grid.rooms = dn.rooms
	grid.trap_kinds = Core.trapKindsOf(dn)
	grid.rumors = dn.rumors
	var comfort := Core.roomComfort(dn)
	grid.comfort = comfort
	var area := Core.roomArea(dn)
	grid.links = Sim.teamLinks({"rooms": dn.rooms, "cols": area.cols, "rows": area.rows})
	grid.posts = Core.postMonsters(dn)
	grid.flow = {}
	grid.forks = {}
	grid.lost_at = {}
	grid.issues = issues
	grid.issues_stale = issues_stale
	grid.queue_redraw()
	forecast = {"comfort": comfort}
	title.text = dn.name if Core.floorsOf(dn) > 1 else "%sの中を作る（%s・%s）" % [dn.name, Core.dungeonKinds[dn.kind].name, Core.dungeonSizes[Core.js_str(dn.size)].name]
	grid.rocks = dn.rocks
	_sync_floor()
	undo_btn.disabled = history.is_empty()
	var stats := Core.roomStats(dn)
	var can_walk := G.canGhostWalk(dn)
	trial_btn.disabled = not can_walk or step != ""
	trial_btn.tooltip_text = "魔物のいない ダンジョンを、ふつうの人が %d人歩きます。どこを通るか見てみよう" % TRIAL_WALKERS if can_walk else "入口を置いて、道を掘ると見られます"
	_sync_pdca()
	pages = {"found": _found_text()}
	if _trap_text_wanted():
		pages.trap = (_trap_kind_text(dn) + "\n" if tool == "trap" else "") + _trap_rate_text(dn)
	if not stats.ok:
		move_box.text = ""
		var base_text: String
		base_text = "[color=#f3dca0][b]まだ営業できません[/b][/color]\n%s\n" % stats.problem
		# まだ何も掘っていないときは、一本道のおてほんをすぐ置ける（rooms-view.js の roomsStart）
		if dn.kind != "ruin" and not dn.rooms.any(func(c): return Core.truthy(c)):
			var dig := maxi(0, Core.digCount(Core.roomsOf(dn), Core.simpleRooms()) - Core.freeDigs(G.state, dn)) * Core.DIG_COST
			var price := "素材%s・%d魔貨" % [Core.js_str(Core.SIMPLE_TEMPLATE_COST), dig]
			var can: bool = G.state.material >= Core.SIMPLE_TEMPLATE_COST and G.state.maka >= dig and not Core.truthy(G.state.outcome) and G.state.settlement == null
			base_text += "\n%s\n%s\n" % [BEGINNER_TIP, ("[url=simple][color=#f3dca0][b]▶ 一本道のおてほんを置く（%s）[/b][/color][/url]" if can else "[color=#8a7d9a]一本道のおてほんを置く（%s・足りません）[/color]") % price]
		else:
			base_text += _lead_text(dn, stats)
		pages.guess = base_text
		_show_page()
		return
	var ready: bool = G.totalGarrison(dn) > 0
	var f := G.forecastBattle(dn)
	forecast.result = f.sim
	if lens == "flow" and f.sim.adventurers.size():
		grid.flow = Sim.flow(f.sim)
		grid.flow_n = f.sim.adventurers.size()
		grid.forks = f.sim.forks
		grid.lost_at = f.sim.lostAt
	var m: Dictionary = Sim.mood(f.sim.counts)
	var rating := Core.roomRating(dn)
	var danger := Core.roomDanger(dn)
	var vis: int = maxi(1, int(f.sim.visitors))
	var kill_pct := int(Sim.js_round(float(f.sim.counts.defeated) * 100.0 / vis))
	var guard_pr: float = Core.deptEffect(G.state, "pr").guard
	var m_rev := Core.monthReviews(f.sim.counts, int(f.sim.treasureTaken), guard_pr, str(dn.id), int(G.state.turn), int(f.sim.get("earlyFled", 0)) + int(f.sim.get("sour", 0)), int(f.sim.stall.gouged), int(f.sim.stall.kind) * Core.STALL_TALK)
	var after_star := Core.reviewPreview(dn, m_rev)
	var est_vis := mini(Core.visitorCap(dn, G.capUp(dn)), int(Sim.js_round(G.dungeonDemand(dn.x, dn.y, dn.terrain, Core.chestLure(dn), float(dn.rating), G.cityAccess(dn.x, dn.y)) * float(rating.visitorFactor) * float(danger.visitorFactor) * Core.sizePull(dn) * Core.awarenessFactor(dn))))
	forecast.summary = {"score": m.score, "stars": rating.score, "defeated": f.sim.counts.defeated, "stressed": f.sim.counts.stressed, "star": after_star, "kill_pct": kill_pct, "curve": Sim.hpCurve(f.sim)}
	hp_line.show_curve(forecast.summary.curve, before.curve if before != null and before.has("curve") else {}, _hp_note(forecast.summary.curve, f.sim))
	# 「することは1つだけ」言う：最初の15分はミルカの案内、そのあとは次の一手
	var onboarding: bool = not dn.opened and int(dn.operatingMonths) == 0 and G.state.dungeons.size() == 1
	var milca: bool = onboarding and not tried
	if milca:
		move_box.text = "[color=#f3dca0][b]ミルカ[/b][/color]\n[font_size=16][b]%s[/b][/font_size]" % ("「シミュレーション」で、人の動きを 見てみましょう" if treasure_moved else "宝を、奥に 置いてみましょう")
	else:
		var next: String = G.nextMove(dn).title
		move_box.text = "[color=#f3dca0][b]次の一手[/b][/color]%s[font_size=%d][b]%s[/b][/font_size]" % (["\n", 16, UI.esc(next)] if next.length() <= 19 else ["　", 15, UI.esc(next)])  # 長いときは、見出しのとなりから
	# 予想（1項目1行。行の順はいつも同じ。直して変わった数だけ、前の数をそえる）
	var old: Dictionary = before if before != null and before.has("star") else {}
	var text := "・倒す割合：[b]%d%%[/b]%s（%s）\n" % [kill_pct, _was("%d%%" % int(old.kill_pct)) if old.size() and int(old.kill_pct) != kill_pct else "", m.label]
	text += "・口コミ：%s[b]%.1f[/b]%s\n" % [UI.star_bb(), after_star, _was("%.1f" % float(old.star)) if old.size() and "%.1f" % float(old.star) != "%.1f" % after_star else ""]
	text += "・来る人：約[b]%d人[/b]／月（Lv%s）\n" % [maxi(1, est_vis), Core.js_str(f.level)]
	text += _wish_text(f.sim)
	text += _down_text(dn, f.sim)
	text += _rumor_text(dn)
	var said: bool = not milca and (not G.totalGarrison(dn) or not Core.chestGoods(dn) or not Core.roomStats(dn).ok)  # 「次の一手」が同じことを言っている
	if f.warning != "" and not said:
		text += "[color=#f3c070]%s[/color]\n" % UI.esc(f.warning)
	pages.guess = text
	pages.chain = _chain_text(f.sim, false) + _chain_text(f.sim, true)
	text = "%s　%s点　来る人×%.2f\n" % [UI.stars_bb(int(rating.stars), 18), Core.js_str(rating.score), float(rating.visitorFactor)]
	for part in rating.parts:
		text += _meter(part.label, part.points, part.max)
	var tips: Array = rating.tips.filter(func(t): return not _locked_words(t))
	text += ("[color=#c8b8a0]%s。[/color]\n" % UI.esc("。".join(tips.slice(0, 2)))) if tips.size() else "[color=#7fd38a]すばらしい形！[/color]\n"
	pages.shape = text
	text = "[b]%s[/b]（%s点）\n" % [danger.label, Core.js_str(danger.score)]
	for part in danger.parts:
		text += _meter(part.label, part.points, part.max)
	var ways := Core.wayText(f.sim.wayWhy)
	if ways != "":
		text += "\n・分かれ道：%s\n" % ways
	if int(f.sim.lost) > 0:
		text += "・帰りに迷う人：[b]%d%%[/b]（人の流れの「？」）\n" % roundi(float(f.sim.lost) * 100 / vis)
	pages.danger = text
	pages.comfort = _comfort_text(dn, stats) + _lead_text(dn, stats)
	pages.taste = _types_text(f.sim) if ready else "魔物を置くと、冒険者の好みが 分かります。"
	_show_page()

static func _was(t: String) -> String:
	return "[color=#b9aacd]（前 %s）[/color]" % t

func _open_page(id: String) -> void:
	page = id
	page_btns[id].modulate = Color.WHITE
	page_back = id if id != "trap" else page_back
	_show_page()

# いまのページを出す。同じページの文を書きかえるときは、見ていた所から動かさない
var _page_shown := ""
func _show_page() -> void:
	for id in PAGE_FROM:
		if _page_wait(id):
			pages.erase(id)
	if not pages.has(page):
		page = "guess"
	for id in page_btns:
		page_btns[id].set_pressed_no_signal(id == page)
	_place_info()
	var text: String = str(pages[page]).strip_edges()
	if info.text == text:
		return
	var at := info.get_v_scroll_bar().value if _page_shown == page else 0.0
	_page_shown = page
	info.text = text
	info.get_v_scroll_bar().set_deferred("value", at)

# 「気づき」のページ：シミュレーションのあとの、気づいた所と 歩いた人の気持ち
func _found_text() -> String:
	if not tried:
		return "「シミュレーション」で 人を歩かせると、\n気づいた所が ここに出ます。"
	return _issues_text() if issues.size() else "[color=#7fd38a]動きに、こまった所はありません！[/color]\n\n" + _mood_text()

# 目当てがかなう見こみ（好みごと。来ない好みは出さない）
static func _wish_text(sim: Dictionary) -> String:
	var parts: Array = []
	for t in sim.wishes:
		var w: Array = sim.wishes[t]
		if int(w[0]) > 0:
			var pct := roundi(float(w[1]) * 100 / w[0])
			parts.append("%s[color=%s][b]%d%%[/b][/color]" % [{"treasure": "宝探し", "fighter": "腕だめし", "explorer": "探検"}[t], "#7fd38a" if pct >= 60 else "#ffd35a" if pct >= G.WISH_LOW * 100 else "#ef7a6a", pct])
	return "・目当てがかなう人\n　" + "　".join(parts) + "\n" if parts.size() else ""

# 街に場所を知られた しかけ（1つもなければ出さない）
# 分かれ道の口を指したとき：その道をえらんだ人の割合（好みごと）
func _fork_text(c: int) -> String:
	var sim: Dictionary = forecast.get("result", {})
	for key in sim.get("forks", {}):
		if int(String(key).get_slice("-", 1)) == c:
			var e: Dictionary = sim.forks[key]
			return "　この道へ：" + "・".join(Sim.TYPE_IDS.filter(func(t): return e.has(t)).map(func(t): return "%s%d%%" % [Sim.TYPES[t].name, roundi(float(e[t][0]) * 100 / e[t][1])]))
	return ""

static func _rumor_text(dn: Dictionary) -> String:
	var r := G.rumorState(dn)
	var out := ""
	if r.known.size():
		out += "・知られたしかけ：[color=#ff8a7a][b]%dこ中%dこ[/b][/color]（目の印）\n" % [r.all, r.known.size()]
	if r.old:
		out += "・古いうわさ：[color=#7fd38a][b]%dか所[/b][/color]（信じた人が油断）\n" % r.old
	return out

# 右の欄の下半分：見出しのボタンと、いまのページ。掘る案内（lesson・mend）のあいだは しまう
func _place_info() -> void:
	var on := step == "" and not mend
	var stats := Core.roomStats(d())
	var guess: bool = page == "guess" and stats.ok
	hp_line.visible = on and guess and G.totalGarrison(d()) > 0
	move_box.visible = on and guess
	info.visible = on
	for id in page_btns:
		page_btns[id].visible = on and pages.has(id)
	info.position.y = PAGE_TOP if not guess else 524.0 if hp_line.visible else 386.0
	info.size.y = 694 - info.position.y

# 体力の線の右上の一言：帰りついたときの体力と、行き・帰りで倒れる人
static func _hp_note(c: Dictionary, sim: Dictionary) -> String:
	var n := maxi(1, int(c.n))
	var alive := maxi(1, n - int(c.fallsIn) - int(c.fallsHome))
	var left := float(c.avg[c.avg.size() - 1]) * n / alive  # 生きて帰った人の平均
	return "帰るとき%d%%　倒れる 行き%d%%・帰り%d%%" % [roundi(left * 100), roundi(c.fallsIn * 100.0 / n), roundi(c.fallsHome * 100.0 / n)]

# 連携：いまの置き方で、予想の客のうち何人に決まるか。決まっていないもの（todo）は、その下に作り方
func _chain_text(sim: Dictionary, todo: bool) -> String:
	var n := maxi(1, int(sim.visitors))
	var text := "\n[color=#f3dca0][b]連携[/b][/color]　[color=#c8b8a0]6歩いないに 続けて会わせると決まる[/color]\n"
	if todo:
		text = "\n[color=#f3dca0][b]まだ決まっていない連携[/b][/color]\n"
	var some := false
	for k in Sim.CHAIN_IDS:
		var pct := int(Sim.js_round(float(sim.chains[k]) * 100.0 / n))
		var c: Dictionary = Core.CHAIN_INFO[k]
		if pct > 0:
			if todo:
				continue
			some = true
			text += "・[b]%s[/b] [color=#7fd38a][b]%d%%[/b][/color]　%s。%s\n" % [c.name, pct, c.how, c.effect]
		elif todo and (k != "stagger" or Core.partKnown(G.state, "trap")):
			some = true
			text += "[color=#8a7d9a]・%s　%s[/color]\n" % [c.name, c.how]
	if not some:
		text = ""
	if not todo and int(sim.againstWind) > 0:
		text += "[color=#ef7a6a][b]帰り道がない！[/b] %d%%の人が 風や扉に さからって帰り、口コミが下がる。ぐるっと回れる 道にしよう[/color]\n" % int(Sim.js_round(float(sim.againstWind) * 100.0 / n))
	return text

# ワナ・落とし穴の作動率（見ぬかれなかったとき、n回に1回うごく）。知っているパーツか、置いてあるときだけ出す
func _trap_rate_text(dn: Dictionary) -> String:
	var st := Core.roomStats(dn)
	var text := ""
	for part in Core.TRAP_RATE_PARTS:
		var placed: int = st.traps + st.backtraps if part == "trap" else st.pits
		if not Core.partKnown(G.state, part) and placed == 0:
			continue
		var now := int(dn.trapRate[part])
		var opts: Array = []
		for n in Core.TRAP_RATES:
			var label := "毎回" if n == 1 else "1/%d" % n
			opts.append("[color=#ffd98a][b]［%s］[/b][/color]" % label if n == now else "[url=rate:%s:%d][color=#b9aacd]%s[/color][/url]" % [part, n, label])
		text += "%s（%d個）　%s\n" % [Core.roomParts[part].name, placed, "　".join(opts)]
	if tool != "trap" and (Core.partKnown(G.state, "trap") or st.traps > 0):
		text += "\n" + _trap_kind_text(dn)
	if text != "":
		text = "[color=#f3dca0][b]ワナの作動率[/b][/color]　[color=#c8b8a0]見ぬかれなかったとき、動く割合（1/5＝5回に1回）。低いほど やさしい[/color]\n" + text
	return text

# 置くワナの種類（えらぶとワナを持つ。置いたワナの上に置くと種類だけ かわる）
func _trap_kind_text(dn: Dictionary) -> String:
	var count := {}
	var kinds := Core.trapKindsOf(dn)
	for i in dn.rooms.size():
		if dn.rooms[i] == "trap":
			var k: String = kinds.get(str(i), Core.TRAP_BASE)
			count[k] = int(count.get(k, 0)) + 1
	var opts: Array = []
	for k in Core.TRAP_KIND_IDS:
		var label := "%s%s%s" % [UI.icon_bb(UI.ICON_TRAPS[k], 22, false), Core.TRAP_KINDS[k].name, "%d" % count[k] if count.has(k) else ""]
		if not Core.trapKindOpen(G.state, k):
			label += "（探索）" if Core.TRAP_KINDS[k].has("find") else "（資格）"
		opts.append("[color=#ffd98a][b]［%s］[/b][/color]" % label if k == trap_kind else "[url=tkind:%s][color=#b9aacd]%s[/color][/url]" % [k, label])
	var rows := ""  # 1行に2つずつ（名前が行をまたがないように）
	for n in opts.size():
		rows += str(opts[n]) + ("" if n == opts.size() - 1 else "\n" if n % 2 else "　")
	return "[color=#f3dca0][b]ワナの種類[/b][/color]\n%s\n[color=#c8b8a0]%s。置いたワナの上に 置くと種類だけ 変わる（素材なし）[/color]\n%s" % [rows, Core.TRAP_KINDS[trap_kind].hint, "" if Core.trapKindOpen(G.state, trap_kind) else "[color=#ef7a6a]%s置ける[/color]\n" % Core.trapKindWhy(trap_kind)]

# シミュレーションで気づいた所。押すとそのマスに印をつけ、直すのに向いたパーツを持つ
func _issues_text() -> String:
	if issues.is_empty():
		return ""
	var text := "[color=#c8b8a0]%s[/color]\n" % ("形を変えたので、前の結果です。もう一度「シミュレーション」で確認" if issues_stale else "押すと その場所へ")
	for i in issues.size():
		var info2 := _issue_info(issues[i])
		text += "[url=%d][color=#%s]%d.[/color] %s[/url]\n[color=#c8b8a0]　%s[/color]\n" % [i, GridView.ISSUE_COLORS.get(issues[i].kind, Color.WHITE).to_html(false), i + 1, UI.esc(info2.title), UI.esc(info2.hint)]
	return text + "\n" + _mood_text()

# 歩いた人の気持ち：シミュレーションの吹き出しが、10人中何人に出たか（うれしい・いや を1行ずつ）
func _mood_text() -> String:
	if moods.is_empty() or issues_stale:
		return ""
	var text := "[color=#f3dca0][b]歩いた人の気持ち[/b][/color]　[color=#c8b8a0]%d人中の人数[/color]\n" % TRIAL_WALKERS
	for good in [true, false]:
		var parts: Array = []
		for id in Core.MOODS:
			if Core.MOODS[id].good == good and moods.has(id):
				parts.append("[img=26x26]res://art/mood_%s.png[/img]%s[b]%d[/b]" % [id, Core.MOODS[id].name, moods[id]])
		if parts.size():
			text += "　".join(parts) + "\n"
	return text + "\n"

func _issue_clicked(meta) -> void:
	if str(meta).begins_with("tip:"):  # アイコンの説明（押しても何もしない）
		return
	if str(meta) == "simple":
		_command("simple")
		return
	if str(meta).begins_with("tkind:"):
		var k := str(meta).substr(6)
		if Core.TRAP_KINDS.has(k):
			trap_kind = k
			if Core.partUnlocked(G.state, "trap"):
				_pick("trap")
			_refresh()
		return
	if str(meta).begins_with("rate:"):
		var bits := str(meta).split(":")
		if Core.setTrapRate(G.state, dungeon_id, bits[1], int(bits[2])):
			issues_stale = issues.size() > 0
			_refresh()
			changed.emit()
		return
	var k := int(str(meta))
	if k < 0 or k >= issues.size():
		return
	var it: Dictionary = issues[k]
	var info2 := _issue_info(it)
	show_spot(int(it.cell), info2.tool, info2.hint)

# そのマスへ飛び、向いたパーツを持って、言葉を出す（気づいた所・店の詳細の「場所を見る」）
func show_spot(cell: int, part, text: String, cells: Array = []) -> void:
	grid.focus = cell
	grid.marks = cells
	if cell >= 0:
		show_floor(cell / Core.GRID_CELLS)
		grid.focus = cell
	grid.position = board.size / 2 - grid.center(cell)  # 拡大しているときは、そのマスをまん中に
	_pan(Vector2.ZERO)
	if part != null and part != "" and _open(part):
		_pick(part)
	hint.text = text
	grid.queue_redraw()

const BEGINNER_TIP := "①入口を置く\n②奥まで 道を掘る\n③宝箱と 魔物の巣を置く\n④いちばん奥に ボスを置く\n\n公開してすぐは、Lv1の 初心者が来ます。"

# 大きさと、作り方ごとの説明（rooms-view.js の roomsLead）
func _lead_text(dn: Dictionary, stats: Dictionary) -> String:
	var tricks := []
	for id in ["secret", "pit", "key", "guard"]:
		if _open(id):
			tricks.append(Core.roomParts[id].name)
	var common := "冒険者は 入口から流れこみ、まだ見ていない所と 宝箱を目ざして 歩きます。%sぐるっと回れる道（バイパス）・たくさんの宝箱%sは 形の評価が上がり、長すぎる通路や 広すぎる部屋は 下がります。" % ["%sで、冒険者の歩き方を 変えられます。" % "・".join(tricks) if tricks.size() else "", "・明るい道" if _open("torch") else ""]
	var lead := ""
	if dn.kind == "ruin":
		lead = "廃墟は壁が こわせないので、新しく掘ることは できません。床の上のパーツだけ 置きかえられます。" + common
	elif dn.kind == "castle":
		lead = "魔王城は、最後のダンジョンです。岩がなく、いちばん広く、中はぜんぶ明るいので、好きな形に組めます。いちばん強い冒険者が来ます。ヴェルは2回まで 立ち上がるので、1か月に3人に 負かされないように、研究で強い魔物を そろえよう。" + common
	elif dn.kind == "tower":
		lead = "塔は岩がなく、好きな形に組めます。中はぜんぶ明るく、豪華なので 冒険者が 見て回るのを 楽しみます。入口から ボスの部屋まで つなげて、宝箱も置こう（ドラッグで まとめて作れる）。" + common
	else:
		lead = "洞くつは暗いので、%s灰色のかたい岩は 掘れないので、よけて「掘る」で道を作ろう。1マス幅は通路、広く掘れば部屋になる（ドラッグで まとめて掘れる）。入口から ボスの部屋まで つなげて、宝箱も置こう。%s" % ["たいまつで明るくしよう。" if _open("torch") else "暗いと冒険者は ストレスを 感じます。", common]
	var area := Core.roomArea(dn)
	return "\n[color=#9d90b4]大きさ「%s」%s×%sマス。広げると 右と下に増えます。素材 %s\n%s[/color]\n" % [Core.dungeonSizes[Core.js_str(dn.size)].name, Core.js_str(area.cols), Core.js_str(area.rows), Core.js_str(G.state.material), lead]

static func _meter(label: String, points, mx) -> String:
	var n := int(round(10.0 * float(points) / maxf(1, float(mx))))
	return "%s　[color=#e0b84a]%s[/color][color=#4a3a52]%s[/color]　%s/%s\n" % [label, "■".repeat(n), "■".repeat(10 - n), Core.js_str(points), Core.js_str(mx)]

# まだ使えないパーツの名前が入った言葉は出さない（roomsLockedWords）
func _locked_words(text: String) -> bool:
	for id in Core.roomParts:
		if not Core.partUnlocked(G.state, id) and text.contains(Core.roomParts[id].name):
			return true
	return false

# お客さんの好み：タイプごとに満足して帰った割合（roomsTypesHTML）
func _types_text(sim: Dictionary) -> String:
	var theme: Dictionary = Core.monthTheme(G.state)
	var text := "\n[color=#f3dca0][b]冒険者の好み[/b][/color]（満足して帰った割合）\n"
	for t in Sim.TYPE_IDS:
		var c: Dictionary = sim.byType[t]
		var total := 0
		for k in Sim.OUTCOMES:
			total += int(c[k])
		var pct := int(Sim.js_round(float(c.satisfied) / total * 100)) if total else 0
		var n := int(round(pct / 10.0))
		text += "%s%s　[color=#7fd38a]%s[/color][color=#4a3a52]%s[/color]　%s\n" % ["★" if theme.id == t else "", UI.icon_bb(UI.ICON_TYPES.get(t, ""), 18) + Sim.TYPES[t].name, "■".repeat(n), "■".repeat(10 - n), "%d%%" % pct if total else "―"]
	text += "[color=#c8b8a0]%s[/color]\n" % ("今月のお題「%s」：%s。" % [theme.name, theme.hint] if Core.truthy(theme.get("mix")) else "宝探し＝宝箱と中身、腕だめし＝魔物の巣、探検ずき＝広い道とバイパス（行き止まりが大きらい）が好き。")
	text += _jobs_text(sim)
	return text

# 来る冒険者の職業（Lvが上がるほど職業の人がふえる）。来た人の割合と、満足して帰った割合
const JOB_HINTS := {"warrior": "体力と力が高い。スライムが苦手", "mage": "暗い所も見え、ゴーストに強い。コウモリが苦手", "priest": "ピンチで回復、ゾンビ・ゴーストに強い。大グモが苦手", "thief": "ワナ・ミミック・隠し扉を見ぬく、鍵の扉をあける。ガーゴイルが苦手"}
func _jobs_text(sim: Dictionary) -> String:
	var by: Dictionary = sim.get("byJob", {})
	var all := 0
	var rows: Array = []
	for j in Sim.JOB_IDS:
		var c: Dictionary = by.get(j, {})
		var n := 0
		for k in Sim.OUTCOMES:
			n += int(c.get(k, 0))
		all += n
		rows.append([j, n, int(c.get("satisfied", 0))])
	if all == 0:
		return ""
	var text := "[color=#f3dca0][b]来る職業[/b][/color]（来た人の割合・満足した割合）\n"
	for r in rows:
		if r[1] == 0:
			continue
		text += "%s　%d%%・満足%d%%%s\n" % [Sim.JOBS[r[0]].name, int(Sim.js_round(r[1] * 100.0 / all)), int(Sim.js_round(r[2] * 100.0 / r[1])), "　[color=#c8b8a0]%s[/color]" % JOB_HINTS[r[0]] if JOB_HINTS.has(r[0]) else ""]
	return text

# 住みごこちチェック（roomsComfortHTML）
func _comfort_text(dn: Dictionary, stats: Dictionary) -> String:
	var fc: Dictionary = Core.roomComfort(dn).factors
	var rows := [
		[float(fc.wide) / fc.thin >= 0.3 if fc.thin else false, "広い通路（2マス幅）", "%s/%sマス" % [Core.js_str(fc.wide), Core.js_str(fc.thin)] if fc.thin else "―"],
		[not fc.cramped, "せまい所", "%sマス" % Core.js_str(fc.cramped)],
		[fc.corners <= 4, "死角（細道のまがり角）", "%sマス" % Core.js_str(fc.corners)],
		[stats.dark <= stats.cells * 0.3, "くらいマス", "%sマス" % Core.js_str(stats.dark)],
		[fc.noisy <= 6, "うるさい所（魔物の近く）", "%sマス" % Core.js_str(fc.noisy)],
		[fc.calm > 0, "やすらぐ所（泉・かざりの近く）", "%sマス" % Core.js_str(fc.calm)],
		[stats.benches + stats.decors + stats.signs > 0, "休けい所・かざり・道しるべ", "%s・%s・%s" % [Core.js_str(stats.benches), Core.js_str(stats.decors), Core.js_str(stats.signs)]],
	]
	var text := "\n[color=#f3dca0][b]住みごこちチェック[/b][/color]\n"
	for r in rows:
		text += "%s %s　%s\n" % [UI.icon_bb("check_ok" if r[0] else "check_warn", 18), r[1], r[2]]
	return text + "[color=#c8b8a0]%sの所を直すと、ストレスで 帰る人が減ります。「いごこち」で方眼紙の色を見よう。[/color]\n" % UI.icon_bb("check_warn", 16)

static func _cmp(name: String, diff, up_good: bool) -> String:
	if diff == 0:
		return "%s　変わらない\n" % name
	var good: bool = (diff > 0) == up_good
	return "%s　[color=%s]%s%s[/color]\n" % [name, "#7fd38a" if good else "#ef7a6a", "▲" if diff > 0 else "▼", Core.js_str(absf(diff))]

func _sync_pdca() -> void:
	var stage := 1 if sim_view != null else (3 if issues_stale else 2) if tried else 0
	for i in pdca_labels.size():
		var l: Label = pdca_labels[i]
		l.add_theme_color_override("font_color", UI.GOLD if i == stage else Color("#8fbf8a") if i < stage else UI.MUTED)
		l.text = PDCA[i]
		l.add_theme_color_override("font_outline_color", Color("#6a4a10"))
		l.add_theme_constant_override("outline_size", 4 if i == stage else 0)
	trial_btn.text = "もう一度シミュレーション" if tried else ("★ " if treasure_moved else "") + TRIAL_NAME
	trial_btn.modulate = Color(1.18, 1.12, 0.85) if (treasure_moved and not tried) else Color.WHITE

# 魔物なしで、ふつうの人の動きだけを見る（G.ghostWalk）。掘りかけの形でも見られる。見るのは巡回観察と同じ画面で、3Dから始まる
func _trial() -> void:
	var dn := d()
	if sim_view != null or not G.canGhostWalk(dn):
		return
	var sim := G.ghostWalk(dn, TRIAL_WALKERS, trial_round)
	trial_round += 1
	var input := G.patrolInput(dn, {}, Sim.sample(sim, TRIAL_WALKERS))
	input.garrison = {}
	input.bossName = null
	pending_issues = G.roomIssues(sim, dn)
	issues = []
	grid.issues = []
	grid.focus = -1
	G.state.tutorial.rooms = true
	var p := PatrolView.new()
	p.input = input
	p.ghost = true
	p.title = TRIAL_NAME
	p.size = size
	p.closed.connect(func():
		sim_view.queue_free()
		sim_view = null
		add_to_group("pad_own_keys")
		_trial_done())
	sim_view = p
	remove_from_group("pad_own_keys")
	_sync_pdca()
	add_child(p)
	moods = PatrolCore.moodCounts(p.plan)

# 見る画面をとじたら、課題の札を立てる
func _trial_done() -> void:
	tried = true
	issues = pending_issues
	issues_stale = false
	grid.issues = issues
	grid.issues_stale = false
	page = "found"
	_page_shown = ""
	_refresh()
	_sync_lens()
	_sync_pdca()
	hint.text = "気づいた所に 番号の札を 立てました。右の文を押すと、その場所へ飛びます。" if issues.size() else "動きに、こまった所はありません。"
	grid.queue_redraw()
	# はじめて札が立ったときに、その場で直し方を話す（前は15か月目すぎの会話で、おそすぎた）
	if issues.size() and G.state.introSeen and not G.state.talksSeen.has("improve"):
		_say("improve")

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
		"fell":
			if it.ok:
				return {"title": "ここで倒れた人：%s" % of, "hint": "倒れる人は1割くらいが いちばん。このままでいい", "tool": null}
			if G.nearEntrance(d(), int(it.cell)):
				return {"title": "ここで倒れた人：%s" % of, "hint": "入口の近くで倒しすぎ → 魔物を奥へ", "tool": "move"}
			return {"title": "ここで倒れた人：%s" % of, "hint": "倒しすぎ。口コミが下がる → 魔物を減らす", "tool": null}
		"empty":
			var p := ["move", "入口の近くで魔物におそわれて逃げた → 魔物を奥へ" if G.nearEntrance(d(), int(it.cell)) else "魔物に負けそうで逃げた → 魔物を減らすか、奥へ"]
			if top == "stressed":
				p = _pick_opt([["torch", "つかれて帰った → たいまつで明るくする"], ["path", "つかれて帰った → 道を2マス幅に広げる"]])
			elif top != "pinch":
				p = _pick_opt([["sign", "宝を見つける前に帰った → 道しるべで教える"], ["treasure", "宝を見つける前に帰った → とちゅうに宝箱を"]])
			return {"title": "宝を取らずに 引き返した人：%s" % of, "hint": p[1], "tool": p[0]}
		"grabbed":
			if G.chestShallow(d()):
				return {"title": "宝だけ取って 引き返した人：%s" % of, "hint": "宝が手前 → 奥に動かすと、ヴィータが増える見込み", "tool": "move"}
			return {"title": "宝だけ取って 引き返した人：%s" % of, "hint": "この先にも宝や部屋があると、もっと奥へ来る", "tool": "treasure"}
		"lost":
			return {"title": "ここで道に迷った人：%s" % of, "hint": "迷うほどヴィータは増える。つかれて帰る人が多ければ、道しるべを", "tool": null}
		"defeated":
			if by == "ワナ":
				return {"title": "%sが、ここで倒れた（ワナ）" % of, "hint": "倒しすぎ。ワナを減らすか、奥に移そう。", "tool": null}
			var p := _pick_opt([["spring", "倒しすぎ。手前に回復の泉や 休けい所を置くか、魔物を減らそう。"], [null, "倒しすぎ。魔物の数を減らすか、ボスを奥に置こう。"]])
			return {"title": "%sが、ここで倒れた（%s）" % [of, by], "hint": p[1], "tool": p[0]}
		"stressed":
			var opts := [["torch", "ここは暗くて こわいみたい。たいまつで明るくしよう。"]] if dark else []
			opts += [["bench", "細い道を 2マス幅にするか、休けい所やかざりを 近くに置こう。"], ["torch", "細い道を 2マス幅にするか、たいまつで明るくしよう。"], ["path", "細い道が続いて つかれたみたい。床を2マス幅に広げて、部屋を作ろう。"]]
			var p := _pick_opt(opts)
			return {"title": "%sが、ここでストレスで帰った" % of, "hint": p[1], "tool": p[0]}
		"bored":
			return {"title": "%sが、ここで「ものたりない」と帰った" % of, "hint": "この先に見どころを。宝箱・魔物の 巣・新しい 部屋を足そう。" if _open("lair") else "この先に見どころを。宝箱や新しい 部屋を足そう。", "tool": "treasure"}
		"deadEnd":
			var p := _pick_opt([["sign", "道しるべを置くか、ぐるっと回れる道に つなげよう。"], ["path", "行き止まりの先を、ほかの道とつなげて ぐるっと 回れるようにしよう。"]])
			return {"title": "%sが、行き止まりでがっかり" % of, "hint": p[1], "tool": p[0]}
		"trap":
			return {"title": "%sが、ワナにかかった" % of, "hint": "ワナはドキドキするけど、多いとストレス。ちょうどよい数に。", "tool": null}
		"guarded":
			return {"title": "ボスが守っている宝箱（ボスに勝つ人だけのもの）", "hint": "ボスの部屋の中や 向こうの宝箱は、ボスに勝つ人しか 取れません。宝箱を ボスの手前に 移すか、べつの道から 行けるようにしよう。", "tool": "treasure"}
		"lonelyChest":
			var pc := _pick_opt([["sign", "この宝箱まで、だれも来なかった。道しるべで 場所を教えるか、通り道の近くに移そう。"], ["treasure", "この宝箱まで、だれも来なかった。通り道の近くに移そう。"]])
			return {"title": "この宝箱には、だれも来なかった", "hint": pc[1], "tool": pc[0]}
		"bossDown":
			var p := _pick_opt([["guard", "ボスの近くに 魔物の巣や 見張りを置くと、ボス戦に助けに来ます。"], ["boss", "ボスを入口から 遠い奥に置こう。魔物の数を 増やすのも手です。"]])
			return {"title": "ボスがたおされた（%s人に負けた）" % n, "hint": p[1], "tool": p[0]}
	var p := _pick_opt([["sign", "入口から遠いか、行き止まりの先。道しるべや 宝箱でさそおう。"], ["treasure", "入口から遠いか、行き止まりの先。宝箱を置いて さそおう。"]])
	return {"title": "%sマスに、だれも来なかった" % n, "hint": p[1], "tool": p[0]}
