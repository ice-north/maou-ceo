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
const Tricks = preload("res://scripts/ui/tricks_view.gd")
const Patrol = preload("res://scripts/ui/patrol_view.gd")
const Story = preload("res://scripts/story/story.gd")
const PathChoice = preload("res://scripts/ui/path_choice.gd")
const DragScroll = preload("res://scripts/ui/drag_scroll.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")
const OpeningView = preload("res://scripts/ui/opening_view.gd")
const FirstTry = preload("res://scripts/ui/first_try_view.gd")
const MapOpen = preload("res://scripts/ui/map_open.gd")
const Resume = preload("res://scripts/ui/resume.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const ReachRow = preload("res://scripts/ui/reach_row.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")
const AdminView = preload("res://scripts/ui/admin_view.gd")
const DialogView = preload("res://scripts/ui/dialog_view.gd")
const DeptsView = preload("res://scripts/ui/depts_view.gd")
const WorkshopView = preload("res://scripts/ui/workshop_view.gd")
const StockView = preload("res://scripts/ui/stock_view.gd")
const BooksView = preload("res://scripts/ui/books_view.gd")
const NameSign = preload("res://scripts/ui/name_sign.gd")
const ClearView = preload("res://scripts/ui/clear_view.gd")
const PolicyView = preload("res://scripts/ui/policy_view.gd")
const CheckView = preload("res://scripts/ui/check_view.gd")
const SlackView = preload("res://scripts/ui/slack_view.gd")
const Slack = preload("res://scripts/core/company_slack.gd")
const WorksView = preload("res://scripts/ui/works_view.gd")
const WorkSign = preload("res://scripts/ui/work_sign.gd")
const WorksPanel = preload("res://scripts/ui/works_panel.gd")
const BuzzChart = preload("res://scripts/ui/buzz_chart.gd")
const Quiz = preload("res://scripts/core/company_quiz.gd")
const RatingShow = preload("res://scripts/ui/rating_show.gd")
const Rating = preload("res://scripts/core/company_rating.gd")
const ScoreView = preload("res://scripts/ui/score_view.gd")
const RateChart = preload("res://scripts/ui/rate_chart.gd")
const ReportBoard = preload("res://scripts/ui/report_board.gd")

# 下のコマンド（HTML 版の commandBar と同じ順）
const COMMANDS := [["build", "建設"], ["stock", "仕入れ"], ["market", "両替所"], ["sns", "魔導\n掲示板"], ["resources", "素材の\nお店"], ["people", "社員"], ["facilities", "ダンジョン"], ["goals", "目標"], ["depts", "部署"], ["research", "研究"], ["log", "記録"], ["score", "成績表"]]
const STORE_MATERIAL_GUIDE := 106  # Math.round((48 + 26 + 18) * 1.15)
const MINE_MATERIAL_GUIDE := 46    # Math.round(42 * 1.1)

var map: Control
var status_box: Control
var motion: Control  # 月が進む空の色と、お金の数え上げ（motion.gd）
var _month_text := ""
var policy_btn: Button
var works_panel: Control
var quiet: Control  # しずかな月の短い結果
var quiet_turn := -1
var check_btn: Button
var month_btn: Button
var guide_paper: Panel  # 「次にやること」の紙
var guide_text: Label
var guide_btn: Button
var guide_face: TextureRect
var commands := {}
var drawer: Panel = null
var drawer_name := ""
var detail: Panel = null
var detail_scroll: ScrollContainer = null
var detail_tab := "main"
const DETAIL_W := 548.0     # 店の詳細の中身のはば
const REVIEW_LINES := 6    # 口コミの書きこみを出す行の数（1画面におさめる）
const REASON_SHOWN := 150  # 「くわしい数字」で出す、できごとの字数
var renaming := ""         # 見出しで名前を変えているダンジョンの id（保存しない）
var last_numbers := false  # 「先月」で、わけの代わりに くわしい数字を出しているか（保存しない）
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
var work_sign: Panel  # 仕事を始めたときの知らせ（work_sign.gd）
var toast_time := 0.0
var tip: Label
var overlay: Control = null  # 中を作る・巡回観察（全画面）
var talk_view: Control = null  # 会話（全画面の場面か、地図の下の案内）
var talk_id := ""
var view_command := ""  # いま開いている画面の、下の帯のボタン
var view_sig := 0  # 小窓を作ったときの状態の hash（同じなら refresh で作り直さない）
var view: Control = null  # 社員と会社・部署・製作部・決算書・成績表（地図の上の大きな小窓）
var reports_seen := -1
var last_log := ""
# ダンジョンの詳細でえらんでいる物（ダンジョンごと）
# 5: クリック安全（素材店・市場の確認と直前取消）
var shop_pick := 20
var last_material_buy := 0
var market_pending = null
# 10: 月末カウントアップ演出と1か月目ミルカ振り返り
var report_anim_month := -1
var overlay_is_first := false  # いま開いているのが、その巡回
var report_wait := false  # 巡回を見せているあいだ、月末の報告はまだ開かない

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = size
	add_child(bg)
	# 地図は画面いっぱい。上下の帯を その上に重ねる
	map = MapView.new()
	map.size = size
	map.pad_top = 70
	map.pad_bottom = 112
	add_child(map)
	map.picked.connect(_on_pick)
	map.clicked_point.connect(_on_build_point)
	map.hovered_point.connect(_on_hover)
	motion = Motion.new()
	motion.map = map
	motion.size = size
	add_child(motion)
	# 上の帯
	var top := UI.panel(self, Rect2(0, 0, 1280, 68), _band(4))
	status_box = Control.new()
	status_box.position = Vector2(10, 7)
	top.add_child(status_box)
	motion.bar = Control.new()
	motion.bar.position = status_box.position
	motion.bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(motion.bar)
	month_btn = UI.set_icon(UI.primary(UI.button(top, "１か月進める", Rect2(1048, 7, STATUS_W, 54), _on_month, 19)), "btn_next_month", 30)
	var menu_btn := UI.set_icon(UI.button(top, "", Rect2(1221, 7, 50, 54), _toggle_menu, 22), "btn_menu", 34)
	menu_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_btn.tooltip_text = "メニュー"
	month_btn.set_meta("pad_month", true)
	menu_btn.set_meta("pad_text", "☰")  # ゲームパッドのスタートボタン・B で押す所（pad.gd）
	for i in 3:
		var b := UI.set_icon(UI.button(self, "", Rect2(16, 84 + i * 48, 42, 42), _map_tool.bind(i), 20), ["btn_zoom_in", "btn_zoom_out", "btn_fit"][i], 30)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = ["地図を拡大", "地図を縮小", "全体を見る"][i]
	# いまだけできること：年のはじめの方針と、月ごとの帳簿チェック（できないときは出さない）
	works_panel = WorksPanel.new()
	works_panel.position = Vector2(16, 340)
	add_child(works_panel)
	works_panel.picked.connect(open_view.bind("works"))
	works_panel.done.connect(_check_works)
	policy_btn = UI.set_icon(UI.button(self, "方針を決める", Rect2(16, 234, 160, 42), open_view.bind("policy"), 15), "ui_goal", 26)
	check_btn = UI.set_icon(UI.button(self, "発表会の練習", Rect2(16, 282, 160, 42), open_view.bind("check"), 15), "qual_bookkeeping", 26)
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
	var bottom := UI.panel(self, Rect2(0, 608, 1280, 112), _band(1))
	# 秘書ミルカの顔（帯の上に少し出る）。ふき出しの形の紙に、つぎにやることを言う
	guide_face = TextureRect.new()
	guide_face.position = Vector2(2, 578)
	guide_face.size = Vector2(120, 142)
	guide_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	guide_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	guide_face.texture_filter = UI.SMOOTH
	guide_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(guide_face)
	var paper := UI.ornate(Color("#f1e3c2"), Color("#d8c197"), Color("#8a6a35"), 2, 7)
	paper.inner = Color(0.5, 0.36, 0.14, 0.35)
	paper.shine = 0.6
	guide_paper = UI.panel(bottom, Rect2(122, 12, 516, 90), paper)
	var guide := guide_paper
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([Vector2(2, 30), Vector2(-11, 42), Vector2(2, 50)])
	tail.color = Color("#e6d5af")
	guide.add_child(tail)
	UI.label(guide, "次にやること", Vector2(16, 8), 14, Color("#7a5a2c"))
	guide_text = UI.label(guide, "", Vector2(16, 29), 16, Color("#2a1a08"), 356)
	guide_btn = UI.primary(UI.button(guide, "", Rect2(376, 20, 128, 50), _on_guide, 15))
	guide_btn.set_meta("pad_default", true)  # ゲームパッドで最初にえらぶ所（pad.gd）
	for c in COMMANDS:
		# アイコン36（目安32〜40）。字が2行でも入るよう、上下の余白をつめる
		commands[c[0]] = UI.tight(UI.set_icon(UI.button(bottom, c[1], Rect2(COMMAND_X, 8, 64, 98), _on_command.bind(c[0]), 13), UI.ICON_COMMANDS.get(c[0], ""), 48, true), 1, 2)
		commands[c[0]].add_theme_constant_override("h_separation", 0)  # アイコンと字のあいだ（字が2行でも枠からはみ出さない）
		if String(c[1]).contains("\n"):  # 字が2行のボタンは、行のあいだと絵をすこしつめる
			commands[c[0]].add_theme_constant_override("line_spacing", -6)
			commands[c[0]].add_theme_constant_override("icon_max_width", 34)
		if c[0] == "facilities":  # 5文字なので、枠に入る大きさに
			commands[c[0]].add_theme_font_size_override("font_size", 12)
		commands[c[0]].size.y = 98
	# お知らせ（いちばん新しい記録）
	toast = Label.new()
	toast.position = Vector2(260, 540)
	toast.size = Vector2(760, 0)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size", 16)
	var sb := UI.panel_style(true)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	toast.add_theme_stylebox_override("normal", sb)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.visible = false
	add_child(toast)
	work_sign = WorkSign.new()
	add_child(work_sign)
	last_log = G.state.log[0] if G.state.log.size() else ""
	# 地図でも、はじまりの物語でも、ずっとヴェルの曲（ユーザー指示 2026-12-29）。新しいゲームでは、暗いまま間を置いてから（_show_legend）
	if G.state.introSeen:
		UI.AudioMgr.play_bgm(self, "vel", 2.0)
	refresh()

# 上下の帯の板（画面のはしまで。地図がわのふちだけに金の線）
func _band(edge: int) -> StyleBox:
	var sb := UI.ornate(Color("#34234c") if edge == 4 else Color("#2c1c40"), Color("#1a1027") if edge == 4 else Color("#120a1b"), UI.LINE, 2)
	sb.edges = edge
	sb.inner = Color(UI.LINE.r, UI.LINE.g, UI.LINE.b, 0.3)
	sb.shadow = 10.0
	return sb

# ミルカの顔つき：あと払い・討伐隊・店の困りごとがあれば心配、進めてよければ笑顔
func _guide_mood(task: Dictionary) -> String:
	if G.state.debt > 0 or G.state.dungeons.any(func(d): return d.opened and G.threatInfo(d).coming):
		return "face_secretary_worried"
	return "face_secretary_smile" if ["month", "open", "nextGoal", "market"].has(task.action) else "face_secretary_normal"

func _process(delta: float) -> void:
	# 地図をかくす画面（社員と会社などの小窓・中を作る・巡回観察・全画面の会話）が出ている間は、海の動きを止める
	map.fx_paused = view != null or overlay != null or legend != null or first_try != null or (talk_view != null and talk_view.get("scene") == true)
	# 上の帯が見えている画面（社員など）では、払った分を その場で へらす
	motion.paused = (map.fx_paused and not (view != null and view.get("sheet") == true and overlay == null and legend == null)) or modal_key == "report"  # 結果を見おわってから、上の帯の数がうごく
	works_panel.paused = motion.paused
	_guide_shown()
	_one_gold()
	_quiet_show()
	if toast.visible:
		toast_time -= delta
		if toast_time <= 0:
			toast.visible = false

# 金のボタンは1画面に1つ。小窓や店の詳細に 押してほしいボタンがあれば、それだけを金にする。
# なければ「次にやること」。月を進めるだけのときは、右上の「１か月進める」
var guide_action := ""
func _one_gold() -> void:
	var golds: Array = get_tree().get_nodes_in_group("gold").filter(func(b): return b != guide_btn and b != month_btn and not b.disabled and b.is_visible_in_tree())
	# 上に重なっている画面ほど先（会話・中を作る・巡回 → 小窓 → 店の詳細）
	var layer := func(b: Node) -> int:
		if b.has_meta("on_top"):  # 小窓の中で、さらに上に重なる画面（会話・動きを見る）
			return 4
		return 3 if [overlay, talk_view, legend, first_try].any(func(n): return n != null and n.is_ancestor_of(b)) else 1 if [detail, drawer].any(func(n): return n != null and n.is_ancestor_of(b)) else 2
	var top := 0
	for b in golds:
		top = maxi(top, layer.call(b))
	for b in golds:
		UI.calm(b, layer.call(b) < top)
	var month := guide_action in ["month", "settlement"]
	UI.calm(month_btn, top > 0 or not month)
	UI.calm(guide_btn, top > 0 or month, true)

# 1行に入らない長いお知らせは、文の切れ目（。のあと）か、うしろの（ ）の前で行をかえる
static func _toast_lines(s: String) -> String:
	if s.length() <= 40:
		return s
	var at := s.find("。") + 1
	if at < 8 or at >= s.length() or s.length() - at > 40:
		at = s.rfind("（")
	return s if at < 8 else s.substr(0, at) + "\n" + s.substr(at)

# お知らせの帯の場所。会話が出たり とじたりしたら、すぐに動かす（会話の枠や名前の札と重ねない。ユーザー指摘 2026-12-28）
func _place_toast() -> void:
	# 店の詳細を開いているときは、お知らせを地図の左がわに寄せる（詳細を隠さない）
	# 左の引き出し（建設など）を開いているときは、右がわに寄せる
	toast.position.x = 72.0 if detail != null else 510.0 if drawer != null else 260.0
	toast.size.x = 586.0 if detail != null else 760.0
	# 会話の案内が出ているあいだは、地図の上のほうへ
	var guiding: bool = talk_view != null and not talk_view.scene
	# 店の詳細を開いているあいだも、上のほうへ（左下の「進行中」をかくさない）
	toast.size.y = 0.0
	toast.size.y = toast.get_minimum_size().y
	toast.position.y = 82.0 if detail != null else 128.0 if guiding else 596.0 - toast.size.y
	if guiding:
		talk_view.set_aside(detail != null)
		_cover_talk()

# ===== 描き直し =====
func refresh(save := true) -> void:
	G.prepareCompany()
	if G.firstPicking() and not G.state.build.armed:  # はじめの店：地図の光る所から、場所をえらんでもらう
		G.state.build.merge({"type": "dungeon", "kind": "cave", "size": 1, "armed": true, "relocateId": null}, true)
	_status()
	policy_btn.visible = false
	check_btn.visible = false
	works_panel.visible = false
	var task := nextCompanyTask()
	_guide_say(task.text)
	guide_btn.text = task.label
	guide_action = task.action
	guide_btn.add_theme_font_size_override("font_size", 16 if _wide(task.label, 16) <= GUIDE_BTN else 14)
	guide_face.texture = UI.tex(_guide_mood(task))
	guide_btn.disabled = ["done", "placing"].has(task.action)
	guide_btn.visible = not G.firstPicking() and task.action != "placing"  # 地図の光を押すときなので、押せないボタンは出さない
	month_btn.disabled = Core.truthy(G.state.outcome) or G.firstPicking() or Core.lessonOn(G.state) or G.setupOn()
	month_btn.text = "月末の確認" if G.state.settlement != null else "１か月進める"
	var has_shop: bool = G.state.dungeons.size() > 0
	var opened_any: bool = G.state.dungeons.any(func(d): return d.opened)
	var month2: bool = int(G.state.turn) >= 2 or G.state.tutorial.operated
	commands.build.visible = not G.firstPicking()
	commands.stock.visible = has_shop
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
	_side_buttons()
	_layout_commands()
	_detail()
	_modal()
	_light_commands()
	# 月末に入ったら、日がくれてから 結果を出す
	var covered: bool = overlay != null or view != null or (talk_view != null and talk_view.scene)
	if motion.month(int(G.state.turn), G.state.settlement != null, covered) and modal_key == "report":
		motion.reveal_after(modal)
	_quiet_strip()
	_check_books()
	_check_works()
	_check_slack()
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
	_guide_shown()
	map.queue_redraw()
	if G.state.log.size() and G.state.log[0] != last_log:
		last_log = G.state.log[0]
		toast.text = _toast_lines(last_log)
		toast.visible = view == null and modal == null and (quiet == null or not _quiet_free())
		toast_time = 4.0
	_place_toast()
	work_sign.position.x = 360.0 if view != null else 72.0 if detail != null else 506.0 if drawer != null else 360.0  # 左の小窓・右の詳細に重ねない
	if work_sign.look():  # 同じことを二度言わない
		toast.visible = false
	if modal != null:
		toast.visible = false
	if save:
		G.persistCompany()

# 上の帯：いま・3つのお金・素材・称号。素材は、宝を作るときや建てるときに いつも見たい（ユーザー指示 2026-12-29）。目標は「目標」の画面（admin_view の goals）で見る（ユーザー指示 2026-12-26）
# 箱は「１か月進める」まで、みんな同じ幅（ユーザー指示 2026-12-30）
const STATUS_W := 167.0
func _status() -> void:
	UI.clear(status_box)
	var s: Dictionary = G.state
	var items := [
		["今・月末の確認" if s.settlement != null else "今", "終わり" if Core.truthy(s.outcome) and Core.nextScenario(s) == "" else "%sか月目" % Core.js_str(s.settlement.month if s.settlement != null else s.turn), "ui_month"],
		["ヴィータ", Core.js_str(s.vita), UI.ICON_VITA],
		["魔貨", Core.js_str(s.maka), "ui_money"],
		["ゴールド", Core.js_str(s.gold), "ui_gold"],
		["素材", Core.js_str(s.material), "ui_materials"],
		["称号", Core.ranks[s.lord.rank].name, UI.rank_icon(s.lord.rank)],
	]
	var x := 0.0
	for i in items.size():
		var w := STATUS_W
		var plate := UI.ornate(Color("#140c1f"), Color("#241733"), Color("#8d7249") if i == 2 else Color("#54426a"), 1.2, 6)
		var p := UI.panel(status_box, Rect2(x, 0, w, 54), plate)
		x += w + 6
		UI.icon_rect(p, items[i][2], 42, Vector2(6, 6))
		UI.label(p, items[i][0], Vector2(54, 4), 13, UI.MUTED)
		var v := UI.label(p, items[i][1], Vector2(54, 20), [21, 24, 24, 24, 24, 20][i], UI.GOLD if i == 2 else UI.TEXT)
		v.clip_text = true
		v.size = Vector2(w - 58, 32)
		_fit(v)
		if i == 0:
			if _month_text != "" and _month_text != items[0][1] and "か月目" in items[0][1]:
				motion.flip_page(Rect2(x - w - 6 + 4, 4, w - 8, 46), _month_text)
			_month_text = items[0][1]
		elif i <= 3:
			var key: String = ["vita", "maka", "gold"][i - 1]
			motion.money(key, float(s[key]), v, x - 6 - w / 2)
		if i == 1 and int(s.vita) > 0:
			_status_note(p, w, UI.short_num(G.unsoldVitaCash()), "今売ると約%s魔貨（売るまでは現金ではない）" % Core.js_str(int(G.unsoldVitaCash())), UI.MUTED, true)
		if i == 2 and s.debt > 0:  # あと払いは、あるときだけ
			_status_note(p, w, "あと払い %s" % Core.js_str(s.debt), "まだ払っていないお金", Color("#ef7a6a"))
		if i == 3 and int(s.gold) > 0:
			_status_note(p, w, UI.short_num(G.goldPrice(int(s.turn)) * s.gold), "人間のお金。今の値段で約%s魔貨" % Core.js_str(int(G.goldPrice(int(s.turn)) * s.gold)), UI.MUTED, true)
		if i == 5:
			_status_note(p, w, "魔力 %s" % Core.js_str(s.lord.power), "称号を上げる力")

# 上の帯の箱の場所（「魔貨」「素材」など。会話が その箱の話をするあいだ、仕入れの画面が赤く囲む）
func _status_chip(name_: String) -> Rect2:
	for p in status_box.get_children():
		if not p.is_queued_for_deletion() and p.find_children("*", "Label", true, false).any(func(l): return l.text == name_):
			return p.get_global_rect()
	return Rect2()

# 幅に入らない長い名前・大きな数は、入るまで字を小さくする
func _fit(l: Label) -> void:
	var px := l.get_theme_font_size("font_size")
	while px > 14 and l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > l.size.x:
		px -= 1
	l.add_theme_font_size_override("font_size", px)

# 箱の右上の小さな字（右にそろえる）。coin：魔貨にした値段は、字のかわりに小さな金貨の絵をつける（「約171魔貨」と書くと、見出しに重なる）
func _status_note(p: Control, w: float, text: String, tip_text: String, color := UI.MUTED, coin := false) -> void:
	var l := UI.label(p, text, Vector2(84, 4), 13, color)
	l.size.x = w - 92
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.tooltip_text = tip_text
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	if coin:
		var tw: float = l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		l.size.x = w - 88
		UI.icon_rect(p, "ui_money", 13, Vector2(w - 4 - tw - 14, 7))

# 地図の左の、いまだけできることのボタン
func _side_buttons() -> void:
	# 小窓（建設・記録など）が左に出ている間は、かさなるので出さない
	policy_btn.visible = drawer == null and G.state.settlement == null and Core.policyOpen(G.state)
	check_btn.visible = drawer == null and G.state.talksSeen.has("bookCheck") and Quiz.ready(G.state)
	check_btn.position.y = 282 if policy_btn.visible else 234
	# 進行中の帯は、小窓が出ているあいだも かくさず、その右どなりへ（ユーザー指示 2027-01-01）。場所えらび中と、右の詳細も開いているときだけ出さない
	works_panel.visible = (drawer == null or (not G.state.build.armed and detail == null)) and int(G.state.turn) >= Core.WORKS_FROM and G.state.dungeons.size() > 0
	works_panel.position = Vector2(16, 340) if drawer == null else Vector2(506, 190)
	if works_panel.visible:
		works_panel.show_state()
	map.covers = [Rect2(16, 84, 42, 138)]
	for c in [policy_btn, check_btn, works_panel, drawer, detail]:
		if c != null and is_instance_valid(c) and not c.is_queued_for_deletion() and c.visible:
			map.covers.append(Rect2(c.position, c.size))
	_cover_talk()
	map.queue_redraw()

# 地図の下の会話の枠：うしろに、町の名前や雲の札を のぞかせない
func _cover_talk() -> void:
	if talk_view != null and is_instance_valid(talk_view) and not talk_view.scene:
		map.covers.append(talk_view._box.get_global_rect().grow(18))

# 毎月の補充は、ミルカがひとりでにする（2026-12-31：案内どおりだと、毎月「入れ直す」を押すだけになっていた）。
# はじめの3か月は1つずつ、6か月目までは「入れ直す」で自分でやって、しくみを覚えてから。メニューで「自分で」に もどせる
const AUTO_FROM := 7
static var auto_restock := true
func _auto_restock(all := false) -> void:
	var s: Dictionary = G.state
	if not auto_restock or int(s.turn) < AUTO_FROM or not s.tutorial.operated or s.settlement != null or Core.truthy(s.outcome):
		return
	# 月のはじめは、魔物や宝を替えたほうがよいダンジョンをのこす（弱い魔物と地味な宝を、また買わない）。月を進めるときは、のこり全部
	var skip: Array = [] if all else s.dungeons.filter(func(d): return _better_task(d).size() > 0).map(func(d): return d.id)
	var plan := G.restockPlan(skip)
	if not G.restockAll(skip):
		return
	var text := _restock_text(plan)
	G.addLog("%sへった分を 入れ直しました：%s（%s）" % ["これからは毎月、ミルカが入れ直します。" if int(s.turn) == AUTO_FROM and not all else "", text[0], text[1]])

# [入れ直す物, はらう物]
func _restock_text(plan: Dictionary) -> Array:
	var what: Array = ["魔物%d匹" % plan.monsters] if plan.monsters else []
	if plan.goods:
		what.append("宝%d個" % plan.goods)
	var pay: Array = ["魔貨%d" % plan.maka] if plan.maka else []
	if plan.material:
		pay.append("素材%s" % Core.js_str(plan.material))
	return ["・".join(what), "・".join(pay) if pay.size() else "手持ちから"]

# ===== 次にやること（management.js の nextCompanyTask） =====
const RESTOCK_FROM := 4
func nextCompanyTask() -> Dictionary:
	var s: Dictionary = G.state
	if Core.truthy(s.outcome):
		if Core.nextScenario(s) == "endless":
			return {"text": "目標は ぜんぶ達成！ 会社は、このまま続けられます", "label": "続ける", "action": "nextGoal"}
		if Core.nextScenario(s) != "":
			return {"text": "目標達成！ 会社はそのまま、「%s」へ進もう" % Core.scenarios[Core.nextScenario(s)].name, "label": "次の目標へ", "action": "nextGoal"}
		return {"text": s.outcome, "label": "おしまい", "action": "done"}
	if s.settlement != null:
		return {"text": "ヴィータを売るか決めて、支払いを確かめよう", "label": "月末の確認", "action": "settlement"}
	if G.firstPicking():
		return {"text": "光っている所を選んで、\nダンジョンを建てよう", "label": "場所を選ぶ", "action": "placing"}
	if s.build.armed:
		return {"text": "光っている廃墟を選ぼう" if map.ruin_picking() else "光の柱は、冒険者が多く来る所。\n地図で 建てたい場所を選ぼう" if G.nextSites().size() else "地図で建てたい場所を選ぼう", "label": "場所を選ぶ", "action": "placing"}
	if not s.dungeons.size() and not s.mines.size() and s.material < 32:  # 店ができたあとは、宝や修理に足りないときだけ言う（魔物や宝の案内をかくさない）
		return {"text": "素材が少ないよ。お店で買うか、お助け便を使おう", "label": "素材のお店", "action": "resources"}
	if not s.dungeons.size():
		return {"text": "まずはダンジョンを作ろう", "label": "建設を始める", "action": "build"}
	# 手元が 支払い1か月ぶんもない：何より先に 両替
	if s.turn >= RESTOCK_FROM and s.maka * CASH_FULL < G.cashNeed():
		var empty := _money_task()
		if empty.size():
			return empty
	# 弱い魔物・地味な宝は、入れ直す前に替える（入れ直してからだと、弱い魔物と地味な宝を また買ってしまう）
	if s.turn >= RESTOCK_FROM and s.tutorial.operated:
		for d in s.dungeons:
			var better := _better_task(d)
			if better.size():
				return better
	# 先月 へった分は、1回で入れ直せる（はじめの3か月は、1つずつ自分で）
	if s.turn >= RESTOCK_FROM and s.tutorial.operated:
		var plan := G.restockPlan()
		if plan.ok:
			var text := _restock_text(plan)
			return {"text": "先月 へった分を、まとめて入れ直そう。\n%s（%s）" % text, "label": "入れ直す", "action": "restock"}
	for d in s.dungeons:
		if G.cityAccess(d.x, d.y) == null:
			return {"text": "%sには街からの 道がありません。移転か解体で立て直そう" % d.name, "label": "場所を変える", "action": "facilities", "id": d.id}
		if Core.lessonStep(s, d) != "":  # 1つめのダンジョンを、ミルカと掘っているとちゅう
			return {"text": "%sの中を掘ろう" % d.name, "label": "中を作る", "action": "rooms", "id": d.id}
		if not Core.truthy(d.bossId):
			if not s.people.any(func(p): return Core.assignment(s, p.id) == null) and s.tutorial.operated:  # 任せられる社員がいない：先に募集
				if Core.recruitOpen(s):
					return {"text": "面接に来た3人から、%sのボスをやとおう" % d.name, "label": "面接をする", "action": "people"}
				if Core.recruitPending(s):
					continue
				return {"text": "%sのボスになる社員が いません。募集しよう" % d.name, "label": "募集を出す", "action": "people"}
			return {"text": "%sにボスを任命しよう" % d.name, "label": "社員名簿へ", "action": "list", "id": d.id}
		var rooms := Core.roomStats(d)
		if not rooms.ok:
			return {"text": "%sの中：%s" % [d.name, rooms.problem], "label": "中を作る", "action": "rooms", "id": d.id}
		if not d.integrity:
			return {"text": "%sがこわれているよ" % d.name, "label": "素材のお店" if s.material < 20 else "修理する", "action": "resources" if s.material < 20 else "dungeon", "id": d.id}
		if not G.totalGarrison(d):
			if not G.totalMonsterStock() and s.maka < 2 and int(s.vita) > 0 and G.marketReady():
				return {"text": "ヴィータを売って魔物を買うお金を作ろう", "label": "ヴィータを売る", "action": "market"}
			return {"text": "%sに魔物を置こう" % d.name, "label": "魔物を置く", "action": "stock", "page": "monster", "id": d.id}
		if Core.chestGoods(d) and not d.opened:
			return {"text": "%sの準備ができた！ 公開すると冒険者が来るよ" % d.name, "label": "公開する", "action": "open", "id": d.id}
		if not Core.chestGoods(d):
			return {"text": "%sの宝箱がからっぽだよ。%s" % [d.name, "素材が足りないので、お店で買おう" if s.material < 4 else "手持ちの素材%sで、宝を作れるよ" % Core.js_str(s.material)], "label": "素材のお店" if s.material < 4 else "宝を入れる", "action": "resources" if s.material < 4 else "stock", "page": "chest", "id": d.id}
	if int(s.vita) > 0 and G.marketReady() and (not s.tutorial.traded or s.debt):
		return {"text": "ヴィータを売ってお金にしよう（取りこむとヴェルの魔力）", "label": "ヴィータを売る", "action": "market"}
	var first = null
	for d in s.dungeons:
		if d.operatingMonths > 0:
			first = d
			break
	# はじめて中を直す：宝を奥へ（会話 chestDeep のあと、4か月目まで）
	if first != null and G.mendOn(first):
		return {"text": "%sの宝箱を、奥のボスの部屋へ動かしてみよう" % first.name, "label": "中を作る", "action": "rooms", "id": first.id}
	# 宝で来る客に守りが足りない店（会話 strongGuests のあと）
	if s.talksSeen.has("strongGuests"):
		for d in s.dungeons:
			if d.operatingMonths > 0 and Core.chestGoods(d) and G.totalGarrison(d):
				var o := G.defenceOutlook(d)
				if not o.ok:
					return {"text": "%sにLv%dの冒険者が来る。守り%dでは足りない（要る守り%d）。%s" % [d.name, o.level, int(floor(o.have)), o.need, "強い魔物を置こう" if o.weak.size() else "魔物を増やそう"], "label": "魔物を置く", "action": "stock", "page": "monster", "id": d.id}
	if first != null and not s.tutorial.rooms:
		return {"text": "%sの中を作ってみよう。「掘る」で道と部屋を作れるよ" % first.name, "label": "中を作る", "action": "rooms", "id": first.id}
	# お金の守り：支払い2か月ぶんより 少なければ 両替所へ。取り込む・建てるは、3か月ぶんあるときだけ。
	# 2つの間をあけて、「よゆうがある」の次の月に「たりない」と言わないようにする
	if s.maka * CASH_FULL < G.cashNeed() * CASH_LOW:
		var short := _money_task()
		if short.size():
			return short
	# 赤字のダンジョンは、次を建てる前に直す
	for d in s.dungeons:
		if d.operatingMonths < 2 or not (d.get("last") is Dictionary) or float(d.last.get("profit", 0)) >= 0 or int(s.turn) - int(guide_mended.get(d.id, -9)) < MEND_GAP:
			continue
		var fix := _mend_task(d)
		if fix.size():
			return fix
	var goal := Core.goals(s)
	var next_store: int = s.dungeons.size() + 1
	var wants_store: bool = s.tutorial.operated and not Core.workPending(s, "buildAt") and s.dungeons.size() < goal.config.stores
	# 2店目は、会話で「社員をやとう」「2店目」を教えてから（それより前にすすめると、ボスにする社員がいなくて行き止まりになる）。
	# 先に、ボスになる社員をさがす。自分で先に建てるのは自由
	if wants_store:
		if s.dungeons.size() == 1 and not (s.talksSeen.has("hiring") or s.talksSeen.has("secondStore")):
			wants_store = false
		elif not s.people.any(func(p): return Core.assignment(s, p.id) == null):
			if Core.recruitPending(s) and not Core.recruitOpen(s):
				wants_store = false
			else:
				if Core.recruitOpen(s):
					return {"text": "面接に来た3人から、%dつめのダンジョンのボスをやとおう" % next_store, "label": "面接をする", "action": "people"}
				return {"text": "%dつめのダンジョンには、ボスがもう1人 要ります。社員を募集しよう" % next_store, "label": "募集を出す", "action": "people"}
	if wants_store and s.material >= STORE_MATERIAL_GUIDE:
		var short := _money_task()  # 建てる前は、3か月ぶん
		if short.size():
			return short
		return {"text": "目標はダンジョン%sつ。%dつめのダンジョンを建てよう" % [Core.js_str(goal.config.stores), next_store], "label": "建設を始める", "action": "build"}
	if wants_store and not s.mines.size():
		if s.material >= MINE_MATERIAL_GUIDE:
			return {"text": "%dつめのダンジョンには 素材が約%dいるよ。先に素材を 掘る工場を 建てよう" % [next_store, STORE_MATERIAL_GUIDE], "label": "工場を建てる", "action": "buildMine"}
		return {"text": "%dつめのダンジョンの前に、工場を建てる素材（約%d）をお店で買おう" % [next_store, MINE_MATERIAL_GUIDE], "label": "素材のお店", "action": "resources", "need": MINE_MATERIAL_GUIDE}
	var tip := _tip_task(s.dungeons.size() < goal.config.stores and not Core.workPending(s, "buildAt"))
	if tip.size():
		return tip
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
		var gap_text := "魔力は足りているよ。「%s」まで配下があと%d。配下は、配置した魔物と、ダンジョンに任命した社員（1人10）です" % [next_rank.name, follower_gap]
		if idle:
			return {"text": gap_text, "label": "社員名簿へ", "action": "list"}
		if roomy != null:
			return {"text": gap_text, "label": "魔物を置く", "action": "stock", "page": "monster", "id": roomy.id}
	if next_rank != null and s.lord.rank < goal_rank and s.lord.power >= next_rank.power and follower_gap <= 0:
		var miss: Array = Core.rankNeeds(s, int(s.lord.rank) + 1).filter(func(x): return not x.ok and x.id != "power" and x.id != "followers")
		if miss.size() and _tip_ready("need"):
			var m: Dictionary = miss[0]
			var how := {"rating": "満足して帰る人を増やして★を上げよう", "profit": "ダンジョンのもうけをためよう", "kill": "倒れる人を1割くらいにしよう（倒しすぎも、ぜんぜん倒さないのもだめ）", "guard": "「部署」の「本社」から建てられる"}
			return {"text": "「%s」には%sが%sいるよ（今%s）。%s" % [next_rank.name, m.label, m.need, m.now, how.get(m.id, "")], "label": "ダンジョンを見る", "action": "dungeon", "id": s.dungeons[0].id, "tip": "need"} if s.dungeons.size() else {"text": "", "label": "", "action": "month"}
	if next_rank != null and s.lord.rank < goal_rank and s.lord.power < next_rank.power and int(s.vita) > 0 and G.marketReady() and s.maka >= maxi(20, G.cashNeed()):
		# 毎月は言わない：称号にとどく月と、何か月かに1回だけ
		if s.lord.power + int(s.vita) >= next_rank.power:
			return {"text": "ヴィータを取り込むと、魔力が %sに とどくよ。\n「%s」は もうすぐ！" % [Core.js_str(next_rank.power), next_rank.name], "label": "取り込む", "action": "market", "absorb": true}
		if _tip_ready("absorb"):
			return {"text": "お金に よゆうがあるよ。ヴィータを取り込んで魔力を%sにすると「%s」に近づくよ" % [Core.js_str(next_rank.power), next_rank.name], "label": "取り込む", "action": "market", "absorb": true, "tip": "absorb"}
	for d in s.dungeons:
		if d.awareness < 40 and d.get("rumorMonth") != s.turn and s.maka >= Core.rumor.cost + 10 and G.deptOpen("pr"):
			return {"text": "%sはまだ 知られていないよ。宣伝部で噂を 流して冒険者を呼ぼう" % d.name, "label": "宣伝部へ", "action": "pr"}
		if d.awareness < 40 and d.get("rumorMonth") != s.turn and s.maka >= Core.rumor.cost + 10:
			break
	for d in s.dungeons:
		if G.raidComing(d):
			return {"text": "%sに 来月、討伐隊が来そう！ 魔物を足して備えよう" % d.name, "label": "ダンジョンを見る", "action": "dungeon", "id": d.id}
	var idea := _idea_task(wants_store)
	if idea.size():
		return idea
	if wants_store:
		return {"text": "%dつめのダンジョンの 素材をためよう（今%s／目安%d）。工場が 毎月掘ってくれます" % [next_store, Core.js_str(s.material), STORE_MATERIAL_GUIDE], "label": "１か月進める", "action": "month"}
	return {"text": "準備OK！ １か月進めて冒険者を待とう", "label": "１か月進める", "action": "month"}

const CASH_LOW := 2   # 手元が この月数ぶんより少なければ、両替をすすめる
const CASH_FULL := 3  # G.cashNeed() は この月数ぶん（G.CASH_MONTHS）
func _money_task() -> Dictionary:
	var s: Dictionary = G.state
	if (int(s.vita) < 10 and int(s.gold) < 10) or not G.marketReady() or not s.tutorial.operated or s.maka >= G.cashNeed():
		return {}
	var have := "ヴィータ" if int(s.gold) < 10 else "ゴールド" if int(s.vita) < 10 else "ヴィータかゴールド"
	return {"text": "手元は%s魔貨。3か月ぶんの支払い（約%d）に たりず、黒字でも お金が切れそう。%sを かえよう" % [Core.js_str(s.maka), G.cashNeed(), have], "label": "両替所へ", "action": "market"}

# 来る冒険者に弱い魔物を、合う魔物に入れかえる。もうかっているダンジョンは、いい宝へ（先に魔物、つぎに宝。宝だけ替えると赤字になる）。
# 払っても、支払い CASH_LOW か月ぶんは のこるときだけ
func _better_task(d: Dictionary) -> Dictionary:
	var s: Dictionary = G.state
	if not d.opened or not Core.chestGoods(d) or not G.totalGarrison(d):
		return {}
	var spare := func(maka: int) -> bool: return (s.maka - maka) * CASH_FULL >= G.cashNeed() * CASH_LOW
	var swap := G.swapPlan(d)
	if swap.ok and spare.call(swap.maka) and _tip_ready("swap", d.id):
		return {"text": "%sの魔物は、Lv%dの冒険者に弱く、元気なまま帰られる。\n%sに替えよう（%d匹・魔貨%d）" % [d.name, swap.level, G.monsterLabel(swap.key), swap.n, swap.maka], "label": "入れかえる", "action": "swap", "id": d.id, "tip": "swap" + str(d.id)}
	if not _tip_ready("chest", d.id) or guide_tips.get("grow", -1) == int(s.turn) and guide_tips.get("grow_id", "") != str(d.id):
		return {}
	var up := G.upgradePlan(d)
	if not up.ok or not spare.call(up.swap.maka):
		return {}
	var gem: String = Core.chestItems[up.item].name
	if up.swap.n > 0:
		return {"text": "いい宝には、強い冒険者が来る。先に %sの魔物を\n%sに替えよう（%d匹・魔貨%d）" % [d.name, G.monsterLabel(up.swap.key), up.swap.n, up.swap.maka], "label": "入れかえる", "action": "swap", "level": up.level, "id": d.id, "grow": true}
	return {"text": "%sの宝を「%s」に替えよう。\n強い冒険者（Lv%d）ほど、ヴィータが多いよ" % [d.name, gem, up.level], "label": "宝を入れる", "action": "stock", "page": "chest", "item": up.item, "n": up.n, "id": d.id, "tip": "chest" + str(d.id), "grow": true}

# 自分からは気づきにくいこと：面接に来た人・手のあいた社員・あいている研究・いい宝・担当のいない部。
# 1度押したら、しばらく言わない（TIP_GAP）。会社を大きくする話（研究・宝・募集）は、1か月に1つまで。
# saving：次のダンジョンの素材をためている間は、素材や人を使う話をしない
const TIP_GAP := {"visit": 1, "idle": 2, "general": 6, "research": 1, "swap": 2, "chest": 4, "hire": 4, "absorb": 4, "need": 4, "remodel": 4, "build": 4, "people": 4}
var guide_tips := {}  # 案内した月：何の話か → 月
func _tip_ready(kind: String, key := "") -> bool:
	return int(G.state.turn) - int(guide_tips.get(kind + str(key), -99)) >= TIP_GAP[kind]

func _tip_task(saving: bool) -> Dictionary:
	var s: Dictionary = G.state
	if not s.tutorial.operated:
		return {}
	if Core.recruitOpen(s) and _tip_ready("visit"):
		return {"text": "面接の人たちが 来ているよ。会えるのは 今月だけ", "label": "面接をする", "action": "people", "tip": "visit"}
	var free: Array = Core.DEPTS.keys().filter(func(k): return G.deptOpen(k) and Core.deptHead(s, k) == null)
	# ボスを待っている（これからの）ダンジョンの分は、手をあけておく
	var idle: Array = s.people.filter(func(p): return Core.assignment(s, p.id) == null and not p.injury)
	var bosses: int = s.dungeons.filter(func(d): return not Core.truthy(d.bossId)).size() + (1 if saving or Core.workPending(s, "buildAt") else 0)
	if idle.size() > bosses and free.size():
		for p in idle:
			if _tip_ready("idle", str(p.id)):
				var dept: String = p.likes if free.has(p.likes) else free[0]
				return {"text": "%sの 手があいているよ。%sを まかせてみよう" % [p.name, Core.DEPTS[dept].name], "label": "社員名簿へ", "action": "list", "person": p.id, "dept": dept, "tip": "idle" + str(p.id)}
	# 迷宮建築士は、総務部にいて はじめて大きなダンジョンを建てられる（ボスの社員は、動かすと穴があくので言わない）
	if Core.generalOpen(s) and s.general.size() < Core.GENERAL_SEATS and G.maxDungeonScale() == 1:
		for p in s.people:
			var job = Core.assignment(s, p.id)
			if (p.licenses.has("architect") or p.licenses.has("architect1")) and not (job != null and job.get("dungeon") != null) and _tip_ready("general"):
				return {"text": "%sは 迷宮建築士だよ。総務部に入れると、もっと大きいダンジョンを 建てられるよ" % p.name, "label": "社員名簿へ", "action": "list", "person": p.id, "dept": "general", "tip": "general"}
	if saving or guide_tips.get("grow") == int(s.turn):
		return {}
	var study := _study_task()
	if study.size() and _tip_ready("research"):
		return study
	if free.size() and idle.is_empty() and not Core.recruitPending(s) and not Core.recruitOpen(s) and s.maka >= G.cashNeed() and _tip_ready("hire"):
		return {"text": "%sに 担当がいないよ。社員を募集して、仕事をまかせよう" % Core.DEPTS[free[0]].name, "label": "募集を出す", "action": "people", "tip": "hire", "grow": true}
	return {}

# ほかに することがない月：1か月に1つ、会社をよくする話（ダンジョンの中の直し方・あいている工事・探索と資格）。
# しばらく言っていない物から順に。どれも、前からある画面へ行くだけ
func _idea_task(saving: bool) -> Dictionary:
	var s: Dictionary = G.state
	if not s.tutorial.operated or int(s.turn) < AUTO_FROM or guide_tips.get("idea", -1) == int(s.turn) or guide_tips.get("grow", -1) == int(s.turn):
		return {}
	var list: Array = []  # [前に言った月, 順, 案内]
	for d in s.dungeons:
		if not d.opened or not _tip_ready("remodel", d.id):
			continue
		var ideas := []
		for c in G.resultWhy(d):
			if c.go == "rooms" and c.fix != "" and not (c.result.begins_with("もうけ")):
				ideas.append(c)
				break
		if ideas.is_empty():  # 困っていないダンジョンは、試すと効きそうなことを1つ
			var t := G.tryIdea(d)
			if t.size():
				ideas.append(t)
		for c in ideas:
			list.append([int(guide_tips.get("remodel" + str(d.id), -99)), list.size(), {"text": "%s：%s。\n「%s」を ためしてみよう" % [d.name, c.why, c.fix], "label": "中を作る", "action": "why", "card": c, "id": d.id, "tip": "remodel" + str(d.id)}])
	if s.maka >= G.cashNeed():
		for lane in ["people"] if saving else ["build", "people"]:
			if Core.workNow(s, lane) != null or not _tip_ready(lane):
				continue
			var ideas: Array = G.workIdeas(lane).filter(func(i): return i.ready)
			if ideas.size():
				list.append([int(guide_tips.get(lane, -99)), list.size(), {"text": "%sの手が あいているよ。\n「%s」は どうかな？" % ["工事" if lane == "build" else "人", ideas[0].title], "label": "工事と研究", "action": "works", "tip": lane}])
	if list.is_empty():
		return {}
	list.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var out: Dictionary = list[0][2]
	out.idea = true
	return out

# 研究の列があいている月：強い魔物の研究をすすめる（素材がなければ、お金があるとき 先に素材）
func _study_task() -> Dictionary:
	var s: Dictionary = G.state
	if not s.tutorial.operated or not s.tutorial.traded or Core.workPending(s, "research") or Core.workNow(s, "study") != null or int(s.research.monsterLevel) >= G.MAX_MONSTER_LEVEL:
		return {}
	var cost := G.monsterLevelResearchCost()
	var out := {"tip": "research", "grow": true}
	var keep := int(ceil(G.treasureUse()))  # 来月 宝を入れ直す素材は、のこす
	if s.material >= cost + keep:
		out.merge({"text": "研究の手が あいているよ。「魔物のレベル」を研究すると、強い魔物を置けて、いい宝も 守れるよ", "label": "研究する", "action": "research"})
	elif s.maka >= G.cashNeed() + cost:
		out.merge({"text": "お金に よゆうがあるよ。素材を買って、強い魔物の研究（素材%d）を始めよう" % cost, "label": "素材のお店", "action": "resources", "need": cost + keep})
	else:
		return {}
	return out

# 赤字のダンジョンの直し方：先月の「わけ」の、いちばん大事なもの
const MEND_GAP := 3  # 同じダンジョンの直し方は、この月数あけて すすめる（直した効き目を待つ）
var guide_mended := {}  # 案内した赤字のダンジョン：id → 月
func _mend_task(d: Dictionary) -> Dictionary:
	for c in G.resultWhy(d):
		if c.tone != "bad" or c.fix == "" or (c.go == "" and c.fix.contains("待つ")):  # 待てばよいときは、直させない
			continue
		var out := {"text": "%sが 先月%s魔貨の赤字。%s。\n「%s」を ためそう" % [d.name, Core.js_str(d.last.profit), c.why.trim_suffix("1割くらいが いちばん").trim_suffix("。"), c.fix], "id": d.id, "mend": d.id}
		match c.go:
			"rooms":  # 直す場所が光る
				out.merge({"label": "中を作る", "action": "why", "card": c} if c.cell >= 0 else {"label": "中を作る", "action": "rooms"})
			"monster", "chest":
				out.merge({"label": "魔物を置く" if c.go == "monster" else "宝を入れる", "action": "stock", "page": c.go})
			"pr":
				out.merge({"label": "宣伝部へ", "action": "pr"})
			_:
				out.merge({"label": "ダンジョンを見る", "action": "dungeon"})
		return out
	return {}

func _on_guide() -> void:
	var task := nextCompanyTask()
	# 開いている画面は、先にとじる（うしろに残すと、板とボタンが重なる）
	_close_view()
	if modal != null and SHEET_MODALS.has(modal_key) and modal_key != task.action:
		_close_modal()
	if drawer != null and not task.action in ["build", "buildMine", "research"]:
		_open_drawer("")
	if task.has("mend"):
		guide_mended[task.mend] = int(G.state.turn)
	if task.has("tip"):
		guide_tips[task.tip] = int(G.state.turn)
	if task.has("idea"):
		guide_tips["idea"] = int(G.state.turn)
	if task.has("grow"):
		guide_tips["grow"] = int(G.state.turn)
		guide_tips["grow_id"] = str(task.get("id", ""))
	match task.action:
		"nextGoal":
			G.coreOp("continueScenario", [])
		"build":
			G.state.build.type = "dungeon"
			_open_drawer("build")
		"buildMine":
			G.state.build.type = "mine"
			_open_drawer("build")
		"restock":
			G.restockAll()
		"why":
			_why_go(Core.find_dungeon(G.state, task.id), task.card)
			return
		"works":
			open_view("works")
			return
		"swap":
			G.swapWeak(Core.find_dungeon(G.state, task.id), int(task.get("level", 0)))
		"research":
			_open_drawer("research")
		"resources":
			for n in [100, 50, 20, 10]:  # 要る分に とどく、いちばん小さい袋を えらんでおく
				if G.state.material + n >= int(task.get("need", 0)) and task.has("need"):
					shop_pick = n
			_open_modal("resources")
		"market":
			_fx_preset()
			_open_modal("market")
		"settlement", "month":
			_on_month()
			return
		"rooms":
			open_rooms(Core.find_dungeon(G.state, task.id))
			return
		"dungeon":
			G.state.selected = {"type": "dungeon", "id": task.id}
		"stock":
			open_view("stock", [task.id, task.get("page", "")])
			if task.has("item"):
				view.choose(task.item, int(task.get("n", 0)))
			return
		"open":
			G.state.selected = {"type": "dungeon", "id": task.id}
			_ask_open(Core.find_dungeon(G.state, task.id))
		"people", "list", "facilities":
			open_view("admin", task.action)
			if task.action == "list" and task.has("id"):
				view.appoint(task.id)
			elif task.has("person"):
				view.suggest(task.person, task.dept)
			return
		"pr":
			open_view("depts", "pr")
			return
	refresh()

# ===== コマンド =====
func _on_command(id: String) -> void:
	if view_command == id:  # 開いている画面のボタンをもう一度押すと、地図へもどる
		_close_view()
		if modal != null:
			_close_modal()
		if drawer != null:
			_open_drawer("")
		refresh(false)
		return
	_close_view()
	if modal != null and SHEET_MODALS.has(modal_key):  # 両替所などから、そのまま ほかの画面へ
		_close_modal()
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
			open_view("admin", "people" if Core.recruitOpen(G.state) or G.state.people.is_empty() else "list")
			return
		"facilities", "goals":
			open_view("admin", id)
			return
		"depts":
			open_view("depts")
			return
		"stock":
			open_view("stock", [G.state.selected.id if G.state.get("selected") is Dictionary and G.state.selected.type == "dungeon" else null, ""])
			return
		"score":
			open_view("score")
			return
	refresh()

var empty_ok := -1  # 公開前でも進めると答えた月
func _on_month() -> void:
	if view != null and view.get("sheet") == true:
		_close_view()
	if Core.truthy(G.state.outcome):
		return
	if works_panel.veil != null:  # できあがりを見せている途中
		works_panel.skip()
		return
	if G.state.settlement != null:
		G.state.marketOpen = false
		G.state.reportOpen = true
		refresh()
		return
	if drawer != null or G.state.build.armed:  # 建設などの小窓は、かたづけてから月を進める（結果の上に残さない）
		if G.state.build.kind == "castle":
			G.state.build.kind = "cave"
		_open_drawer("")
	if G.state.dungeons.size() and not G.state.dungeons.any(func(d): return d.opened) and int(G.state.turn) != empty_ok:  # 公開していないのに押した：1か月むだにする前に、確かめる
		UI.confirm(self, "まだ ダンジョンを公開していません。\nこのまま進めると、冒険者は だれも来ません。", "進める", func():
			empty_ok = int(G.state.turn)
			_on_month())
		return
	var passed := nextCompanyTask()  # すすめたのに押さずに進めた：しばらく言わない（同じことを毎月くり返さない）
	if passed.has("tip"):
		guide_tips[passed.tip] = int(G.state.turn)
	_auto_restock(true)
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
	if not _month_tour(rank_before):
		_after_tour(rank_before)

# しずかな月か：大きな出来事がない月は、結果を地図の上に短く出すだけで、そのまま次の月へ進める
const QUIET_FROM := 7  # はじめの6か月は、いつも くわしい 結果を見せる
func _quiet_month(rank_before: int) -> bool:
	var s: Dictionary = G.state
	if s.settlement == null or int(s.turn) <= QUIET_FROM or Core.truthy(s.outcome) or s.debt > s.maka:
		return false
	var month := int(s.settlement.month)
	if int(s.lord.rank) > rank_before or Core.closingMonth(s, month) or Story.settlementTalk(s) != null or (s.tripLast != null and int(s.tripLast.turn) == month) or s.townNews.size():
		return false
	if G.reachTop(s.monthReport) >= 0 or s.monthReport.any(func(r): return G.changeLine(r).size() > 0):  # 中を変えた効き目を見せる
		return false
	var profit := -float(Core.deptWage(s))
	for i in s.monthReport.size():
		var r: Dictionary = s.monthReport[i]
		profit += float(r.get("profit", 0))
		if str(r.get("reason", "")).begins_with("ネームド冒険者の"):
			return false
		if int(r.get("raidLoss", 0)) > 0 or int(r.get("bossDown", 0)) > 0 or int(r.get("visitors", 0)) == 0 or float(r.get("profit", 0)) < 0:
			return false  # 1つでも赤字のダンジョンがあれば、くわしい結果で わけを見せる
	return profit > 0

# しずかな月の札は、地図だけが見えているときに出す（小窓・会話・月の結果の 確かめるボタンを かくさない）
func _quiet_free() -> bool:
	return view == null and modal == null and overlay == null and talk_view == null and legend == null

func _quiet_show() -> void:
	if quiet != null:
		quiet.visible = _quiet_free()

# しずかな月の短い結果（地図の上）
func _quiet_strip() -> void:
	if quiet != null:
		quiet.queue_free()
		quiet = null
	var s: Dictionary = G.state
	if quiet_turn != int(s.turn) or s.settlement != null or drawer != null or detail != null or s.build.armed or not s.monthReport.size():
		return
	var profit := -float(Core.deptWage(s))
	var vita := 0
	var people := 0
	var spread := 0
	for r in s.monthReport:
		profit += float(r.get("profit", 0))
		vita += int(r.get("vita", 0))
		people += int(r.get("visitors", 0))
	for d in s.dungeons:
		spread += Core.buzzSum(d.buzz.last)
	quiet = UI.panel(self, Rect2(290, 448, 700, 74), UI.semi_panel_style(0.92))
	quiet.visible = _quiet_free()
	UI.label(quiet, "%dか月目：ぶじに 終わり" % (int(s.turn) - 1), Vector2(16, 8), 15, UI.GOLD)
	var gone: Array = []  # 次も楽しめないと来なくなる常連
	for d in s.dungeons:
		gone.append_array(d.patrons.filter(func(p): return int(p.cold) > 0).map(func(p): return "常連の%sが あきている（%s）" % [p.name, d.name]))
	if gone.size():
		UI.label(quiet, gone[0], Vector2(230, 9), 14, Color("#ffb08a"), 320).clip_text = true
	var t := UI.rich(quiet, Rect2(16, 34, 520, 30), 17)
	t.text = "もうけ [color=#7fd38a][b]+%d[/b][/color]　冒険者 [b]%d[/b]人　%s [b]+%d[/b]　うわさ [color=#ffd36e][b]+%d[/b][/color]" % [int(Core.js_round(profit)), people, UI.icon_bb(UI.ICON_VITA, 20), vita, spread]
	UI.button(quiet, "くわしく", Rect2(556, 20, 128, 36), func(): G.state.reportOpen = true; refresh(false), 15).tooltip_text = "この月の結果と、ミルカの今月の判断"

# 月を進めたあとの見まわり（ユーザー指示 2026-12-29）：客が来た店の動きを、順に見せる。全員が帰ると、その店の成績が出る。
# 店ごとに「結果まで進める」、ぜんぶは「全部とばす」。最後の店が終わると、月末の報告（しずかな月は、短い結果）へ
var tour: Array = []  # まだ見せていない店の番号
var tour_rank := 0  # 月を進める前の称号
func _month_tour(rank_before: int) -> bool:
	var s: Dictionary = G.state
	tour.clear()
	tour_rank = rank_before
	if s.settlement == null:
		return false
	for i in s.monthReport.size():
		if i < s.dungeons.size() and int(s.monthReport[i].get("visitors", 0)) > 0:
			tour.append(i)
	if tour.is_empty():
		return false
	_tour_next()
	return true

func _tour_next() -> void:
	if tour.is_empty():
		_close_overlay()
		UI.AudioMgr.change_bgm(self, "vel", 0.4)
		_after_tour(tour_rank)
		return
	var s: Dictionary = G.state
	var i: int = tour.pop_front()
	open_patrol(s.dungeons[i], s.monthReport[i], "%s：%sか月目" % [s.dungeons[i].name, Core.js_str(s.settlement.month)], s.dungeons[i].lastWalk, true)
	refresh()

func skip_tour() -> void:
	tour.clear()
	_tour_next()

func _after_tour(rank_before: int) -> void:
	if _quiet_month(rank_before):
		G.state.reportOpen = false
		G.finishSettlement()
		_auto_restock()
		quiet_turn = int(G.state.turn)
	refresh()

func _map_tool(i: int) -> void:
	if i == 0:
		map.zoom(1.25, map.center())
	elif i == 1:
		map.zoom(0.8, map.center())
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
	menu = UI.panel(self, Rect2(1074, 64, 196, 540))
	menu.z_index = 40
	var items := [
		["セーブ", _save],
		["ロード", _load],
		["前のセーブ", _open_back],
		["文字速度：%s" % _text_speed_label(), func(): _cycle_text_speed(); _toggle_menu(); _toggle_menu()],
		["BGM：%s" % UI.AudioMgr.label_vol(UI.AudioMgr.bgm_vol), func(): UI.AudioMgr.cycle_bgm(self); _toggle_menu(); _toggle_menu()],
		["効果音：%s" % UI.AudioMgr.label_vol(UI.AudioMgr.se_vol), func(): UI.AudioMgr.cycle_se(self); _toggle_menu(); _toggle_menu()],
		["動き：%s" % ("すくなめ" if Motion.reduced else "ふつう"), func(): Motion.reduced = not Motion.reduced; refresh(false); _toggle_menu(); _toggle_menu()],
		["入れ直し：%s" % ("ミルカ" if auto_restock else "自分で"), func(): auto_restock = not auto_restock; _toggle_menu(); _toggle_menu()],
		["初めから", _restart],
		["タイトルへ", func(): to_title.emit()],
	]
	if OS.has_feature("editor"):  # 開発中（Godot で動かすとき）だけ。書き出したゲームには出さない
		items.append(["テスト用", _open_test_panel])
	for i in items.size():
		UI.button(menu, items[i][0], Rect2(14, 12 + i * 47, 168, 42), items[i][1], 15)

# 前のセーブ：ひとつ前の自動・手動セーブを読む
func _open_back() -> void:
	_toggle_menu()
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.6)
	veil.size = size
	veil.z_index = 45
	add_child(veil)
	var p := UI.panel(veil, Rect2(400, 190, 480, 290))
	UI.label(p, "前のセーブを読む", Vector2(24, 16), 22, UI.GOLD)
	UI.label(p, "いまの進み方は、その時まで もどります。", Vector2(24, 56), 16)
	for i in 2:
		UI.button(p, ["ひとつ前の自動セーブ", "ひとつ前の手動セーブ"][i], Rect2(24, 96 + i * 60, 432, 50), func():
			veil.queue_free()
			_load_back(i == 1), 17)
	UI.button(p, "やめる", Rect2(24, 226, 432, 46), veil.queue_free, 16)

