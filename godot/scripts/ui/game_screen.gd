extends Control
# 経営の画面（index.html・game.js の render・management.js の renderManagement の書き写し）。
# 「上：状態と目標」「中央：地図」「下：次にやること＋コマンド」の3段。建設・研究・記録は地図の上の小窓、
# 施設をえらぶと右に詳細、月末の結果・両替所・素材のお店・できごとはまん中の小窓。
# 操作のあとは refresh()：作り直せる値をそろえ、画面を描き直し、セーブする（JS の render と同じ）。

signal to_title
signal restarted

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const MapView = preload("res://scripts/ui/map_view.gd")
const Rooms = preload("res://scripts/ui/rooms_editor.gd")
const Patrol = preload("res://scripts/ui/patrol_view.gd")
const Story = preload("res://scripts/story/story.gd")
const PathChoice = preload("res://scripts/ui/path_choice.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")
const Resume = preload("res://scripts/ui/resume.gd")
const AdminView = preload("res://scripts/ui/admin_view.gd")
const DeptsView = preload("res://scripts/ui/depts_view.gd")
const WorkshopView = preload("res://scripts/ui/workshop_view.gd")
const BooksView = preload("res://scripts/ui/books_view.gd")
const ScoreView = preload("res://scripts/ui/score_view.gd")
const RateChart = preload("res://scripts/ui/rate_chart.gd")

# 下のコマンド（HTML 版の commandBar と同じ順）
const COMMANDS := [["build", "建設"], ["market", "両替所"], ["sns", "魔導\n掲示板"], ["resources", "素材の\nお店"], ["people", "社員"], ["facilities", "店舗"], ["goals", "目標"], ["depts", "部署"], ["research", "研究"], ["log", "記録"], ["score", "成績表"]]
const STORE_MATERIAL_GUIDE := 106  # Math.round((48 + 26 + 18) * 1.15)
const MINE_MATERIAL_GUIDE := 46    # Math.round(42 * 1.1)

var map: Control
var status_box: Control
var goal_box: Control
var month_btn: Button
var guide_text: Label
var guide_btn: Button
var commands := {}
var drawer: Panel = null
var drawer_name := ""
var detail: Panel = null
var detail_scroll: ScrollContainer = null
var detail_key := ""
var detail_sig := 0  # いまの店の詳細を作ったときの状態の hash（同じなら作り直さない。作り直しは重い）
var modal: Control = null
var modal_scroll: ScrollContainer = null
var modal_key := ""
var sns_open := false  # 魔導掲示板の小窓（保存しない）
var report_detail := false  # 月の結果の「くわしい内訳」を開いているか（保存しない）
var monthly_choice_turn := -1  # 今月の「ミルカの判断」を選んだ月（保存しない）
var monthly_choice_msg := ""
var menu: Panel = null
var test_panel: Panel = null  # テスト用の操作（☰メニューの「テスト用」から。開発中の確かめ用）
var toast: Label
var toast_time := 0.0
var tip: Label
var overlay: Control = null  # 中を作る・巡回観察（全画面）
var talk_view: Control = null  # 会話（全画面の場面か、地図の下の案内）
var talk_id := ""
var view_sig := 0  # 小窓を作ったときの状態の hash（同じなら refresh で作り直さない）
var view: Control = null  # 社員と会社・部署・製作部・決算書・成績表（地図の上の大きな小窓）
var reports_seen := -1
var last_log := ""
# ダンジョンの詳細でえらんでいる物（ダンジョンごと）
var draft := {}
# 5: クリック安全（素材店・市場の確認と直前取消）
var shop_pick := 20
var last_material_buy := 0
var market_pending = null
# 10: 月末カウントアップ演出と1か月目ミルカ振り返り
var report_anim_month := -1
var m1_reflected := false

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = size
	add_child(bg)
	# 上の帯
	var top := UI.panel(self, Rect2(8, 8, 1264, 100), UI.panel_style(false))
	status_box = Control.new()
	status_box.position = Vector2(10, 8)
	top.add_child(status_box)
	goal_box = Control.new()
	goal_box.position = Vector2(10, 66)
	top.add_child(goal_box)
	month_btn = UI.set_icon(UI.primary(UI.button(top, "１か月進める", Rect2(1050, 12, 152, 48), _on_month, 18)), "btn_next_month", 28)
	var menu_btn := UI.set_icon(UI.button(top, "", Rect2(1210, 12, 44, 48), _toggle_menu, 22), "btn_menu", 34)
	menu_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_btn.tooltip_text = "メニュー"
	menu_btn.set_meta("pad_text", "☰")  # ゲームパッドのスタートボタン・B で押す所（pad.gd）
	# 地図
	map = MapView.new()
	map.position = Vector2(8, 118)
	map.size = Vector2(1264, 476)
	add_child(map)
	map.picked.connect(_on_pick)
	map.clicked_point.connect(_on_build_point)
	map.hovered_point.connect(_on_hover)
	var frame := Panel.new()
	frame.position = map.position
	frame.size = map.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0), UI.LINE, 2, 6))
	add_child(frame)
	for i in 3:
		var b := UI.set_icon(UI.button(self, "", Rect2(22, 132 + i * 50, 40, 40), _map_tool.bind(i), 20), ["btn_zoom_in", "btn_zoom_out", "btn_fit"][i], 30)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = ["地図を拡大", "地図を縮小", "全体を見る"][i]
	tip = Label.new()
	tip.visible = false
	tip.add_theme_font_size_override("font_size", 14)
	var tsb := UI.box(Color(0.08, 0.05, 0.1, 0.94), UI.DIM_LINE, 1, 4)
	tsb.content_margin_left = 8
	tsb.content_margin_right = 8
	tsb.content_margin_top = 4
	tsb.content_margin_bottom = 4
	tip.add_theme_stylebox_override("normal", tsb)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 40
	add_child(tip)
	# 下の帯：次にやること＋コマンド
	var bottom := UI.panel(self, Rect2(8, 604, 1264, 108), UI.panel_style(false))
	var guide := UI.panel(bottom, Rect2(8, 8, 560, 88), UI.box(Color("#f6ecd2"), UI.LINE, 2, 6))
	UI.label(guide, "つぎにやること", Vector2(16, 8), 13, Color("#7a6548"))
	guide_text = UI.label(guide, "", Vector2(16, 28), 16, Color("#2a1a08"), 390)
	guide_btn = UI.primary(UI.button(guide, "", Rect2(414, 20, 136, 48), _on_guide, 15))
	guide_btn.set_meta("pad_default", true)  # ゲームパッドで最初にえらぶ所（pad.gd）
	for c in COMMANDS:
		# アイコン36（目安32〜40）。字が2行でも入るよう、上下の余白をつめる
		commands[c[0]] = UI.tight(UI.set_icon(UI.button(bottom, c[1], Rect2(578, 6, 64, 96), _on_command.bind(c[0]), 13), UI.ICON_COMMANDS.get(c[0], ""), 36, true), -1, 2)
		commands[c[0]].add_theme_constant_override("h_separation", 0)  # アイコンと字のあいだ（字が2行でも枠からはみ出さない）
	# お知らせ（いちばん新しい記録）
	toast = Label.new()
	toast.position = Vector2(260, 540)
	toast.size = Vector2(760, 0)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size", 17)
	var sb := UI.box(Color(0.1, 0.06, 0.14, 0.96), UI.LINE, 2, 6)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	toast.add_theme_stylebox_override("normal", sb)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.visible = false
	add_child(toast)
	last_log = G.state.log[0] if G.state.log.size() else ""
	UI.AudioMgr.play_bgm(self, "map")
	refresh()

func _process(delta: float) -> void:
	# 地図をかくす画面（社員と会社などの小窓・中を作る・巡回観察・全画面の会話）が出ている間は、海の動きを止める
	map.fx_paused = view != null or overlay != null or (talk_view != null and talk_view.get("scene") == true)
	if toast.visible:
		toast_time -= delta
		if toast_time <= 0:
			toast.visible = false

# ===== 描き直し =====
func refresh(save := true) -> void:
	G.prepareCompany()
	_status()
	_goals()
	var task := nextCompanyTask()
	guide_text.text = task.text
	guide_btn.text = task.label
	guide_btn.disabled = ["done", "placing"].has(task.action)
	month_btn.disabled = Core.truthy(G.state.outcome)
	month_btn.text = "月末の確認" if G.state.settlement != null else "１か月進める"
	var has_shop: bool = G.state.dungeons.size() > 0
	var opened_any: bool = G.state.dungeons.any(func(d): return d.opened)
	var month2: bool = int(G.state.turn) >= 2 or G.state.tutorial.operated
	commands.resources.visible = has_shop and (month2 or G.state.material < 32)
	commands.market.visible = G.marketReady()
	commands.sns.visible = G.snsReady()
	commands.research.visible = G.state.tutorial.traded and month2
	commands.people.visible = has_shop and month2
	commands.facilities.visible = opened_any and month2
	commands.depts.visible = DeptsView.any_open() and month2
	commands.goals.visible = has_shop
	commands.log.visible = has_shop
	commands.score.visible = Core.truthy(G.state.outcome)
	if G.state.build.armed and drawer_name != "build":
		_open_drawer("build")
	elif drawer != null:
		_open_drawer(drawer_name, true)
	_layout_commands()
	_detail()
	_modal()
	_check_books()
	if view != null:
		# 小窓の中の操作は状態を変えるので作り直す。状態が同じ（ほかの所の描き直し）なら作り直さない
		var vs := hash(G.state)
		if vs != view_sig:
			view_sig = vs
			view.rebuild()
		move_child(view, -1)
	move_child(toast, -1)
	if overlay != null:
		move_child(overlay, -1)
	_update_talk()
	map.queue_redraw()
	if G.state.log.size() and G.state.log[0] != last_log:
		last_log = G.state.log[0]
		toast.text = last_log
		toast.visible = view == null and modal == null
		toast_time = 4.0
	# 店の詳細を開いているときは、お知らせを地図の左がわに寄せる（詳細を隠さない）
	toast.position.x = 18.0 if detail != null else 260.0
	if modal != null:
		toast.visible = false
	if save:
		G.persistCompany()

func _next_goal_short(s: Dictionary) -> String:
	var goal := Core.goals(s)
	if goal.won:
		return "目標達成！"
	if goal.stores < goal.config.stores:
		return "店あと%d" % int(goal.config.stores - goal.stores)
	if goal.profit < goal.config.profit:
		return "利益あと%s" % Core.js_str(ceil(goal.config.profit - goal.profit))
	if not goal.rank:
		return "称号 %s" % Core.ranks[int(goal.config.rank)].name
	if s.debt > 0:
		return "あと払い0へ"
	return "もう少し！"

func _status() -> void:
	UI.clear(status_box)
	var s: Dictionary = G.state
	var items := [
		["いま・月末の確認" if s.settlement != null else "いま", "終わり" if Core.truthy(s.outcome) else "%sか月目" % Core.js_str(s.settlement.month if s.settlement != null else s.turn), "ui_month"],
		["現金", "%s魔貨" % Core.js_str(s.maka), "ui_money"],
		["ヴィータ", Core.js_str(s.vita), UI.ICON_VITA],
		["称号", Core.ranks[s.lord.rank].name, UI.rank_icon(s.lord.rank)],
		["次の目標まで", _next_goal_short(s), "ui_goal"],
	]
	for i in items.size():
		var w := 200
		var p := UI.panel(status_box, Rect2(i * 206, 0, w, 52), UI.box(Color("#1a1226"), Color("#4a3a5e"), 1, 4))
		UI.icon_rect(p, items[i][2], 38, Vector2(6, 7))
		UI.label(p, items[i][0], Vector2(48, 4), 12, UI.MUTED)
		var v := UI.label(p, items[i][1], Vector2(48, 20), 20, UI.TEXT)
		v.clip_text = true
		v.size = Vector2(w - 54, 28)
		if i == 2 and int(s.vita) > 0:
			var sv := UI.label(p, "約%s魔貨" % Core.js_str(int(G.unsoldVitaCash())), Vector2(120, 4), 12, UI.MUTED)
			sv.tooltip_text = "いま売ると約%s魔貨（売るまでは現金ではない）" % Core.js_str(int(G.unsoldVitaCash()))
		if i == 3:  # 魔力は 称号の箱の右上に小さく
			UI.icon_rect(p, "ui_magic", 16, Vector2(138, 4))
			var pw := UI.label(p, Core.js_str(s.lord.power), Vector2(156, 3), 12, UI.MUTED)
			pw.tooltip_text = "魔力"
			pw.mouse_filter = Control.MOUSE_FILTER_PASS

func _goals() -> void:
	UI.clear(goal_box)
	var goal := Core.goals(G.state)
	var chips := [["もくひょう" if not Core.truthy(G.state.outcome) else "チャレンジ終了", goal.config.name, false, "ui_goal"],
		["営業した店", "%s/%s" % [Core.js_str(goal.stores), Core.js_str(goal.config.stores)], goal.stores >= goal.config.stores, "ui_open_shops"],
		["もうけ", "%s/%s" % [Core.js_str(goal.profit), Core.js_str(goal.config.profit)], goal.profit >= goal.config.profit, "ui_profit"],
		["称号", Core.ranks[goal.config.rank].name, goal.rank, UI.rank_icon(goal.config.rank)]]
	if G.state.talksSeen.has("rivalAppear"):
		var rv := Core.rival(G.state)
		chips.append(["ライバル", "%s・%s" % [rv.name, rv.rankName], G.state.lord.rank > rv.rank, "ui_rival"])
	chips += [["あと払い", Core.js_str(G.state.debt), G.state.debt == 0, "ui_pay_later"],
		["期限", "%sか月目" % Core.js_str(goal.config.months), false, "ui_deadline"]]
	var x := 0.0
	for c in chips:
		var text := "%s %s" % [c[0], c[1]]
		var chip := PanelContainer.new()
		var sb := UI.box(Color("#1a1226"), UI.GOOD if c[2] else Color("#4a3a5e"), 1, 10)
		sb.content_margin_left = 6
		sb.content_margin_right = 10
		sb.content_margin_top = 1
		sb.content_margin_bottom = 1
		chip.add_theme_stylebox_override("panel", sb)
		chip.position = Vector2(x, 0)
		goal_box.add_child(chip)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		chip.add_child(row)
		UI.icon_rect(row, c[3], 18)
		var l := Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", UI.GOOD if c[2] else UI.TEXT)
		row.add_child(l)
		x += UI.theme().default_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 46