func _load_back(manual: bool) -> void:
	map.wait_paint()
	_close_view()
	if not G.loadCompany(manual, true):
		G.addLog("読み込める前の セーブがありません。今の冒険はそのままです。")
	refresh()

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

# 雲でかくす：外の土地をまた雲の下にもどす（次の月から、称号が届いていれば会話でもう一度開く）
func _test_close_frontier() -> void:
	var r: Dictionary = G.closeFrontier()
	G.addLog(("（テスト）" + r.message) if r.ok else r.message)
	refresh()
	_open_test_panel()

# はじめから（game.js の resetBtn）：同じセーブ枠で新しいゲームにする。手動セーブは残る
func _restart() -> void:
	_toggle_menu()
	UI.confirm(self, "今の冒険をやめて、初めから遊びますか？\n手動セーブは残ります。", "初めから", _new_world)

# 途中で待つので、ボタンの関数（押した窓といっしょに消える）の中には書かない
func _new_world() -> void:
	# 世界づくりのあいだ数秒止まるので、先に ひとこと出してから作る
	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.02, 0.06)
	veil.z_index = 70
	veil.size = Vector2(1280, 720)
	add_child(veil)
	UI.label(veil, "世界を 作っています…", Vector2(0, 340), 24, UI.GOLD, 1280).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for n in 2:
		await get_tree().process_frame
	map.wait_paint()
	G.state = G.initialState(G.newSeed())
	G.prepareCompany()
	G.persistCompany()
	restarted.emit()

func _save() -> void:
	G.persistCompany(true)
	_toggle_menu()
	refresh(false)

func _load() -> void:
	map.wait_paint()
	_toggle_menu()
	if G.loadCompany(true):
		G.addLog("手動セーブを 読み込みました。")
	else:
		G.addLog("手動セーブは まだありません。")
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
	if G.firstPicking():
		if G.firstStore({"x": p.x, "y": p.y}, true):
			_open_drawer("")
			tip.visible = false
			map.raise_store(G.state.dungeons[0].id)
		else:
			G.addLog("地図の光っている所を 選びましょう。")
		refresh()
		return
	var before: int = G.state.dungeons.size() + G.state.mines.size() + G.state.farms.size() + G.state.pharmacies.size()
	var ruin = map.ruin_at(p) if map.ruin_picking() else null
	if ruin != null:
		G.buildAt({"x": ruin.x, "y": ruin.y})
	else:
		var lit = G.nextSiteAt({"x": p.x, "y": p.y})  # 光の柱の近くを押したら、その場所
		if lit != null:
			p = Vector2(lit.pos.x, lit.pos.y)
		G.buildAt({"x": G.js_round(p.x), "y": G.js_round(p.y)})
	if G.state.dungeons.size() + G.state.mines.size() + G.state.farms.size() + G.state.pharmacies.size() > before or not G.state.build.armed:  # 工事を始めたときも、板をとじる
		_open_drawer("")
		tip.visible = false  # 場所の札は、建てたらしまう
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
	if G.firstPicking():  # はじめの店：光る所だけ（指した所ではなく、光る場所の数字を出す）
		var site = G.firstSiteAt(pt)
		if site == null:
			return ""
		return "%s（%s）の近く　%s\n1か月に約%d人が来る見こみ\n必要な素材：%d / 持っている素材：%s" % [site.city.name, G.cityKindName(site.city), G.crowdText(site.city), int(G.js_round(site.want)), G.buildCostAt(site.pos.x, site.pos.y), Core.js_str(G.state.material)]
	if map.ruin_picking():  # 廃墟えらび：指した廃墟の数字を出す
		var ruin = map.ruin_at(w)
		if ruin == null:
			return "光っている廃墟を 選びましょう"
		w = Vector2(ruin.x, ruin.y)
		pt = {"x": w.x, "y": w.y}
	var lit = G.nextSiteAt(pt)
	if lit != null:
		w = Vector2(lit.pos.x, lit.pos.y)
		pt = lit.pos
	if not G.isLand(pt):
		return "海には建てられません"
	if not G.inOpenLand(pt):
		return "雲の向こうの土地には、まだ行けません\n称号「%s」になると、雲が晴れます" % Core.ranks[Core.FRONTIER_RANK].name
	var b: Dictionary = G.state.build
	var cost := G.buildCostAt(w.x, w.y)
	if b.type == "mine":
		var mining := G.miningPreview(w.x, w.y)
		return "素材を掘る工場の候補\n毎月とれる素材：%s個\n建設に必要な素材：%d / 持っている素材：%s" % [Core.js_str(mining.yield), cost, Core.js_str(G.state.material)]
	if b.type == "pharmacy":
		return "魔導薬局の候補\n場所は、どこでも同じです\n建設に必要な素材：%d / 持っている素材：%s" % [cost, Core.js_str(G.state.material)]
	if b.type == "farm":
		var land: String = G.terrainAt(w.x, w.y)
		return "魔物飼育場の候補\n地形：%s　よく育つ：%s\n建設に必要な素材：%d / 持っている素材：%s" % [G.TERRAIN[land].name, _farm_home(land), cost, Core.js_str(G.state.material)]
	if b.kind == "ruin":
		var ruin = G.ruinNear(pt)
		if ruin == null:
			return "光っている廃墟を選ぼう"
		return "%s（廃墟）\n大きさ：%s\n%s\n直すのに必要な素材：%d / 持っている素材：%s" % [ruin.name, Core.dungeonSizes[Core.js_str(ruin.size)].name, _guest_text(Vector2(ruin.x, ruin.y), "ruin", int(ruin.size)), cost, Core.js_str(G.state.material)]
	var terrain: String = G.terrainAt(w.x, w.y)
	var near = G.cityAccess(w.x, w.y)
	var pop: float = G.populationAt(w.x, w.y)
	var risk := "低"
	if near != null and near.d < 90:
		risk = "極高"
	elif near != null and near.d < 145:
		risk = "高"
	elif pop > 42:
		risk = "中"
	var verdict := G.siteGradeText(G.siteGrade(near.d if near != null else null), near != null)
	if b.type == "dungeon" and b.kind != "castle" and near != null and G.siteGrade(near.d) == "good" and G.siteEstimate(w.x, w.y, b.kind, int(b.size)).visitors < G.SITE_THIN:
		verdict = "△ 静かすぎる：冒険者が少なく、赤字になりやすい"
	var price := "建てる費用は、はらってあります" if b.kind == "castle" and b.relocateId == null else "必要な素材：%d / 持っている素材：%s" % [cost, Core.js_str(G.state.material)]
	return "%s\n地形：%s　人口：%s　討伐される危険：%s\n%s\n%s\n%s" % [verdict, G.TERRAIN[terrain].name, "高" if pop > 55 else "中" if pop > 22 else "低", risk,
		"つながる街：%s（%s）　%s%s" % [near.city.name, G.cityKindName(near.city), G.crowdText(near.city), "\n難しさ：" + G.landText(near.city) if Core.truthy(G.state.map.get("open")) else ""] if near != null else "注意：街から陸の道がありません", _guest_text(w, b.kind, int(b.size)), price]

# 建てる前の見こみ：来る人数とLv、合う魔物（いま仕入れられるものから）
func _guest_text(w: Vector2, kind: String, size: int) -> String:
	var e = G.siteEstimate(w.x, w.y, kind, size)
	if e == null:
		return "来る冒険者の見こみ：なし"
	var fit: Array = G.monsterRanks().filter(func(k): return G.monsterFit(k, e.level) == "fit")
	var later: Array = G.monsterRanksOf(G.MONSTERS.size(), G.MAX_MONSTER_LEVEL).filter(func(k): return G.monsterFit(k, e.level) == "fit")
	var names := "・".join(fit.slice(0, 3).map(func(k): return G.monsterLabel(k))) + (" など" if fit.size() > 3 else "")
	return "来る冒険者の見こみ：1か月に約%d人・Lv%dくらい（安い宝のとき）\n合う魔物：%s\nいちばんいい宝を置くと：Lv%dくらい" % [e.visitors, e.level, names if fit.size() else "まだいない（研究で「%s」から）" % G.monsterLabel(later[0]) if later.size() else "まだいない", e.best]

# ===== 地図の上の小窓：建設・研究・記録 =====
func _open_drawer(name: String, keep := false) -> void:
	call_deferred("_side_buttons")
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
	drawer = UI.panel(self, Rect2(72, 82, 420, 454 if name == "build" and Core.firstBuild(G.state) else 486), UI.semi_panel_style(0.90))
	drawer.z_index = 25
	drawer.add_to_group("pad_panel")
	drawer.set_meta("pad_group", "drawer:" + name)  # えらぶたびに作り直すので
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
	# 何を建てるか（2列×2段）
	var why: String = {"farm": Core.farmProblem(s), "pharmacy": Core.pharmacyProblem(s)}.get(s.build.type, "")
	var types := [["dungeon", "ダンジョン"], ["mine", "素材を掘る工場"], ["farm", "魔物飼育場"], ["pharmacy", "魔導薬局"]]
	for i in types.size():
		var id: String = types[i][0]
		var b := UI.button(drawer, types[i][1], Rect2(16 + i % 2 * 198, y + i / 2 * 35, 190, 31), func(): G.state.build.type = id; refresh(false), 15)
		b.toggle_mode = true
		b.button_pressed = s.build.type == id
		b.disabled = id != "dungeon" and (not s.tutorial.operated or Core.truthy(s.outcome))
	y += 74
	if s.build.type == "dungeon":
		if s.build.kind == "castle":
			s.build.kind = "cave"
		UI.label(drawer, "作り方と場所のめやす" if first else "1 作り方を選ぶ", Vector2(16, y), 14, UI.GOLD)
		y += 24
		var free_ruins: int = s.map.ruins.filter(func(r): return not s.dungeons.any(func(d): return d.get("ruinId") == r.id)).size()
		var kinds := ["cave", "ruin", "tower"]
		if first:
			s.build.kind = Core.FIRST_BUILD.kind
			s.build.size = Core.FIRST_BUILD.size
			UI.label(drawer, "最初のダンジョンは「洞くつ・小（20×20）」で建てます。", Vector2(16, y), 14, UI.TEXT, 388)
			y += 28
			for site in G.recommendedBuildSites():
				var sc := Color("#ff8a65") if site.id == "near" else (Color("#7fe3a0") if site.id == "good" else Color("#d8d0e6"))  # 地図の色分け（赤＝近すぎ・緑＝ちょうどよい・色なし＝遠い）にそろえる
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
			UI.label(drawer, "2 大きさを選ぶ", Vector2(16, y), 14, UI.GOLD)
			y += 24
			if s.build.kind == "ruin":
				UI.label(drawer, "%s。大きさは 廃墟ごとに 決まっています。" % Core.dungeonKinds.ruin.hint, Vector2(16, y), 14, UI.MUTED, 388)
				y += 56
			else:
				for size in [1, 2, 3]:
					var info: Dictionary = Core.dungeonSizes[str(size)]
					var note := "建築士が要る" if size > max_scale else "素材 %s" % _cost_range(size, s.build.kind)
					var b := UI.button(drawer, "%s %s×%s\n%s" % [info.name, Core.js_str(info.cells), Core.js_str(info.cells), note], Rect2(16 + (size - 1) * 130, y, 122, 56), _pick_size.bind(size), 13)
					b.toggle_mode = true
					b.button_pressed = s.build.size == size
					b.disabled = size > max_scale
				y += 68
			UI.label(drawer, "3 地図で場所を選ぶ（建てたあと：中を作る → 魔物と宝 → 公開）", Vector2(16, y), 14, UI.GOLD, 388)
			y += 50
	if s.build.type == "farm":
		UI.label(drawer, "ヴィータをエサにして、魔物を育てる所です。仕入れの手助けで、Lv1の魔物が 少しずつ増えます。", Vector2(16, y), 15, UI.TEXT, 388)
		y += 50
		UI.label(drawer, "土地ごとに、よく育つ魔物", Vector2(16, y), 14, UI.GOLD)
		y += 24
		for t in Core.FARM_HOME:
			UI.label(drawer, "%s：%s" % [G.TERRAIN[t].name, _farm_home(t)], Vector2(16, y), 14, UI.TEXT, 388)
			y += 22
		y += 10
	if s.build.type == "pharmacy":
		UI.label(drawer, "売店の薬を作る所です。会社に1つ建てると、売店のある ダンジョンぜんぶに ききます。", Vector2(16, y), 15, UI.TEXT, 388)
		y += 54
		for line in ["回復薬と解毒薬の仕入れが、半分の値段になる", "どの店番でも、解毒薬を売れる", "解毒薬は、毒のワナにかかった冒険者が買う"]:
			UI.label(drawer, "・" + line, Vector2(16, y), 14, UI.TEXT, 388)
			y += 24
		y += 10
	if why != "":
		UI.label(drawer, why + "。", Vector2(16, y), 15, Color("#ff9a8a"), 388)
		y += 30
	var sample := Core.js_str(G.buildCostAt(G.WORLD_W / 2.0, G.WORLD_H / 2.0)) if s.build.type != "dungeon" else _cost_range(1 if s.build.kind == "ruin" else s.build.size, s.build.kind)
	var hint := ("光っている廃墟を選ぼう。" if s.build.kind == "ruin" and s.build.type == "dungeon" else "地図で場所を選ぼう。海には作れません。") if s.build.armed else "必要な素材：%s。" % sample if s.build.type in ["farm", "pharmacy"] else "必要な素材の目安：%s。場所によって変わります。" % sample
	UI.label(drawer, hint, Vector2(16, y), 14, UI.MUTED, 388)
	var by := drawer.size.y - 56
	if s.build.armed:
		UI.button(drawer, "建設をやめる", Rect2(16, by, 388, 44), func(): G.state.build.armed = false; refresh(false))
	else:
		var go := UI.primary(UI.button(drawer, "場所を選ぶ", Rect2(16, by, 388, 44), _arm_build, 18))
		go.disabled = Core.truthy(s.outcome) or s.settlement != null or why != ""