# ===== 次にやること（management.js の nextCompanyTask） =====
func nextCompanyTask() -> Dictionary:
	var s: Dictionary = G.state
	if Core.truthy(s.outcome):
		return {"text": s.outcome, "label": "チャレンジ終了", "action": "done"}
	if s.settlement != null:
		return {"text": "ヴィータを売るか決めて、支払いをたしかめよう", "label": "月末の確認", "action": "settlement"}
	if s.build.armed:
		return {"text": "地図で建てたい場所をえらぼう", "label": "場所をえらぶ", "action": "placing"}
	if not s.mines.size() and s.material < 32:
		return {"text": "素材が少ないよ。お店で買うか、お助け便を使おう", "label": "素材のお店", "action": "resources"}
	if not s.dungeons.size():
		return {"text": "まずはダンジョンを作ろう", "label": "建設をはじめる", "action": "build"}
	for d in s.dungeons:
		if G.cityAccess(d.x, d.y) == null:
			return {"text": "%sには街からの道がありません。移転か解体で立て直そう" % d.name, "label": "場所を変える", "action": "facilities", "id": d.id}
		if not Core.truthy(d.bossId):
			return {"text": "%sにボスを任命しよう" % d.name, "label": "社員名簿へ", "action": "people", "id": d.id}
		var rooms := Core.roomStats(d)
		if not rooms.ok:
			return {"text": "%sの中：%s" % [d.name, rooms.problem], "label": "中を作る", "action": "rooms", "id": d.id}
		if not s.tutorial.rooms and not d.opened and d.operatingMonths == 0:
			return {"text": "%sの中を見て、宝の位置を変えてみよう" % d.name, "label": "中を作る", "action": "rooms", "id": d.id}
		if not d.integrity:
			return {"text": "%sがこわれているよ" % d.name, "label": "素材のお店" if s.material < 20 else "修理する", "action": "resources" if s.material < 20 else "dungeon", "id": d.id}
		if not G.totalGarrison(d):
			if not G.totalMonsterStock() and s.maka < 2 and int(s.vita) > 0 and G.marketReady():
				return {"text": "ヴィータを売って魔物を買うお金を作ろう", "label": "ヴィータを売る", "action": "market"}
			return {"text": "%sに魔物を置こう" % d.name, "label": "魔物を置く", "action": "dungeon", "id": d.id}
		if Core.chestGoods(d) and not d.opened:
			return {"text": "%sの準備ができた！ 公開すると冒険者が来るよ" % d.name, "label": "公開する", "action": "open", "id": d.id}
		if not Core.chestGoods(d):
			return {"text": "%sの宝箱がからっぽだよ" % d.name, "label": "素材のお店" if s.material < 4 else "宝を入れる", "action": "resources" if s.material < 4 else "dungeon", "id": d.id}
	if int(s.vita) > 0 and G.marketReady() and (not s.tutorial.traded or s.debt):
		return {"text": "ヴィータを売ってお金にしよう（取りこむとヴェルの魔力）", "label": "ヴィータを売る", "action": "market"}
	var first = null
	for d in s.dungeons:
		if d.operatingMonths > 0:
			first = d
			break
	if first != null and not s.tutorial.rooms:
		return {"text": "%sの中を作ってみよう。「掘る」で道と部屋を作り、冒険者の流れを作ろう" % first.name, "label": "中を作る", "action": "rooms", "id": first.id}
	var goal := Core.goals(s)
	var next_store: int = s.dungeons.size() + 1
	var wants_store: bool = s.tutorial.operated and s.dungeons.size() < goal.config.stores
	if wants_store and s.material >= STORE_MATERIAL_GUIDE:
		return {"text": "目標は%s店舗。%d店舗目を建てよう" % [Core.js_str(goal.config.stores), next_store], "label": "建設をはじめる", "action": "build"}
	if wants_store and not s.mines.size():
		if s.material >= MINE_MATERIAL_GUIDE:
			return {"text": "%d店舗目には素材が約%dいるよ。先に素材を掘る工場を建てよう" % [next_store, STORE_MATERIAL_GUIDE], "label": "工場を建てる", "action": "buildMine"}
		return {"text": "%d店舗目の前に、工場を建てる素材（約%d）をお店で買おう" % [next_store, MINE_MATERIAL_GUIDE], "label": "素材のお店", "action": "resources"}
	var goal_rank: int = Core.scenario(s).rank
	var next_rank = Core.ranks[s.lord.rank + 1] if s.lord.rank + 1 < Core.ranks.size() else null
	var follower_gap: int = int(next_rank.followers - Core.followers(s)) if next_rank != null and s.lord.rank < goal_rank and s.lord.power >= next_rank.power else 0
	if follower_gap > 0:
		var idle: bool = s.people.any(func(p): return Core.assignment(s, p.id) == null)
		var roomy = null
		for d in s.dungeons:
			if G.dungeonCapacity(d) > G.totalGarrison(d):
				roomy = d
				break
		var gap_text := "魔力は足りているよ。「%s」まで配下があと%d。配下は、配置した魔物と、店に任命した社員（1人10）です" % [next_rank.name, follower_gap]
		if idle:
			return {"text": gap_text, "label": "社員名簿へ", "action": "people"}
		if roomy != null:
			return {"text": gap_text, "label": "魔物を置く", "action": "dungeon", "id": roomy.id}
	if next_rank != null and s.lord.rank < goal_rank and s.lord.power >= next_rank.power and follower_gap <= 0:
		var miss: Array = Core.rankNeeds(s, int(s.lord.rank) + 1).filter(func(x): return not x.ok and x.id != "power" and x.id != "followers")
		if miss.size():
			var m: Dictionary = miss[0]
			var tip := {"rating": "満足して帰る人をふやして★を上げよう", "profit": "店のもうけをためよう", "kill": "倒れる人を1割くらいにしよう（倒しすぎも、ぜんぜん倒さないのもだめ）"}
			return {"text": "「%s」には%sが%sいるよ（いま%s）。%s" % [next_rank.name, m.label, m.need, m.now, tip.get(m.id, "")], "label": "店を見る", "action": "dungeon", "id": s.dungeons[0].id} if s.dungeons.size() else {"text": "", "label": "", "action": "month"}
	if next_rank != null and s.lord.rank < goal_rank and s.lord.power < next_rank.power and int(s.vita) > 0 and G.marketReady() and s.maka >= 20:
		return {"text": "ヴィータを取り込んで魔力を%sにすると「%s」に近づくよ" % [Core.js_str(next_rank.power), next_rank.name], "label": "ヴィータを取り込む", "action": "market"}
	for d in s.dungeons:
		if d.awareness < 40 and d.get("rumorMonth") != s.turn and s.maka >= Core.rumor.cost + 10 and G.deptOpen("pr"):
			return {"text": "%sはまだ知られていないよ。宣伝部で噂を流して客を呼ぼう" % d.name, "label": "宣伝部へ", "action": "pr"}
		if d.awareness < 40 and d.get("rumorMonth") != s.turn and s.maka >= Core.rumor.cost + 10:
			break
	for d in s.dungeons:
		if G.raidComing(d):
			return {"text": "%sに 次の月、人間の討伐隊が来そう！ 魔物を足すか、「強い敵が来たら」を決めて備えよう" % d.name, "label": "店を見る", "action": "dungeon", "id": d.id}
	if wants_store:
		return {"text": "%d店舗目の素材をためよう（いま%s／目安%d）。工場が毎月掘ってくれます" % [next_store, Core.js_str(s.material), STORE_MATERIAL_GUIDE], "label": "１か月進める", "action": "month"}
	return {"text": "準備OK！ １か月進めて冒険者を待とう", "label": "１か月進める", "action": "month"}

func _on_guide() -> void:
	var task := nextCompanyTask()
	match task.action:
		"build":
			G.state.build.type = "dungeon"
			_open_drawer("build")
		"buildMine":
			G.state.build.type = "mine"
			_open_drawer("build")
		"resources":
			_open_modal("resources")
		"market":
			_open_modal("market")
		"settlement", "month":
			_on_month()
			return
		"rooms":
			open_rooms(Core.find_dungeon(G.state, task.id))
			return
		"dungeon":
			G.state.selected = {"type": "dungeon", "id": task.id}
		"open":
			G.state.selected = {"type": "dungeon", "id": task.id}
			G.openDungeon(Core.find_dungeon(G.state, task.id))
		"people", "facilities":
			open_view("admin", task.action)
			return
		"pr":
			open_view("depts", "pr")
			return
	refresh()

# ===== コマンド =====
func _on_command(id: String) -> void:
	match id:
		"build", "research", "log":
			_open_drawer("" if drawer_name == id else id)
		"market":
			_open_modal("market")
		"resources":
			_open_modal("resources")
		"sns":
			sns_open = true
		"people":
			open_view("admin", "people")
			return
		"facilities", "goals":
			open_view("admin", id)
			return
		"depts":
			open_view("depts")
			return
		"score":
			open_view("score")
			return
	refresh()

func _on_month() -> void:
	if Core.truthy(G.state.outcome):
		return
	if G.state.settlement != null:
		G.state.marketOpen = false
		G.state.reportOpen = true
		refresh()
		return
	var rank_before: int = int(G.state.lord.rank)
	G.advanceMonth()
	if int(G.state.lord.rank) > rank_before:
		UI.AudioMgr.play_se(self, "rankup")
	elif G.state.monthReport.any(func(r): return int(r.get("vita", 0)) > 0):
		UI.AudioMgr.play_se(self, "soul")
	elif G.state.monthReport.any(func(r): return int(r.get("visitors", 0)) > 0):
		UI.AudioMgr.play_se(self, "review")
	else:
		UI.AudioMgr.play_se(self, "month")
	refresh()

func _map_tool(i: int) -> void:
	if i == 0:
		map.zoom(1.25, map.size / 2)
	elif i == 1:
		map.zoom(0.8, map.size / 2)
	else:
		map.reset_view()

func _cycle_text_speed() -> void:
	const StoryText = preload("res://scripts/ui/story_text_view.gd")
	const ORDER := ["normal", "fast", "instant", "slow"]
	var i := ORDER.find(StoryText.speed_mode)
	StoryText.speed_mode = ORDER[(i + 1) % ORDER.size()]

func _text_speed_label() -> String:
	const StoryText = preload("res://scripts/ui/story_text_view.gd")
	return {"normal": "普通", "fast": "速い", "instant": "一括", "slow": "遅い"}.get(StoryText.speed_mode, "普通")

func _toggle_menu() -> void:
	if menu != null:
		menu.queue_free()
		menu = null
		return
	menu = UI.panel(self, Rect2(1074, 64, 196, 488))
	menu.z_index = 40
	var items := [
		["セーブ", _save],
		["ロード", _load],
		["文字速度：%s" % _text_speed_label(), func(): _cycle_text_speed(); _toggle_menu(); _toggle_menu()],
		["BGM：%s" % UI.AudioMgr.label_vol(UI.AudioMgr.bgm_vol), func(): UI.AudioMgr.cycle_bgm(self); _toggle_menu(); _toggle_menu()],
		["効果音：%s" % UI.AudioMgr.label_vol(UI.AudioMgr.se_vol), func(): UI.AudioMgr.cycle_se(self); _toggle_menu(); _toggle_menu()],
		["はじめから", _restart],
		["タイトルへ", func(): to_title.emit()],
		["テスト用", _open_test_panel],
	]
	for i in items.size():
		UI.button(menu, items[i][0], Rect2(14, 14 + i * 58, 168, 48), items[i][1], 15)

# ===== テスト用の操作パネル（開発中の確かめ用。外の土地の雲を晴らす・もどす） =====
func _open_test_panel() -> void:
	if menu != null:
		_toggle_menu()
	_close_test_panel()
	test_panel = UI.panel(self, Rect2(860, 64, 410, 300))
	UI.label(test_panel, "テスト用の操作", Vector2(20, 14), 20, UI.GOLD)
	var open: bool = Core.truthy(G.state.map.get("open"))
	UI.label(test_panel, "外の土地：%s" % ("開いている（雲が晴れている）" if open else "雲でかくれている"), Vector2(20, 52), 16)
	var clear_btn := UI.button(test_panel, "雲が晴れる（外の土地を開く）", Rect2(20, 90, 370, 52), _test_open_frontier, 17)
	clear_btn.disabled = open
	var hide_btn := UI.button(test_panel, "雲でかくす（外の土地をとじる）", Rect2(20, 152, 370, 52), _test_close_frontier, 17)
	hide_btn.disabled = not open
	UI.button(test_panel, "とじる", Rect2(20, 228, 370, 52), _close_test_panel, 17)

func _close_test_panel() -> void:
	if test_panel != null:
		test_panel.queue_free()
		test_panel = null

# 雲が晴れる：会話は出さずに外の土地を開く（会話は見たことにする）
func _test_open_frontier() -> void:
	if Core.openFrontier(G.state):
		if not G.state.talksSeen.has("frontier"):
			G.state.talksSeen.append("frontier")
		G.addLog("（テスト）雲が晴れて、外の土地が開きました。")
	refresh()
	_open_test_panel()

# 雲でかくす：外の土地をまた雲の下にもどす（次の月から、売上が届けば会話でもう一度開く）
func _test_close_frontier() -> void:
	var r: Dictionary = G.closeFrontier()
	G.addLog(("（テスト）" + r.message) if r.ok else r.message)
	refresh()
	_open_test_panel()

# はじめから（game.js の resetBtn）：同じセーブ枠で新しいゲームにする。手動セーブは残る
func _restart() -> void:
	_toggle_menu()
	UI.confirm(self, "今の冒険をやめて、はじめから遊びますか？\n手動セーブは残ります。", "はじめから", func():
		G.state = G.initialState(int(Time.get_unix_time_from_system() * 1000) % 1000000)
		G.prepareCompany()
		G.persistCompany()
		restarted.emit())

func _save() -> void:
	G.persistCompany(true)
	_toggle_menu()
	refresh(false)

func _load() -> void:
	_toggle_menu()
	if G.loadCompany(true):
		G.addLog("手動セーブを読み込みました。")
	else:
		G.addLog("手動セーブはまだありません。")
	refresh()

# ===== 地図 =====
func _on_pick(kind: String, id: String) -> void:
	if kind == "":
		if G.state.selected != null:
			G.state.selected = null
			refresh(false)
		return
	G.state.selected = {"type": kind, "id": id}
	refresh(false)

func _on_build_point(p: Vector2) -> void:
	var before: int = G.state.dungeons.size() + G.state.mines.size()
	var moving: bool = G.state.build.get("relocateId") != null
	G.buildAt({"x": G.js_round(p.x), "y": G.js_round(p.y)})
	if G.state.dungeons.size() + G.state.mines.size() > before or (moving and not G.state.build.armed):
		_open_drawer("")
	refresh()

func _on_hover(p, screen: Vector2) -> void:
	if p == null:
		tip.visible = false
		return
	var w: Vector2 = p
	var lines := ""
	if G.state.build.armed:
		lines = _site_text(w)
	else:
		# 7: 設置した店（ダンジョン）にマウスを乗せると、大きさ・予想収支・ボス・口コミ★を出す
		for d in G.state.dungeons:
			if G.distance(d, {"x": w.x, "y": w.y}) < 46.0:
				var info: Dictionary = Core.dungeonSizes[Core.js_str(d.size)]
				var boss_name: String = d.bossState.name if d.bossState is Dictionary and d.bossState.has("name") else "なし"
				var fc := G.forecastMonth(d)
				var rev := int(round(float(fc.get("revenue", 0))))
				var exp_c := int(round(float(fc.get("expense", 0))))
				var net := rev - exp_c
				lines = "%s（%s・%s）\nボス：%s　口コミ：★%.1f\n予想収支：%d − %d ＝ %+d魔貨（ヴィータ%d）" % [d.name, Core.dungeonKinds[d.kind].name, info.name, boss_name, float(d.get("rating", 3.0)), rev, exp_c, net, int(fc.get("vita", 0))]
				break
	tip.text = lines
	tip.visible = lines != ""
	if tip.visible:
		tip.reset_size()
		tip.position = Vector2(clampf(map.position.x + screen.x + 16, 8, 1272 - tip.size.x), clampf(map.position.y + screen.y + 16, 8, 600 - tip.size.y))

func _site_text(w: Vector2) -> String:
	var pt := {"x": w.x, "y": w.y}
	if not G.isLand(pt):
		return "海には建てられません"
	if not G.inOpenLand(pt):
		return "雲の向こうの土地には、まだ行けません"
	var b: Dictionary = G.state.build
	var cost := G.buildCostAt(w.x, w.y)
	if b.type == "mine":
		var mining := G.miningPreview(w.x, w.y)
		return "素材を掘る工場の候補\n毎月とれる素材：%s個\n建設に必要な素材：%d / 持っている素材：%s" % [Core.js_str(mining.yield), cost, Core.js_str(G.state.material)]
	if b.kind == "ruin":
		var ruin = G.ruinNear(pt)
		if ruin == null:
			return "廃墟をえらぼう（地図の灰色の建物）"
		return "%s（廃墟）\n大きさ：%s\n直すのに必要な素材：%d / 持っている素材：%s" % [ruin.name, Core.dungeonSizes[Core.js_str(ruin.size)].name, cost, Core.js_str(G.state.material)]
	var terrain: String = G.terrainAt(w.x, w.y)
	var near = G.cityAccess(w.x, w.y)
	var visitors := G.js_round(G.dungeonDemand(w.x, w.y, terrain, Core.chestItems.coins.lure, 3, near))
	var pop: float = G.populationAt(w.x, w.y)
	var risk := "低"
	if near != null and near.d < 90:
		risk = "極高"
	elif near != null and near.d < 145:
		risk = "高"
	elif pop > 42:
		risk = "中"
	var verdict := G.siteGradeText(G.siteGrade(near.d if near != null else null), near != null)
	return "%s\n%sの候補\n地形：%s　人口：%s　討伐される危険：%s\n%s\n来訪の目安：%s（安い宝を置いた場合）\n必要な素材：%d / 持っている素材：%s" % [verdict, Core.dungeonKinds[b.kind].name, G.TERRAIN[terrain].name, "高" if pop > 55 else "中" if pop > 22 else "低", risk,
		"つながる街：%s（%s）　%s" % [near.city.name, G.cityKindName(near.city), G.crowdText(near.city)] if near != null else "注意：街から陸の道がありません", "なし" if near == null else "多" if visitors > 20 else "中" if visitors > 9 else "少", cost, Core.js_str(G.state.material)]

# ===== 地図の上の小窓：建設・研究・記録 =====
func _open_drawer(name: String, keep := false) -> void:
	if drawer != null:
		drawer.queue_free()
		drawer = null
	drawer_name = name
	if name == "":
		if G.state.build.armed:
			G.state.build.armed = false
		return
	# 場所をえらんでいる間は、地図をかくさないよう小さな帯だけにする（ユーザー指摘：小窓がじゃまで建てられる所が限られる）
	if name == "build" and G.state.build.armed:
		_build_armed_bar()
		return
	drawer = UI.panel(self, Rect2(72, 112, 420, 424 if name == "build" and Core.firstBuild(G.state) else 456), UI.semi_panel_style(0.90))
	drawer.z_index = 25
	var title: String = {"build": "建設", "research": "研究・パワーアップ", "log": "できごとの記録"}[name]
	UI.label(drawer, title, Vector2(16, 12), 20, UI.GOLD)
	UI.button(drawer, "とじる", Rect2(330, 10, 78, 32), func(): _open_drawer(""); refresh(false), 18)
	match name:
		"build": _build_drawer()
		"research": _research_drawer()
		"log": _log_drawer()