func _build_armed_bar() -> void:
	var s: Dictionary = G.state
	if G.firstPicking():
		return  # 何をするかは 下の「次にやること」に1つだけ。地図の上には、光と札だけを出す
	drawer = UI.panel(self, Rect2(72, 82, 420, 108), UI.semi_panel_style(0.90))
	drawer.z_index = 25
	var what := "素材を掘る工場" if s.build.type == "mine" else "魔物飼育場" if s.build.type == "farm" else "魔導薬局" if s.build.type == "pharmacy" else "%s・%s" % [Core.dungeonKinds[s.build.kind].name, "廃墟の大きさ" if s.build.kind == "ruin" else Core.size_info(s.build.size).get("name", "")]
	UI.label(drawer, "建設：" + what, Vector2(16, 6), 18, UI.GOLD, 388)
	var hint := "光っている廃墟を選ぼう。" if s.build.kind == "ruin" and s.build.type == "dungeon" else "地図で場所を選ぼう。海には作れません。"
	if not G.worksNow() and s.build.type != "mine" and s.build.kind != "castle" and s.build.relocateId == null:
		hint += "\nできるまで %dか月。" % Core.workMonths(s, "buildAt", [0, 0, s.build.type]) + ("今の工事のあとに、予約します。" if Core.workNow(s, "build") != null else "")
	UI.label(drawer, hint, Vector2(16, 34), 14, UI.MUTED, 388)
	UI.button(drawer, "建設をやめる", Rect2(16, 64, 388, 34), func(): G.state.build.armed = false; _cancel_build(), 16)

func _cancel_build() -> void:
	if G.state.build.kind == "castle":
		G.state.build.kind = "cave"
		_open_drawer("")
	else:
		_open_drawer("build")
	refresh(false)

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
	# ほかの研究（しかけ）が進んでいるときも、ここで分かるようにする
	var now = Core.workNow(s, "study")
	var y := 52
	if now != null and now.op != "research":
		_study_row(y, "", now.title, "", false)
		y += 76
	var all_types: bool = next_m == null
	var all_levels: bool = s.research.monsterLevel >= G.MAX_MONSTER_LEVEL
	_study_row(y, "type", "新しい魔物" if all_types else "新しい魔物：%s" % next_m.name, "" if all_types else "素材%d" % G.monsterTypeResearchCost(), s.material < G.monsterTypeResearchCost())
	y += 76
	_study_row(y, "level", "魔物のレベル" if all_levels else "魔物のレベル：%d → %d" % [s.research.monsterLevel, s.research.monsterLevel + 1], "" if all_levels else "素材%d" % G.monsterLevelResearchCost(), s.material < G.monsterLevelResearchCost())
	y += 76
	if G.deptOpenAny():
		var done: bool = s.research.dept >= Core.DEPT_RESEARCH_MAX
		_study_row(y, "dept", "部署の研修" if done else "部署の研修：担当の働き Lv+%d" % (int(s.research.dept) + 1), "" if done else "魔貨%s" % Core.js_str(Core.deptResearchCost(s)), s.maka < Core.deptResearchCost(s))
		y += 76
	if locked:
		UI.label(drawer, "月末の確認を 終えると 研究できます。" if s.settlement != null else "ヴィータを一度売ると、研究できるようになります。", Vector2(16, y + 6), 15, UI.BAD, 388)

# 研究の1行：ふだんは始めるボタン。進行中なら むらさきに光り、目もりと「あと○か月」（押すと「進行中の仕事」へ）。kind が空＝しかけ
func _study_row(y: int, kind: String, name_: String, cost: String, short: bool) -> void:
	var s: Dictionary = G.state
	var now = Core.workNow(s, "study")
	var next = s.works.study.next
	var is_now: bool = now != null and (kind == "" or now.op == "research" and now.args[0] == kind)
	var is_next: bool = next != null and kind != "" and next.op == "research" and next.args[0] == kind
	var b := UI.button(drawer, "", Rect2(16, y, 388, 68), func(): open_view("works") if is_now or is_next else _research(kind), 15)
	b.tooltip_text = name_
	UI.icon_rect(b, UI.ICON_RESEARCH.get(kind, "dept_general" if kind == "dept" else "research_kinds"), 40, Vector2(10, 14))
	var t := UI.label(b, name_, Vector2(60, 8), 18, UI.TEXT)
	UI.fit_label(t, 316, 18)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_now:
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UI.pick_box(UI.ornate(Color("#2a1a44"), Color("#3a2560"), UI.GOLD, 1.5, 8)))
		var bar: Control = WorksView.pips(now, 150, 11)
		bar.position = Vector2(60, 36)
		b.add_child(bar)
		UI.label(b, "研究中　あと%dか月" % now.left, Vector2(224, 36), 16, UI.GOLD).mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	var line := "すべて終わった"
	if is_next:
		line = "予約ずみ（今の研究のあとに始まる）"
	elif cost != "":
		line = cost if G.worksNow() else "%s・%dか月%s" % [cost, Core.workMonths(s, "research", [kind]), "（今の研究のあとに予約）" if now != null else ""]
	UI.label(b, line, Vector2(60, 36), 16, UI.GOLD if is_next else UI.BAD if short and cost != "" and now == null else UI.MUTED).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.disabled = not is_next and (cost == "" or not s.tutorial.traded or G.workOff("research", short))

func _research(kind: String) -> void:
	G.researchMonsters(kind)
	refresh()

func _log_drawer() -> void:
	var t := UI.rich(drawer, Rect2(16, 52, 388, 336), 15)
	var grade := Rating.current(G.state)
	UI.button(drawer, "決算書を見る" + ("（格付け %s）" % grade if grade != "" else ""), Rect2(16, 398, 388, 44), func(): open_view("books"), 17)
	var text := ""
	for line in G.state.log:
		text += "・%s\n" % UI.esc(line)
	t.text = text

# ===== 右の詳細 =====
func _detail() -> void:
	var sig := hash([G.state, _selected_key(), detail_tab, renaming, last_numbers, G.testerLevel, Core.testerTheme])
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
		map.show_beside(null, 0)
		return
	var item = null
	match sel.type:
		"dungeon": item = Core.find_dungeon(G.state, sel.id)
		"mine":
			for m in G.state.mines:
				if m.id == sel.id:
					item = m
		"farm":
			for f in G.state.farms:
				if f.id == sel.id:
					item = f
		"pharmacy":
			for f in G.state.pharmacies:
				if f.id == sel.id:
					item = f
		"city":
			for c in G.state.map.cities:
				if c.id == sel.id:
					item = c
	if item == null:
		G.state.selected = null
		map.show_beside(null, 0)
		return
	var shop: bool = sel.type == "dungeon"
	var wide := DETAIL_W + 36 if shop else 466.0
	map.show_beside(item, 1262 - wide)
	detail = UI.panel(self, Rect2(1262 - wide, 88, wide, 500))
	detail.add_to_group("pad_panel")
	detail.set_meta("pad_group", "detail")
	if shop:
		_name_head(item)
	else:
		UI.label(detail, item.name, Vector2(16, 12), 20, UI.GOLD)
	UI.button(detail, "とじる", Rect2(wide - 90, 10, 78, 32), func(): renaming = ""; G.state.selected = null; refresh(false), 18)
	var scroll := DragScroll.new()
	scroll.position = Vector2(14, 52)
	scroll.size = Vector2(wide - 20, 440)
	if shop:
		var x := 14.0
		for t in DETAIL_TABS:
			var tw := 72.0 if String(t[1]).length() > 2 else 62.0
			var tb := UI.button(detail, t[1], Rect2(x, 50, tw, 32), _set_detail_tab.bind(t[0]), 14)
			tb.toggle_mode = true
			tb.set_meta("pad_tab", true)
			tb.button_pressed = detail_tab == t[0]
			x += tw + 4
		scroll.position.y = 92
		scroll.size.y = 400
	detail.add_child(scroll)
	detail_scroll = scroll
	scroll.set_deferred("scroll_vertical", keep)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(DETAIL_W if shop else 428.0, 0)
	box.add_theme_constant_override("separation", 7)
	scroll.add_child(box)
	match sel.type:
		"dungeon": _dungeon_detail(box, item)
		"farm": _farm_detail(box, item)
		"pharmacy": _pharmacy_detail(box)
		"mine": _text(box, "月産の素材 [b]%s[/b]\n地形 %s\nこれまでに掘った素材 %s\n\n毎月、素材を生産します。ダンジョンの拡張と宝の設置の土台です。" % [Core.js_str(item.yield), G.TERRAIN[item.terrain].name, Core.js_str(item.total)])
		"city": _city_detail(box, item)

# 街：風景の絵と 紹介。数は、来る冒険者・土地のむずかしさ・町の育ちの3つだけ（ユーザー指示 2026-12-30）
func _meter(p: Control, from: float, to: float, value: float, w: float) -> void:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = from
	bar.max_value = to
	bar.value = value
	bar.custom_minimum_size = Vector2(w, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UI.box(Color("#1a1128"), Color("#8a6a35"), 1, 4))
	bar.add_theme_stylebox_override("fill", UI.box(UI.GOLD, UI.GOLD, 0, 4))
	p.add_child(bar)

const CITY_ART := {"castle": Rect2(560, 90, 900, 420), "village": Rect2(60, 230, 900, 420), "port": Rect2(480, 240, 1350, 630), "magic": Rect2(620, 220, 1050, 490), "temple": Rect2(450, 130, 1050, 490), "mine": Rect2(300, 160, 1350, 630)}
func _city_detail(box: Control, c: Dictionary) -> void:
	var kind := G.cityKind(c)
	var own := "res://art/town_%s.png" % kind  # 街の種類ごとの絵がとどいたら、そちらを使う
	var pic := TextureRect.new()
	if ResourceLoader.exists(own):
		pic.texture = load(own)
	else:
		var part := AtlasTexture.new()
		part.atlas = load("res://art/bg_%s.png" % G.CITY_KINDS[kind].art)
		part.region = CITY_ART[kind]
		pic.texture = part
		pic.self_modulate = Color(1.35, 1.3, 1.25)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.custom_minimum_size = Vector2(428, 200)
	pic.clip_contents = true
	pic.texture_filter = UI.SMOOTH
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pic)
	var edge := Panel.new()
	edge.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0), Color("#8a6a35"), 1, 2))
	edge.size = pic.custom_minimum_size
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(edge)
	_text(box, "%s[color=#f3dca0][b]%s[/b][/color]\n%s" % [_city_bb(c), "王都" if Core.truthy(c.get("capital")) else G.cityKindName(c), G.cityAbout(c)], 17)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	_text(box, "[color=#b9aacd]来る冒険者[/color]　%s" % _crowd_bb(c).replace("冒険者：", ""), 16).tooltip_text = "この街の近くにダンジョンを建てると、来やすい職業。\n街に近いほど 人が多く、討伐隊も来やすい"
	_text(box, "[color=#b9aacd]土地[/color]　%s　[color=#%s][b]%s[/b][/color]" % [G.landOf(c).name, G.landRank(c).color.to_html(false), G.landText(c)], 16)
	# 町の育ち：いまの段と、つぎまでの目もり
	var lv := Core.townLevel(G.state, c.id)
	var row := _row(box)
	_text(row, "[color=#b9aacd]にぎわい[/color]　%s" % Core.TOWN_NAMES[lv], 16).custom_minimum_size.x = 250
	if lv < 2:
		_meter(row, Core.TOWN_AT[lv], Core.TOWN_AT[lv + 1], int(G.state.towns.get(c.id, 0)), 166)
		_text(box, "[color=#b9aacd]近くのダンジョンの口コミを ★%s以上にすると、町が育つ[/color]" % Core.js_str(Core.TOWN_STAR), 14)

# 魔導薬局：きき目と、先月 売店で売れた薬
func _pharmacy_detail(box: Control) -> void:
	_text(box, "売店の薬の仕入れが[b]半分の値段[/b]になり、どの店番でも[b]解毒薬[/b]を売れます。")
	var why := Core.tonicProblem(G.state)
	_text(box, "[color=#f3dca0][b]強壮薬を飲ませる[/b][/color]　今月は魔物が%s倍強く、来月は%s倍に弱る\n[color=#b9aacd]ダンジョンの名前の右は、先月 売店で売れた数[/color]" % [Core.js_str(Core.TONIC.on), Core.js_str(Core.TONIC.tired)], 14)
	if why != "":
		_text(box, "[color=#ff9a8a]%s[/color]" % why, 14)
	for d in G.state.dungeons.filter(func(x): return x.opened):
		var row := _row(box)
		var sold := "　回復薬%s・解毒薬%s" % [Core.js_str(d.last.get("stallSold", 0)), Core.js_str(d.last.get("stallCures", 0))] if Core.hasStall(d) else ""
		_text(row, UI.esc(d.name) + "[color=#b9aacd]%s[/color]" % sold, 14).custom_minimum_size.x = 266
		var b := _btn(row, {"": "強壮薬 %d魔貨" % Core.tonicCost(d), "on": "今月は元気", "tired": "つかれている"}[d.tonic], func(): _shop_op("giveTonic", [d.id]), 150, 32)
		b.disabled = _locked() or why != "" or d.tonic != "" or G.state.maka < Core.tonicCost(d)
	_text(box, "[color=#b9aacd]解毒薬は、毒のワナに かかった人が 買います。毒のワナの先に、売店を置こう。[/color]", 14)

# その土地でよく育つ魔物の名前
static func _farm_home(terrain: String) -> String:
	return "・".join(G.MONSTERS.filter(func(m): return Core.FARM_HOME[terrain].has(m.id)).map(func(m): return m.name))

# 魔物飼育場：いまの育ちぐあい → 育てる魔物 → 強さ。押すとすぐ決まる
func _farm_detail(box: Control, f: Dictionary) -> void:
	var s: Dictionary = G.state
	var now := ""
	if f.breed != null:
		now = G.parseMonsterKey(f.breed).monster.id
		var plan := G.farmPlan(f, f.breed)
		var left: int = plan.months - int(f.grown)
		_text(box, "[b]%s[/b] を育てています　[color=#f3dca0]あと%dか月[/color]で %d匹\n毎月のエサ：%sヴィータ %d%s" % [G.monsterLabel(f.breed), left, plan.count, UI.icon_bb(UI.ICON_VITA, 18), plan.feed, "　[color=#ff9a8a]先月はエサが足りなかった[/color]" if f.last.hungry else ""])
		_text(box, "同じ数を買うと 今%d魔貨 ／ エサは約%d魔貨ぶん" % [G.monsterBuyPrice(f.breed) * plan.count, G.js_round(plan.feed * plan.months * Core.VITA.base)], 14)
	else:
		_text(box, "育てる魔物を選ぼう。毎月ヴィータを エサにして育ち、育つと手持ちに入ります。")
	_text(box, "[color=#f3dca0][b]育てる魔物[/b][/color]　ここは%s。よく育つ：%s" % [G.TERRAIN[f.terrain].name, _farm_home(f.terrain)], 14)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var locked := _locked()
	for m in G.MONSTERS.slice(0, int(s.research.monsterTypes)):
		var home: bool = Core.FARM_HOME[f.terrain].has(m.id)
		var key := "%s:lv1" % m.id
		var pl := G.farmPlan(f, key)
		var b := _btn(grid, "%s%s\n%dか月で%d匹" % [m.name, "◎" if home else "", pl.months, pl.count], func(): G.setFarm(f.id, key); refresh(), 138, 48)
		b.add_theme_font_size_override("font_size", 14)
		b.icon = UI.icon(UI.ICON_MONSTERS[m.id])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 28)
		b.toggle_mode = true
		b.button_pressed = now == m.id
		b.disabled = locked
	_text(box, "育つのは Lv1 だけで、数も少しです。強い魔物や、足りない分は 仕入れましょう。", 14)
	var foot := _row(box)
	_btn(foot, "休ませる", func(): G.setFarm(f.id, null); refresh(), 110, 32).disabled = locked or f.breed == null
	_text(foot, "変えると、初めから育て直し（これまで%s匹）" % Core.js_str(f.total), 13).custom_minimum_size.x = 300

# 公開する。まだ名前を付けていない店は、先に看板へ名前を書く（name_sign.gd）
func _ask_open(d) -> void:
	if d == null:
		return
	if not G.unnamed(d) or _locked() or not G.openChecklist(d).all(func(c): return c.ok):
		G.openDungeon(d)
		return
	_close_overlay()
	var v := NameSign.new()
	v.dungeon = d
	v.closed.connect(func(): _close_overlay(); refresh(false))
	v.named.connect(func(t):
		if t != d.name:
			G.renameDungeon(d, t)
		_close_overlay()
		G.openDungeon(d)
		refresh())
	overlay = v
	add_child(v)

# ダンジョンの見出し：名前と「名前を変える」。押すと、その場で書きかえる（Enter でも決まる）
func _name_head(d: Dictionary) -> void:
	if renaming != str(d.id):
		var name: String = d.name
		UI.label(detail, name, Vector2(16, 12), clampi(int(340.0 / maxi(1, name.length())), 14, 20), UI.GOLD)
		UI.button(detail, "名前を変える", Rect2(374, 10, 112, 32), func(): renaming = str(d.id); _detail(), 14)
		return
	var edit := LineEdit.new()
	edit.text = d.name
	edit.max_length = G.NAME_MAX
	edit.position = Vector2(14, 8)
	edit.size = Vector2(326, 36)
	edit.add_theme_font_size_override("font_size", 16)
	detail.add_child(edit)
	var done := func() -> void:
		if G.renameDungeon(d, edit.text):
			renaming = ""
			refresh()
		else:
			refresh(false)
	edit.text_submitted.connect(func(_t): done.call())
	UI.primary(UI.button(detail, "決める", Rect2(346, 10, 68, 32), done, 14))
	UI.button(detail, "やめる", Rect2(418, 10, 68, 32), func(): renaming = ""; _detail(), 14)
	edit.grab_focus.call_deferred()
	edit.select_all.call_deferred()

# 冒険者の評価：星と直近50人の平均（小数第1位）、よい所（○）・わるい所（△）の短い理由
func _star_review(box: VBoxContainer, d: Dictionary) -> void:
	var r := G.starReview(d)
	var head := "[color=#f3dca0][b]冒険者の口コミ[/b][/color]　" + ("[color=#ffd98a][font_size=20]%s[/font_size]　[b]%.1f[/b][/color]　[color=#b9aacd]%s[/color]" % [G.starText(r.stars), r.rating, "直近%d人の平均" % r.count if r.count else "まだ口コミがない"] if r.stars else "[color=#b9aacd]まだ星はつかない[/color]")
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
	_text(card, "\n".join(lines), 14).custom_minimum_size.x = DETAIL_W - 24

# 下のボタンをならべる。11こ全部のときも重ならないよう、はばを少しせまくする（すき間4）
const COMMAND_X := 650.0
func _layout_commands() -> void:
	var x := COMMAND_X
	var shown := commands.values().filter(func(b): return b.visible).size()
	var even := minf(76.0, (1274.0 - COMMAND_X) / maxf(1, shown))
	var wide: float = maxf(even, 69.0) if commands.facilities.visible else 0.0  # 「ダンジョン」は5文字なので、ボタンが多いときも せまくしない
	var rest := minf(76.0, (1274.0 - COMMAND_X - wide) / maxf(1, shown - (1 if wide > 0 else 0)))
	for id in commands:
		if commands[id].visible:
			var step := wide if id == "facilities" else rest
			commands[id].position.x = x
			var icon_w: int = 34 if String(commands[id].text).contains("\n") else 48
			commands[id].add_theme_constant_override("icon_max_width", mini(icon_w, int(step) - 8))
			commands[id].size = Vector2(minf(70.0, step - 4.0), 98)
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
	t.add_theme_font_size_override("normal_font_size", UI.fs(size))
	t.add_theme_font_size_override("bold_font_size", UI.fs(size))
	t.text = bb
	box.add_child(t)
	return t

# 人間の警戒：数字だけでなく、なぜ上がったか・どう下げられるか・討伐隊の予告を見せる
func _threat(box: Control, d: Dictionary) -> void:
	var t: Dictionary = G.threatInfo(d)
	if t.coming:
		_text(box, UI.icon_bb("ui_raid", 22) + "[color=#ef7a6a][b]来月、討伐隊が来そう！[/b][/color]\n[color=#f3dca0]→ 魔物を足し、守り方を決める[/color]", 14)
	var why: Array = []
	if t.near >= 0.5:
		why.append("街に近い +%s" % Core.js_str(G.js_round(t.near)))
	if t.kills > 0:
		why.append("%s人倒した +%s" % [Core.js_str(t.kills), Core.js_str(G.js_round(t.killHeat))])
	var how := "倒す人を減らす" if t.kills > 0 else "コウモリ・ゴーストを置く" if t.heat >= 1 else "毎月 3割ずつ下がる"
	var level := "低い" if t.threat < 12 else "高い" if t.chance >= 0.1 else "ふつう"
	_text(box, "%s人間の警戒 [b]%s[/b]（%s）\n%s[color=#f3dca0]→ %s[/color]" % [UI.icon_bb("ui_raid", 20), Core.js_str(G.js_round(t.threat)), level, "わけ：%s\n" % "・".join(why) if why.size() else "", how], 14).tooltip_text = "高くなると 人間の討伐隊が 来ることがある。毎月3割ずつ下がる。\n下げるには ：倒す人を 減らす・コウモリや ゴーストを 置く・調査部に 担当を 置く・次のダンジョンは 街から はなす"

func _heading(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 16)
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
	UI.fit_button(b, 16, w)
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
		var cols := {"path": Color("#6e5a44"), "entrance": Color("#7fd38a"), "treasure": Color("#ffe37a"), "boss": Color("#ef7a6a"), "lair": Color("#b48cff"), "trap": Color("#ff9855"), "backtrap": Color("#6fa8ff"), "ambush": Color("#6fd08a"), "torch": Color("#ffd27f"), "guard": Color("#70c8ff"), "bench": Color("#88b89a"), "spring": Color("#64d2ff"), "decor": Color("#d896ff"), "fadelight": Color("#7fb4ff"), "scare": Color("#b8b2cc"), "bell": Color("#ffd040"), "gate_r": Color("#5ae890"), "gate_l": Color("#5ae890"), "gate_u": Color("#5ae890"), "gate_d": Color("#5ae890")}
		for y in cells:
			for x in cells:
				var k: String = str(rooms[y * 50 + x]) if y * 50 + x < rooms.size() else ""
				if k == "":
					continue
				draw_rect(Rect2(ox + x * cs, oy + y * cs, maxf(1.0, cs - 0.5), maxf(1.0, cs - 0.5)), cols.get(k, Color("#887766")), true)
		draw_rect(Rect2(Vector2.ZERO, size), UI.LINE, false, 1.5)

# 店の詳細は、スクロールせずに1画面でおさまるよう、タブで分ける（ユーザー指示 2026-12-22）。
# 長い説明は ボタンのふきだし（tooltip）へ。足したら tests/ui_test.gd の「スクロールしない」を通すこと
const DETAIL_TABS := [["main", "まとめ"], ["guests", "冒険者"], ["guess", "予想"], ["last", "先月"], ["voice", "口コミ"], ["guard", "守り"], ["town", "まわり"], ["shop", "建物"]]

const DROP_SHORT := {"sell": "ゴールドが入る", "chest": "霊薬や銀貨にして宝箱へ", "return": "知名度が上がり、警戒が下がる", "shop": "少しずつ高く売る"}  # くわしくは ふきだし（DROP_POLICIES の hint）
const CHECK_SHORT := ["中を作る", "ボスがいる", "魔物を置く", "宝を入れる", "街から道がある"]  # G.openChecklist の順

func _set_detail_tab(id: String) -> void:
	detail_tab = id
	_detail()

func _dungeon_detail(box: VBoxContainer, d: Dictionary) -> void:
	match detail_tab:
		"guests": _detail_guests(box, d)
		"guess": _balance(box, d)
		"last": _detail_last(box, d)
		"voice": _detail_voice(box, d)
		"guard": _detail_guard(box, d)
		"town": _detail_town(box, d)
		"shop": _detail_shop(box, d)
		_: _detail_main(box, d)

func _locked() -> bool:
	return Core.truthy(G.state.outcome) or G.state.settlement != null

# まとめ：いまの店のようすと、次にすること
func _detail_main(box: VBoxContainer, d: Dictionary) -> void:
	var boss: Dictionary = d.bossState
	var route = G.cityAccess(d.x, d.y)
	var rooms := Core.roomStats(d)
	var garrison := G.totalGarrison(d)
	var line: String = "「建物」で修理しよう" if not d.integrity else "街から陸の道がない" if route == null else "社員名簿でボスを決めよう" if not Core.truthy(d.bossId) else rooms.problem if not rooms.ok else ""  # 魔物・宝・公開は、金のボタンが言うので書かない
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 12)
	box.add_child(top_h)
	var mini := MiniDungeonMap.new()
	mini.rooms = d.get("rooms", [])
	mini.cells = int(Core.dungeonSizes[Core.js_str(d.size)].cells)
	mini.custom_minimum_size = Vector2(112, 112)
	top_h.add_child(mini)
	var right_v := VBoxContainer.new()
	right_v.custom_minimum_size.x = DETAIL_W - 124
	top_h.add_child(right_v)
	var fc := G.forecastMonth(d)
	var fc_rev := int(round(float(fc.get("revenue", 0))))
	var fc_exp := int(round(float(fc.get("expense", 0))))
	var fc_net := fc_rev - fc_exp
	var alerts := _detail_alerts(d)
	_text(right_v, "%s%.1f　%s満足度 %s　ボス %s" % [UI.star_bb(), float(d.rating), UI.icon_bb("ui_satisfaction", 18), Core.js_str(d.last.get("satisfaction", "―")) if d.last.get("visitors", 0) else "―", boss.name if boss.has("name") else "なし"], 14)
	# 知名度：目もりと呼び名（ユーザー指示 2026-12-30）
	var fame := _row(right_v)
	_text(fame, "%s知名度 [b]%s[/b]" % [UI.icon_bb("ui_awareness", 18), Core.js_str(G.js_round(d.awareness))], 14).custom_minimum_size.x = 100
	_meter(fame, 0, 100, float(d.awareness), 170)
	_text(fame, "[color=#f3dca0]%s[/color]" % Core.fameName(d), 14).custom_minimum_size.x = 130
	fame.tooltip_text = "町にどれだけ知られているか。高いほど、冒険者が多く来る。\n満足した人の口コミや 宣伝部の噂で上がり、毎月2ずつ下がる"
	fame.mouse_filter = Control.MOUSE_FILTER_PASS
	_text(right_v, "来月の予想 [color=%s][b]%+d魔貨[/b][/color]%s" % ["#7fd38a" if fc_net >= 0 else "#ef7a6a", fc_net, "\n[color=#ffb08a]%s[/color]" % "・".join(alerts) if alerts.size() else ""], 14)
	if line != "":
		_text(box, "[color=#f3c070][b]%s[/b][/color]" % line, 15)
	# 大きな4つのボタン（足りない所を目立たせる）
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	var w := int((DETAIL_W - 8) / 2)
	var rb := UI.set_icon(_btn(grid, "ダンジョンの中を作る", func(): open_rooms(d), w, 54), "btn_build", 32)
	var pb := UI.set_icon(_btn(grid, "のぞく（来月の予想）", func(): open_patrol(d, G.forecastMonth(d), "%sの巡回：来月の予想" % d.name), w, 54), "ui_awareness", 32)
	pb.disabled = not rooms.ok
	var sm := UI.set_icon(_btn(grid, "魔物を買って置く\n%d / %d匹" % [garrison, G.dungeonCapacity(d)], func(): open_view("stock", [d.id, "monster"]), w, 54), "ui_monsters", 32)
	var st := UI.set_icon(_btn(grid, "宝箱に宝を入れる\n%s個" % Core.js_str(Core.chestCount(d)), func(): open_view("stock", [d.id, "chest"]), w, 54), "treasure_silver_coin", 32)
	if not rooms.ok:
		UI.primary(rb)
	elif not garrison:
		UI.primary(sm)
	elif not Core.chestGoods(d):
		UI.primary(st)
	# ゲームパッド：店をえらんだら、まず ここへ（つぎにすること）
	(rb if not rooms.ok else sm if not garrison else st if not Core.chestGoods(d) else pb).set_meta("pad_default", true)
	if not d.opened:
		var list: Array = []
		var all_ok := true
		for c in G.openChecklist(d):
			list.append("%s%s" % ["[color=#7fd38a]✓[/color]" if c.ok else "・", CHECK_SHORT[list.size()]])
			all_ok = all_ok and c.ok
		_text(box, "　".join(list), 13)
		var ob := UI.primary(_btn(box, "公開する", func(): _ask_open(d); refresh(), 0, 44))
		ob.disabled = not all_ok or _locked()
		if not ob.disabled:
			ob.set_meta("pad_default", true)
		return
	var why := G.resultWhy(d)
	if why.size() and garrison and Core.chestGoods(d):  # 魔物や宝がないときは、金のボタンが わけを言っている
		var c: Dictionary = why[0]
		var wrow := _row(box)
		_text(wrow, "%s[b]%s[/b]　[color=%s]%s[/color]" % [UI.icon_bb(c.icon, 20), UI.esc(c.result), "#ffb08a" if c.tone == "bad" else "#7fd38a", UI.esc(c.why)], 14).custom_minimum_size.x = DETAIL_W - 130
		_btn(wrow, "なぜ？", func(): last_numbers = false; _set_detail_tab("last"), 110, 34)
	var role := Core.storeRole(d)
	_text(box, "%s役割：[color=#f3dca0]%s[/color]" % [UI.icon_bb(UI.ICON_ROLES.get(role.id, ""), 22), role.name], 14).tooltip_text = role.hint

# 見のがすと困ること（まとめに1行で出し、くわしくは それぞれのタブ）
func _detail_alerts(d: Dictionary) -> Array:
	var out: Array = []
	if G.threatInfo(d).coming:
		out.append("討伐隊が来そう（まわり）")
	var plan = G.state.named.plan
	if plan != null and plan.dungeonId == d.id and Core.namedInfo(plan.id) != null:
		out.append("%sが来る（冒険者）" % Core.namedInfo(plan.id).name)
	if d.patrons.any(func(p): return int(p.cold) > 0):
		out.append("常連がはなれそう（冒険者）")
	if G.copyNoteText(d) != "":
		out.append("まねっこ（まわり）")
	return out

# 月の結果の「口コミ」の札：うわさが どれだけ広まったか・来月どれだけ広まるか（全部の店の合計）
func _buzz_total(s: Dictionary) -> int:  # この月に広まった うわさ
	return s.dungeons.reduce(func(n, d): return n + Core.buzzSum(d.buzz.last), 0)

# うわさの広がりの棒グラフ（店の「お客」）
func _buzz_box(box: Control, d: Dictionary) -> void:
	if not BuzzChart.any(d):
		return
	_text(box, "[color=#f3dca0][b]うわさの広がり[/b][/color]　%s" % BuzzChart.legend(d), 14).tooltip_text = "噂や口コミは、3か月かけて町へ広がる。\n毎月続けると、重なって大きな波になる"
	var c := BuzzChart.new()
	c.dungeon = d
	c.custom_minimum_size = Vector2(DETAIL_W, 128)
	box.add_child(c)

# お客：今月だれが来るか・どこから来るか
func _detail_guests(box: VBoxContainer, d: Dictionary) -> void:
	_buzz_box(box, d)
	_named_note(box, d)
	_trend_note(box, d)
	var theme := Core.monthTheme(G.state)
	if theme.get("mix") != null:
		_text(box, "%s[color=#f3dca0]今月のお題「%s」[/color]" % [UI.icon_bb("ui_theme", 22), theme.name], 14).tooltip_text = theme.hint
	var route = G.cityAccess(d.x, d.y)
	if route != null:
		_text(box, "%s%s（%s）　%s" % [_city_bb(route.city), route.city.name, "近い" if route.d < 145 else "ほどよい" if route.d < 300 else "遠い", _crowd_bb(route.city)], 14)
	else:
		_text(box, "[color=#ef7a6a]街から陸の道がない[/color]", 14)
	if G.deptOpen("pr"):
		_btn(_row(box), "宣伝する", func(): open_view("depts", "pr"), 200, 32)
	_patron_list(box, d)

# 育つ常連：名前・Lv・いちばん深く行った階・いまの気持ち
func _patron_list(box: Control, d: Dictionary) -> void:
	if d.patrons.is_empty():
		return
	_text(box, "[color=#f3dca0][b]常連[/b][/color]　[color=#b9aacd]来るたびに強くなる[/color]", 15).tooltip_text = "手ごたえのある 戦いをするか、初めての階へ行くと、Lvが上がる。強い常連ほど ヴィータが多い。でも、魔物やボスも倒しやすい。倒れると、もう来ない"
	for p in d.patrons:
		var mood := Core.patronMood(d, p)
		var floor_text := "　最深 %s" % Core.floorName(d, int(p.deep)) if Core.floorsOf(d) > 1 else ""
		_text(box, "[b]%s[/b]　Lv%d　%s　%d回目%s\n[color=%s]%s[/color]" % [p.name, int(p.level), _adv_bb(p.job, p.type), int(p.visits), floor_text, {"good": "#8fd694", "warn": "#f0b860", "bad": "#ef7a6a"}[mood.tone], mood.text], 14)
	var need := Core.patronNeed(d)
	if need > 0:
		_text(box, "[color=#f0b860]魔物の巣・宝箱・しかけを、あと%dか所 変えると、また新しく感じる[/color]" % need, 13)

# 守り：ボスと、強い敵が来たときの決まり・落とし物
func _detail_guard(box: VBoxContainer, d: Dictionary) -> void:
	var boss: Dictionary = d.bossState
	_text(box, "[color=#f3dca0][b]ボス[/b][/color]　" + ("%s Lv%s　%s" % [boss.name, Core.js_str(boss.level), "けがで休養中・あと%sか月" % Core.js_str(boss.injury) if boss.injury else "勤務中"] if Core.truthy(d.bossId) else "[color=#ef7a6a]いません[/color]") + "　　建物 %s/3" % Core.js_str(d.integrity), 15)
	var cover = Core.standIn(G.state, d)
	if cover != null:
		_text(box, "[color=#b9aacd]代わり：%s[/color]" % ["非番の" + String(cover.name) if cover.person != null and not cover.sub else "サブボスの" + String(cover.name) if cover.sub else "臨時の代役（弱い）"], 13)
	_btn(_row(box), "社員名簿へ", func(): open_view("admin", "list"), 260)
	_text(box, "[color=#f3dca0][b]強い敵が来たら[/b][/color]", 15)
	var prow := _row(box)
	for opt in [["safe", "早めに逃げる", "けがは軽い。宝の半分と建物1を失う"], ["hold", "最後まで戦う", "宝と建物を守る。けがは長引く"]]:
		var b := _btn(prow, opt[1], func(): d.retreat = opt[0]; refresh(), 170)
		b.toggle_mode = true
		b.button_pressed = d.retreat == opt[0]
		b.tooltip_text = opt[2]
		if d.retreat == opt[0]:
			_text(box, "[color=#b9aacd]%s[/color]" % opt[2], 13)
	_text(box, "[color=#f3dca0][b]逃げた冒険者の落とし物[/b][/color]", 15)
	var drow := _row(box)
	for pid in ["sell", "chest", "return", "shop"]:
		if pid == "shop" and not G.state.townShop.built:
			continue
		var db := _btn(drow, Core.DROP_POLICIES[pid].name, func(): d.dropPolicy = pid; refresh(), 126)
		db.toggle_mode = true
		db.button_pressed = d.dropPolicy == pid
		db.tooltip_text = Core.DROP_POLICIES[pid].hint
	_text(box, "[color=#b9aacd]%s[/color]" % DROP_SHORT[d.dropPolicy], 13)

# まわり：人間の警戒・ライバル・まねっこ
func _detail_town(box: VBoxContainer, d: Dictionary) -> void:
	_threat(box, d)
	_rival_note(box, d)
	_copy_note(box, d)
	_btn(_row(box), "守り方を決める", _set_detail_tab.bind("guard"), 200, 34)

# 店：修理・移転・街の店（名前は見出しで変える）
func _detail_shop(box: VBoxContainer, d: Dictionary) -> void:
	var rooms := Core.roomStats(d)
	var shop: Dictionary = G.state.townShop
	_text(box, "[color=#f3dca0][b]%s・%s[/b][/color]" % [Core.dungeonKinds[d.kind].name, G.dungeonIdentity(d)], 15)
	_text(box, "建物のじょうぶさ [b]%s / 3[/b]%s" % [Core.js_str(d.integrity), "　入口 %s" % ("広い" if rooms.entranceWide else "せまい") if rooms.ok else ""], 14)
	var grow := _row(box)
	_btn(grow, "修復 素材20", func(): G.repairDungeon(d); refresh(), 116).disabled = _locked()
	_btn(grow, "移転・拡張・解体", func(): open_view("admin", "facilities"), 240)
	if G.deptOpen("craft"):
		_btn(grow, "製作部で宝を作る", func(): open_view("workshop", d.id), 168)
	if Core.hasStall(d):
		var clerk = Core.person(G.state, d.clerkId)
		var stall := Core.stallInput(G.state, d)
		_text(box, "[color=#f3dca0][b]売店の回復薬%s[/b][/color]　店番：%s" % ["と解毒薬" if float(stall.get("cure", 0.0)) > 0 else "", ("%s（%s）" % [UI.esc(clerk.name), "けがでお休み" if stall.is_empty() else "月に%d個まで" % stall.stock]) if clerk != null else "[color=#ef7a6a]いない[/color]"], 15)
		var hrow := _row(box)
		for id in Core.STALL_PRICES:
			var info: Dictionary = Core.STALL_PRICES[id]
			var hb := _btn(hrow, "%s %s魔貨" % [info.name, Core.js_str(info.price)], func(): d.stallPrice = id; refresh(), 138, 32)
			hb.toggle_mode = true
			hb.button_pressed = d.stallPrice == id
			hb.tooltip_text = info.hint
		if clerk == null:
			_btn(hrow, "店番を選ぶ", func(): open_view("admin", "list"), 104, 32)
		if not Core.innKnown(G.state):  # 宿の話のあとは、宿のぶん場所がいる（説明はボタンのふきだしに）
			_text(box, "[color=#b9aacd]%s[/color]" % Core.STALL_PRICES[d.stallPrice].hint, 13)
	_inn(box, d)
	# 街の店（改善指示7）：ヴィータを売れるようになってから
	if not G.marketReady():
		return
	_text(box, "[color=#f3dca0][b]街の店[/b][/color]　[color=#b9aacd]落とし物を少し高く売る[/color]", 15)
	var srow := _row(box)
	if not shop.built:
		var shop_ready: bool = int(G.state.turn) >= 13 or G.state.dungeons.size() >= 2
		var sb := _btn(srow, "人間の街に店を開く（%s魔貨）" % Core.js_str(Core.TOWN_SHOP.cost), func(): _shop_op("openTownShop", []), 280)
		sb.disabled = _locked() or not shop_ready or G.state.maka < Core.TOWN_SHOP.cost
		_text(box, "[color=#b9aacd]%s[/color]" % ("ふつうの%s倍で売れる" % Core.js_str(Core.TOWN_SHOP.markup) if shop_ready else "ダンジョンが2つになるか、13か月目から"), 13).tooltip_text = "落とし物を 毎月少しずつ売る。売り上げは ゴールドで入り、両替所で魔貨にかえる。\n売れすぎると目立って、警戒が上がる。"
	else:
		_btn(srow, "売れ残りをこのダンジョンの宝箱へ", func(): _shop_op("shopToChest", [d.id]), 250, 32).disabled = _locked() or shop.stock < int(Core.chestItems.coins.cost)
		_text(box, "棚 %s魔貨ぶん　先月の売り上げ %s　ゴールド %s" % [Core.js_str(shop.stock), Core.js_str(shop.lastSold), Core.js_str(G.state.gold)], 14).tooltip_text = "ゴールドは 両替所で 魔貨にかえる。1か月に %s魔貨ぶんを こえて売れると、目立って警戒が上がる" % Core.js_str(Core.TOWN_SHOP.loud)

# 生還者の宿：けがをして帰った客が泊まる副業
func _inn(box: VBoxContainer, d: Dictionary) -> void:
	if not Core.innKnown(G.state):
		return
	if not Core.hasInn(d):
		_text(box, "[color=#f3dca0][b]生還者の宿[/b][/color]　[color=#b9aacd]けがをして帰った冒険者を泊める[/color]", 15)
		var brow := _row(box)
		var ib := _btn(brow, G.workLabel("buildInn", [d.id], "宿を建てる（%s魔貨）" % Core.js_str(Core.INN.cost)), func(): _shop_op("buildInn", [d.id]), 270)
		ib.disabled = not d.opened or G.workOff("buildInn", G.state.maka < Core.INN.cost, [d.id])
		ib.tooltip_text = "逃げられても、倒さずに帰しても、もうかる。倒れた人と 元気な人は 泊まらない。\n宿代は人間のお金（ゴールド）で入り、両替所で魔貨にかえる。社員を1人、店主にする。"
		return
	var p = Core.person(G.state, d.hostId)
	var host := Core.innHost(G.state, d)
	var who := "[color=#ef7a6a]いない[/color]"
	if p != null:
		who = "%s（%s）" % [UI.esc(p.name), "けがでお休み" if host.is_empty() else "月に%d人まで" % host.beds]
	_text(box, "[color=#f3dca0][b]生還者の宿%s[/b][/color]　店主：%s%s" % ["・薬湯つき" if d.inn.herb else "・温泉つき" if d.inn.spa else "", who, "　先月 %s人・%sゴールド" % [Core.js_str(d.last.innGuests), Core.js_str(d.last.innGold)] if d.last.get("innGuests") else ""], 15)
	var row := _row(box)
	for id in Core.INN_PRICES:
		var b := _btn(row, "宿代 %s" % Core.INN_PRICES[id].name, func(): d.inn.price = id; refresh(), 156, 32)
		b.toggle_mode = true
		b.button_pressed = d.inn.price == id
		b.tooltip_text = Core.INN_PRICES[id].hint
	if p != null and not d.inn.spa:
		var why := Core.spaProblem(G.state, d)
		var sb := _btn(row, G.workLabel("buildSpa", [d.id], "温泉 %s" % Core.js_str(Core.SPA.cost)), func(): _shop_op("buildSpa", [d.id]), 116, 32)
		sb.disabled = G.workOff("buildSpa", why != "", [d.id])
		sb.tooltip_text = "宿に温泉を作る。もっと軽いけがの 人も泊まり、宿代が%s倍になる。\n「ふつう」の宿代なら、泊まった人の 口コミも上がる" % Core.js_str(Core.SPA.fee) + ("\n%s" % why if why != "" else "")
	elif p != null and not d.inn.herb:
		var why := Core.herbBathProblem(G.state, d)
		var hb := _btn(row, G.workLabel("buildHerbBath", [d.id], "薬湯 %s" % Core.js_str(Core.HERB_BATH.cost)), func(): _shop_op("buildHerbBath", [d.id]), 116, 32)
		hb.disabled = G.workOff("buildHerbBath", why != "", [d.id])
		hb.tooltip_text = "温泉に薬を入れる。重いけがの人の宿代が %s倍になる" % Core.js_str(Core.HERB_BATH.heavy) + ("\n%s" % why if why != "" else "")
	if p == null:
		_btn(row, "店主を選ぶ", func(): open_view("admin", "list"), 104, 32)

# 先月：結果と、なぜこうなったか（結果 ← わけ → つぎの一手）。数字の細かい所は「くわしい数字」で
func _detail_last(box: VBoxContainer, d: Dictionary) -> void:
	var last: Dictionary = d.last
	var why := G.resultWhy(d)
	if why.is_empty():
		_text(box, "まだ営業していません", 15)
		return
	if last.get("visitors", 0):
		var head := _row(box)
		_text(head, "来た人 [b]%s[/b]　%s [b]%s[/b]" % [Core.js_str(last.visitors), UI.icon_bb(UI.ICON_VITA, 20), Core.js_str(last.get("vita", 0))], 15).custom_minimum_size.x = DETAIL_W - 260
		_btn(head, "わけを見る" if last_numbers else "くわしい数字", func(): last_numbers = not last_numbers; _detail(), 120, 32)
		_btn(head, "様子を見る", func(): open_patrol(d, d.last, "%sの巡回：先月の記録" % d.name, d.lastWalk), 120, 32)
		_outcome(box, _last_counts(last), DETAIL_W - 10)
		if last_numbers:
			_last_detail(box, last)
			return
	_text(box, "[color=#f3dca0][b]なぜこうなった？[/b][/color]", 15)
	for c in why:
		_why_card(box, d, c)

func _why_card(box: Control, d: Dictionary, c: Dictionary, w := DETAIL_W, go_to := Callable()) -> void:
	var bad: bool = c.tone == "bad"
	var card := PanelContainer.new()
	var cs := UI.box(Color("#2a1722") if bad else Color("#17261f"), Color("#b0604a") if bad else Color("#4f8f62"), 1, 6)
	cs.content_margin_left = 10
	cs.content_margin_right = 8
	cs.content_margin_top = 5
	cs.content_margin_bottom = 5
	card.add_theme_stylebox_override("panel", cs)
	box.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var res := _text(row, "%s [b]%s[/b]" % [UI.icon_bb(c.icon, 22), UI.esc(c.result)], 15)
	res.custom_minimum_size.x = 142
	res.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var go: bool = c.go != ""
	var mid := _text(row, UI.esc(c.why) + ("\n[color=#f3dca0]→ %s[/color]" % UI.esc(c.fix) if c.fix != "" else ""), 14)
	mid.custom_minimum_size.x = w - 142 - 26 - (108 if go else 0)
	mid.set_meta("join", true)  # 月の結果がこみあうときは、わけと直し方を1行にする
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if go:
		var b := UI.button(row, "直しに行く" if c.go != "rooms" else "ここを直す" if bad else "場所を見る", Rect2(0, 0, 100, 36), go_to if go_to.is_valid() else _why_go.bind(d, c), 14)
		b.custom_minimum_size = Vector2(100, 36)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER

# わけのカードのボタン：直せる画面へ（中を作る画面なら、そのマスへ）
func _why_go(d: Dictionary, c: Dictionary) -> void:
	match c.go:
		"rooms":
			open_rooms(d)
			if c.cell >= 0 and overlay is Rooms:
				overlay.show_spot(c.cell, c.part, "%s：%s%s" % [c.result, c.why, " → %s" % c.fix if c.fix != "" else ""], c.get("cells", []))
		"monster", "chest": open_view("stock", [d.id, c.go])
		"research":
			G.state.selected = null
			_open_drawer("research")
			refresh(false)
		"people": open_view("admin", "list")
		"facilities": open_view("admin", "facilities")
		"pr": open_view("depts", "pr")
		_: _set_detail_tab(c.go)

# 月の結果のカードの「ここを直す」：月末を終えて、そのまま中を作る画面の そのマスへ（精算のあいだは 中を直せないため）
func _report_fix(d: Dictionary, c: Dictionary) -> void:
	if G.state.settlement != null:
		G.finishSettlement()
		_auto_restock()
	else:
		_close_modal()
	_why_go(d, c)
	refresh()

# 月の結果から直しに行けるか：直す場所がある悪い知らせだけ。あと払いが残る月は、先に支払いを決める。
# はじめての「宝を奥へ」は、このあとミルカが案内する（会話 chestDeep）ので、ここには出さない
func _can_report_fix(c: Dictionary) -> bool:
	var s: Dictionary = G.state
	return c.tone == "bad" and c.go == "rooms" and c.cell >= 0 and (s.settlement == null or s.debt <= s.maka) and (s.talksSeen.has("chestDeep") or int(s.turn) > G.FIRST_LESSONS)

# もうけの式に足す、売店の売上（売れた月だけ）
func _stall_part(r: Dictionary) -> String:
	return (" ＋ 泉の料金 %s" % Core.js_str(r.fees) if r.get("fees") else "") + (" ＋ 売店 %s" % Core.js_str(r.stallSales) if r.get("stallSales") else "") + (" ＋ 宿 %sゴールド" % Core.js_str(r.innGold) if r.get("innGold") else "")

# くわしい数字：お金の計算と、先月のできごと
func _last_detail(box: Control, last: Dictionary) -> void:
	_text(box, "もうけ [b][color=%s]%s[/color][/b] ＝ ヴィータのねうち %s ＋ 落とし物 %sゴールド%s − 費用 %s\n[color=#b9aacd]費用：魔物 %s・宝 %s・維持費と給料 %s[/color]\n%sヴィータ：ダメージで %s ＋ 倒して %s　魔物の消費 %s匹" % ["#ef7a6a" if last.profit < 0 else "#7fd38a", _signed(last.profit), Core.js_str(last.get("revenue", 0)), Core.js_str(last.get("drops", 0)), _stall_part(last), Core.js_str(last.get("cost", 0)), Core.js_str(last.get("monsterCost", "―")), Core.js_str(last.get("treasureCost", "―")), Core.js_str(last.get("upkeep", 0)), UI.icon_bb(UI.ICON_VITA, 20), Core.js_str(last.get("vitaHurt", 0)), Core.js_str(last.get("vitaKill", 0)), Core.js_str(last.get("monsterLoss", 0))], 14)
	# 上の数字と同じことは省き、長いときは とちゅうまで（全部は ふきだしに）
	var why := " / ".join(Array(String(last.reason).split(" / ")).filter(func(t): return not (t.begins_with("満足度") or t.begins_with("ヴィータ") or t.begins_with("口コミ ★"))))
	_text(box, "[color=#b9aacd]%s[/color]" % UI.esc(why if why.length() <= REASON_SHOWN else why.left(REASON_SHOWN) + "…"), 13).tooltip_text = String(last.reason).replace(" / ", "\n")