func _build_drawer() -> void:
	var s: Dictionary = G.state
	var first := Core.firstBuild(s)
	var max_scale: int = Core.FIRST_BUILD.size if first else G.maxDungeonScale()
	if first and s.build.type == "dungeon":
		s.build.kind = Core.FIRST_BUILD.kind
	s.build.size = clampi(int(s.build.size), 1, max_scale)
	var y := 52
	var tb := UI.button(drawer, "ダンジョン", Rect2(16, y, 190, 40), func(): G.state.build.type = "dungeon"; refresh(false))
	var mb := UI.button(drawer, "素材を掘る工場", Rect2(214, y, 190, 40), func(): G.state.build.type = "mine"; refresh(false))
	tb.toggle_mode = true
	mb.toggle_mode = true
	tb.button_pressed = s.build.type == "dungeon"
	mb.button_pressed = s.build.type == "mine"
	mb.disabled = not s.tutorial.operated or Core.truthy(s.outcome)
	y += 52
	if s.build.type == "dungeon":
		UI.label(drawer, "1 作り方をえらぶ" + ("（最初は「穴を掘る」の小から）" if first else ""), Vector2(16, y), 14, UI.GOLD)
		y += 24
		var free_ruins: int = s.map.ruins.filter(func(r): return not s.dungeons.any(func(d): return d.get("ruinId") == r.id)).size()
		var kinds := ["cave", "ruin", "tower"]
		if first:
			s.build.kind = Core.FIRST_BUILD.kind
			s.build.size = Core.FIRST_BUILD.size
			UI.label(drawer, "最初の店は「洞くつ・小（20×20）」で建てます。", Vector2(16, y), 14, UI.TEXT, 388)
			y += 28
			for site in G.recommendedBuildSites():
				var sc := Color("#ff8a65") if site.id == "near" else (Color("#ffe37a") if site.id == "good" else Color("#70c8ff"))
				UI.label(drawer, "● %s（%s・%s）" % [site.label, site.city, site.jobHint], Vector2(16, y), 13, sc, 388)
				y += 20
				UI.label(drawer, "　%s" % site.desc, Vector2(16, y), 12, UI.MUTED, 388)
				y += 24
			y += 6
		else:
			for i in kinds.size():
				var id: String = kinds[i]
				var k: Dictionary = Core.dungeonKinds[id]
				var b := UI.button(drawer, k.name, Rect2(16 + i * 130, y, 122, 60), _set_kind.bind(id), 15)
				b.add_theme_constant_override("icon_max_width", 44)
				b.tooltip_text = "%s：%s" % [k.verb, k.hint]
				b.toggle_mode = true
				b.button_pressed = s.build.kind == id
				b.disabled = id == "ruin" and not free_ruins
				b.icon = UI.icon(UI.ICON_KINDS[id])
				b.texture_filter = UI.SMOOTH
				b.expand_icon = true
				b.add_theme_constant_override("icon_max_width", 40)
			y += 72
			UI.label(drawer, "2 大きさをえらぶ", Vector2(16, y), 14, UI.GOLD)
			y += 24
			if s.build.kind == "ruin":
				UI.label(drawer, "%s。大きさは廃墟ごとに決まっています。" % Core.dungeonKinds.ruin.hint, Vector2(16, y), 14, UI.MUTED, 388)
				y += 56
			else:
				for size in [1, 2, 3]:
					var info: Dictionary = Core.dungeonSizes[str(size)]
					var note := "研究で解放" if size > max_scale else "素材 %s" % _cost_range(size, s.build.kind)
					var b := UI.button(drawer, "%s %s×%s\n%s" % [info.name, Core.js_str(info.cells), Core.js_str(info.cells), note], Rect2(16 + (size - 1) * 130, y, 122, 56), _pick_size.bind(size), 13)
					b.toggle_mode = true
					b.button_pressed = s.build.size == size
					b.disabled = size > max_scale
				y += 68
			UI.label(drawer, "3 地図で場所をえらぶ（建てたあと：中を作る → 魔物と宝 → 公開）", Vector2(16, y), 14, UI.GOLD, 388)
			y += 50
	var sample := Core.js_str(G.buildCostAt(G.WORLD_W / 2.0, G.WORLD_H / 2.0)) if s.build.type == "mine" else _cost_range(1 if s.build.kind == "ruin" else s.build.size, s.build.kind)
	var hint := ("地図の廃墟（灰色の建物）をえらぼう。" if s.build.kind == "ruin" and s.build.type == "dungeon" else "地図で場所をえらぼう。海には作れません。") if s.build.armed else "必要な素材の目安：%s。場所によって変わります。" % sample
	UI.label(drawer, hint, Vector2(16, y), 14, UI.MUTED, 388)
	var by := drawer.size.y - 56
	if s.build.armed:
		UI.button(drawer, "建設をやめる", Rect2(16, by, 388, 44), func(): G.state.build.armed = false; refresh(false))
	else:
		var go := UI.primary(UI.button(drawer, "場所をえらぶ", Rect2(16, by, 388, 44), _arm_build, 18))
		go.disabled = Core.truthy(s.outcome) or s.settlement != null

func _build_armed_bar() -> void:
	var s: Dictionary = G.state
	drawer = UI.panel(self, Rect2(72, 122, 420, 108), UI.semi_panel_style(0.90))
	drawer.z_index = 25
	var what := "素材を掘る工場" if s.build.type == "mine" else "%s・%s" % [Core.dungeonKinds[s.build.kind].name, "廃墟の大きさ" if s.build.kind == "ruin" else Core.size_info(s.build.size).get("name", "")]
	UI.label(drawer, "建設：" + what, Vector2(16, 10), 18, UI.GOLD, 388)
	var hint := "地図の廃墟（灰色の建物）をえらぼう。" if s.build.kind == "ruin" and s.build.type == "dungeon" else "地図で場所をえらぼう。海には作れません。"
	UI.label(drawer, hint, Vector2(16, 38), 14, UI.MUTED, 388)
	UI.button(drawer, "建設をやめる", Rect2(16, 64, 388, 34), func(): G.state.build.armed = false; _open_drawer("build"); refresh(false), 16)

func _set_kind(id: String) -> void:
	G.state.build.kind = id
	refresh(false)

func _pick_size(size: int) -> void:
	G.state.build.size = size
	refresh(false)

func _arm_build() -> void:
	G.state.build.relocateId = null
	G.state.build.armed = true
	G.state.selected = null
	G.addLog("建設モード: マップ上の陸地をクリックして設置してください。")
	refresh(false)

func _cost_range(size, kind: String) -> String:
	var lo := 1 << 30
	var hi := 0
	for t in G.TERRAIN:
		var c := Core.constructionCost(t, size, kind)
		lo = mini(lo, c)
		hi = maxi(hi, c)
	return str(lo) if lo == hi else "%d〜%d" % [lo, hi]

func _research_drawer() -> void:
	var s: Dictionary = G.state
	var locked: bool = not s.tutorial.traded or Core.truthy(s.outcome) or s.settlement != null
	var next_m = G.MONSTERS[s.research.monsterTypes] if s.research.monsterTypes < G.MONSTERS.size() else null
	var rows := [
		["type", "種類研究", "完了" if next_m == null else "素材%d（次：%s）" % [G.monsterTypeResearchCost(), next_m.name], next_m == null or s.material < G.monsterTypeResearchCost()],
		["level", "Lv研究", "完了" if s.research.monsterLevel >= G.MAX_MONSTER_LEVEL else "素材%d（いまLv%s）" % [G.monsterLevelResearchCost(), Core.js_str(s.research.monsterLevel)], s.research.monsterLevel >= G.MAX_MONSTER_LEVEL or s.material < G.monsterLevelResearchCost()],
		["demon", "建設の研究", "完了" if G.demonSkillLevel() >= Core.MAX_SIZE - 1 else "魔貨%d" % G.demonTrainingCost(), G.demonSkillLevel() >= Core.MAX_SIZE - 1 or s.maka < G.demonTrainingCost()],
	]
	if G.deptOpenAny():
		var done: bool = s.research.dept >= Core.DEPT_RESEARCH_MAX
		rows.append(["dept", "部署の研修", "完了" if done else "魔貨%s" % Core.js_str(Core.deptResearchCost(s)), done or s.maka < Core.deptResearchCost(s)])
	for i in rows.size():
		var r: Array = rows[i]
		var b := UI.set_icon(UI.button(drawer, "%s　%s" % [r[1], r[2]], Rect2(16, 56 + i * 56, 388, 46), _research.bind(r[0]), 15), UI.ICON_RESEARCH.get(r[0], "dept_general" if r[0] == "dept" else ""), 34)
		b.disabled = locked or r[3]
	var info := "魔物 %s/%d ・ 建てられる大きさ %sまで" % [Core.js_str(s.research.monsterTypes), G.MONSTERS.size(), Core.dungeonSizes[str(G.maxDungeonScale())].name]
	if G.deptOpenAny():
		info += "\n部署の研修 %s/%s（どの部の担当も Lv＋%s の働き）" % [Core.js_str(s.research.dept), Core.js_str(Core.DEPT_RESEARCH_MAX), Core.js_str(s.research.dept)]
	UI.label(drawer, info, Vector2(16, 56 + rows.size() * 56), 14, UI.MUTED, 388)
	if locked:
		UI.label(drawer, "月末の確認を終えると研究できます。" if s.settlement != null else "ヴィータを一度売ると、研究できるようになります。", Vector2(16, 110 + rows.size() * 56), 14, UI.BAD, 388)

func _research(kind: String) -> void:
	G.researchMonsters(kind)
	refresh()

func _log_drawer() -> void:
	var t := UI.rich(drawer, Rect2(16, 52, 388, 336), 15)
	UI.button(drawer, "決算書を見る", Rect2(16, 398, 388, 44), func(): open_view("books"), 17)
	var text := ""
	for line in G.state.log:
		text += "・%s\n" % UI.esc(line)
	t.text = text

# ===== 右の詳細 =====
func _detail() -> void:
	var sig := hash([G.state, _selected_key(), draft, G.testerLevel, Core.testerTheme])
	if detail != null and is_instance_valid(detail) and sig == detail_sig:
		return
	detail_sig = sig
	var keep := 0
	if detail != null:
		if detail_key == _selected_key() and detail_scroll != null:
			keep = detail_scroll.scroll_vertical
		detail.queue_free()
		detail = null
	detail_scroll = null
	detail_key = _selected_key()
	var sel = G.state.get("selected")
	if not (sel is Dictionary):
		return
	var item = null
	match sel.type:
		"dungeon": item = Core.find_dungeon(G.state, sel.id)
		"mine":
			for m in G.state.mines:
				if m.id == sel.id:
					item = m
		"city":
			for c in G.state.map.cities:
				if c.id == sel.id:
					item = c
	if item == null:
		G.state.selected = null
		return
	detail = UI.panel(self, Rect2(796, 128, 466, 456))
	UI.label(detail, item.name, Vector2(16, 12), 20, UI.GOLD)
	UI.button(detail, "とじる", Rect2(376, 10, 78, 32), func(): G.state.selected = null; refresh(false), 18)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 52)
	scroll.size = Vector2(446, 396)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(scroll)
	detail_scroll = scroll
	scroll.set_deferred("scroll_vertical", keep)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(428, 0)
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	match sel.type:
		"dungeon": _dungeon_detail(box, item)
		"mine": _text(box, "月産の素材 [b]%s[/b]\n地形 %s\nこれまでに掘った素材 %s\n\n毎月、素材を生産します。ダンジョンの拡張と宝の設置の土台です。" % [Core.js_str(item.yield), G.TERRAIN[item.terrain].name, Core.js_str(item.total)])
		"city": _text(box, "%s[b]%s[/b]　%s\n人口圧 [b]%s[/b]\n規模 %s\n警戒 %s\n\n街の近くは来訪者が多い反面、ダンジョンが駆逐されやすくなります。近くに建てると、この街の客層の冒険者が来ます。" % [_city_bb(item), G.cityKindName(item), _crowd_bb(item), Core.js_str(G.populationAt(item.x, item.y)), Core.js_str(item.size), "高" if Core.truthy(item.get("capital")) else "中"])

# 冒険者の評価：星と直近50人の平均（小数第1位）、よい所（○）・わるい所（△）の短い理由
func _star_review(box: VBoxContainer, d: Dictionary) -> void:
	var r := G.starReview(d)
	var head := "[color=#f3dca0][b]冒険者の評価[/b][/color]　" + ("[color=#ffd98a][font_size=20]%s[/font_size]　[b]%.1f[/b][/color]　[color=#b9aacd]%s[/color]" % [G.starText(r.stars), r.rating, "直近%d人の平均" % r.count if r.count else "まだ口コミがない"] if r.stars else "[color=#b9aacd]まだ星はつかない[/color]")
	var lines: Array = [head]
	for t in r.good:
		lines.append("[color=#7fd38a]○[/color] %s" % UI.esc(t))
	for t in r.bad:
		lines.append("[color=#f3a070]△[/color] %s" % UI.esc(t))
	if r.stars and r.good.is_empty() and r.bad.is_empty():
		lines.append("[color=#b9aacd]とくに目立つ所はありません[/color]")
	var card := PanelContainer.new()
	var cs := UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6)
	cs.content_margin_left = 10
	cs.content_margin_right = 10
	cs.content_margin_top = 6
	cs.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", cs)
	box.add_child(card)
	_text(card, "\n".join(lines), 14).custom_minimum_size.x = 400

# 下のボタンをならべる。11こ全部のときも重ならないよう、はばを少しせまくする（すき間4）
func _layout_commands() -> void:
	var x := 578.0
	var shown := commands.values().filter(func(b): return b.visible).size()
	var step := minf(68.0, (1256.0 - 578.0) / maxf(1, shown))
	for id in commands:
		if commands[id].visible:
			commands[id].position.x = x
			commands[id].size.x = minf(64.0, step - 4.0)
			x += step

# えらんでいる施設（描き直しても同じ施設なら、詳細のスクロールの位置を保つ）
func _selected_key() -> String:
	var sel = G.state.get("selected")
	return "%s:%s" % [sel.type, sel.id] if sel is Dictionary else ""

func _text(box: Control, bb: String, size := 15) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.texture_filter = UI.SMOOTH  # アイコンをなめらかに
	UI.hook_tips(t)  # アイコンにマウスを乗せると説明
	t.fit_content = true
	t.scroll_active = false
	t.custom_minimum_size = Vector2(box.custom_minimum_size.x if box.custom_minimum_size.x > 0 else 400, 0)
	t.add_theme_font_size_override("normal_font_size", size)
	t.add_theme_font_size_override("bold_font_size", size)
	t.text = bb
	box.add_child(t)
	return t

# 人間の警戒：数字だけでなく、なぜ上がったか・どう下げられるか・討伐隊の予告を見せる
func _threat(box: Control, d: Dictionary) -> void:
	var t: Dictionary = G.threatInfo(d)
	if t.coming:
		_text(box, UI.icon_bb("ui_raid", 22) + "[color=#ef7a6a][b]討伐隊の予告：次の月、人間の討伐隊が来そう！[/b][/color]\n[color=#ffb08a]備え：魔物を足して守りを厚くする・「強い敵が来たら」を えらぶ（早めに逃げると けがは軽いが宝と建物が減る）[/color]", 14)
	var why: Array = []
	if t.near >= 0.5:
		why.append("街に近い（毎月 +%s）" % Core.js_str(G.js_round(t.near)))
	if t.kills > 0:
		why.append("先月 %s人倒した（+%s）" % [Core.js_str(t.kills), Core.js_str(G.js_round(t.killHeat))])
	var how: Array = ["警戒は毎月 3割ずつ下がる"]
	if t.kills > 0:
		how.push_front("倒す人をへらす")
	if t.near >= 0.5:
		how.push_front("次の店は街から少しはなす")
	if t.heat >= 1:
		how.append("コウモリ・ゴーストを置く（目をつけられにくい）")
	if t.intel >= 1:
		how.append("調査部に担当を置く")
	var level := "低い" if t.threat < 12 else "高い・討伐隊が来ることがある" if t.chance >= 0.1 else "ふつう"
	_text(box, "人間の警戒 [b]%s[/b]（%s）\n[color=#b9aacd]上がったわけ：%s\n下げるには：%s[/color]" % [Core.js_str(G.js_round(t.threat)), level, "・".join(why) if why.size() else "とくになし", "・".join(how)], 14)

func _heading(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", UI.GOLD)
	box.add_child(l)

func _row(box: Control) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 6)
	r.add_theme_constant_override("v_separation", 6)
	box.add_child(r)
	return r

func _btn(parent: Control, text: String, on_press: Callable, w := 0, h := 38) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

class MiniDungeonMap extends Control:
	var rooms: Array = []
	var cells := 20
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#130c1c"), true)
		if rooms.is_empty():
			return
		var cs := minf(size.x / float(cells), size.y / float(cells))
		var ox := (size.x - cs * cells) * 0.5
		var oy := (size.y - cs * cells) * 0.5
		var cols := {"path": Color("#6e5a44"), "entrance": Color("#7fd38a"), "treasure": Color("#ffe37a"), "boss": Color("#ef7a6a"), "lair": Color("#b48cff"), "trap": Color("#ff9855"), "torch": Color("#ffd27f"), "guard": Color("#70c8ff"), "bench": Color("#88b89a"), "spring": Color("#64d2ff"), "decor": Color("#d896ff")}
		for y in cells:
			for x in cells:
				var k: String = str(rooms[y * 50 + x]) if y * 50 + x < rooms.size() else ""
				if k == "":
					continue
				draw_rect(Rect2(ox + x * cs, oy + y * cs, maxf(1.0, cs - 0.5), maxf(1.0, cs - 0.5)), cols.get(k, Color("#887766")), true)
		draw_rect(Rect2(Vector2.ZERO, size), UI.LINE, false, 1.5)

func _dungeon_detail(box: VBoxContainer, d: Dictionary) -> void:
	var s: Dictionary = G.state
	var locked: bool = Core.truthy(s.outcome) or s.settlement != null
	var boss: Dictionary = d.bossState
	var route = G.cityAccess(d.x, d.y)
	var rooms := Core.roomStats(d)
	var garrison := G.totalGarrison(d)
	var line: String = "こわれています。修理しましょう" if not d.integrity else "街から陸の道がなく、冒険者が来られません" if route == null else "社員名簿からボスを任命しよう" if not Core.truthy(d.bossId) else "ダンジョンの中：%s" % rooms.problem if not rooms.ok else "魔物を置くと、準備が進みます" if not garrison else "あと少し！ 宝箱に宝を入れましょう" if not Core.chestGoods(d) else "準備OK！ 「公開する」を押すと冒険者が来ます" if not d.opened else "営業の準備OK！ １か月進めましょう"
	var ready: bool = d.integrity and route != null and Core.truthy(d.bossId) and rooms.ok and garrison and Core.chestGoods(d)
	# 7: 内部の図と予想収支を並べて見せる（右枠幅におさまるサイズ）
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 10)
	box.add_child(top_h)
	var mini := MiniDungeonMap.new()
	mini.rooms = d.get("rooms", [])
	mini.cells = int(Core.dungeonSizes[Core.js_str(d.size)].cells)
	mini.custom_minimum_size = Vector2(104, 104)
	top_h.add_child(mini)
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 3)
	top_h.add_child(right_v)
	var fc := G.forecastMonth(d)
	var fc_rev := int(round(float(fc.get("revenue", 0))))
	var fc_exp := int(round(float(fc.get("expense", 0))))
	var fc_net := fc_rev - fc_exp
	_text(right_v, "評価 %s%.1f　ボス：%s\n予想：収入%d（ヴィータ%d）−支出%d\n＝ [color=%s][b]%+d魔貨[/b][/color]" % [UI.star_bb(), float(d.rating), boss.name if boss is Dictionary and boss.has("name") else "なし", fc_rev, int(fc.get("vita", 0)), fc_exp, "#7fd38a" if fc_net >= 0 else "#ef7a6a", fc_net], 14)
	_star_review(box, d)
	_text(box, "[color=%s][b]%s[/b][/color]" % ["#7fd38a" if ready else "#f3c070", line], 15)
	if not d.opened:
		_heading(box, "公開する")
		var list := ""
		var all_ok := true
		for c in G.openChecklist(d):
			list += "%s %s\n" % ["[color=#7fd38a]✓[/color]" if c.ok else "・", c.label]
			all_ok = all_ok and c.ok
		_text(box, list.strip_edges())
		var ob := UI.primary(_btn(box, "公開する", func(): G.openDungeon(d); refresh(), 0, 44))
		ob.disabled = not all_ok or locked
	_text(box, "魔物 [b]%d / %d匹[/b]　宝箱 [b]%s個[/b]\n評価 %s%.1f ・ %s認知度 %s　%s先月の満足度 %s" % [garrison, G.dungeonCapacity(d), Core.js_str(Core.chestCount(d)), UI.star_bb(), d.rating, UI.icon_bb("ui_awareness", 18), Core.js_str(G.js_round(d.awareness)), UI.icon_bb("ui_satisfaction", 18), Core.js_str(d.last.get("satisfaction", "―")) if d.last.get("visitors", 0) else "―"])
	_text(box, "[color=#b9aacd]満足度が高い → 口コミで[b]評価★[/b]と[b]認知度[/b]が上がる → 来る冒険者が増える[/color]", 13)
	var role := Core.storeRole(d)
	_text(box, "%s[color=#f3dca0][b]店の役割：%s[/b][/color]　%s。%s" % [UI.icon_bb(UI.ICON_ROLES.get(role.id, ""), 22), role.name, role.hint, "本気の店があると、ここで腕を上げた冒険者がそちらへ向かう" if role.id == "easy" else "満足度の高いやさしい店があると、毎月 認知度が上がる" if role.id == "hunt" else "中を作る画面のむずかしさで変わる"], 14)
	_rival_note(box, d)
	_copy_note(box, d)
	_named_note(box, d)
	_trend_note(box, d)
	var theme := Core.monthTheme(s)
	if theme.get("mix") != null:
		_text(box, "%s[color=#f3dca0][b]今月のお題「%s」[/b][/color]　%s" % [UI.icon_bb("ui_theme", 22), theme.name, theme.hint], 14)
	var r1 := _row(box)
	var rb := _btn(r1, "ダンジョンの中を作る", func(): open_rooms(d), 210, 44)
	if not rooms.ok:
		rb.add_theme_color_override("font_color", Color("#ffd27a"))
	_btn(r1, "のぞく（来月の予想）", func(): open_patrol(d, G.forecastMonth(d), "%sの巡回：来月の予想" % d.name), 210, 44)
	if d.last.get("visitors", 0):
		_btn(r1, "先月の様子を見る", func(): open_patrol(d, d.last, "%sの巡回：先月の記録" % d.name, d.lastWalk), 210, 44)
	if rooms.ok:
		_text(box, "[color=#b9aacd]1マスのストレス %.1f・くらいマス%s・入口%s[/color]" % [rooms.stressPerStep, Core.js_str(rooms.dark), "広い" if rooms.entranceWide else "せまい"], 14)
	# 魔物
	var dr: Dictionary = draft.get(d.id, {})
	draft[d.id] = dr
	var keys := G.monsterRanks()
	if not keys.has(dr.get("monster", "")):
		dr.monster = keys[0]
	if not dr.has("mq"):
		dr.mq = 5
	if not dr.has("item") or not Core.CHEST_IDS.has(dr.item):
		dr.item = "coins"
	if not dr.has("tq"):
		dr.tq = 3
	_monster_market(box)
	_heading(box, "１ 魔物をえらぶ")
	var mrow := _row(box)
	var marked: bool = s.turn >= Core.MONSTER_MARKET_FROM
	for key in keys:
		var mk := _market_mark(G.monsterMarket(key)) if marked else ""
		var b := UI.set_icon(_btn(mrow, "%s\n１匹%d魔貨%s" % [G.monsterLabel(key), G.monsterBuyPrice(key), " " + mk if mk != "" else ""], func(): dr.monster = key; refresh(false), 136, 48), UI.ICON_MONSTERS.get(G.parseMonsterKey(key).monster.id, ""), 36)
		var mid: String = G.parseMonsterKey(key).monster.id
		var foe := Core.monsterFoeText(mid)
		b.tooltip_text = "%s\n買って店に置く魔物（消耗品）%s" % [G.monsterLabel(key), "\n" + foe if foe != "" else ""]
		b.toggle_mode = true
		b.button_pressed = dr.monster == key
		if mk == "▲高い":
			b.add_theme_color_override("font_color", Color(RateChart.MK_UP))
		elif mk == "▼安い":
			b.add_theme_color_override("font_color", Color(RateChart.MK_DOWN))
	var key: String = dr.monster
	var room := G.dungeonCapacity(d) - garrison
	var stock := int(s.monsters.get(key, 0))
	var qrow := _row(box)
	for n in [1, 5, 10]:
		var b := _btn(qrow, "%d匹" % n, func(): dr.mq = n; refresh(false), 70)
		b.toggle_mode = true
		b.button_pressed = dr.mq == n
	_btn(qrow, "置けるだけ", func(): dr.mq = maxi(1, room); refresh(false), 110)
	var mq: int = dr.mq
	var usual := "（いつものねだんなら%d魔貨）" % (G.monsterCost(key) * mq) if G.monsterBuyPrice(key) != G.monsterCost(key) else ""
	_text(box, "%d匹買うと %d魔貨%s / 手持ち %d匹 / 空き %d匹\n[color=#b9aacd]%s[/color]" % [mq, G.monsterBuyPrice(key) * mq, usual, stock, room, _monster_role(G.parseMonsterKey(key).monster.id)], 14)
	var arow := _row(box)
	_btn(arow, "魔物を買う", func(): G.buyMonsters(key, mq); refresh(), 136).disabled = locked or G.monsterBuyPrice(key) * mq > s.maka
	_btn(arow, "手持ちから置く", func(): G.deployMonsters(d, key, mq); refresh(), 136).disabled = locked or mq > stock or mq > room
	_btn(arow, "手持ちにもどす", func(): G.deployMonsters(d, key, mq, true); refresh(), 136).disabled = locked or mq > int(d.garrison.get(key, 0))
	var locked_m: Array = G.MONSTERS.slice(s.research.monsterTypes)
	if locked_m.size():
		_text(box, "[color=#b9aacd]研究でふえる魔物：%s[/color]" % "・".join(locked_m.map(func(m): return m.name)), 13)
	# 宝
	_heading(box, "２ 宝箱に入れる")
	_text(box, "いまの中身：[b]%s[/b]" % Core.chestText(d.chest), 14)
	var trow := _row(box)
	for id in Core.CHEST_IDS:
		var t: Dictionary = Core.chestItems[id]
		var b := UI.set_icon(_btn(trow, "%s\n素材%s" % [t.name, Core.js_str(t.cost)], func(): dr.item = id; refresh(false), 136, 48), UI.ICON_CHEST.get(id, ""), 32)
		b.toggle_mode = true
		b.button_pressed = dr.item == id
	var item: Dictionary = Core.chestItems[dr.item]
	var tq_row := _row(box)
	for n in [1, 3, 5]:
		var b := _btn(tq_row, "%d個" % n, func(): dr.tq = n; refresh(false), 70)
		b.toggle_mode = true
		b.button_pressed = dr.tq == n
	_btn(tq_row, "作れるだけ", func(): dr.tq = maxi(1, int(s.material / maxf(1, item.cost))); refresh(false), 110)
	var tq: int = dr.tq
	_text(box, "【%s】%s\n必要な素材 %s / 持っている素材 %s" % [item.kind, item.hint, Core.js_str(item.cost * tq), Core.js_str(s.material)], 14)
	_btn(box, "作って宝箱に入れる", func(): G.placeTreasure(d, dr.item, tq); refresh(), 0, 40).disabled = locked or item.cost * tq > s.material
	_text(box, "[color=#b9aacd]いい宝ほど強い冒険者が来て、持ち帰られると口コミで評判が上がります。中身が地味だと、ものたりなく感じます。[/color]", 13)
	# 宣伝
	_heading(box, "３ 宣伝（認知度 %s）" % Core.js_str(G.js_round(d.awareness)))
	_text(box, "[color=#b9aacd]認知度が高いほど冒険者が来ます。満足した冒険者の口コミでも上がり、営業しないと下がります。%s[/color]" % ("噂を流す・街の人の調査は宣伝部でできます。" if G.deptOpen("pr") else "宣伝は、会社が育つと ミルカが宣伝部を作ってくれます。"), 13)
	if G.deptOpen("pr"):
		_btn(box, "宣伝部へ", func(): open_view("depts", "pr"), 0, 38)
	_balance(box, d)
	# 守りと修理
	_heading(box, "ボス・守りの設定")
	_text(box, "%s Lv%s %s" % [boss.name, Core.js_str(boss.level), "けがで休養中・あと%sか月" % Core.js_str(boss.injury) if boss.injury else "勤務中"] if Core.truthy(d.bossId) else "ボスがいません", 14)
	var cover = Core.standIn(G.state, d)
	if cover != null:
		_text(box, "[color=#b9aacd]ボスが休むあいだも店は開けます。代わりにボスを務めるのは %s。%s[/color]" % ["非番の" + String(cover.name) if cover.person != null and not cover.sub else "サブボスの" + String(cover.name) if cover.sub else "臨時の代役（弱い）", "非番の魔族（役職のない社員）がいると、代わりが強くなります。" if cover.person == null else "休むのも仕事のうち。"], 13)
	_text(box, G.keeperText(d), 13)
	var lrow := _row(box)
	_btn(lrow, "社員名簿で採用・任命・育成", func(): open_view("admin", "people"), 240)
	if G.deptOpen("craft"):
		_btn(lrow, "製作部で宝を作る", func(): open_view("workshop", d.id), 170)
	_text(box, "強い敵が来たら", 14)
	var prow := _row(box)
	for opt in [["safe", "早めに逃げる"], ["hold", "最後まで戦う"]]:
		var b := _btn(prow, opt[1], func(): d.retreat = opt[0]; refresh(), 150)
		b.toggle_mode = true
		b.button_pressed = d.retreat == opt[0]
	_text(box, "[color=#b9aacd]早めに逃げると魔物とボスの被害が減りますが、残った宝の半分と建物のじょうぶさ１を失います。最後まで戦うと宝と建物を守れますが、魔物の被害が増え、ボスのけがが長引きます（けがの間は代わりの魔族が店を開けます）。[/color]", 13)
	_text(box, "逃げた冒険者の落とし物", 14)
	var drow := _row(box)
	var shop: Dictionary = G.state.townShop
	for pid in ["sell", "chest", "return", "shop"]:
		if pid == "shop" and not shop.built:
			continue
		var db := _btn(drow, Core.DROP_POLICIES[pid].name, func(): d.dropPolicy = pid; refresh(), 150)
		db.toggle_mode = true
		db.button_pressed = d.dropPolicy == pid
	_text(box, "[color=#b9aacd]%s[/color]" % Core.DROP_POLICIES[d.dropPolicy].hint, 13)
	# 街の店（改善指示7）：ヴィータを売れるようになってから
	if G.marketReady():
		var srow := _row(box)
		if not shop.built:
			var shop_ready: bool = int(G.state.turn) >= 13 or G.state.dungeons.size() >= 2
			var sb := _btn(srow, "人間の街に店を開く（%s魔貨）" % Core.js_str(Core.TOWN_SHOP.cost), func(): _shop_op("openTownShop", []), 280)
			sb.disabled = locked or not shop_ready or G.state.maka < Core.TOWN_SHOP.cost
			if not shop_ready:
				sb.tooltip_text = "店が2つになるか、13か月目から開きます"
				_text(box, "[color=#b9aacd]街の店：店が2つになるか、13か月目から開きます[/color]", 13)
			_text(box, "[color=#b9aacd]街の店：落とし物（回収品）を棚にならべ、毎月すこしずつ ふつうの%s倍で人間に売る店。売り上げはゴールド（人間のお金）で入り、両替所で魔貨にかえる。売れすぎると目立って、ダンジョンの警戒が上がる。[/color]" % Core.js_str(Core.TOWN_SHOP.markup), 13)
		else:
			_btn(srow, "売れ残りをこの店の宝箱へ", func(): _shop_op("shopToChest", [d.id]), 250).disabled = locked or shop.stock < int(Core.chestItems.coins.cost)
			_text(box, "[color=#b9aacd]街の店：棚に%s魔貨ぶん。先月は%s魔貨ぶん売れた（1か月に%s魔貨ぶんをこえて売れると目立つ）。手元のゴールド %s（両替所で魔貨にかえる）。[/color]" % [Core.js_str(shop.stock), Core.js_str(shop.lastSold), Core.js_str(Core.TOWN_SHOP.loud), Core.js_str(G.state.gold)], 13)
	var grow := _row(box)
	_btn(grow, "修復 素材20", func(): G.repairDungeon(d); refresh(), 120).disabled = locked
	_btn(grow, "店舗一覧で移転・拡張・解体", func(): open_view("admin", "facilities"), 250)
	# 二つ名と名前
	_text(box, "[color=#f3dca0][b]%s・%s[/b][/color]" % [Core.dungeonKinds[d.kind].name, G.dungeonIdentity(d)], 15)
	var nrow := _row(box)
	var name_edit := LineEdit.new()
	name_edit.text = d.name
	name_edit.max_length = 24
	name_edit.custom_minimum_size = Vector2(250, 38)
	name_edit.add_theme_font_size_override("font_size", 15)
	nrow.add_child(name_edit)
	_btn(nrow, "名前を変える", func(): if G.renameDungeon(d, name_edit.text): refresh(), 150)
	# 先月のけっか
	var last: Dictionary = d.last
	_heading(box, "先月のけっか")
	if last.get("visitors", 0):
		_text(box, "来た人 [b]%s人[/b]　倒した人 [b]%s人[/b]　帰った人 [b]%s人[/b]\n営業のもうけ（ねうち） [b][color=%s]%s[/color][/b]\n%sヴィータ %s（ダメージで %s ＋ 倒して %s）\n[color=#b9aacd]ヴィータのねうち %s ＋ 帰った人の落とし物 %s魔貨 − 消耗品や運営の費用 %s[/color]\n満足度 %s（%s） / 認知度 %s" % [Core.js_str(last.visitors), Core.js_str(last.souls), Core.js_str(last.get("escaped", 0)), "#ef7a6a" if last.profit < 0 else "#7fd38a", _signed(last.profit), UI.icon_bb(UI.ICON_VITA, 20), Core.js_str(last.get("vita", 0)), Core.js_str(last.get("vitaHurt", 0)), Core.js_str(last.get("vitaKill", 0)), Core.js_str(last.get("revenue", 0)), Core.js_str(last.get("drops", 0)), Core.js_str(last.get("cost", 0)), Core.js_str(last.get("satisfaction", "―")), Sim.mood(_last_counts(last)).label, Core.js_str(G.js_round(d.awareness))])
		_outcome(box, _last_counts(last), 420)
		var advice := G.lossAdvice(last)
		if advice != "":
			_text(box, "[color=#ffb08a]%s[/color]" % advice, 14)
		_text(box, "[color=#b9aacd]ヴィータは売ってはじめて魔貨になります。この店が今月直接払った運営費は%s魔貨。売上のうち、もうけの割合 %s%% / 魔物の消費 %s匹[/color]" % [Core.js_str(last.get("upkeep", 0)), Core.js_str(last.get("margin", 0)), Core.js_str(last.get("monsterLoss", 0))], 13)
	_threat(box, d)
	_text(box, "評価 %s%.1f / 建物のじょうぶさ %s/3\n%s" % [UI.star_bb(), d.rating, Core.js_str(d.integrity), UI.esc(last.get("reason", "")) if Core.truthy(last.get("reason")) else "まだ営業していません。１か月進めると結果が出ます。"], 14)
	if route != null:
		_text(box, "[color=#b9aacd]冒険者が来る街：%s%s（%s） / 道のり：%s\n%s[/color]" % [_city_bb(route.city), route.city.name, G.cityKindName(route.city), "近い" if route.d < 145 else "ほどよい" if route.d < 300 else "遠い", _crowd_bb(route.city)], 14)
	else:
		_text(box, "[color=#ef7a6a]街から陸の道がつながっていません。冒険者は来られません。[/color]", 14)
	# 魔導掲示板（生還した冒険者の口コミ）
	_heading(box, "魔導掲示板")
	if d.reviews.size():
		var lines := []
		for rv in d.reviews:
			lines.append("%s%s [color=#b9aacd]冒険者Lv%s・%sか月目[/color]\n%s" % [UI.stars_bb(int(rv.stars), 16, true), "", Core.js_str(rv.level), Core.js_str(rv.month), UI.esc(rv.text)])
		_text(box, "\n".join(lines), 14)
	else:
		_text(box, "[color=#b9aacd]生還した冒険者が、ここに口コミを書きます。[/color]", 14)