# 口コミ：星の評価と、魔導掲示板の新しい書きこみ
func _detail_voice(box: VBoxContainer, d: Dictionary) -> void:
	_star_review(box, d)
	if d.reviews.is_empty():
		_text(box, "[color=#b9aacd]生還した冒険者が、ここに口コミを書きます。[/color]", 14)
		return
	_text(box, "[color=#f3dca0][b]魔導掲示板[/b][/color]", 15)
	var left := REVIEW_LINES
	for rv in d.reviews:
		left -= 1 + int(ceil(String(rv.text).length() / 38.0))
		if left < 0:
			break
		_text(box, "%s [color=#b9aacd]冒険者Lv%s・%sか月目[/color]\n%s" % [UI.stars_bb(int(rv.stars), 16, true), Core.js_str(rv.level), Core.js_str(rv.month), UI.esc(rv.text)], 14)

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
		parts.append("%s%s %d%%" % [UI.icon_bb(UI.ICON_OUTCOMES[k], 16), G.OUTCOME_SHORT[k], int(G.js_round(float(counts.get(k, 0)) / total * 100))])
	_text(box, "  ".join(parts), 14)

# 倒す割合（experience.js の battleComparisonHTML）
func _balance(box: VBoxContainer, d: Dictionary) -> void:
	var f := G.forecastBattle(d)
	var effect = G.state.get("monthEffect")
	_text(box, "来る人 Lv%s　%s予想満足度 [b]%s[/b]（%s）%s" % [Core.js_str(f.level), UI.icon_bb("ui_satisfaction", 18), Core.js_str(f.satisfaction), f.mood.label, "\n[color=#f3c070]来月だけ：%s[/color]" % ("冒険者Lv＋%s" % Core.js_str(effect.level) if effect.get("level", 0) else "来る人%s" % ("半分" if effect.visitors == 0.5 else "25%アップ")) if effect is Dictionary else ""], 15).tooltip_text = "冒険者%d人を歩かせた予想" % G.FORECAST_VISITORS
	_outcome(box, f.counts, DETAIL_W - 10)
	# この形のまま40人来たら、口コミで評価がどうなるか（直近50人の平均）
	var guard: float = Core.deptEffect(G.state, "pr").guard
	var month_reviews := Core.monthReviews(f.counts, int(f.sim.treasureTaken), guard, str(d.id), int(G.state.turn), int(f.sim.get("earlyFled", 0)) + int(f.sim.get("sour", 0)))
	var after := Core.reviewPreview(d, month_reviews)
	var scary: int = month_reviews.size() - int(f.counts.satisfied + f.counts.pinch + f.counts.bored + f.counts.stressed)
	_text(box, "口コミ %s%.1f → [b]%s%.1f[/b]%s" % [UI.star_bb(), d.rating, UI.star_bb(), after, "　[color=#ffb08a]「こわい」の★1が%d件つきそう[/color]" % scary if scary > 0 else ""], 14)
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
	var dull: bool = Core.thrillKind(float(f.rate)) == "dull" and f.mood.score >= 70
	_text(box, "[color=#f3dca0]→ %s[/color]" % ("安全すぎて「つまらない」と言われそう。奥に魔物を足そう" if dull else f.warning), 14)

# ライバル（ゾルガ）のねぐらが近いとき（management.js の rivalNoteHTML）
func _rival_note(box: Control, d: Dictionary) -> void:
	if not G.state.talksSeen.has("rivalAppear"):
		return
	var lair = Core.rivalLair(G.state, d)
	if lair == null:
		return
	var r := Core.rival(G.state)
	var f: float = Core.rivalFactor(G.state, d)
	var how := "満足度で勝っている（来る人×%s）" % Core.js_str(f) if f > 1 else "まだ口コミがない（来る人×%s）" % Core.js_str(f) if f == Core.RIVAL.fresh else "満足度%sに負けている（来る人×%s）" % [Core.js_str(r.mood), Core.js_str(f)]
	_text(box, "%s[color=%s][b]%sのねぐら[/b][/color]　%s" % [UI.icon_bb("ui_rival", 22), "#7fd38a" if f > 1 else "#ef7a6a", r.name, how], 14)

# まねっこダンジョン（他社・子会社）
func _copy_note(box: Control, d: Dictionary) -> void:
	for c in G.state.copycats:
		if c.from != d.id:
			continue
		var t := "%s[color=#7fd38a]子会社「%s」[/color]　先月 %d魔貨" % [UI.icon_bb("ui_subsidiary", 22), UI.esc(c.name), int(c.lastIncome)] if c.owned else "%s[color=#ef7a6a][b]まねっこ「%s」[/b][/color]　来る人×%.2f" % [UI.icon_bb("ui_copycat", 22), UI.esc(c.name), Core.COPY_STEAL]
		_text(box, t, 14).tooltip_text = G.copyNoteText(d)
		if not c.owned:
			_btn(_row(box), "買って子会社にする（%d魔貨）" % Core.copyPrice(c), func(): open_view("admin", "facilities"), 260, 34)
		return

# 今月この店に来るネームド冒険者
func _named_note(box: Control, d: Dictionary) -> void:
	var plan = G.state.named.plan
	if plan == null or plan.dungeonId != d.id:
		return
	var n = Core.namedInfo(plan.id)
	if n == null:
		return
	var m := Core.namedMet(G.state, n.id)
	_text(box, "%s[color=#f3dca0][b]今月、%sが来る！[/b][/color]　Lv%d・%s\n倒す → ヴィータ%s、でも口コミが下がる\n満足させる → 宣伝してくれる" % [UI.icon_bb("ui_named", 22), n.name, n.level, _adv_bb(n.job, n.type), Core.js_str(n.vita)], 14).tooltip_text = "%s\n%sが好き（なかよし度：%s）\n倒すと「こわいダンジョン」の★1が%d件・知名度%s、もう来ない。\n満足して帰すと、★5の口コミと 知名度が上がる。" % [n.personality, "%sのダンジョン" % Core.dungeonKinds[n.kind].name, Core.NAMED_FRIEND[m.friend], int(Core.NAMED_LOSS.reviews), Core.js_str(Core.NAMED_LOSS.awareness)]

# はやり（魔導掲示板）がこの店に効いているとき。知らないはやり（兆しで宣伝部がいない）は出さない
func _trend_note(box: Control, d: Dictionary) -> void:
	if not G.snsReady():
		return
	var t: Dictionary = Core.trendKnown(G.state).now
	if t.is_empty():
		return
	var f := Core.trendVisit(G.state, d)
	var name := G.trendName(t)
	var why := "%sのダンジョンだから" % name if t.kind == "dungeon" else "%sを置いているから" % name
	if t.phase == "sign":
		_text(box, "%s[color=#f3dca0][b]はやりの兆し：%s[/b][/color]　今のうちに準備" % [UI.icon_bb("trend_sign", 22), name], 14)
	elif f != 1.0:
		_text(box, "%s[color=%s][b]はやり：%s「%s」[/b][/color]　来る人 ×%s" % [UI.icon_bb(UI.ICON_TRENDS.get(t.phase, ""), 22), "#7fd38a" if f > 1 else "#ef7a6a", name, t.name, Core.js_str(f)], 14).tooltip_text = why
	else:
		_text(box, "%s[color=#b9aacd]はやり：%s「%s」%s[/color]" % [UI.icon_bb(UI.ICON_TRENDS.get(t.phase, ""), 22), name, t.name, "　このダンジョンは対象外" if t.kind == "dungeon" else "　置くと来る人 ×%s" % Core.js_str(t.visit)], 14)

static func _plain(bb: String) -> String:
	return RegEx.create_from_string("\\[[^\\]]*\\]").sub(bb, "", true)

static func _signed(n) -> String:
	return ("+" if n > 0 else "") + Core.js_str(n)

static func _last_counts(r: Dictionary) -> Dictionary:
	return {"satisfied": r.get("satisfied", 0), "pinch": r.get("pinch", 0), "stressed": r.get("stressed", 0), "bored": r.get("bored", 0), "defeated": r.get("souls", 0)}

# ===== まん中の小窓：月末の結果・両替所・素材のお店・できごと =====
func _open_modal(which: String) -> void:
	quiet_turn = -1  # しずかな月の札は、ほかの画面を開いたら おしまい
	market_pending = null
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

# 下のメニューから開く小窓のうち、上と下の帯の間いっぱいに出す物（形は dialog_view.gd の sheet と同じ）
const SHEET_MODALS := ["market", "resources", "sns"]
const SHEET_W := DialogView.SHEET_W
const SHEET_H := DialogView.SHEET_H

func _sheet_modal(key: String, keep: int) -> void:
	var s: Dictionary = G.state
	modal = ColorRect.new()
	var at := Vector2.ZERO
	if s.settlement != null:  # 月末のとちゅう：ほかの画面へは うつれないので、上と下の帯も暗くする
		modal.color = Color(0, 0, 0, 0.55)
		modal.size = size
		at = DialogView.SHEET_RECT.position
	else:
		modal.color = Color(0, 0, 0, 0)
		modal.position = DialogView.SHEET_RECT.position
		modal.size = DialogView.SHEET_RECT.size
	add_child(modal)
	var p := UI.panel(modal, Rect2(at, DialogView.SHEET_RECT.size), UI.box(Color("#1b1328"), UI.DIM_LINE, 2, 0))
	UI.icon_rect(p, UI.ICON_COMMANDS[key], 36, Vector2(18, 10))
	UI.label(p, {"market": "両替所", "resources": "素材のお店", "sns": "魔導掲示板"}[key], Vector2(62, 11), 24, UI.GOLD)
	if s.settlement == null:
		UI.button(p, "とじる", Rect2(1164, 9, 96, 40), _close_modal, 17).set_meta("pad_cancel", true)
	elif key == "market":
		UI.primary(UI.button(p, "結果にもどる", Rect2(1080, 9, 180, 40), func(): G.state.marketOpen = false; G.state.reportOpen = true; refresh(false), 17))
	var area := Control.new()
	area.position = Vector2(20, DialogView.SHEET_TOP)
	area.size = Vector2(SHEET_W, SHEET_H)
	p.add_child(area)
	match key:
		"market": _market(area)
		"resources": _resources(area)
		"sns": _sns(area)
	if modal_scroll != null:
		modal_scroll.set_deferred("scroll_vertical", keep)

# たてに長いときだけ動く箱
func _scroller(parent: Control, r: Rect2, sep := 8) -> VBoxContainer:
	var sc := DragScroll.new()
	sc.position = r.position
	sc.size = r.size
	parent.add_child(sc)
	modal_scroll = sc
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(r.size.x - 6, 0)
	box.add_theme_constant_override("separation", sep)
	sc.add_child(box)
	return box

func _modal() -> void:
	var s: Dictionary = G.state
	var event = G.pendingStoryEvent() if s.get("eventOpen", false) else null
	var market_open: bool = s.get("marketOpen", false)
	var resources_open: bool = s.get("resourcesOpen", false)
	var key := "event" if event != null else "resources" if resources_open else "market" if market_open else "sns" if sns_open else "report" if s.get("reportOpen", false) and not report_wait else ""
	# 同じ小窓を描き直すときは、スクロールの位置を保つ
	var keep := 0
	if modal != null:
		if key == modal_key and modal_scroll != null:
			keep = modal_scroll.scroll_vertical
		modal.queue_free()
		modal = null
	modal_scroll = null
	var fresh := key != modal_key
	modal_key = key
	if key == "":
		return
	if SHEET_MODALS.has(key):
		_sheet_modal(key, keep)
		if fresh:
			modal.add_to_group("pad_new")
			modal.add_to_group("pad_panel")
		return
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.55)
	modal.size = size
	add_child(modal)
	if key == "event":
		_event(event)
		return
	var p := UI.panel(modal, Rect2(220, 12, 840, 696), Ledger.new())
	UI.label(p, "%sか月目の結果" % Core.js_str(s.turn - 1), Vector2(20, 14), 22, UI.GOLD)
	if s.settlement == null:
		UI.button(p, "とじる", Rect2(744, 12, 82, 34), _close_modal, 18)
	var scroll := DragScroll.new()
	scroll.position = Vector2(16, 56)
	# 月の結果は、いちばん下にボタンを置いたまま（スクロールしなくても月末を終えられる）
	scroll.size = Vector2(808, 556 if s.settlement != null else 624)
	p.add_child(scroll)
	modal_scroll = scroll
	scroll.set_deferred("scroll_vertical", keep)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(784, 0)
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	UI.button(p, "くわしい内訳をとじる" if report_detail else "くわしい内訳を見る", Rect2(640 if s.settlement != null else 550, 12, 184, 34), func(): report_detail = not report_detail; refresh(false), 15)
	UI.button(p, "しくみを見る", Rect2(520 if s.settlement != null else 430, 12, 112, 34), open_tricks, 15).tooltip_text = "どうすると、何が起きるかの早見表"
	_report(box)
	if s.settlement != null:
		_report_foot(p)
	Ledger.on_paper(p)
	if not report_detail:
		_fit_report(box, scroll.size.y)

# 知らせの多い月の結果：はみ出すときだけ、文字と すきまを 1段ずつ小さくして、1画面におさめる（くわしい内訳は、動かして読む）
const REPORT_STEPS := [[16, 14, 4, 4, 34], [14, 13, 3, 3, 30], [13, 12, 2, 2, 28], [12, 12, 1, 1, 26]]  # 大きい字・ふつうの字・すきま・カードの上下・ボタンの高さ
func _fit_report(box: VBoxContainer, room: float) -> void:
	box.modulate.a = 0.0  # 決まるまで見せない（大きさが変わるところを見せない）
	for step in [[]] + REPORT_STEPS:
		if step.size():
			_tighten(box, step)
			box.add_theme_constant_override("separation", step[2])
		await get_tree().process_frame
		await get_tree().process_frame
		if not is_instance_valid(box):
			return
		if box.get_combined_minimum_size().y <= room:
			break
	box.modulate.a = 1.0

func _tighten(n: Node, step: Array) -> void:
	if n is RichTextLabel:
		var big: bool = n.get_meta("big", n.get_theme_font_size("normal_font_size") >= 16)
		n.set_meta("big", big)
		for k in ["normal_font_size", "bold_font_size"]:
			n.add_theme_font_size_override(k, step[0] if big else step[1])
		if n.has_meta("join") and step[1] <= 12:
			n.remove_meta("join")
			n.text = n.text.replace("\n", "　")
	elif n is Button:
		n.custom_minimum_size.y = minf(n.custom_minimum_size.y, step[4])
		n.add_theme_font_size_override("font_size", mini(n.get_theme_font_size("font_size"), maxi(step[1], 13)))
	elif n is TextureRect:
		n.custom_minimum_size = n.custom_minimum_size.min(Vector2(48, 48))
	elif n is PanelContainer:
		n.custom_minimum_size.y = minf(n.custom_minimum_size.y, 48)
		var cs: StyleBox = n.get_theme_stylebox("panel").duplicate()
		cs.content_margin_top = step[3]
		cs.content_margin_bottom = step[3]
		n.add_theme_stylebox_override("panel", cs)
	elif n is BoxContainer:
		n.add_theme_constant_override("separation", mini(n.get_theme_constant("separation"), 6 if n is HBoxContainer else step[2]))
	for c in n.get_children():
		_tighten(c, step)

# できごと：1枚の知らせの紙（文の量に合わせた大きさ。大きな窓を からっぽのまま出さない）
func _event(event: Dictionary) -> void:
	var paper := UI.ornate(Color("#f1e3c2"), Color("#d8c197"), Color("#8a6a35"), 2, 7)
	paper.inner = Color(0.5, 0.36, 0.14, 0.35)
	var p := UI.panel(modal, Rect2(330, 190, 620, 330), paper)
	UI.label(p, event.title, Vector2(34, 26), 24, Ledger.HEAD, 440).add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	UI.button(p, "とじる", Rect2(512, 22, 82, 36), _close_modal, 16)
	var rule := ColorRect.new()
	rule.color = Ledger.RULE
	rule.position = Vector2(34, 70)
	rule.size = Vector2(552, 1)
	p.add_child(rule)
	UI.label(p, event.text, Vector2(34, 86), 18, Ledger.INK, 552).add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	for i in event.choices.size():
		# えらんでも月は進めない（JS と同じ。もう一度「１か月進める」を押す）。えらべなかったときは小窓を残す
		UI.button(p, event.choices[i], Rect2(34, 190 + i * 62, 552, 50), func(): G.resolveStoryEvent(i); refresh(), 17)

# 魔導掲示板：ミルカの報告・はやりの説明・今月の書きこみ
func _sns(area: Control) -> void:
	var s: Dictionary = G.state
	# 左＝ミルカの報告と お忍び、右＝今月の書きこみ
	var left := _scroller(area, Rect2(0, 0, 440, SHEET_H - 160), 12)
	var foot := _sheet_box(area, Rect2(0, SHEET_H - 150, 434, 150))
	var box := _scroller(area, Rect2(464, 0, SHEET_W - 464, SHEET_H))
	_text(left, "[color=#f3dca0][b]ミルカの報告[/b][/color]\n" + "\n".join(G.snsReport().map(func(l): return UI.esc(l))), 16)
	_text(left, "[color=#b9aacd]はやり：人間の街で、ある魔物や ダンジョンの 作り方が急に 人気になること。「兆し」→「噂」→「ブーム」→「終わり」と進みます。先に気づいて 準備した人が 得をし、ブームのあとに 買いすぎていると 損をします。[/color]", 15)
	# お忍び：魔王が自分で街へ（月に1回）。兆し・来月の見通し・ヴィータのねだんがわかるが、見つかると警戒が上がる
	var went: bool = s.incognitoMonth == s.turn
	var locked: bool = s.settlement != null or Core.truthy(s.outcome)
	_btn(foot, "今月は街へ行った" if went else "お忍びで街へ（%s魔貨）" % Core.js_str(Core.INCOGNITO.cost), func(): _incognito(), 0, 48).disabled = went or locked or s.maka < Core.INCOGNITO.cost
	_text(foot, "[color=#b9aacd]変装して人間の街へ。はやりの兆し・来月の 見通し・ヴィータの 値段の動きを 聞けます。でも%d%%くらいで 見つかって、公開中のダンジョンの警戒が %d上がります。[/color]" % [int(Core.INCOGNITO.found * 100), int(Core.INCOGNITO.threat)], 15)
	_heading(box, "今月の書きこみ")
	# 倒したネームド冒険者は、もう書きこまない
	var gone: Array = Core.NAMED.filter(func(n): return Core.namedMet(s, n.id).gone).map(func(n): return n.name)
	for post in G.namedPosts() + G.rumorPosts() + Core.snsPosts(s.seed, s.turn).filter(func(p): return not gone.has(p.user)):
		var card := PanelContainer.new()
		var cs := UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6)
		cs.content_margin_left = 10
		cs.content_margin_right = 10
		cs.content_margin_top = 4
		cs.content_margin_bottom = 4
		card.add_theme_stylebox_override("panel", cs)
		box.add_child(card)
		var t := _text(card, "[color=%s][b]%s[/b][/color]%s\n%s　%s[color=#ef8fa8]同感 %d[/color]" % ["#f3dca0" if post.get("named", false) else "#c9b8e8", UI.esc(post.user), "　%s[color=#f3dca0]ネームド[/color]" % UI.icon_bb("ui_named", 20) if post.get("named", false) and Core.isNamedName(post.user) else "", UI.esc(G.snsText(post)), UI.icon_bb("ui_agree", 18), int(post.likes)], 16)
		t.custom_minimum_size.x = SHEET_W - 464 - 30
	_named_list(box)

# 動かない箱
func _sheet_box(parent: Control, r: Rect2, sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.position = r.position
	v.size = r.size
	v.custom_minimum_size = Vector2(r.size.x, 0)
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v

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
			more = "\n[color=#c9b8e8]街の外れに %sの墓標が立ち、冒険者たちが花を そなえている。%s[/color]" % [n.name, "あとをついで %s（Lv%d）が冒険を始めたらしい。" % [heir.name, heir.level] if heir != null else ""]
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
	G.addLog("素材%d個の購入を 取り消しました（+%d魔貨）。" % [n, n])
	refresh(false)

func _resources(area: Control) -> void:
	var s: Dictionary = G.state
	var locked: bool = s.settlement != null or Core.truthy(s.outcome)
	# 左＝いくつ買うか、右＝買うと どうなるか
	var left := _sheet_box(area, Rect2(0, 0, 320, 300))
	for n in [10, 20, 50, 100]:
		var b := UI.set_icon(_btn(left, "素材 %d個\n%d魔貨" % [n, n], func(): shop_pick = n; refresh(false), 314, 62), "ui_materials", 40)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_pressed = shop_pick == n
	var p := UI.panel(area, Rect2(SHEET_W - 904, 0, 904, SHEET_H), UI.box(Color("#241a35"), UI.DIM_LINE, 1, 8))
	UI.label(p, "素材 %d個を 買う" % shop_pick, Vector2(20, 16), 24, UI.GOLD)
	UI.label(p, "ダンジョンや工場を建てる・宝を作る・研究する のに使います。", Vector2(20, 56), 16, UI.MUTED, 860)
	var cost := shop_pick
	var short: bool = float(s.maka) < cost
	var rows := [["素材", "ui_materials", s.material, s.material + shop_pick], ["魔貨", "ui_money", s.maka, s.maka - cost]]
	for i in 2:
		var c := UI.panel(p, Rect2(20 + i * 290, 100, 276, 96), UI.box(Color("#1a1226"), UI.DIM_LINE, 1, 6))
		UI.icon_rect(c, rows[i][1], 44, Vector2(14, 26))
		UI.label(c, rows[i][0], Vector2(74, 12), 15, UI.MUTED)
		UI.rich(c, Rect2(74, 42, 196, 36), 22).text = "%s → [b][color=%s]%s[/color][/b]" % [Core.js_str(floorf(rows[i][2])), "#ef7a6a" if i == 1 and short else "#7fd38a" if i == 0 else "#f3dca0", Core.js_str(floorf(rows[i][3]))]
	var buy := UI.primary(UI.button(p, "精算中は 買えません" if locked else "魔貨が 足りません（あと%d）" % ceili(cost - s.maka) if short else "買う（%d魔貨）" % cost, Rect2(904 - 298, SHEET_H - 66, 280, 50), func():
		G.buyMaterials(shop_pick)
		last_material_buy = shop_pick
		refresh(), 18))
	buy.disabled = locked or short
	if last_material_buy > 0 and not locked:
		UI.button(p, "いまの買い物を 取り消す（素材-%d・魔貨+%d）" % [last_material_buy, last_material_buy], Rect2(18, SHEET_H - 66, 400, 50), _undo_last_material_buy, 16)
	# お助け便：困ったときだけ出す（使えるときと、使えないわけ）
	var needy: bool = not Core.truthy(s.rescueUsed) and s.mines.size() == 0
	if needy:
		UI.label(p, "お助け便：素材が32個より少なくなったら、1回だけ ただで 素材50個とスライム5匹を 頼めます。", Vector2(20, 226), 16, UI.TEXT, 860)
		if float(s.material) < 32.0 and not locked:
			UI.button(p, "お助け便を たのむ", Rect2(20, 262, 280, 48), func(): G.requestRescue(); refresh(), 17)

func _market(area: Control) -> void:
	var s: Dictionary = G.state
	# 左に両替商が立つ（会ったあと）。上＝今の値段、下＝することを横にならべる（売る・取り込む・両替）
	var left := 0.0
	if s.talksSeen.has("merchant"):
		left = 236.0
		var shelf := UI.panel(area, Rect2(0, 0, 220, SHEET_H), UI.box(Color("#241a35"), UI.DIM_LINE, 1, 8))
		shelf.clip_contents = true
		var who := TextureRect.new()
		who.texture = preload("res://art/soul_merchant_normal.png")
		who.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		who.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		who.texture_filter = UI.SMOOTH
		who.position = Vector2(-84, -40)
		who.size = Vector2(380, 570)
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shelf.add_child(who)
	var box := _scroller(area, Rect2(left, 0, SHEET_W - left, SHEET_H))
	var shortage := maxi(0, int(s.debt - s.maka))
	_vita_rate_board(box)
	if s.debt > 0:  # ふつうの月は書かない（手元のお金は上の帯にある）
		_text(box, "[color=#ef7a6a]あと払い %s魔貨%s[/color]" % [Core.js_str(s.debt), " / 支払いに %d魔貨 足りない" % shortage if shortage else ""], 17)
	# 5: 売買の確認枠（クリック1回で即確定させない）
	if market_pending != null:
		var mp: Dictionary = market_pending
		var mc := PanelContainer.new()
		var ms := UI.box(Color("#2a1d3d"), UI.GOLD, 2, 6)
		ms.set_content_margin_all(10)
		mc.add_theme_stylebox_override("panel", ms)
		box.add_child(mc)
		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 6)
		mc.add_child(mv)
		_text(mv, "[color=#ffe37a][b]取引の確認[/b][/color]　%s\n[color=#b9aacd]※確定後は 取り消せません。[/color]" % UI.esc(mp.desc), 18)
		var mr := _row(mv)
		UI.primary(_btn(mr, "この内容で確定する", func():
			var fn: Callable = mp.run
			market_pending = null
			fn.call()
			refresh(), 240, 50))
		_btn(mr, "やめる", func(): market_pending = null; refresh(false), 130, 50)
		return  # 確かめているあいだは、ほかの物を出さない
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
	# 使い道は2つ：売れば現金、取り込めばヴェルが育つ。札を2枚ならべて、えらぶ
	var sell10 := mini(10, have)
	var off := ended or have < 1
	var three: bool = G.fxOpen()
	var pairs := HBoxContainer.new()
	pairs.add_theme_constant_override("separation", 12)
	box.add_child(pairs)
	var cw: float = (box.custom_minimum_size.x - 12) * (0.36 if three else 0.5)
	var grow: Array = Core.growthPreview(s)
	var cards := [
		["売る", "ui_money", "10で %d魔貨" % G.vitaCash(10), "全部（%s）で %d魔貨" % [Core.js_str(have), G.vitaCash(have)] if have else "ヴィータは、冒険者が奥で 戦って、弱って帰ると 集まる",
			"10売る", {"desc": "ヴィータを%s売る（現金+%d魔貨 → 残高%d魔貨）" % [Core.js_str(sell10), G.vitaCash(sell10), int(s.maka) + G.vitaCash(sell10)], "run": func(): G.sellVita(sell10)},
			"全部売る", {"desc": "ヴィータを%sすべて売る（現金+%d魔貨 → 残高%d魔貨）" % [Core.js_str(have), G.vitaCash(have), int(s.maka) + G.vitaCash(have)], "run": func(): G.sellVita(have)}],
		["取り込む", UI.rank_icon(s.lord.rank), "10で 魔力+10（今 %s）" % Core.js_str(s.lord.power), grow[0] if grow.size() else "もう いちばん上まで育っています",
			"10取り込む", {"desc": "ヴィータを%s取り込む（魔力+%s・現金は変わりません）" % [Core.js_str(sell10), Core.js_str(sell10)], "run": func(): G.coreOp("absorbVita", [sell10])},
			"全部取り込む", {"desc": "ヴィータを%sすべて取り込む（魔力+%s・現金は変わりません）" % [Core.js_str(have), Core.js_str(have)], "run": func(): G.coreOp("absorbVita", [have])}],
	]
	if three:  # 「売る」は、両替の「ヴィータ → 魔貨」と同じなので出さない（同じことを二度言わない）
		cards.pop_front()
	for c in cards:
		var card := PanelContainer.new()
		var cs := UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6)
		cs.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", cs)
		card.custom_minimum_size = Vector2(cw, 0)
		pairs.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		var t := _text(v, "%s [color=#f3dca0][b]%s[/b][/color]\n%s\n[color=#b9aacd]%s[/color]" % [UI.icon_bb(c[1], 26), c[0], c[2], c[3]], 16)
		t.custom_minimum_size = Vector2(cw - 26, 78)
		for k in [4, 6]:
			var plan: Dictionary = c[k + 1]
			_btn(v, c[k], func(): market_pending = plan; refresh(false), 0, 44).disabled = off
	if three:
		_fx_panel(pairs, box.custom_minimum_size.x - 12 - cw)