# 帰り方の帯と、その下の割合（outcomeBarHTML）
func _outcome(box: Control, counts: Dictionary, w: float) -> void:
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(w, 14)
	box.add_child(bar)
	UI.outcome_bar(bar, Rect2(0, 0, w, 14), counts)
	var total := 0.0
	for k in Sim.OUTCOMES:
		total += float(counts.get(k, 0))
	total = maxf(total, 1)
	var parts := []
	for k in Sim.OUTCOMES:
		parts.append("%s%s %d%%" % [UI.icon_bb(UI.ICON_OUTCOMES[k], 18), G.OUTCOME_SHORT[k], int(G.js_round(float(counts.get(k, 0)) / total * 100))])
	_text(box, "　".join(parts), 13)

# 倒す割合（experience.js の battleComparisonHTML）
func _balance(box: VBoxContainer, d: Dictionary) -> void:
	var f := G.forecastBattle(d)
	_heading(box, "倒す割合（予想：%s）" % f.mood.label)
	var lines := ["[b]次に来る冒険者の予想：Lv%s[/b]" % Core.js_str(f.level)]
	var effect = G.state.get("monthEffect")
	if effect is Dictionary:
		lines.append("[color=#f3c070]次の１か月だけ：%s[/color]" % ("冒険者Lv＋%s" % Core.js_str(effect.level) if effect.get("level", 0) else "来訪者%s" % ("半分" if effect.visitors == 0.5 else "25%アップ")))
	lines.append("冒険者%d人を歩かせた予想 ／ 予想満足度 [b]%s[/b]（%s）" % [G.FORECAST_VISITORS, Core.js_str(f.satisfaction), f.mood.label])
	_text(box, "\n".join(lines), 14)
	_outcome(box, f.counts, 420)
	var thrill := {"dull": "だれも倒れない安全すぎる店は「つまらない」と口コミが広まりにくい。奥に魔物を足そう", "thrill": "倒れる人が1割前後：「危ないけど面白い店」として口コミがよく広まる", "usual": "倒れる人が多め。1割前後にすると口コミがいちばん広まる", "scary": "倒れる人が多すぎ：「こわい店」として口コミが広まりにくく、街の警戒も上がる"}
	_text(box, "[color=#b9aacd]%s[/color]" % thrill[Core.thrillKind(float(f.rate))], 13)
	# この形のまま40人来たら、口コミで評価がどうなるか（直近50人の平均）
	var guard: float = Core.deptEffect(G.state, "pr").guard
	var month_reviews := Core.monthReviews(f.counts, int(f.sim.treasureTaken), guard, str(d.id), int(G.state.turn), int(f.sim.get("earlyFled", 0)))
	var after := Core.reviewPreview(d, month_reviews)
	var scary: int = month_reviews.size() - int(f.counts.satisfied + f.counts.pinch + f.counts.bored + f.counts.stressed)
	_text(box, "口コミの予想：評価 %s%.1f → [b]%s%.1f[/b]（直近%d人の平均）" % [UI.star_bb(), d.rating, UI.star_bb(), after, Core.REVIEW_MAX], 14)
	if scary > 0:
		_text(box, "[color=#ffb08a]倒しすぎると、「こわい店」の★1の口コミが%d件つきそう%s[/color]" % [scary, "。宣伝部の広報のおかげで %d%%へっている" % int(G.js_round(guard * 100)) if guard else "。宣伝部に担当がいると、広報でへらせる"], 14)
	var mx: float = maxf(maxf(f.power, f.pressure), 1)
	for row in [["ダンジョンの守り", f.power, Color("#8fb6ff")], ["冒険者の戦力", f.pressure, Color("#ef7a6a")]]:
		var line := Control.new()
		line.custom_minimum_size = Vector2(420, 22)
		box.add_child(line)
		UI.label(line, row[0], Vector2(0, 0), 14, UI.TEXT)
		var back := ColorRect.new()
		back.color = Color(0, 0, 0, 0.45)
		back.position = Vector2(140, 5)
		back.size = Vector2(220, 12)
		line.add_child(back)
		var fill := ColorRect.new()
		fill.color = row[2]
		fill.position = back.position
		fill.size = Vector2(220 * clampf(float(row[1]) / mx, 0, 1), 12)
		line.add_child(fill)
		UI.label(line, Core.js_str(G.js_round(row[1])), Vector2(370, 0), 14, UI.GOLD)
	_text(box, f.warning, 14)

# ライバル（ゾルガ）のねぐらが近いとき（management.js の rivalNoteHTML）
func _rival_note(box: Control, d: Dictionary) -> void:
	if not G.state.talksSeen.has("rivalAppear"):
		return
	var lair = Core.rivalLair(G.state, d)
	if lair == null:
		return
	var r := Core.rival(G.state)
	var f: float = Core.rivalFactor(G.state, d)
	var how := "こちらの満足度（%s）が上。冒険者がこちらに流れてくる（来る人×%s）" % [Core.js_str(d.last.get("satisfaction")), Core.js_str(f)] if f > 1 else "まだ評判がない。冒険者をとられている（来る人×%s）" % Core.js_str(f) if f == Core.RIVAL.fresh else "ゾルガの評判（満足度%s）に負けて、冒険者をとられている（来る人×%s）" % [Core.js_str(r.mood), Core.js_str(f)]
	_text(box, "[color=%s][b]%sのそばに、%sのねぐら[/b][/color]\n%s" % ["#7fd38a" if f > 1 else "#ef7a6a", lair.city, r.name, how], 14)

# まねっこダンジョン（他社・子会社）
func _copy_note(box: Control, d: Dictionary) -> void:
	var t: String = G.copyNoteText(d)
	if t == "":
		return
	var owned := t.begins_with("子会社")
	_text(box, "%s[color=%s]%s[/color]" % [UI.icon_bb("ui_subsidiary" if owned else "ui_copycat", 22), "#7fd38a" if owned else "#ef7a6a", t], 14)
	if not owned:
		_btn(box, "店舗一覧で買う", func(): open_view("admin", "facilities"), 0, 34)

# 今月この店に来るネームド冒険者
func _named_note(box: Control, d: Dictionary) -> void:
	var plan = G.state.named.plan
	if plan == null or plan.dungeonId != d.id:
		return
	var n = Core.namedInfo(plan.id)
	if n == null:
		return
	var m := Core.namedMet(G.state, n.id)
	_text(box, "[color=#f3dca0][b]今月、ネームド冒険者の%sが来る！[/b][/color]　Lv%d・%s・%sが好き（なかよし度：%s）\n%s\n[color=#b9aacd]倒す → ヴィータ%s。でも「こわい店」の★1が%d件・認知度%s、もう来ない。\n満足して帰す → 魔導掲示板で宣伝（★5の口コミと認知度が上がる）。ものたりない・つかれた → 少しわるい口コミ。[/color]" % [n.name, n.level, _adv_bb(n.job, n.type), "%sのダンジョン" % Core.dungeonKinds[n.kind].name, Core.NAMED_FRIEND[m.friend], n.personality, Core.js_str(n.vita), int(Core.NAMED_LOSS.reviews), Core.js_str(Core.NAMED_LOSS.awareness)], 14)

# はやり（魔導掲示板）がこの店に効いているとき。知らないはやり（兆しで宣伝部がいない）は出さない
func _trend_note(box: Control, d: Dictionary) -> void:
	if not G.snsReady():
		return
	var t: Dictionary = Core.trendKnown(G.state).now
	if t.is_empty():
		return
	var f := Core.trendVisit(G.state, d)
	var name := G.trendName(t)
	var why := "%sの店だから" % name if t.kind == "dungeon" else "%sを置いているから" % name
	if t.phase == "sign":
		_text(box, "%s[color=#f3dca0][b]はやりの兆し：%s[/b][/color]　まだ来る人は変わらない。いまのうちに準備すると得をするかも" % [UI.icon_bb("trend_sign", 22), name], 14)
	elif f != 1.0:
		_text(box, "%s[color=%s][b]はやり：%s「%s」[/b][/color]　%s、来る人 ×%s" % [UI.icon_bb(UI.ICON_TRENDS.get(t.phase, ""), 22), "#7fd38a" if f > 1 else "#ef7a6a", name, t.name, why, Core.js_str(f)], 14)
	else:
		_text(box, "%s[color=#b9aacd][b]はやり：%s「%s」[/b]　%s[/color]" % [UI.icon_bb(UI.ICON_TRENDS.get(t.phase, ""), 22), name, t.name, "この店には効いていない（%s）" % ("作り方がちがう" if t.kind == "dungeon" else "%sを置くと来る人が ×%s" % [name, Core.js_str(t.visit)])], 14)

static func _signed(n) -> String:
	return ("+" if n > 0 else "") + Core.js_str(n)

static func _last_counts(r: Dictionary) -> Dictionary:
	return {"satisfied": r.get("satisfied", 0), "pinch": r.get("pinch", 0), "stressed": r.get("stressed", 0), "bored": r.get("bored", 0), "defeated": r.get("souls", 0)}

# ===== まん中の小窓：月末の結果・両替所・素材のお店・できごと =====
func _open_modal(which: String) -> void:
	G.state.resourcesOpen = which == "resources"
	G.state.marketOpen = which == "market" and G.marketReady()
	if which == "report":
		G.state.reportOpen = true

func _close_modal() -> void:
	sns_open = false
	G.state.resourcesOpen = false
	G.state.marketOpen = false
	G.state.reportOpen = false
	G.state.eventOpen = false
	refresh(false)

func _modal() -> void:
	var s: Dictionary = G.state
	var event = G.pendingStoryEvent() if s.get("eventOpen", false) else null
	var market_open: bool = s.get("marketOpen", false)
	var resources_open: bool = s.get("resourcesOpen", false)
	var key := "event" if event != null else "resources" if resources_open else "market" if market_open else "sns" if sns_open else "report" if s.get("reportOpen", false) else ""
	# 同じ小窓を描き直すときは、スクロールの位置を保つ
	var keep := 0
	if modal != null:
		if key == modal_key and modal_scroll != null:
			keep = modal_scroll.scroll_vertical
		modal.queue_free()
		modal = null
	modal_scroll = null
	modal_key = key
	if key == "":
		return
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.55)
	modal.size = size
	add_child(modal)
	var p := UI.panel(modal, Rect2(220, 40, 840, 640))
	var title := ""
	if event != null:
		title = event.title
	elif resources_open:
		title = "素材のお店・お助け便"
	elif market_open:
		title = "両替所 / %sか月目のヴィータの相場" % Core.js_str(G.vitaMonth())
	elif key == "sns":
		title = "魔導掲示板 / %sか月目" % Core.js_str(s.turn)
	else:
		title = "%sか月目のけっか" % Core.js_str(s.turn - 1)
	UI.label(p, title, Vector2(20, 14), 22, UI.GOLD)
	if s.settlement == null:
		UI.button(p, "とじる", Rect2(744, 12, 82, 34), _close_modal, 18)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(16, 56)
	scroll.size = Vector2(808, 568)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(scroll)
	modal_scroll = scroll
	scroll.set_deferred("scroll_vertical", keep)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(784, 0)
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	if event != null:
		_text(box, UI.esc(event.text), 17)
		for i in event.choices.size():
			# えらんでも月は進めない（JS と同じ。もう一度「１か月進める」を押す）。えらべなかったときは小窓を残す
			_btn(box, event.choices[i], func(): G.resolveStoryEvent(i); refresh(), 0, 48)
	elif resources_open:
		_resources(box)
	elif market_open:
		_market(box)
	elif key == "sns":
		_sns(box)
	else:
		_report(box)

# 魔導掲示板：ミルカの報告・はやりの説明・今月の書きこみ
func _sns(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	_text(box, "[color=#f3dca0][b]ミルカの報告[/b][/color]\n" + "\n".join(G.snsReport().map(func(l): return UI.esc(l))), 16)
	_text(box, "[color=#b9aacd]はやり：人間の街で、ある魔物やダンジョンの作り方が急に人気になること。「兆し」→「噂」→「ブーム」→「終わり」と進みます。先に気づいて準備した人が得をし、ブームのあとに買いすぎていると損をします。[/color]", 13)
	# お忍び：魔王が自分で街へ（月に1回）。兆し・来月の見通し・ヴィータのねだんがわかるが、見つかると警戒が上がる
	var went: bool = s.incognitoMonth == s.turn
	var locked: bool = s.settlement != null or Core.truthy(s.outcome)
	var r := _row(box)
	_btn(r, "今月は街へ行った" if went else "お忍びで街へ（%s魔貨）" % Core.js_str(Core.INCOGNITO.cost), func(): _incognito(), 260, 44).disabled = went or locked or s.maka < Core.INCOGNITO.cost
	_text(r, "[color=#b9aacd]変装して人間の街へ。はやりの兆し・来月の見通し・ヴィータのねだんの動きを聞けます。でも%d%%くらいで見つかって、公開中の店の警戒が%d上がります。[/color]" % [int(Core.INCOGNITO.found * 100), int(Core.INCOGNITO.threat)], 13).custom_minimum_size.x = 500
	_heading(box, "今月の書きこみ")
	# 倒したネームド冒険者は、もう書きこまない
	var gone: Array = Core.NAMED.filter(func(n): return Core.namedMet(s, n.id).gone).map(func(n): return n.name)
	for post in G.namedPosts() + Core.snsPosts(s.seed, s.turn).filter(func(p): return not gone.has(p.user)):
		var card := PanelContainer.new()
		var cs := UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6)
		cs.content_margin_left = 10
		cs.content_margin_right = 10
		cs.content_margin_top = 4
		cs.content_margin_bottom = 4
		card.add_theme_stylebox_override("panel", cs)
		box.add_child(card)
		var t := _text(card, "[color=%s][b]%s[/b][/color]%s\n%s　%s[color=#ef8fa8]同感 %d[/color]" % ["#f3dca0" if post.get("named", false) else "#c9b8e8", UI.esc(post.user), "　%s[color=#f3dca0]ネームド[/color]" % UI.icon_bb("ui_named", 20) if post.get("named", false) and Core.isNamedName(post.user) else "", UI.esc(G.snsText(post)), UI.icon_bb("ui_agree", 18), int(post.likes)], 15)
		t.custom_minimum_size.x = 740
	_named_list(box)

func _gold_op(amount: int) -> void:
	var r: Dictionary = G.exchangeGold(amount)
	G.addLog(r.message)
	refresh()

func _shop_op(fn: String, args: Array) -> void:
	var r: Dictionary = G.coreOp(fn, args)
	G.addLog(r.message)
	refresh()

func _incognito() -> void:
	var r: Dictionary = G.coreOp("goIncognito", [G.state.turn])
	G.addLog(r.message)
	refresh()

# 会ったことのあるネームド冒険者（性格・好み・なかよし度）
func _named_list(box: VBoxContainer) -> void:
	var met: Dictionary = G.state.named.met
	if met.is_empty():
		return
	_heading(box, "会ったことのあるネームド冒険者")
	for n in Core.NAMED:
		if not met.has(n.id):
			continue
		var m: Dictionary = met[n.id]
		var rel := "[color=#ef7a6a]倒れて伝説になった（もう来ない）[/color]" if m.gone else "なかよし度：[b]%s[/b]（来た回数 %d）" % [Core.NAMED_FRIEND[m.friend], m.visits]
		var more := ""
		if m.gone:
			# 伝説：墓標と、あとつぎ（いれば）
			var heir = Core.namedHeir(n.id)
			more = "\n[color=#c9b8e8]街の外れに%sの墓標が立ち、冒険者たちが花をそなえている。%s[/color]" % [n.name, "あとをついで %s（Lv%d）が冒険をはじめたらしい。" % [heir.name, heir.level] if heir != null else ""]
		_text(box, "[color=#f3dca0][b]%s[/b][/color]　Lv%d・%s・%sのダンジョンが好き　%s\n[color=#b9aacd]%s[/color]%s" % [n.name, n.level, _adv_bb(n.job, n.type), Core.dungeonKinds[n.kind].name, rel, n.personality, more], 14)

func _undo_last_material_buy() -> void:
	if last_material_buy <= 0:
		return
	var n := last_material_buy
	if G.state.material < n:
		G.addLog("すでに取り消せません（素材を使用済み）")
		last_material_buy = 0
		refresh(false)
		return
	G.state.material -= n
	G.state.maka += n
	last_material_buy = 0
	G.addLog("素材%d個の購入を取り消しました（+%d魔貨）。" % [n, n])
	refresh(false)

func _resources(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var locked: bool = s.settlement != null or Core.truthy(s.outcome)
	_text(box, "素材１個＝１魔貨　／　現金 [b]%s魔貨[/b]　／　素材 [b]%s個[/b]" % [Core.js_str(s.maka), Core.js_str(s.material)], 17)
	_text(box, "[color=#b9aacd]1. 個数をえらぶ（クリックだけでは購入されません）[/color]", 14)
	var r := _row(box)
	for n in [10, 20, 50, 100]:
		var b := _btn(r, "素材 %d個（%d魔貨）" % [n, n], func(): shop_pick = n; refresh(false), 184, 44)
		b.toggle_mode = true
		b.button_pressed = shop_pick == n
	# 確認枠（払う額・残る現金・取り消し可否）
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.semi_panel_style(0.92))
	box.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)
	var can_buy: bool = (not locked) and float(s.maka) >= shop_pick
	var remain := int(s.maka) - shop_pick
	_text(cv, "[color=#f3dca0][b]2. 購入内容の確認[/b][/color]　素材 [b]%d個[/b]　／　払う額：[b]%d魔貨[/b]　／　残る現金：[b]%d魔貨[/b]\n[color=#b9aacd]※購入直後は下の「取り消す」ボタンで戻せます。[/color]" % [shop_pick, shop_pick, remain], 15)
	var act_row := _row(cv)
	var buy_lbl := "購入する（%d魔貨）" % shop_pick if can_buy else ("精算中は購入できません" if locked else "現金が足りません（あと%d魔貨）" % (shop_pick - int(s.maka)))
	var buy_btn := UI.primary(_btn(act_row, buy_lbl, func():
		G.buyMaterials(shop_pick)
		last_material_buy = shop_pick
		refresh(), 280, 46))
	buy_btn.disabled = not can_buy
	if last_material_buy > 0 and not locked:
		_btn(act_row, "直前の購入を取り消す（素材-%d・現金+%d）" % [last_material_buy, last_material_buy], _undo_last_material_buy, 320, 46)
	_text(box, "素材が32個未満で、工場がまだないときは、１回だけお助け便を頼めます。")
	var rescue_disabled: bool = Core.truthy(s.rescueUsed) or s.mines.size() > 0 or float(s.material) >= 32.0 or locked
	var rescue_lbl := "お助け便：素材50個・スライム５匹" if not rescue_disabled else ("お助け便（使用済み）" if Core.truthy(s.rescueUsed) else "お助け便（素材32個未満で解放）")
	_btn(box, rescue_lbl, func(): G.requestRescue(); refresh(), 0, 44).disabled = rescue_disabled

func _market(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var shortage := maxi(0, int(s.debt - s.maka))
	_vita_rate_board(box)
	_text(box, "手元 %s魔貨 / あと払い %s魔貨 / 支払いの不足 %d魔貨" % [Core.js_str(s.maka), Core.js_str(s.debt), shortage], 17)
	# 5: 売買の確認枠（クリック1回で即確定させない）
	if market_pending != null:
		var mp: Dictionary = market_pending
		var mc := PanelContainer.new()
		mc.add_theme_stylebox_override("panel", UI.box(Color("#2a1d3d"), UI.GOLD, 2, 6))
		box.add_child(mc)
		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 6)
		mc.add_child(mv)
		_text(mv, "[color=#ffe37a][b]取引の確認[/b][/color]　%s\n[color=#b9aacd]※確定後は取り消せません。[/color]" % UI.esc(mp.desc), 15)
		var mr := _row(mv)
		UI.primary(_btn(mr, "この内容で確定する", func():
			var fn: Callable = mp.run
			market_pending = null
			fn.call()
			refresh(), 220, 42))
		_btn(mr, "やめる", func(): market_pending = null; refresh(false), 120, 42)
	var ended: bool = Core.truthy(s.outcome)
	var have := int(s.vita)
	if shortage and have > 0 and not ended:
		var plan: Dictionary = G.shortfallSalePlan()
		var need := 0
		for it in plan.plan:
			need += int(it.count)
		_btn(box, "不足分だけ売る（ヴィータ%s）" % Core.js_str(need), func():
			market_pending = {"desc": "不足分を売る（ヴィータ%s）" % Core.js_str(need), "run": func():
				for it in G.shortfallSalePlan().plan:
					G.sellVita(int(it.count))}
			refresh(false), 0, 42)
	# 売る・取り込む（10ずつ と 全部）
	var r := _row(box)
	UI.icon_rect(r, UI.ICON_VITA, 32)
	var l := Label.new()
	l.text = "ヴィータ %s　10で %d魔貨" % [Core.js_str(have), G.vitaCash(10)]
	l.custom_minimum_size = Vector2(250, 40)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(l)
	var sell10 := mini(10, have)
	_btn(r, "10売る", func():
		market_pending = {"desc": "ヴィータを%s売る（現金+%d魔貨 → 残高%d魔貨）" % [Core.js_str(sell10), G.vitaCash(sell10), int(s.maka) + G.vitaCash(sell10)], "run": func(): G.sellVita(sell10)}
		refresh(false), 90).disabled = ended or have < 1
	_btn(r, "全部売る", func():
		market_pending = {"desc": "ヴィータを%sすべて売る（現金+%d魔貨 → 残高%d魔貨）" % [Core.js_str(have), G.vitaCash(have), int(s.maka) + G.vitaCash(have)], "run": func(): G.sellVita(have)}
		refresh(false), 100).disabled = ended or have < 1
	_btn(r, "10取り込む", func():
		market_pending = {"desc": "ヴィータを%s取り込む（魔力+%s・現金は変わりません）" % [Core.js_str(sell10), Core.js_str(sell10)], "run": func(): G.coreOp("absorbVita", [sell10])}
		refresh(false), 110).disabled = ended or have < 1
	_btn(r, "全部取り込む", func():
		market_pending = {"desc": "ヴィータを%sすべて取り込む（魔力+%s・現金は変わりません）" % [Core.js_str(have), Core.js_str(have)], "run": func(): G.coreOp("absorbVita", [have])}
		refresh(false), 130).disabled = ended or have < 1
	if have < 1:
		_text(box, "ヴィータはまだありません。冒険者が奥でこわい思いをして帰ると集まります。")
	# 買う（手数料こみ。いつも同じねだんで、どの月に売るよりも高い）
	var br := _row(box)
	var bl := Label.new()
	bl.text = "買う：10で %d魔貨（手数料こみ）" % G.vitaCost(10)
	bl.custom_minimum_size = Vector2(286, 40)
	bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	br.add_child(bl)
	for n in [10, 100]:
		var cost := G.vitaCost(n)
		_btn(br, "%s買う" % Core.js_str(n), func():
			market_pending = {"desc": "ヴィータを%s買う（現金−%d魔貨 → 残高%d魔貨）" % [Core.js_str(n), cost, int(s.maka) - cost], "run": func(): G.buyVita(n)}
			refresh(false), 100).disabled = ended or s.settlement != null or s.maka < cost
	_text(box, "[color=#b9aacd]買うねだんは、どの月に売るねだんよりも高い（手数料）。売り買いだけでは ふえません。お金が足りないときに売る、が基本です。[/color]", 13)
	# ゴールド（人間のお金）：街の店の売り上げ。月ごとのレートで魔貨とかえる（手数料つき）
	if s.gold > 0 or s.townShop.built:
		var rate: float = Core.goldRate(s.seed, s.turn)
		var nxt: float = Core.goldRate(s.seed, s.turn + 1)
		_text(box, "[color=#f3dca0][b]ゴールドの両替[/b][/color]　手元 %sゴールド　今月のレート 1ゴールド＝%s魔貨（%s）　手数料%d%%\n[color=#b9aacd]ゴールドは人間のお金。街の店の売り上げで入ります。レートは月ごとに上がり下がりします。魔貨にかえるときに手数料がかかります（ゴールドを買うことはできません）。[/color]" % [Core.js_str(s.gold), Core.js_str(rate), _market_mark(rate), int(Core.GOLD.fee * 100)], 15)
		var gr := _row(box)
		var locked_g: bool = Core.truthy(s.outcome)
		_btn(gr, "10ゴールドを魔貨に（%s魔貨）" % Core.js_str(Core.goldToMaka(s.seed, s.turn, 10)), func(): _gold_op(10), 260).disabled = locked_g or s.gold < 10
		_btn(gr, "全部を魔貨に（%s魔貨）" % Core.js_str(Core.goldToMaka(s.seed, s.turn, int(s.gold))), func(): _gold_op(int(G.state.gold)), 240).disabled = locked_g or Core.goldToMaka(s.seed, s.turn, int(s.gold)) < 1
		if G.deptOpen("finance") and Core.deptHead(s, "finance") != null:
			_text(box, "[color=#b9aacd]経理部の見通し：来月のレートは 1ゴールド＝%s魔貨。[/color]" % Core.js_str(nxt), 13)
	if s.settlement != null:
		_btn(box, "けっかにもどる", func(): G.state.marketOpen = false; G.state.reportOpen = true; refresh(false), 0, 44)

# ヴィータのニュース：今月のニュースと、先月のニュースのなごり
func _soul_news(box: VBoxContainer) -> void:
	var m := G.vitaMonth()
	var now = Core.vitaNews(G.state.seed, m)
	var prev = Core.vitaNews(G.state.seed, m - 1)
	var lines := []
	if now != null:
		lines.append("[b]ヴィータのニュース[/b]「%s」[color=%s]%s[/color]" % [now.text, RateChart.SOUL_UP if now.up else RateChart.SOUL_DOWN, _news_pct(now, false)])
	if prev != null:
		lines.append("[color=#9d90b4]先月のニュースのなごり：「%s」%s（来月には消える）[/color]" % [prev.text, _news_pct(prev, true)])
	if lines.size():
		_text(box, "\n".join(lines), 15)

func _news_pct(n: Dictionary, half: bool) -> String:
	return "%s%d%%" % ["+" if n.up else "−", int(G.js_round(n.size * (50 if half else 100)))]

# ヴィータの相場の板：いまのねだん・先月との差・この8か月のグラフ（soulRateBoardHTML）
func _vita_rate_board(box: VBoxContainer) -> void:
	_soul_news(box)
	var month := G.vitaMonth()
	var now: float = G.vitaPrice()
	var before: float = G.vitaPrice(month - 1)
	var trend := "[color=%s]▲%.2f[/color]" % [RateChart.SOUL_UP, now - before] if now > before else "[color=%s]▼%.2f[/color]" % [RateChart.SOUL_DOWN, before - now] if now < before else "[color=#b9aacd]→0.00[/color]"
	var vals := []
	for mo in RateChart.months_until(month):
		vals.append(G.vitaPrice(mo))
	var base: float = Core.VITA.base
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6))
	box.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	var t := _text(v, "%sヴィータ（人間の生命力）\n[b][color=#f3dca0]10ヴィータ＝%.1f魔貨[/color][/b] %s\n%s\n[color=#b9aacd]手持ち %s ／ 取り込むと 1つで魔力＋1[/color]" % [UI.icon_bb(UI.ICON_VITA, 28), now * 10, trend, RateChart.level_bb(vals, base), Core.js_str(G.state.vita)], 14)
	t.custom_minimum_size.x = 330
	h.add_child(RateChart.make(vals, base, null, 420, 90))
	_text(box, "[color=#b9aacd]▲▼は先月とくらべて、点線はいつものねだん。安い月は取っておき、高い月に売ることもできます。[/color]", 13)
	# 売れば現金、取り込めば成長（改善指示1-3）：取り込むと何が近づくかを見せる
	var grow: Array = Core.growthPreview(G.state)
	_text(box, "[color=#f3dca0][b]売る＝いまの現金[/b]　店を建てる・魔物を買う・給料を払う[/color]\n[color=#8fd3ff][b]取り込む＝ヴェルの成長[/b]　魔力%s：%s[/color]" % [Core.js_str(G.state.lord.power), "・".join(grow) if grow.size() else "もう いちばん上まで育った"], 14)

func _monster_role(id: String) -> String:
	var foe := Core.monsterFoeText(id)
	return str(Core.monsterRoles[id]) + ("\n" + UI.icon_bb(UI.ICON_JOBS.get(Core.MONSTER_FOE.get(id, ""), ""), 18) + foe if foe != "" else "")

# 街の種類のアイコン（文の中）
func _city_bb(city) -> String:
	return UI.icon_bb(UI.ICON_CITIES.get(G.cityKind(city), ""), 20)

# 客層の文に、多い職業のアイコンをつける
func _crowd_bb(city) -> String:
	var k := G.cityKind(city)
	var icons := ""
	if G.CITY_KINDS.has(k):
		for j in G.CITY_KINDS[k].jobs:
			if float(G.CITY_KINDS[k].jobs[j]) > 1.0:
				icons += UI.icon_bb(UI.ICON_JOBS.get(j, ""), 18)
	return icons + G.crowdText(city)

# 冒険者の職業とタイプ（アイコンつき）
func _adv_bb(job: String, type: String) -> String:
	return "%s%s・%s%s" % [UI.icon_bb(UI.ICON_JOBS.get(job, ""), 18), Sim.JOBS[job].short, UI.icon_bb(UI.ICON_TYPES.get(type, ""), 18), Sim.TYPES[type].name]

func _monster_name(id: String) -> String:
	for m in G.MONSTERS:
		if m.id == id:
			return m.name
	return "魔物"

# 魔物のニュース：今月・先月のなごり・魔物管理部の見通し（monsterNewsHTML）。仕入れは上がる＝赤・下がる＝緑
func _monster_news(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var k := G.marketKinds()
	var now = Core.monsterNews(s.seed, s.turn, k)
	var prev = Core.monsterNews(s.seed, s.turn - 1, k)
	var next = Core.monsterNews(s.seed, s.turn + 1, k) if Core.deptHead(s, "monster") != null else null
	var text := func(n): return String(n.text).replace("{m}", _monster_name(n.id))
	var lines := []
	if now != null:
		lines.append("[b]魔物のニュース[/b]「%s」[color=%s]%s %s[/color]" % [text.call(now), RateChart.MK_UP if now.up else RateChart.MK_DOWN, _monster_name(now.id), _news_pct(now, false)])
	if prev != null:
		lines.append("[color=#9d90b4]先月のニュースのなごり：「%s」%s %s（来月には消える）[/color]" % [text.call(prev), _monster_name(prev.id), _news_pct(prev, true)])
	if next != null:
		lines.append("[color=#e8e2d0]魔物管理部の見通し：来月「%s」%s %s[/color]" % [text.call(next), _monster_name(next.id), _news_pct(next, false)])
	if lines.size():
		_text(box, "\n".join(lines), 14)

# 今月の魔物の相場：種類ごとに この8か月の相場のグラフ（monsterMarketHTML）
func _monster_market(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	if s.turn < Core.MONSTER_MARKET_FROM:
		_text(box, "[color=#b9aacd]魔物の仕入れ値は、%sか月目から月ごとに上がり下がりします（相場）。[/color]" % Core.js_str(Core.MONSTER_MARKET_FROM), 13)
		return
	_monster_news(box)
	var head = Core.deptHead(s, "monster")
	_text(box, "[b]今月の魔物の相場[/b]　[color=#b9aacd]点線はいつものねだん。%s[/color]" % ("白い丸は来月の見通し（魔物管理部）" if head != null else "魔物管理部の担当がいると、来月の見通しも出ます"), 14)
	var kinds := []
	for key in G.monsterRanks():
		var id: String = G.parseMonsterKey(key).monster.id
		if not kinds.has(id):
			kinds.append(id)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for id in kinds:
		var rate := func(mo: int) -> float: return Core.monsterMarket(s.seed, mo, id, G.marketKinds())
		var cost: float = G.monsterCost("%s:lv1" % id)
		var vals := []
		for mo in RateChart.months_until(s.turn):
			vals.append(rate.call(mo) * cost)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6))
		grid.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		card.add_child(v)
		var t := _text(v, "%s%s [b][color=#f3dca0]×%.2f[/color][/b]\n[color=#b9aacd]Lv1 いつも%s → いま%d魔貨[/color]" % [UI.icon_bb(UI.ICON_MONSTERS.get(id, ""), 20), _monster_name(id), rate.call(s.turn), Core.js_str(cost), G.monsterBuyPrice("%s:lv1" % id)], 12)
		t.custom_minimum_size.x = 200
		v.add_child(RateChart.make(vals, cost, rate.call(s.turn + 1) * cost if head != null else null, 200, 44))
		var t2 := _text(v, RateChart.level_bb(vals, cost, true), 12)
		t2.custom_minimum_size.x = 200