# 3つのお金の両替（ユーザー指示 2026-12-25）。2027-01-01 に作り直し）：向き（4つ）と数を1回ずつえらぶと、結果がボタンに出て、押すとかえる
var fx_from := "vita"
var fx_to := "maka"
var fx_amount := "half"

func _fx_panel(parent: Control, w: float) -> void:
	var s: Dictionary = G.state
	var card := PanelContainer.new()
	var cs := UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6)
	cs.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", cs)
	card.custom_minimum_size = Vector2(w, 0)
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	_text(box, "[color=#f3dca0][b]お金の両替[/b][/color]　[color=#b9aacd]%s[/color]" % ("手数料なし" if fx_from == "vita" and fx_to == "maka" else "手数料%d%%" % int(G.fxFee() * 100)), 16).custom_minimum_size.x = w - 26
	var ways := GridContainer.new()
	ways.columns = 2
	ways.add_theme_constant_override("h_separation", 6)
	ways.add_theme_constant_override("v_separation", 6)
	box.add_child(ways)
	for way in G.FX_WAYS:
		var wb := _btn(ways, "%s → %s" % [Core.FX_NAMES[way[0]], Core.FX_NAMES[way[1]]], func(): fx_from = way[0]; fx_to = way[1]; refresh(false), int((w - 32) / 2), 36)
		wb.toggle_mode = true
		wb.button_pressed = way == [fx_from, fx_to]
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 6)
	box.add_child(ar)
	for a in [["10", "10"], ["100", "100"], ["half", "半分"], ["all", "全部"]]:
		var ab := _btn(ar, a[1], func(): fx_amount = a[0]; refresh(false), int((w - 26 - 18) / 4), 36)
		ab.toggle_mode = true
		ab.button_pressed = fx_amount == a[0]
	var most: int = G.fxMax(fx_from)
	var n: int = {"10": 10, "100": 100, "half": most / 2, "all": most}[fx_amount]
	var got: int = G.fxQuote(fx_from, fx_to, n) if n <= most else 0
	var closed: bool = Core.truthy(s.outcome) or (fx_from == "maka" and s.settlement != null)
	var b2 := _btn(box, "%s %s → %s %s" % [Core.FX_NAMES[fx_from], Core.js_str(n), Core.FX_NAMES[fx_to], Core.js_str(got)] if got > 0 else "両替できません", func(): _fx_go(n), 0, 44)
	b2.disabled = closed or got < 1
	# 金にしない：売る・取り込む・替えるは、どれも同じ重さの選択
	var note := ""
	if closed and s.settlement != null:
		note = "月末を終えると、魔貨を かえられます"
	elif n > most or n < 1:
		note = "%sが足りません" % Core.FX_NAMES[fx_from]
	if note != "":
		b2.text = note

# 案内から来たとき：支払い3か月ぶんに とどく いちばん少ない両替を えらんでおく（ゴールドで足りるなら、ゴールドから）
func _fx_preset() -> void:
	var need: int = G.cashNeed() - int(G.state.maka)
	if need <= 0 and G.state.gold < 10:
		return
	fx_to = "maka"
	var gold_all: int = G.fxQuote("gold", "maka", int(G.state.gold))
	fx_from = "gold" if G.state.gold >= 10 and (gold_all >= need or int(G.state.vita) < 10) else "vita"
	var most := int(G.state[fx_from])
	fx_amount = "all"
	for a in [["10", 10], ["100", 100], ["half", most / 2]]:
		if fx_from == "vita" and a[1] <= most and G.fxQuote(fx_from, "maka", a[1]) >= need:
			fx_amount = a[0]
			break

func _fx_go(n: int) -> void:
	var r: Dictionary = G.exchange(fx_from, fx_to, n)
	G.addLog(r.message)
	refresh()

# 今月はじまった波のニュース（月の結果）
func _soul_news(box: VBoxContainer) -> void:
	for n in G.fxNewsNow():
		_text(box, "[b]%sのニュース[/b]「%s」%s" % [Core.FX_NAMES[n.cur], n.text, _news_way(n)], 15)

func _news_way(n: Dictionary) -> String:
	return "[color=%s]▲上がりそう[/color]" % RateChart.SOUL_UP if n.up else "[color=%s]▼下がりそう[/color]" % RateChart.SOUL_DOWN

# 相場の板：ヴィータ（両替が開いたら、ゴールド・ヴィータとゴールドの間も）。ねだん・先月とのちがい・この8か月のグラフ・いまの波のニュース
func _vita_rate_board(box: VBoxContainer) -> void:
	var month := G.vitaMonth()
	var months: Array = RateChart.months_until(month)
	var three: bool = G.fxOpen()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var pairs := [["vita", "10ヴィータ", "魔貨", func(m): return G.vitaPrice(m) * 10, Core.VITA.base * 10]]
	if three:
		pairs.append(["gold", "10ゴールド", "魔貨", func(m): return G.goldPrice(m) * 10, 10.0])
		pairs.append(["cross", "10ヴィータ", "ゴールド", func(m): return G.vitaPrice(m) * 10 / G.goldPrice(m), Core.VITA.base * 10])
	var w: float = (box.custom_minimum_size.x - 16) / 3 if three else box.custom_minimum_size.x
	for p in pairs:
		var rate: Callable = p[3]
		var vals: Array = months.map(rate)
		var now: float = vals[-1]
		var pct: float = (now / float(rate.call(maxi(1, month - 1))) - 1.0) * 100
		var trend := "[color=%s]▲%.1f%%[/color]" % [RateChart.SOUL_UP, pct] if pct >= 0.05 else "[color=%s]▼%.1f%%[/color]" % [RateChart.SOUL_DOWN, -pct] if pct <= -0.05 else "[color=#b9aacd]→0%[/color]"
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(Color("#1d1329"), UI.DIM_LINE, 1, 6))
		card.custom_minimum_size = Vector2(w, 0)
		row.add_child(card)
		var pad := MarginContainer.new()
		for side in ["left", "right", "top"]:
			pad.add_theme_constant_override("margin_" + side, 6)
		card.add_child(pad)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		pad.add_child(v)
		var t := _text(v, "%s＝[b][color=#f3dca0]%.1f[/color][/b]%s\n%s　%s" % [p[1], now, p[2], trend, RateChart.level_bb(vals, p[4])], 15)
		t.custom_minimum_size = Vector2(w - 16, 44)
		v.add_child(RateChart.make(vals, p[4], null, w - 16, 44 if three else 60, months[0]))
		var n = Core.fxLastNews(p[0], G.state.seed, month) if p[0] != "cross" else null
		var say := "[color=#b9aacd]左の2つの、かけひき。\nヴィータが 強いほど上がる[/color]" if p[0] == "cross" else "[color=#b9aacd]大きなニュースはありません[/color]"
		if n != null:
			var ago: int = month - int(n.month)
			say = "%s %s\n[color=#b9aacd]「%s」[/color]" % ["今月" if ago == 0 else "%dか月前" % ago, _news_way(n), n.text]
		_text(v, say, 13).custom_minimum_size = Vector2(w - 16, 58)
	_text(box, "[color=#b9aacd]点線はいつもの値段。%s%s[/color]" % ["ニュースは、ときどき はずれます。" if three else "▲▼は先月と比べた数。", _fx_outlook()], 13)

# 経理部の見通し：来月のねだん（担当Lv3か魔商簿記で数字、それより下は向きだけ）
func _fx_outlook() -> String:
	var e: Dictionary = Core.deptEffect(G.state, "finance")
	if not G.deptOpen("finance") or Core.deptHead(G.state, "finance") == null:
		return "経理部に担当がいると、来月の見通しが 分かります。"
	var m := G.vitaMonth()
	var out: Array = []
	for c in [["ヴィータ", G.vitaPrice(m) * 10, G.vitaPrice(m + 1) * 10], ["ゴールド", G.goldPrice(m) * 10, G.goldPrice(m + 1) * 10]] if G.fxOpen() else [["ヴィータ", G.vitaPrice(m) * 10, G.vitaPrice(m + 1) * 10]]:
		out.append("%s %s" % [c[0], "10＝%.1f魔貨" % c[2] if e.foresight == "exact" else "上がりそう" if c[2] > c[1] else "下がりそう" if c[2] < c[1] else "変わらない"])
	return "[color=#f3dca0]経理部の見通し（来月）：%s[/color]" % "・".join(out)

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

# 相場のしるし：高い・安い・ふつう（marketMark）
func _market_mark(rate: float) -> String:
	return "▲高い" if rate >= 1.1 else "▼安い" if rate <= 0.9 else "ふつう"

func _report(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 5)  # 「成長」の行が出る月も、スクロールなしでおさめる
	var s: Dictionary = G.state
	var cash: Dictionary = G.companyCashReport() if s.settlement != null or not (s.get("lastCashReport") is Dictionary) else s.lastCashReport
	var change: float = cash.get("change", 0)
	var profit := -Core.deptWage(s)
	var vita_gained := 0
	for r in s.monthReport:
		profit += float(r.get("profit", 0))
		vita_gained += int(r.get("vita", 0))
	var soul_count := int(s.vita)
	# 口コミ（公開中の店の平均★）
	var avg_star := 0.0
	var star_n := 0
	for d in s.dungeons:
		if d.opened:
			avg_star += float(d.rating)
			star_n += 1
	var star_val := avg_star / star_n if star_n > 0 else float(Core.REVIEW_START)
	_voice(box)
	# 絵で見る まとめ：冒険者 → 入った・使った → ヴィータ・口コミ・現金 → もうけ → はんこ（同じ数字を ほかの所にくり返さない）
	var cur_m := int(s.settlement.month) if s.settlement != null else int(s.turn - 1)
	var board := ReportBoard.new()
	board.load_month(s.monthReport, Core.deptWage(s))
	var word := _buzz_total(s)
	board.tiles = [
		{"icon": UI.ICON_VITA, "title": "ヴィータ", "value": float(vita_gained), "prefix": "+", "sub": "手元に %s（売れば約%s魔貨）" % [Core.js_str(soul_count), Core.js_str(int(G.unsoldVitaCash()))]},
		{"icon": "ui_star", "title": "口コミ", "value": star_val, "is_float": true, "stars": true, "sub": "知名度 %s" % Core.js_str(G.js_round(s.dungeons[0].awareness)) if s.dungeons.size() == 1 and star_n > 0 else "うわさ +%d" % word if word > 0 else "" if star_n > 0 else "まだ公開前", "bad": star_n > 0 and star_val < 2.5},
		{"icon": "ui_money", "title": "現金", "value": float(cash.get("closing", s.maka)), "suffix": "魔貨", "sub": "先月より %s" % _signed(change), "sub_bad": change < 0},
	]
	board.speed = 1.0 if cur_m <= 3 else 1.8  # なれたら、はやく
	board.finished = report_anim_month == cur_m or Motion.reduced
	board.t = -Motion.DUSK * board.speed  # 日がくれて、小窓が出てから始める
	report_anim_month = cur_m
	box.add_child(board)
	# 店ごと：来た人とヴィータの1行と、「なぜこうなった？」のわけ
	if not s.monthReport.size():
		_text(box, "営業した ダンジョンは ありません。")
	var reach := G.reachTop(s.monthReport)
	var mended := reach  # 中を変えた効き目を出す店（1つだけ）
	for i in s.monthReport.size():
		if mended < 0 and G.changeLine(s.monthReport[i]).size():
			mended = i
	for i in s.monthReport.size():
		_report_shop(box, s.monthReport[i], s.dungeons[i] if i < s.dungeons.size() else null, 2 if s.monthReport.size() == 1 and reach != i else 1, reach == i)
		if reach == i:
			var row := ReachRow.new(s.monthReport[i].reachWas, s.monthReport[i].reachNow)
			row.after = null if board.finished else board  # 上のまとめが 出おわってから、ふえた人が色づく
			box.add_child(row)
		if i == mended:
			var line := G.changeLine(s.monthReport[i], reach == i)
			if line.size():
				var said: Array = line.map(func(x): return "　→　".join((["%s" % UI.esc(x.what)] if x.what != "" else []) + (["・".join(x.words.map(func(w): return "[color=%s]%s[/color]" % ["#7fd38a" if w[1] else "#ef7a6a", UI.esc(w[0])]))] if x.words.size() else [])))
				_text(box, ("" if reach == i else "[color=#f3dca0][b]中を変えた効き目[/b][/color]　") + "　／　".join(said), 15)
	for t in _raise_lines(s):
		_text(box, t, 14)
	if s.tripLast != null and int(s.tripLast.turn) == cur_m:
		_text(box, "[color=#8ec8ff][b]探索：[/b][/color]%s" % UI.esc(s.tripLast.text), 14)
	for t in _named_lines(s):  # 倒すと、1か月ぶんを こえるヴィータが入る。だまって増やさない
		_text(box, "[color=#ffd36e][b]有名人：[/b][/color]%s" % UI.esc(t), 14)
	for t in s.townNews:
		_text(box, "[color=#ffd98a][b]町：[/b][/color]%s" % UI.esc(t), 14)
	# 次の一手（1つだけ。言うことがない月は出さない）
	var next_step := _report_advice(s, profit, change, soul_count)
	if next_step != "":
		_text(box, "[color=#f3dca0][b]次の一手[/b][/color]　" + next_step, 15)
	# 今月の判断（現金・称号・翌月の客が目に見えて変わる大きさ）
	if s.settlement != null or quiet_turn == int(s.turn):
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
	if report_detail:
		_text(box, "[b]会社全体の魔貨の増減[/b]　手元のお金の増減 [b][color=%s]%s魔貨[/color][/b]\n月初め %s魔貨　入ったお金 ＋%s魔貨　買い物・運営・支払い −%s魔貨　%s %s魔貨\n[color=#b9aacd]売っていない ヴィータ：今の 値段で%s魔貨分。営業が黒字でも、ヴィータを 売るまでは お金が増えません。[/color]" % ["#ef7a6a" if change < 0 else "#7fd38a", _signed(change), Core.js_str(cash.get("opening", 0)), Core.js_str(cash.get("income", 0)), Core.js_str(cash.get("spent", 0)), "今" if s.settlement != null else "月終わり", Core.js_str(cash.get("closing", s.maka)), Core.js_str(G.unsoldVitaCash())], 15)
	if not report_detail:
		return
	for i in s.monthReport.size():
		var r: Dictionary = s.monthReport[i]
		var d = s.dungeons[i] if i < s.dungeons.size() else null
		var sec := VBoxContainer.new()
		sec.add_theme_constant_override("separation", 6)
		box.add_child(sec)
		_heading(sec, r.name)
		_text(sec, "%sヴィータ [b]+%s[/b]（ダメージを受けて帰った人から %s ＋ 倒した人の上乗せ %s）" % [UI.icon_bb(UI.ICON_VITA, 20), Core.js_str(r.get("vita", 0)), Core.js_str(r.get("vitaHurt", 0)), Core.js_str(r.get("vitaKill", 0))])
		var regular := " ／ ".join(d.patronNews) if d != null and d.patronNews.size() else G.regularText(d, r)
		if regular != "":
			_text(sec, "[color=#f3dca0]%s[/color]" % UI.esc(regular), 14)
		if r.visitors:
			_text(sec, "満足度 [b]%s[/b]（%s） ／ 知名度 %s" % [Core.js_str(r.get("satisfaction", "―")), Sim.mood(_last_counts(r)).label, Core.js_str(r.get("awareness", "―"))])
			_outcome(sec, _last_counts(r), 780)
		var drops := "帰った人の落とし物で [b]+%sゴールド[/b]。" % Core.js_str(r.drops) if r.get("drops", 0) else ""
		var taken := "（%s）" % Core.chestText(r.taken) if r.get("taken") is Dictionary and r.get("treasureTaken", 0) else ""
		_text(sec, "魔物が%s匹減り、%s人が宝を持ち帰って 宝が%s個へりました%s。%s" % [Core.js_str(r.monsterLoss), Core.js_str(r.get("treasureTaken", 0)), Core.js_str(r.treasureLoss), taken, drops], 14)
		var advice := G.lossAdvice(r)
		if advice != "":
			_text(sec, "[color=#ffb08a]%s[/color]" % advice, 14)
		_text(sec, UI.esc(r.reason), 14)
		_text(sec, "[color=#b9aacd]くわしい数字：ヴィータのねうち %s ＋ 落とし物 %sゴールド%s − かかった費用 %s = もうけ %s（売上のうち、もうけの割合 %s%%）\n費用のうちわけ：魔物の買い直し %s ／ 持ち帰られた宝 %s ／ 維持費・給料 %s　冒険者の平均 Lv%s[/color]" % [Core.js_str(r.get("revenue", 0)), Core.js_str(r.get("drops", 0)), _stall_part(r), Core.js_str(r.get("cost", 0)), Core.js_str(r.profit), Core.js_str(r.get("margin", 0)), Core.js_str(r.get("monsterCost", "―")), Core.js_str(r.get("treasureCost", "―")), Core.js_str(r.get("upkeep", "―")), Core.js_str(r.get("avgLevel", "―"))], 14)

# 店1つの 結果：来た人の数と、わけのカード（おもい順に n 枚。only_bad：中を変えた効き目の絵が出る月は、「この形をつづける」を出さない。直しに行くのは月末を終えてから、店の「先月」で）
func _report_shop(box: Control, r: Dictionary, d, n: int, only_bad := false) -> void:
	if G.state.monthReport.size() >= 3:
		_report_line(box, r, d)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var walk: bool = d != null and r.visitors and d.lastWalk.size()
	var head := _text(row, "[color=#f3dca0][b]%s[/b][/color]%s" % [UI.esc(r.name), "" if G.state.monthReport.size() == 1 else "　来た %s人・倒れた %s人　もうけ [color=%s]%s[/color]" % [Core.js_str(r.visitors), Core.js_str(r.souls), "#ef7a6a" if r.profit < 0 else "#7fd38a", _signed(r.profit)]], 15)  # 店が1つなら、数は上の絵と同じ
	head.custom_minimum_size.x = 784 - (158 if walk else 0)
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if walk:
		_btn(row, "この月の巡回を見る", func(): open_patrol(d, r, "%sの巡回：%sか月目" % [d.name, Core.js_str(G.state.turn - 1)], d.lastWalk), 150, 32).add_theme_font_size_override("font_size", 14)
	if d == null:
		return
	for c in G.resultWhy(d).filter(func(x): return not x.has("change") and (x.tone == "bad" or not (only_bad or x.result.begins_with("もうけ")))).slice(0, n):
		var shown: Dictionary = c.duplicate()
		if not _can_report_fix(c):
			shown.go = ""
		_why_card(box, d, shown, 784, _report_fix.bind(d, c))
	# 常連の知らせは1つだけ（倒れた・はなれた → 新しい → 育った の順。のこりは「くわしい内訳」）
	if d.patronNews.size():
		_text(box, "[color=#ffd98a]%s[/color]" % UI.esc(G.patronTopNews(d)), 14)

# 今月、名前のある冒険者（ネームド）がどうなったか
func _named_lines(s: Dictionary) -> Array:
	var out: Array = []
	for r in s.monthReport:
		var t := str(r.get("reason", ""))
		if t.begins_with("ネームド冒険者の"):
			var told := t.get_slice(" / ", 0).trim_prefix("ネームド冒険者の")
			var shop := str(r.name)
			out.append(told if s.monthReport.size() == 1 else "%s（%s）" % [told, shop if shop.length() <= 12 else shop.left(11) + "…"])  # 店が1つなら、名前は上にある
	return out

# ダンジョンが3つ以上の月：1つを1行の表にする（名前・来た人・もうけ・困っていることと直し方。常連の知らせは「くわしい内訳」）
func _report_line(box: Control, r: Dictionary, d) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var bad: Array = G.resultWhy(d).filter(func(x): return x.tone == "bad").slice(0, 1) if d != null else []
	var why := ""
	for c in bad:
		var what: String = c.why if c.result.begins_with("もうけ") or c.result.begins_with("冒険者") else c.result  # 同じ数字は、左の列にある
		why = "[color=#ef7a6a]%s[/color]%s" % [UI.esc(what), "　→ %s" % UI.esc(c.fix) if c.fix != "" else ""]
	var walk: bool = d != null and r.visitors and d.lastWalk.size()
	var cells := [["[color=#f3dca0][b]%s[/b][/color]" % UI.esc(r.name), 170], ["来た %s人" % Core.js_str(r.visitors), 74], ["もうけ [color=%s]%s[/color]" % ["#ef7a6a" if r.profit < 0 else "#7fd38a", _signed(r.profit)], 96], [why, 784 - 340 - 24 - (112 if walk or bad.size() and _can_report_fix(bad[0]) else 0)]]
	for c in cells:
		var t := _text(row, c[0], 14)
		t.custom_minimum_size.x = c[1]
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.fit_content = false  # 長い名前も、1行で切る
		t.autowrap_mode = TextServer.AUTOWRAP_OFF
		t.clip_contents = true
		t.custom_minimum_size.y = 24
	if bad.size() and _can_report_fix(bad[0]):  # 直す場所があるダンジョンは、そこへ（巡回は、ダンジョンの「先月」でも見られる）
		_btn(row, "ここを直す", _report_fix.bind(d, bad[0]), 104, 26).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif walk:
		_btn(row, "巡回を見る", func(): open_patrol(d, r, "%sの巡回：%sか月目" % [d.name, Core.js_str(G.state.turn - 1)], d.lastWalk), 104, 26).size_flags_vertical = Control.SIZE_SHRINK_CENTER