# 相場のしるし：高い・安い・ふつう（marketMark）
func _market_mark(rate: float) -> String:
	return "▲高い" if rate >= 1.1 else "▼安い" if rate <= 0.9 else "ふつう"

class ReportTicker extends PanelContainer:
	var items: Array = []  # [{label, target, prefix, suffix, is_float, se, color}]
	var step_idx := 0
	var step_t := 0.0
	var speed_mul := 1.0
	var finished := false
	var _lbls: Array = []
	var _skip_btn: Button = null
	const STEP_DUR := 0.55

	func _ready() -> void:
		add_theme_stylebox_override("panel", UI.box(Color("#1a1026"), UI.GOLD, 1, 6))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		add_child(v)
		var hdr := HBoxContainer.new()
		v.add_child(hdr)
		var title := Label.new()
		title.text = "今月の集計（クリックでスキップ）"
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_color_override("font_color", UI.GOLD)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_child(title)
		_skip_btn = Button.new()
		_skip_btn.text = "スキップ"
		_skip_btn.add_theme_font_size_override("font_size", 14)
		_skip_btn.pressed.connect(skip)
		hdr.add_child(_skip_btn)
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 10)
		row.add_theme_constant_override("v_separation", 4)
		v.add_child(row)
		for it in items:
			var l := Label.new()
			l.add_theme_font_size_override("font_size", 15)
			l.add_theme_color_override("font_color", it.get("color", UI.TEXT))
			l.custom_minimum_size = Vector2(142, 24)
			row.add_child(l)
			_lbls.append(l)
		if finished:
			skip()
		else:
			_render()

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not finished:
			accept_event()
			skip()

	func skip() -> void:
		finished = true
		step_idx = items.size()
		if _skip_btn != null:
			_skip_btn.visible = false
		_render()

	func _process(delta: float) -> void:
		if finished or step_idx >= items.size():
			return
		step_t += delta * speed_mul
		if step_t >= STEP_DUR:
			var se_name: String = str(items[step_idx].get("se", "month"))
			UI.AudioMgr.play_se(self, se_name)
			step_idx += 1
			step_t = 0.0
			if step_idx >= items.size():
				finished = true
				if _skip_btn != null:
					_skip_btn.visible = false
		_render()

	func _render() -> void:
		for i in items.size():
			var it: Dictionary = items[i]
			var l: Label = _lbls[i]
			if i > step_idx:
				l.text = "%s：…" % it.label
			else:
				var ratio := 1.0 if i < step_idx or finished else clampf(step_t / STEP_DUR, 0.0, 1.0)
				var val: float = float(it.target) * ratio
				var num_str := ("%.1f" % val) if it.get("is_float", false) else ("%d" % int(round(val)))
				l.text = "%s：%s%s%s" % [it.label, it.get("prefix", ""), num_str, it.get("suffix", "")]

func _open_m1_reflection(s: Dictionary) -> void:
	var vis := 0
	var souls := 0
	var profit := -Core.deptWage(s)
	for r in s.monthReport:
		vis += int(r.get("visitors", 0))
		souls += int(r.get("souls", 0))
		profit += float(r.get("profit", 0))
	var d0 = s.dungeons[0] if s.dungeons.size() else null
	var star := float(d0.rating) if d0 != null else 3.0
	var rate := float(souls) / float(maxi(1, vis))
	var good_line := "1か月目の営業、おつかれさまでした！冒険者が%d人来てくれて、口コミは★%.1fです。" % [vis, star] if vis > 0 else "1か月目が終わりましたね。まずは準備を整えていきましょう！"
	var fix_line := ""
	if vis == 0:
		fix_line = "改善ポイント：まだお客が来ていません。宝箱に宝を入れて店を公開しましょう。"
	elif rate > Core.REVIEW_KILL_LINE:
		fix_line = "改善ポイント：倒す割合が%d%%と少し高めです。魔物を少し奥へ移すと口コミが伸びますよ。" % int(round(rate * 100))
	elif rate < 0.05:
		fix_line = "改善ポイント：倒す割合が低く、ものたりない印象でした。奥に魔物を足して、帰りにピンチを作りましょう。"
	elif profit < 0:
		fix_line = "改善ポイント：今月は%d魔貨の赤字でした。奥でこわい思いをさせて帰すと、ヴィータと口コミが増えて黒字に近づきますよ。" % int(round(profit))
	else:
		fix_line = "改善ポイント：黒字で好発進です！さらに宝を奥へ置くと、ヴィータと口コミがもっと伸びますよ。"
	var next_mv: String = str(G.nextMove(d0).title) if d0 != null else "次の店づくりを進めましょう。"
	var lines := [
		{"who": "secretary", "face": "smile", "text": good_line},
		{"who": "secretary", "face": "explain", "text": fix_line},
		{"who": "secretary", "face": "proud", "text": "次の一手：%s　2か月目も一緒にがんばりましょう！" % next_mv},
	]
	if talk_view != null:
		talk_view.queue_free()
		talk_view = null
	var tv := TalkView.new()
	tv.lines = lines
	tv.scene = false
	tv.state = G.state
	tv.closed.connect(func():
		if talk_view == tv:
			talk_view.queue_free()
			talk_view = null
		refresh(false))
	talk_view = tv
	add_child(tv)

func _report(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var cash: Dictionary = G.companyCashReport() if s.settlement != null or not (s.get("lastCashReport") is Dictionary) else s.lastCashReport
	var change: float = cash.get("change", 0)
	var profit := -Core.deptWage(s)
	var vita_gained := 0
	var rev_cash := 0.0
	var exp_cash := float(Core.deptWage(s))
	for r in s.monthReport:
		profit += float(r.get("profit", 0))
		vita_gained += int(r.get("vita", 0))
		rev_cash += float(r.get("revenue", 0)) + float(r.get("drops", 0))
		exp_cash += float(r.get("cost", 0))
	var soul_count := int(s.vita)
	# 4. 口コミ（公開中の店の平均★）
	var avg_star := 0.0
	var star_n := 0
	for d in s.dungeons:
		if d.opened:
			avg_star += float(d.rating)
			star_n += 1
	var star_val := avg_star / star_n if star_n > 0 else float(Core.REVIEW_START)
	# 10: 収入（ヴィータ）→収入（お金）→支出（経費）→合計→口コミ のカウントアップ演出
	var cur_m := int(s.settlement.month) if s.settlement != null else int(s.turn - 1)
	var ticker := ReportTicker.new()
	ticker.items = [
		{"label": "収入（ヴィータ）", "target": vita_gained, "prefix": "+", "suffix": "", "se": "soul", "color": Color("#8fd3ff")},
		{"label": "収入（お金）", "target": rev_cash, "prefix": "+", "suffix": "魔貨", "se": "month", "color": UI.GOOD},
		{"label": "支出（経費）", "target": exp_cash, "prefix": "-", "suffix": "魔貨", "se": "month", "color": UI.BAD},
		{"label": "合計（もうけ）", "target": profit, "prefix": "+" if profit >= 0 else "", "suffix": "魔貨", "se": "month", "color": UI.GOOD if profit >= 0 else UI.BAD},
		{"label": "口コミ", "target": star_val, "prefix": "★", "suffix": "", "is_float": true, "se": "review", "color": UI.GOLD},
	]
	ticker.speed_mul = 1.0 if cur_m <= 1 else 2.5
	ticker.finished = (report_anim_month == cur_m)
	report_anim_month = cur_m
	_voice(box)
	box.add_child(ticker)
	# 1. 現金 → 2. もうけ → 3. ヴィータ → 4. 口コミ の順で最初に出す
	var tiles := _row(box)
	for t in [["1. 現金", "%s魔貨" % Core.js_str(cash.get("closing", s.maka)), "先月比 %s魔貨" % _signed(change), change < 0],
			["2. もうけ", "%s魔貨" % _signed(profit), "黒字" if profit >= 0 else "赤字", profit < 0],
			["3. ヴィータ", "%s%s" % [UI.icon_bb(UI.ICON_VITA, 22), Core.js_str(soul_count)], "今月+%s / 売れば約%s魔貨" % [Core.js_str(vita_gained), Core.js_str(int(G.unsoldVitaCash()))], false],
			["4. 口コミ", "%s%.1f" % [UI.star_bb(), star_val], "公開中の店 %d軒" % star_n if star_n > 0 else "まだ公開前", star_n > 0 and star_val < 2.5]]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6))
		card.custom_minimum_size = Vector2(186, 0)
		tiles.add_child(card)
		_text(card, "[color=#b9aacd]%s[/color]\n[font_size=21][b][color=%s]%s[/color][/b][/font_size]\n[color=#b9aacd]%s[/color]" % [t[0], "#ef7a6a" if t[3] else "#f3dca0", t[1], t[2]], 13).custom_minimum_size.x = 172
	# 5. 立地・設計・人事の結果を1行ずつ（4.2 / 5.3 / 6.2）
	var review_lines := _monthly_cause_lines(s)
	if review_lines.size():
		_text(box, "\n".join(review_lines), 14)
	# 6. 次の一手（1つだけ）
	_text(box, "[color=#f3dca0][b]5. 次の一手[/b][/color]　" + _report_advice(s, profit, change, soul_count), 15)
	# 7. 今月の判断（現金・称号・翌月の客が目に見えて変わる大きさ）
	if s.settlement != null:
		_monthly_choice(box, s, soul_count)
	var memo := Story.monthMemoText(s)
	if memo != "" and report_detail:
		_text(box, "[color=#f3dca0][b]ミルカの簿記メモ[/b][/color]　%s" % UI.esc(Story.plain(memo)), 14)
	if G.marketReady() and report_detail:
		_soul_news(box)
	if G.snsReady() and report_detail:
		var r0 := _row(box)
		var lines := G.snsReport()
		_text(r0, "[color=#f3dca0][b]魔導掲示板[/b][/color]　%s" % UI.esc(lines[0]), 14).custom_minimum_size.x = 600
		_btn(r0, "魔導掲示板を見る", func(): sns_open = true; G.state.reportOpen = false; refresh(false), 160, 38)
	_btn(box, "くわしい内訳をとじる" if report_detail else "くわしい内訳を見る（お金の出入り・店ごとの数字）", func(): report_detail = not report_detail; refresh(false), 0, 38)
	if report_detail:
		_text(box, "[b]会社全体の魔貨の増減[/b]　手元のお金の増減 [b][color=%s]%s魔貨[/color][/b]\n月はじめ %s魔貨　ヴィータを売ったお金・落とし物 ＋%s魔貨　買い物・運営・支払い −%s魔貨　%s %s魔貨\n[color=#b9aacd]売っていないヴィータ：今のねだんで%s魔貨分。営業が黒字でも、ヴィータを売るまではお金が増えません。[/color]" % ["#ef7a6a" if change < 0 else "#7fd38a", _signed(change), Core.js_str(cash.get("opening", 0)), Core.js_str(cash.get("income", 0)), Core.js_str(cash.get("spent", 0)), "いま" if s.settlement != null else "月おわり", Core.js_str(cash.get("closing", s.maka)), Core.js_str(G.unsoldVitaCash())], 15)
	if not s.monthReport.size():
		_text(box, "営業したダンジョンはありません。")
	for i in s.monthReport.size():
		var r: Dictionary = s.monthReport[i]
		var d = s.dungeons[i] if i < s.dungeons.size() else null
		var sec := VBoxContainer.new()
		sec.add_theme_constant_override("separation", 6)
		box.add_child(sec)
		_heading(sec, r.name)
		_text(sec, "来た人 [b]%s人[/b]　倒した人 [b]%s人[/b]　帰った人 [b]%s人[/b]　もうけ [b][color=%s]%s[/color][/b]\n%sヴィータ [b]+%s[/b]（ダメージを受けて帰った人から %s ＋ 倒した人の上乗せ %s）" % [Core.js_str(r.visitors), Core.js_str(r.souls), Core.js_str(r.escaped), "#ef7a6a" if r.profit < 0 else "#7fd38a", _signed(r.profit), UI.icon_bb(UI.ICON_VITA, 20), Core.js_str(r.get("vita", 0)), Core.js_str(r.get("vitaHurt", 0)), Core.js_str(r.get("vitaKill", 0))])
		var regular := G.regularText(d, r)
		if regular != "" and report_detail:
			_text(sec, "[color=#f3dca0]%s[/color]" % UI.esc(regular), 14)
		if r.visitors and report_detail:
			_text(sec, "満足度 [b]%s[/b]（%s） ／ 認知度 %s" % [Core.js_str(r.get("satisfaction", "―")), Sim.mood(_last_counts(r)).label, Core.js_str(r.get("awareness", "―"))])
			_outcome(sec, _last_counts(r), 780)
		var drops := "帰った人の落とし物で [b]+%s魔貨[/b]。" % Core.js_str(r.drops) if r.get("drops", 0) else ""
		var taken := "（%s）" % Core.chestText(r.taken) if r.get("taken") is Dictionary and r.get("treasureTaken", 0) else ""
		if report_detail:
			_text(sec, "魔物が%s匹減り、宝が%s個持ち帰られました%s。%s" % [Core.js_str(r.monsterLoss), Core.js_str(r.treasureLoss), taken, drops], 14)
		var advice := G.lossAdvice(r)
		if advice != "":
			_text(sec, "[color=#ffb08a]%s[/color]" % advice, 14)
		if report_detail:
			_text(sec, UI.esc(r.reason), 14)
			_text(sec, "[color=#b9aacd]くわしい数字：ヴィータのねうち %s ＋ 落とし物 %s − かかった費用 %s = もうけ %s（売上のうち、もうけの割合 %s%%）\n費用のうちわけ：魔物の買い直し %s ／ 持ち帰られた宝 %s ／ 維持費・給料 %s　冒険者の平均 Lv%s[/color]" % [Core.js_str(r.get("revenue", 0)), Core.js_str(r.get("drops", 0)), Core.js_str(r.get("cost", 0)), Core.js_str(r.profit), Core.js_str(r.get("margin", 0)), Core.js_str(r.get("monsterCost", "―")), Core.js_str(r.get("treasureCost", "―")), Core.js_str(r.get("upkeep", "―")), Core.js_str(r.get("avgLevel", "―"))], 14)
		if d != null and r.visitors and d.lastWalk.size():
			_btn(sec, "この月の巡回を見る（冒険者と魔物の戦い）", func(): open_patrol(d, r, "%sの巡回：%sか月目" % [d.name, Core.js_str(s.turn - 1)], d.lastWalk), 0, 40)
	if s.settlement != null:
		var shortage := maxi(0, int(s.debt - s.maka))
		_text(box, ("あと払い %s魔貨 − 手持ちからの支払い %s魔貨 = 残り %d魔貨\n" % [Core.js_str(s.debt), Core.js_str(mini(s.maka, s.debt)), shortage] if s.debt else "") + "%s" % [("ヴィータを売ると、残りの支払いを減らせます。" if G.marketReady() else "落とし物のお金で、少しずつ返していこう。") if shortage else "支払いの準備OK。この月を終えられます。"], 16)
		var r := _row(box)
		if G.marketReady():
			_btn(r, "ヴィータを売る", func(): G.state.marketOpen = true; refresh(false), 180, 48)
		var done_m := int(s.settlement.month)
		UI.primary(_btn(r, "支払いを確認して月末を終える" if shortage else "月末を終える", func():
			G.finishSettlement()
			refresh()
			if done_m == 1 and not m1_reflected:
				m1_reflected = true
				_open_m1_reflection(G.state), 280, 48))
		if shortage and G.marketReady() and G.unsoldVitaCash() > 0:
			_btn(r, "おまかせ：足りない分だけヴィータを売って月末を終える", func():
				G.autoSettle()
				refresh()
				if done_m == 1 and not m1_reflected:
					m1_reflected = true
					_open_m1_reflection(G.state), 0, 48)

# 月末のひとこと：数字の前に、社員の声（顔・名前・ふきだし）。物語の3人がいて、言うことがある月だけ
func _voice(box: VBoxContainer) -> void:
	var v = Story.monthVoice(G.state)
	if v == null:
		return
	var row := _row(box)
	var face := TextureRect.new()
	face.texture = Resume.photo_tex(str(Core.PATHS[v.who].race))
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(76, 76)
	face.texture_filter = UI.SMOOTH
	row.add_child(face)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("#2a2040"), UI.LINE, 1, 8))
	card.custom_minimum_size = Vector2(680, 76)
	row.add_child(card)
	_text(card, "[color=#f3dca0][b]%s[/b][/color]\n%s" % [UI.esc(v.name), UI.esc(v.text)], 16).custom_minimum_size.x = 650

# 4.2・6.2・7.2・8：月末報告で立地・設計・人事の結果と冒険者の声を1行ずつ出す
func _monthly_cause_lines(s: Dictionary) -> Array:
	var out: Array = []
	if s.dungeons.is_empty() or s.monthReport.is_empty():
		return out
	var d0: Dictionary = s.dungeons[0]
	var r0: Dictionary = s.monthReport[0]
	# 立地1行
	var acc = G.cityAccess(d0.x, d0.y)
	if acc != null and acc.get("city") is Dictionary:
		var ck := str(acc.city.get("kind", "village"))
		var grade := G.siteGrade(acc.d)
		var loc_msg := ""
		if ck == "port":
			loc_msg = "港町の近くなのでシーフが多く、ワナを見ぬかれやすい立地でした。"
		elif ck == "castle":
			loc_msg = "城下町の近くなので戦士が多く、粘り強い戦いが続きました。"
		elif ck == "magic":
			loc_msg = "魔法の町の近くなので魔法使いが多く、暗い道でも奥まで進まれました。"
		elif ck == "temple":
			loc_msg = "神殿の町の近くなので僧侶が多く、ピンチでも回復して粘られました。"
		elif grade == "near":
			loc_msg = "街に近いので客は多いですが、警戒が上がっています（警戒%d）。" % int(d0.threat)
		elif grade == "far":
			loc_msg = "街から遠いので客は少なめですが、強い冒険者から多くのヴィータを狙えます。"
		else:
			loc_msg = "%sの近くで、客数と警戒の釣り合いよく営業できました。" % str(acc.city.get("name", "街"))
		out.append("[color=#70c8ff][b]立地：[/b][/color]%s" % UI.esc(loc_msg))
	# 設計・口コミの声1行（成功と失敗の実感）
	var vis := int(r0.get("visitors", 0))
	var kills := int(r0.get("souls", 0))
	if vis > 0:
		var rate := float(kills) / float(vis)
		var design_msg := ""
		if rate > Core.REVIEW_KILL_LINE:
			design_msg = "倒す割合が%d%%と高すぎ、冒険者から「こわすぎる店だ…」と不評がつきました。" % int(round(rate * 100))
		elif rate < 0.05:
			design_msg = "倒す割合が%d%%と低く、冒険者から「ものたりない店だった」と口コミが伸び悩みました。" % int(round(rate * 100))
		else:
			design_msg = "倒す割合%d%%で奥まで引き込め、冒険者から「手ごたえ十分、また挑みたい！」と好評でした。" % int(round(rate * 100))
		out.append("[color=#ffe37a][b]設計：[/b][/color]%s" % UI.esc(design_msg))
	# 人事1行
	var staff_msg := ""
	var fin_p = Core.deptHead(s, "finance")
	var pr_p = Core.deptHead(s, "pr")
	var boss_p = d0.bossState if Core.truthy(d0.bossId) else null
	if fin_p != null:
		staff_msg = "経理の%sのおかげで、ヴィータの売値と資金管理が安定しました。" % str(fin_p.name)
	elif pr_p != null:
		staff_msg = "宣伝の%sのおかげで、認知度が広がり口コミの低下も抑えました。" % str(pr_p.name)
	elif boss_p != null:
		staff_msg = "ボスの%s（Lv%s）が奥を守り、店の戦力を支えました。" % [str(boss_p.name), Core.js_str(boss_p.level)]
	if staff_msg != "":
		out.append("[color=#7fd38a][b]人事：[/b][/color]%s" % UI.esc(staff_msg))
	# 育って月給が上がったボス（来月の分から）
	for d in s.dungeons:
		if Core.truthy(d.get("last")) and Core.or0(d.last.get("bossRaise")) > 0 and Core.truthy(d.bossId):
			var up_p = Core.person(s, d.bossId)
			if up_p != null:
				out.append("[color=#7fd38a][b]昇給：[/b][/color]%s" % UI.esc("%sがLv%sに育ち、来月から月給が%s魔貨になります。" % [up_p.name, Core.js_str(up_p.level), Core.js_str(up_p.wage)]))
	return out

# 7.1：月末にミルカが大きな判断を1つ出す（現金・称号・翌月の客が目に見えて変わる大きさ＋結果の予想つき）
func _monthly_choice(box: VBoxContainer, s: Dictionary, soul_count: int) -> void:
	var m := int(s.settlement.month)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("#231833"), UI.GOLD, 1, 6))
	box.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	if monthly_choice_turn == m:
		_text(v, "[color=#7fd38a][b]今月の判断（決定済み）[/b][/color]　%s" % UI.esc(monthly_choice_msg), 14).custom_minimum_size.x = 760
		return
	var row := _row(v)
	if soul_count >= 20 and G.marketReady() and m % 3 == 1:
		var est_cash := int(G.unsoldVitaCash())
		_text(v, "[color=#f3dca0][b]ミルカの今月の判断[/b][/color]　手元のヴィータ（%s）をどう動かしますか？" % Core.js_str(soul_count), 14).custom_minimum_size.x = 760
		v.move_child(row, -1)
		_btn(row, "全部売る（現金+%d・称号は進まない）" % est_cash, func():
			var c := int(G.state.vita)
			if c > 0:
				G.sellVita(c)
			monthly_choice_turn = m
			monthly_choice_msg = "ヴィータを%sすべて売り、現金を大きく増やした。" % Core.js_str(c)
			refresh(), 280, 40)
		_btn(row, "全部取り込む（魔力+%s・現金は増えない）" % Core.js_str(soul_count), func():
			var c := int(G.state.vita)
			if c > 0:
				G.coreOp("absorbVita", [c])
			monthly_choice_turn = m
			monthly_choice_msg = "ヴィータを%sすべて取り込み、魔力+%sで称号へ大きく近づいた。" % [Core.js_str(c), Core.js_str(c)]
			refresh(), 290, 40)
		_btn(row, "見送る（相場を待つ）", func():
			monthly_choice_turn = m
			monthly_choice_msg = "ヴィータは取っておき、来月の相場を待つことにした。"
			refresh(false), 170, 40)
	elif s.dungeons.size() > 0 and m % 3 == 2:
		var d0: Dictionary = s.dungeons[0]
		_text(v, "[color=#f3dca0][b]ミルカの今月の判断[/b][/color]　来月に向けて、集客投資と現金温存のどちらを選びますか？", 14).custom_minimum_size.x = 760
		v.move_child(row, -1)
		var b1 := _btn(row, "宝を増やして客を呼ぶ（素材-12・認知+10）", func():
			if G.state.material >= 12:
				G.placeTreasure(d0, "coins", 4)
				for dd in G.state.dungeons:
					if dd.opened:
						dd.awareness = minf(100.0, float(dd.awareness) + 10.0)
				monthly_choice_turn = m
				monthly_choice_msg = "宝を大きく補充し、全店の認知度+10（来月の客が増える）。"
			refresh(), 360, 40)
		b1.disabled = s.material < 12
		if b1.disabled:
			b1.tooltip_text = "素材が12足りません"
		_btn(row, "現金と素材を残す（次の店・採用に備える）", func():
			monthly_choice_turn = m
			monthly_choice_msg = "手元を残し、次の店や社員採用に備えることにした。"
			refresh(false), 360, 40)
	else:
		_text(v, "[color=#f3dca0][b]ミルカの今月の判断[/b][/color]　来月の店づくりで、ヴィータと口コミのどちらを優先しますか？", 14).custom_minimum_size.x = 760
		v.move_child(row, -1)
		var b_buy := _btn(row, "魔物を大きく補充（現金-12・スライム6匹）", func():
			if G.state.maka >= 12:
				G.buyMonsters("slime:lv1", 6)
				monthly_choice_turn = m
				monthly_choice_msg = "スライムを6匹仕入れ、来月のヴィータ集めに備えた。"
			refresh(), 310, 40)
		b_buy.disabled = s.maka < 12
		if b_buy.disabled:
			b_buy.tooltip_text = "現金が12魔貨足りません"
		var b_tr := _btn(row, "広報で口コミを守る（現金-10・認知+8・警戒-5）", func():
			if G.state.maka >= 10:
				G.state.maka -= 10
				for dd in G.state.dungeons:
					if dd.opened:
						dd.awareness = minf(100.0, float(dd.awareness) + 8.0)
						dd.threat = maxf(0.0, float(dd.threat) - 5.0)
				monthly_choice_turn = m
				monthly_choice_msg = "街へ大きく広報し、公開中の店の認知+8・警戒-5にした。"
			refresh(), 320, 40)
		b_tr.disabled = s.maka < 10 or not s.dungeons.any(func(dd): return dd.opened)
		if b_tr.disabled:
			b_tr.tooltip_text = "現金10魔貨と公開中の店が必要です"
		_btn(row, "見送る（現金温存）", func():
			monthly_choice_turn = m
			monthly_choice_msg = "今月は無理に動かず、手元の現金を温存した。"
			refresh(false), 150, 40)

# 月の結果のひとこと：赤字ならなぜか・次に何をするか。黒字でお金がへったときは、ヴィータを売っていないから
func _report_advice(s: Dictionary, profit: float, change: float, souls: int) -> String:
	if not s.monthReport.size():
		return "[color=#b9aacd]まだ営業した店がありません。店を公開すると、冒険者が来ます。[/color]"
	if profit < 0:
		var worst = null
		for r in s.monthReport:
			if worst == null or float(r.get("profit", 0)) < float(worst.get("profit", 0)):
				worst = r
		var why := G.lossAdvice(worst)
		if why == "":
			why = "冒険者がまだ来ていない店があり、維持費と給料だけがかかりました。次は魔物と宝をそろえて公開しよう"
		return "[color=#ffb08a][b]今月は赤字です。[/b]%s：%s[/color]" % [worst.name, why]
	# 黒字でも現金がない：利益は出ているのに、手元の魔貨が来月の支払いのめやすより少ない
	var fixed: float = Core.fixedCosts(s)
	if fixed > 0 and float(s.maka) < fixed:
		return "[color=#ffb08a][b]黒字ですが、現金が足りません。[/b]手元は%s魔貨、来月の維持費・給料は約%s魔貨。%s[/color]" % [Core.js_str(s.maka), Core.js_str(G.js_round(fixed)), "ヴィータを売れば約%s魔貨になります（売らずに相場が上がるのを待つと、給料が払えないかも）。" % Core.js_str(int(G.unsoldVitaCash())) if souls > 0 else "ヴィータもないので、使うお金をへらそう。払えない分は あと払い（借り）になります。"]
	if change < 0 and souls > 0:
		return "[color=#b9aacd]もうけは出ていますが、ヴィータを売っていないので現金はへりました（売っていないヴィータ 約%s魔貨ぶん）。お金が要るときは売ろう（取り込むとヴェルが育ちます）。[/color]" % Core.js_str(int(G.unsoldVitaCash()))
	return "[color=#7fd38a]黒字です。[/color][color=#b9aacd]現金・もうけ・ヴィータの3つを見て、次の月の手を決めよう。[/color]"

# ===== 会話：はじまりの物語・全画面の場面・地図の下の案内 =====
# 上から順に条件がそろった1つを出す。月末の確認中・建設の場所えらび・小窓を開いているあいだは、月末に出してよい場面だけ（場所えらびのあいだは、そのための会話 armedTalk も）。
# 中を作る・巡回観察を開いているあいだは出さない
func _update_talk() -> void:
	var s: Dictionary = G.state
	var t = null
	if not s.introSeen:
		t = {"id": "prologue", "scene": true}
	elif overlay == null:
		var blocked: bool = s.settlement != null or s.build.armed or modal != null or view != null
		t = Story.settlementTalk(s) if blocked else Story.pendingTalk(s)
		if t == null and s.build.armed and s.settlement == null and modal == null and view == null:
			t = Story.armedTalk(s)
	if t == null:
		_close_talk_view()
		return
	if talk_view != null and talk_id == t.id:
		move_child(talk_view, -1)
		return
	_close_talk_view()
	var v := TalkView.new()
	v.state = s
	v.scene = t.scene
	if t.id == "prologue":
		v.lines = Story.storyLines("prologue")
		v.done_label = "ダンジョン経営をはじめる"
	else:
		v.lines = Story.talkLines(t, s)
		v.chapter = Story.sceneTitle(t.id) if t.scene else ""
	v.closed.connect(_on_talk_closed.bind(t))
	talk_id = t.id
	talk_view = v
	add_child(v)

func _close_talk_view() -> void:
	if talk_view != null:
		talk_view.queue_free()
		talk_view = null
	talk_id = ""

func _on_talk_closed(t: Dictionary) -> void:
	_close_talk_view()
	if t.id == "prologue":
		G.state.introSeen = true
	elif Story.finishTalk(G.state, t):
		if not t.has("who"):
			G.addLog("ミルカの案内で、使えるパーツがふえました。")
	if t.get("choose", false):
		open_path_choice(t.who)
		return
	refresh()

# 道えらび（会話のあと）。えらぶか「あとで決める」と、もとの地図へもどる
func open_path_choice(who: String) -> void:
	_close_overlay()
	var v := PathChoice.new()
	v.who = who
	v.closed.connect(func(): _close_overlay(); refresh())
	v.chosen.connect(func(_m): _close_overlay(); refresh())
	overlay = v
	add_child(v)

# ===== 全画面：中を作る・巡回観察 =====
func open_rooms(d) -> void:
	if d == null:
		return
	_close_overlay()
	UI.AudioMgr.play_bgm(self, "dungeon")
	var r := Rooms.new()
	r.dungeon_id = d.id
	r.size = size
	r.closed.connect(func(): _close_overlay(); UI.AudioMgr.play_bgm(self, "map"); refresh())
	r.changed.connect(func(): refresh())
	overlay = r
	add_child(r)

func open_patrol(d: Dictionary, report: Dictionary, title: String, walk = null) -> void:
	_close_overlay()
	UI.AudioMgr.play_bgm(self, "dungeon")
	var p := Patrol.new()
	p.input = G.patrolInput(d, report, walk)
	p.title = title
	p.size = size
	p.closed.connect(func(): _close_overlay(); UI.AudioMgr.play_bgm(self, "map"); refresh(false))
	overlay = p
	add_child(p)

func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null

# ===== 地図の上の大きな小窓：社員と会社・部署・製作部・決算書・成績表 =====
func open_view(kind: String, page = null) -> void:
	_close_view()
	G.prepareCompany()
	var v: Control
	match kind:
		"admin":
			v = AdminView.new()
			if page != null:
				v.tab = page
			v.relocate.connect(_begin_relocation)
		"depts":
			if not DeptsView.any_open():
				return
			v = DeptsView.new()
			if page == "pr" and G.deptOpen("pr"):
				v.page = "pr"
			v.open_workshop.connect(func(): open_view("workshop"))
			v.open_admin.connect(func(p): open_view("admin", p))
		"workshop":
			if not G.deptOpen("craft"):
				return
			v = WorkshopView.new()
			v.setup(page if page != null else (G.state.selected.id if G.state.get("selected") is Dictionary and G.state.selected.type == "dungeon" else null))
			v.open_admin.connect(func(p): open_view("admin", p))
		"books":
			v = BooksView.new()
			v.setup()
		"score":
			v = ScoreView.new()
	if drawer != null:
		_open_drawer("")
	toast.visible = false
	v.changed.connect(func(): refresh())
	v.closed.connect(func(): _close_view(); refresh(false))
	view = v
	add_child(v)
	view_sig = hash(G.state)  # add_child で作ったばかりなので、すぐあとの refresh では作り直さない
	refresh(false)

func _close_view() -> void:
	if view != null:
		view.queue_free()
		view = null

# 移転：地図で移転先をえらぶ（company-ui.js の beginRelocation）
func _begin_relocation(id: String) -> void:
	var d = Core.find_dungeon(G.state, id)
	if d == null or Core.truthy(G.state.outcome) or G.state.settlement != null:
		return
	if d.kind == "ruin":
		G.addLog("廃墟は動かせません。")
		refresh()
		return
	_close_view()
	G.state.selected = null
	G.state.build = {"type": "dungeon", "kind": d.kind, "size": d.size, "armed": true, "relocateId": id}
	G.addLog("移転先を地図でえらぼう。素材の費用はカーソルの横に出ます。")
	refresh()

# 決算をしたら決算書を開く（books-view.js の closeYear）
func _check_books() -> void:
	var n: int = G.state.books.reports.size()
	if reports_seen < 0 or n < reports_seen:
		reports_seen = n
		return
	if n > reports_seen:
		reports_seen = n
		if view == null and overlay == null:
			call_deferred("open_view", "books")