# 月の結果の いちばん下：支払いと「月末を終える」（いつも見えている所）
func _report_foot(p: Control) -> void:
	var s: Dictionary = G.state
	var shortage := maxi(0, int(s.debt - s.maka))
	var line := UI.label(p, "あと払い %s − 手持ちから %s ＝ 残り %d魔貨" % [Core.js_str(s.debt), Core.js_str(mini(s.maka, s.debt)), shortage] if s.debt else "", Vector2(20, 622), 14, UI.BAD if shortage else UI.GOOD, 200)
	line.tooltip_text = ("ヴィータを売ると、残りの支払いを 減らせます。" if G.marketReady() else "お金が入ると、先にあと払いへ回ります。") if shortage else "この月を終えられます。"
	var finish := func(auto: bool) -> void:
		if auto:
			G.autoSettle()
		else:
			G.finishSettlement()
		_auto_restock()
		refresh()
	UI.primary(UI.button(p, "支払いを確認して\n月末を終える" if shortage else "月末を終える", Rect2(604, 626, 216, 54), finish.bind(false), 15 if shortage else 16))
	if G.marketReady():
		UI.button(p, "ヴィータを売る", Rect2(456, 626, 140, 54), func(): G.state.marketOpen = true; refresh(false), 15)
		if shortage and (G.unsoldVitaCash() > 0 or s.gold > 0):
			UI.button(p, "おまかせ：足りない分だけ\n売って月末を終える", Rect2(232, 626, 216, 54), finish.bind(true), 14)

# 月末のひとこと：数字の前に、社員の声（顔・名前・ふきだし）。物語の3人がいて、言うことがある月だけ
func _voice(box: VBoxContainer) -> void:
	var v = Story.monthVoice(G.state)
	if v == null:
		return
	var row := _row(box)
	var face := TextureRect.new()
	face.texture = Resume.photo_tex(str(Core.PATHS[v.who].race), Core.PATHS[v.who].person)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(60, 60)
	face.texture_filter = UI.SMOOTH
	row.add_child(face)
	var card := PanelContainer.new()
	var vs := UI.box(Color("#2a2040"), UI.LINE, 1, 8)
	vs.content_margin_left = 14
	vs.content_margin_right = 14
	vs.content_margin_top = 5
	vs.content_margin_bottom = 5
	card.add_theme_stylebox_override("panel", vs)
	card.custom_minimum_size = Vector2(716, 60)
	row.add_child(card)
	_text(card, "[color=#f3dca0][b]%s[/b][/color]\n%s" % [UI.esc(v.name), UI.esc(v.text)], 16).custom_minimum_size.x = 686

# 今月の働きで育った社員（月給が上がるのは来月の分から）。1行にまとめる
func _raise_lines(s: Dictionary) -> Array:
	var names: Array = []
	for p in s.people:
		if p.gain.up > 0:
			var raised: bool = Core.levelWage(p.level) > Core.levelWage(int(p.level) - int(p.gain.up))
			names.append("%sがLv%s%s" % [p.name, Core.js_str(p.level), "（来月から月給%s魔貨）" % Core.js_str(p.wage) if raised else ""])
	for f in s.farms:
		if f.last.key != null:
			names.append("飼育場で%s%d匹" % [G.monsterLabel(f.last.key), f.last.count])
		elif f.last.hungry:
			names.append("%sはエサ不足" % f.name)
	return ["[color=#7fd38a][b]成長：[/b][/color]%s" % UI.esc("・".join(names))] if names.size() else []

# 7.1：月末にミルカが大きな判断を1つ出す（現金・称号・翌月の客が目に見えて変わる大きさ＋結果の予想つき）
func _monthly_choice(box: VBoxContainer, s: Dictionary, soul_count: int) -> void:
	var m := int(s.turn) - 1
	var card := PanelContainer.new()
	var cs := UI.box(Color("#231833"), UI.GOLD, 1, 6)
	cs.content_margin_left = 12
	cs.content_margin_right = 10
	cs.content_margin_top = 6
	cs.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", cs)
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
			monthly_choice_msg = "ヴィータを %sすべて取り込み、魔力+%sで称号へ 大きく近づいた。" % [Core.js_str(c), Core.js_str(c)]
			refresh(), 290, 40)
		_btn(row, "見送る", func():
			monthly_choice_turn = m
			monthly_choice_msg = "ヴィータは取っておき、来月の相場を 待つことにした。"
			refresh(false), 100, 40)
	elif s.dungeons.size() > 0 and m % 3 == 2:
		var d0: Dictionary = s.dungeons[0]
		_text(v, "[color=#f3dca0][b]ミルカの今月の判断[/b][/color]　来月に向けて、冒険者を呼ぶか、現金を残すか、どちらにしますか？", 14).custom_minimum_size.x = 760
		v.move_child(row, -1)
		var b1 := _btn(row, "宝を増やして冒険者を呼ぶ（素材-12・噂+10）", func():
			if G.state.material >= 12:
				G.placeTreasure(d0, "coins", 4)
				for dd in G.state.dungeons:
					if dd.opened:
						Core.addBuzz(dd, "rumor", 10)
				monthly_choice_turn = m
				monthly_choice_msg = "宝を大きく補充し、噂を流した（知名度+10が、3か月かけて広がる）。"
			refresh(), 360, 40)
		b1.disabled = s.material < 12
		if b1.disabled:
			b1.tooltip_text = "素材が12足りません"
		_btn(row, "現金と素材を残す（次のダンジョン・採用に備える）", func():
			monthly_choice_turn = m
			monthly_choice_msg = "手元を残し、次のダンジョンや社員採用に 備えることにした。"
			refresh(false), 360, 40)
	else:
		_text(v, "[color=#f3dca0][b]ミルカの今月の判断[/b][/color]　来月のダンジョンづくりで、ヴィータと口コミのどちらを優先しますか？", 14).custom_minimum_size.x = 760
		v.move_child(row, -1)
		var b_buy := _btn(row, "魔物を補充（現金-12・スライム6匹）", func():
			if G.state.maka >= 12:
				G.buyMonsters("slime:lv1", 6)
				monthly_choice_turn = m
				monthly_choice_msg = "スライムを6匹仕入れ、来月のヴィータ集めに 備えた。"
			refresh(), 290, 40)
		b_buy.disabled = s.maka < 12
		if b_buy.disabled:
			b_buy.tooltip_text = "現金が12魔貨足りません"
		var b_tr := _btn(row, "広報で守る（現金-10・噂+8・警戒-5）", func():
			if G.state.maka >= 10:
				G.state.maka -= 10
				for dd in G.state.dungeons:
					if dd.opened:
						Core.addBuzz(dd, "rumor", 8)
						dd.threat = maxf(0.0, float(dd.threat) - 5.0)
				monthly_choice_turn = m
				monthly_choice_msg = "街へ大きく広報し、警戒-5。知名度+8が、3か月かけて広がる。"
			refresh(), 310, 40)
		b_tr.disabled = s.maka < 10 or not s.dungeons.any(func(dd): return dd.opened)
		if b_tr.disabled:
			b_tr.tooltip_text = "現金10魔貨と公開中のダンジョンが必要です"
		_btn(row, "見送る", func():
			monthly_choice_turn = m
			monthly_choice_msg = "今月は無理に動かず、手元の現金を温存した。"
			refresh(false), 100, 40)

# 月の結果のひとこと：赤字ならなぜか・次に何をするか。黒字でお金がへったときは、ヴィータを売っていないから
func _report_advice(s: Dictionary, profit: float, change: float, souls: int) -> String:
	if not s.monthReport.size():
		return "[color=#b9aacd]まだ営業した ダンジョンがありません。ダンジョンを公開すると、冒険者が来ます。[/color]"
	if profit < 0:
		var worst = null
		var shop = null
		for i in s.monthReport.size():
			var r: Dictionary = s.monthReport[i]
			if worst == null or float(r.get("profit", 0)) < float(worst.get("profit", 0)):
				worst = r
				shop = s.dungeons[i] if i < s.dungeons.size() else null
		# わけは上のカードに出ているので、ここは「まず何をするか」だけ
		var cards: Array = G.resultWhy(shop) if shop != null else []
		if cards.size() and cards[0].tone == "bad":
			if s.monthReport.size() == 1:
				return ""  # 店が1つなら、すぐ上の わけの札と同じ
			return "[color=#ffb08a]%sは、まず「%s」から直そう。[/color]" % [UI.esc(worst.name), UI.esc(cards[0].fix)]
		var why := G.lossAdvice(worst)
		if why == "":
			why = "冒険者が まだ来ていない ダンジョンがあり、維持費と給料だけが かかりました。次は魔物と宝を そろえて 公開しよう"
		return "[color=#ffb08a]%s：%s[/color]" % [worst.name, why]
	# 黒字でも現金がない：利益は出ているのに、手元の魔貨が来月の支払いのめやすより少ない
	var fixed: float = Core.fixedCosts(s)
	if fixed > 0 and float(s.maka) < fixed:
		return "[color=#ffb08a][b]黒字ですが、現金が足りません。[/b]手元は%s魔貨、来月の維持費・給料は約%s魔貨。%s[/color]" % [Core.js_str(s.maka), Core.js_str(G.js_round(fixed)), "ヴィータを売れば 約%s魔貨になります（売らずに相場が 上がるのを待つと、給料が払えないかも）。" % Core.js_str(int(G.unsoldVitaCash())) if souls > 0 else "ヴィータもないので、使うお金を減らそう。払えない分は あと払い（借り）になります。"]
	if change < 0 and souls > 0 and profit > 0:
		return "もうけは ヴィータで入った。売ると 現金になる"
	return ""  # 黒字で、こまったこともない月

# ===== 会話：はじまりの物語・全画面の場面・地図の下の案内 =====
# 上から順に条件がそろった1つを出す。月末の確認中・建設の場所えらび・小窓を開いているあいだは、月末に出してよい場面だけ（場所えらびのあいだは、そのための会話 armedTalk も）。
# 中を作る・巡回観察を開いているあいだは出さない
# ミルカが話しているあいだは、下の「次にやること」をしまう（会話のうしろに重ならない・顔が2人ならばない）
const GUIDE_W := 352.0   # 「次にやること」の文のはば
const GUIDE_BTN := 112.0 # ボタンの字のはば
func _wide(text: String, fs: int) -> float:
	return guide_text.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

# ことばの切れ目で折る。2行に入らない文は、字を少し小さくして3行まで
func _guide_say(text: String) -> void:
	var fs := 16
	var lines: Array = Story.fold(text, GUIDE_W, _wide.bind(fs))
	if lines.size() > 2:
		fs = 14
		lines = Story.fold(text, GUIDE_W, _wide.bind(fs))
	guide_text.add_theme_font_size_override("font_size", fs)
	guide_text.position.y = 29 if fs == 16 else 27
	guide_text.text = "\n".join(PackedStringArray(lines))

func _guide_shown() -> void:
	# 会話の間は しまう（仕入れ・中を作る画面の会話も。ミルカが2人にならないように）
	var talking := talk_view != null or get_tree().get_nodes_in_group("talks").any(func(v): return not v.is_queued_for_deletion())
	guide_face.visible = not talking
	guide_paper.visible = not talking
	# 大きな画面（仕入れなど）の間は、顔を下の帯に入る大きさにする（板で頭が切れないように。ユーザー指摘 2026-12-30）
	var r := Rect2(16, 610, 93, 110) if view != null else Rect2(2, 578, 120, 142)
	if guide_face.size != r.size:
		guide_face.position = r.position
		guide_face.size = r.size

func _update_talk() -> void:
	var s: Dictionary = G.state
	var t = null
	if s.introSeen and legend != null:  # 読みとばした（テスト・写しの道具が、はじまりを終わりにした）
		legend.queue_free()
		legend = null
	if not s.introSeen and not legend_told:
		_show_legend()
		return
	if s.introSeen and first_try != null:
		first_try.queue_free()
		first_try = null
	if first_try != null:
		_show_try()
		return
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
	v.rank_up = int(t.get("rank", 0))
	if t.id == "prologue":
		v.lines = Story.storyLines("prologue")
		v.done_label = "ダンジョン経営を始める"
	else:
		v.lines = Story.talkLines(t, s)
		v.chapter = Story.sceneTitle(t.id) if t.scene else ""
	v.closed.connect(_on_talk_closed.bind(t))
	talk_id = t.id
	talk_view = v
	add_child(v)
	if map_open != null:
		v.visible = false
		v.process_mode = Node.PROCESS_MODE_DISABLED
	_place_toast()

# ニューゲームのはじめ：世界のことを、背景と文字だけで語る（opening_view.gd。台本の legend）。読みおわると、はじまりの物語へ
var legend_told := false
var legend: OpeningView = null
func _show_legend() -> void:
	if legend != null:
		move_child(legend, -1)
		return
	G.firstSites()  # 光らせる場所をさがす計算（1秒ほど）は、語りが始まる前にすませる
	legend = OpeningView.new()
	legend.lines = Story.storyLines("legend")
	UI.AudioMgr.fade_bgm(self, 0.5)
	legend.sound.connect(func(): UI.AudioMgr.play_bgm(self, "vel", 3.0, true))
	legend.closed.connect(func():
		legend_told = true
		legend._sound()  # 間を置いている途中でとじても、曲は鳴らす
		legend.queue_free()
		legend = null
		_update_talk())
	add_child(legend)

func _close_talk_view() -> void:
	if talk_view != null:
		talk_view.queue_free()
		talk_view = null
		_place_toast()
	talk_id = ""

# はじまりの物語から地図へ：物語の画面をのこしたまま暗くして、地図をひらく（map_open.gd）。次の会話は、ひらき終わってから出す
var map_open: MapOpen = null
func _open_map() -> void:
	var old: Control = first_try if first_try != null else talk_view
	talk_view = null
	old.process_mode = Node.PROCESS_MODE_DISABLED
	map_open = MapOpen.new()
	map_open.map = map
	map_open.dark.connect(old.queue_free)
	map_open.done.connect(func():
		map_open.queue_free()
		map_open = null
		if talk_view != null:
			talk_view.visible = true
			talk_view.process_mode = Node.PROCESS_MODE_INHERIT)
	add_child(map_open)

# はじまりの物語のすぐあと：ためしのほら穴（first_try_view.gd）。見おわると、地図へ
var try_told := false
var first_try: Control = null
func _show_try() -> void:
	if first_try != null:
		move_child(first_try, -1)
		return
	first_try = FirstTry.new()
	first_try.closed.connect(func():
		try_told = true
		_on_talk_closed({"id": "prologue"}))
	add_child(first_try)

func _on_talk_closed(t: Dictionary) -> void:
	if t.id == "prologue" and not try_told:
		_close_talk_view()
		_show_try()
		return
	if t.id == "prologue" and not Motion.reduced and (talk_view != null or first_try != null):
		_open_map()
	elif first_try != null:
		first_try.queue_free()
	first_try = null
	_close_talk_view()
	if t.id == "prologue":
		G.state.introSeen = true
	elif Story.finishTalk(G.state, t):
		if not t.has("who"):
			G.addLog("ミルカの案内で、使えるパーツが 増えました。")
	if t.id == Story.RANK_TALKS[-1]:  # 最終話を見おわった：クリアのセーブ
		_open_clear()
		return
	if t.get("choose", false):
		open_path_choice(t.who)
		return
	# はじめての成功のあとの「中を直しましょう」：話したら、そのまま中を作る画面へ（ユーザー指示 2026-12-30）
	# 明かりの案内のあとも同じ：「たいまつ」を持って、中を作る画面へ（説明と、置けるようになる月をそろえた）
	if t.id == "chestDeep" or t.id == "candle":
		for d in G.state.dungeons:
			if d.opened and (d.kind == "cave" if t.id == "candle" else G.mendOn(d)):
				open_rooms(d)
				if t.id == "candle":
					if overlay.mend:  # 宝箱を動かす案内と、まぜない
						overlay._mend_skip()
					overlay._pick("torch")
				break
	refresh()
	if t.id == "bookCheck" and Quiz.ready(G.state):  # 話したら、そのまま1問目
		open_view("check")
	if t.id == "built" and Core.lessonStep(G.state, G.state.dungeons[0]) != "":  # 建てたら、そのまま中を掘る
		open_rooms(G.state.dungeons[0])

# 最終話のあと：クリアした会社をセーブして、タイトルへもどるか、そのまま続ける（つぎに始めると afterMaou の会話から）
func _open_clear() -> void:
	_close_overlay()
	var v := ClearView.new()
	v.to_title.connect(func(): _close_overlay(); to_title.emit())
	v.closed.connect(func(): _close_overlay(); refresh())
	overlay = v
	add_child(v)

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
	r.closed.connect(func():
		_close_overlay()
		UI.AudioMgr.play_bgm(self, "vel")
		refresh()
		if r.dug and G.setupOn():  # 中ができたら、地図にもどさず 魔物 → 宝 → 公開へ
			open_view("stock", [d.id, "monster"]))
	r.changed.connect(func(): refresh())
	overlay = r
	add_child(r)

# 早見表「しくみ」（とじると、もとの画面にもどる）
func open_tricks() -> void:
	_close_overlay()
	var v := Tricks.new()
	v.closed.connect(func(): _close_overlay(); refresh(false))
	overlay = v
	add_child(v)

func open_patrol(d: Dictionary, report: Dictionary, title: String, walk = null, touring := false) -> void:
	_close_overlay()  # ここで report_wait がおりるので、見まわりの印は このあとで立てる
	report_wait = touring
	UI.AudioMgr.change_bgm(self, "patrol", 0.4)  # 冒険者が探索しているときの曲（ユーザー指示 2026-12-30）
	var p := Patrol.new()
	p.input = G.patrolInput(d, report, walk)
	p.title = title
	p.first = report_wait
	if p.first:
		p.store = d
		p.more = tour.size()
		p.skipped.connect(skip_tour)
	p.size = size
	p.closed.connect(_tour_next if p.first else func(): _close_overlay(); UI.AudioMgr.change_bgm(self, "vel", 0.4); refresh(false))
	overlay = p
	overlay_is_first = report_wait
	add_child(p)

func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
	if overlay_is_first:
		report_wait = false
		overlay_is_first = false

# ===== 地図の上の大きな小窓：社員と会社・部署・製作部・決算書・成績表 =====
func open_view(kind: String, page = null) -> void:
	_close_view()
	if kind != "slack":  # 帳簿をとじたあとに、しずかな月の札を見せる
		quiet_turn = -1
	market_pending = null
	G.prepareCompany()
	var v: Control
	match kind:
		"admin":
			v = AdminView.new()
			if page != null:
				v.tab = page
			v.relocate.connect(_begin_relocation)
			v.open_rooms.connect(func(id): _close_view(); open_rooms(Core.find_dungeon(G.state, id)))
		"depts":
			if not DeptsView.any_open():
				return
			v = DeptsView.new()
			if page == "pr" and G.deptOpen("pr"):
				v.page = "pr"
			v.open_workshop.connect(func(): open_view("workshop"))
			v.open_admin.connect(func(p): open_view("admin", p))
			v.place_maou.connect(_place_maou)
		"workshop":
			if not G.deptOpen("craft"):
				return
			v = WorkshopView.new()
			v.setup(page if page != null else (G.state.selected.id if G.state.get("selected") is Dictionary and G.state.selected.type == "dungeon" else null))
			v.open_admin.connect(func(p): open_view("admin", p))
		"stock":
			if not G.state.dungeons.size():
				return
			v = StockView.new()
			v.setup(page[0] if page is Array else null, page[1] if page is Array else "")
			v.chip_at = _status_chip
			v.go.connect(func(where):
				_close_view()
				if where == "resources":
					_open_modal("resources")
				if where.begins_with("open:"):
					_ask_open(Core.find_dungeon(G.state, where.trim_prefix("open:")))
				refresh())
		"books":
			v = BooksView.new()
			v.setup()
			if page != null:
				v.period = int(page)
			v.show_rating.connect(func(i): open_view("rating", i))
		"rating":
			v = RatingShow.new()
			v.setup(int(page))
			v.open_books.connect(func(i): open_view("books", i))
			v.open_policy.connect(func(): open_view("policy"))
		"policy":
			v = PolicyView.new()
		"check":
			v = CheckView.new()
		"slack":
			if not Slack.ready(G.state):
				return
			v = SlackView.new()
		"works":
			v = WorksView.new()
			v.closed.connect(func(): G.state.works.news = [])
			v.go.connect(_works_go)
		"score":
			v = ScoreView.new()
	if drawer != null:
		_open_drawer("")
	toast.visible = false
	v.changed.connect(func(): refresh())
	v.closed.connect(func(): _close_view(); refresh(false))
	view = v
	add_child(v)
	_light_commands()
	view_sig = hash(G.state)  # add_child で作ったばかりなので、すぐあとの refresh では作り直さない
	refresh(false)

func _close_view() -> void:
	if view != null:
		view.queue_free()
		view = null
	_light_commands()

# 開いている画面のボタンを、下の帯で光らせる
func _light_commands() -> void:
	view_command = ""
	if view != null:
		view_command = view.command() if view.get("sheet") == true else ""
	elif modal != null and SHEET_MODALS.has(modal_key):
		view_command = modal_key
	elif drawer != null:
		view_command = drawer_name
	for id in commands:
		var b: Button = commands[id]
		b.set_meta("pad_menu", true)
		b.set_meta("pad_lit", id == view_command)
		if id == view_command:
			var lit := UI.pick_box(b.get_theme_stylebox("pressed").duplicate())
			if not b.has_meta("plain"):
				b.set_meta("plain", b.get_theme_stylebox("normal"))
			b.add_theme_stylebox_override("normal", lit)
			b.add_theme_color_override("font_color", Color.WHITE)
		else:
			if b.has_meta("plain"):
				b.add_theme_stylebox_override("normal", b.get_meta("plain"))
			b.remove_theme_color_override("font_color")

# 魔王城の場所を、地図でえらぶ
func _place_maou() -> void:
	if not Core.maouSite(G.state) or Core.truthy(G.state.outcome) or G.state.settlement != null:
		return
	_close_view()
	G.state.selected = null
	G.state.build = {"type": "dungeon", "kind": "castle", "size": Core.MAX_SIZE, "armed": true, "relocateId": null}
	G.addLog("魔王城を建てる場所を、地図で選ぼう。")
	refresh()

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
	G.addLog("移転先を地図で選ぼう。素材の費用は カーソルの横に 出ます。")
	refresh()

# 決算をしたら、決算発表会を開く（1つも売れなかった期は決算書だけ）（books-view.js の closeYear）
# 進行中の仕事の画面から：場所や人をえらぶ画面へ
func _works_go(where: String) -> void:
	_close_view()
	G.state.works.news = []
	if where == "trip":
		open_view("admin", "trip")
		return
	G.state.build.type = "dungeon" if where == "build" else where
	G.state.selected = null
	_open_drawer("build")
	refresh()

# 仕事ができあがった月：お祝いと、次をえらぶ画面（講習のあとは、先に試験の発表）
func _check_works() -> void:
	if G.state.settlement != null or view != null or overlay != null or modal != null or Core.truthy(G.state.outcome) or G.state.works.news.is_empty():
		return
	if Story.pendingTalk(G.state) != null:
		return
	if works_panel.finishing():  # 目もりがうまるのを見てから
		works_panel.hold()
		return
	if G.state.exam != null:
		(func():
			if view == null and overlay == null:
				open_view("admin", "licenses")).call_deferred()
		return
	(func():
		if view == null and overlay == null and G.state.works.news.size():
			open_view("works")).call_deferred()

# 帳簿の「気になる行」：月のはじめ、会話やお祝いが 終わってから ひらく
func _check_slack() -> void:
	if view != null or overlay != null or modal != null or drawer != null or talk_view != null or legend != null or map_open != null or Core.truthy(G.state.outcome) or G.state.build.armed or G.state.works.news.size() or not Slack.ready(G.state) or Story.pendingTalk(G.state) != null:
		return
	(func():
		if view == null and overlay == null and modal == null and talk_view == null:
			open_view("slack")).call_deferred()

func _check_books() -> void:
	var n: int = G.state.books.reports.size()
	if reports_seen < 0 or n < reports_seen:
		reports_seen = n
		return
	if n > reports_seen:
		reports_seen = n
		if view == null and overlay == null:
			call_deferred("open_view", "rating" if Rating.rate(G.state.books.reports[-1]) != null else "books", n - 1)
