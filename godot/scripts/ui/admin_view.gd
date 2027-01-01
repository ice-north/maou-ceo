extends "res://scripts/ui/dialog_view.gd"
# 下のメニューの「社員」「店舗」「目標」（company-ui.js の renderCompanyAdmin から）。1つのメニューに1つの用事だけ：
# 社員＝名簿（仕事を決める）・募集・資格・探索、店舗＝店と施設の一覧（広げる・移転・解体・M&A）、目標＝会社の目標。
# どのページも、左でえらび、右で見て決める（形は dialog_view.gd の sheet）。

signal relocate(id: String)
signal open_rooms(id: String)

const Rating = preload("res://scripts/core/company_rating.gd")
const PathChoice = preload("res://scripts/ui/path_choice.gd")
const ExamShow = preload("res://scripts/ui/exam_show.gd")
const ROLES := Core.ROLE_NAMES
const Resume = preload("res://scripts/ui/resume.gd")
const RACE_FACES := Resume.RACE_FACES

var hire_pick := -1           # えらんでいる採用候補
var assign_pick := {}         # 社員id → えらんでいる任命先（"wait"・部のid・"general"・"ダンジョンid|役職"）
var license_tab := "dungeon"  # 資格のページ：見ている組
var license_id := ""          # 資格のページ：見ている資格
var trip_place := "rock"      # 探索のページ：えらんでいる行き先と社員
var trip_who: Array = []
var exam_show: Control = null  # 試験の画面
var exam_pick := {}           # 資格id → 受ける社員id
var expand_pick := {}         # ダンジョンid → 広げる大きさ
var resume_id = null          # 社員リストで履歴書を見ている社員のid
const PAGES := {"list": "people", "people": "people", "licenses": "people", "trip": "people", "facilities": "facilities", "goals": "goals"}
var place_pick := {}          # 社員id → 右の板で見ている置き場所（"wait"・部のid・"general"・ダンジョンid）
var show_resume := false      # 名簿の右に、仕事のかわりに履歴書を出している
var place_id = ""             # 店舗のページ：えらんでいる店・施設

func _init() -> void:
	sheet = true

# 下のメニューの、どのボタンの画面か
func command() -> String:
	return PAGES.get(tab, "people")

func before_build() -> void:
	if not PAGES.has(tab):
		tab = "list"
	title = {"people": "社員", "facilities": "ダンジョン", "goals": "目標"}[command()]
	title_icon = UI.ICON_COMMANDS[command()]
	tabs = []
	if command() == "people":
		tabs = [["list", "名簿"], ["people", "募集・面接"]]
		if Core.licenseReady(G.state):
			tabs.append(["licenses", "資格"])
		if Core.tripOpen(G.state):
			tabs.append(["trip", "探索"])
		if not tabs.any(func(x): return x[0] == tab):
			tab = "list"

func build_sheet(area: Control) -> bool:
	match tab:
		"list": _list(area)
		"people": _recruit_page(area)
		"licenses":
			_licenses(area)
			open_exam.call_deferred()
		"trip": _trip(area)
		"facilities": _facilities(area)
		"goals": _goals(area)
	return true

func _wrap(parent: Control, s: String, size := 16, width := RIGHT_W - 36, color := UI.TEXT) -> RichTextLabel:
	return text(parent, "[color=#%s]%s[/color]" % [color.to_html(false), s] if color != UI.TEXT else s, size, width)

# 右の板の頭：絵・名前・そのようす
func _head(p: Panel, name_: String, state_text: String, art: Texture2D = null) -> void:
	var x := 20.0
	if art != null:
		var r := UI.icon_rect(p, "", 72, Vector2(18, 14))
		r.texture = art
		x = 104.0
	UI.label(p, name_, Vector2(x, 14), 24, UI.GOLD)
	UI.label(p, state_text, Vector2(x, 52), 17, UI.TEXT, RIGHT_W - x - 18)

# 顔写真：証明写真の絵（art/id_<種族>.png、縦横3:4）。なければ顔の絵（face_<種族>）、それもなければ種族の頭文字。
# 枠の大きさは幅 s・高さ s×4/3 に固定（絵があってもなくても札の大きさは変わらない）
func photo(parent: Control, p: Dictionary, s := 96) -> void:
	var own: String = Core.ROSTER.get(p.get("who", ""), {}).get("photo", "")
	photo_box(parent, own if own != "" and UI.tex("id_" + own) != null else RACE_FACES.get(p.race, ""), str(p.race).substr(0, 1), s)

func photo_box(parent: Control, race_key: String, letter: String, s := 96) -> void:
	var h := roundi(s * 4.0 / 3.0)
	var holder := Panel.new()
	holder.custom_minimum_size = Vector2(s, h)
	holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	holder.add_theme_stylebox_override("panel", UI.box(Color("#2c2440"), UI.DIM_LINE, 2, 6))
	parent.add_child(holder)
	var t: Texture2D = UI.tex("id_" + race_key) if race_key != "" else null
	if t != null:
		var r := TextureRect.new()
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.position = Vector2(3, 3)
		r.size = Vector2(s - 6, h - 6)
		holder.add_child(r)
	else:
		var l := UI.label(holder, letter, Vector2(0, h / 2.0 - 22), 32, UI.GOLD)
		l.size = Vector2(s, 40)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# ===== 名簿：左で社員をえらび、右で仕事を決める（履歴書にも切りかえられる） =====
func _list(area: Control) -> void:
	var s: Dictionary = G.state
	if s.people.is_empty():
		_recruit_page(area)
		return
	if resume_id == null or Core.person(s, resume_id) == null:
		resume_id = s.people[0].id
	var box := scroller(area, Rect2(0, 0, LIST_W, SHEET_H - 56))
	for p in s.people:
		var pid = p.id
		var b := pick_row(box, "%s　Lv%s" % [p.name, Core.js_str(p.level)], job_text(p) + ("・けが" if p.injury else ""), resume_id == pid, func(): resume_id = pid; rebuild(), Resume.photo_tex(str(p.race), str(p.get("who", ""))))
		if p.injury:
			b.add_theme_color_override("font_color", UI.BAD)
	UI.button(area, "仕事を決める" if show_resume else "履歴書を見る", Rect2(0, SHEET_H - 46, LIST_W - 6, 46), func(): show_resume = not show_resume; rebuild(), 16)
	var p: Dictionary = Core.person(s, resume_id)
	if show_resume:
		var hold := Control.new()
		hold.position = Vector2(SHEET_W - RIGHT_W, 0)
		area.add_child(hold)
		Resume.build(hold, p, false, RIGHT_W, true, SHEET_H)
	else:
		_person_page(area, p)

# 「次にやること」から：あいている社員と、ボスのいないダンジョンを えらんだところまで進めておく
func appoint(dungeon_id: String) -> void:
	var idle: Array = G.state.people.filter(func(p): return Core.assignment(G.state, p.id) == null)
	if idle.is_empty():
		return
	resume_id = idle[0].id
	place_pick[resume_id] = dungeon_id
	assign_pick[resume_id] = dungeon_id + "|boss"
	rebuild()

# 案内から来たとき：手のあいた社員と、すすめる部を えらんでおく（任命するかは、プレイヤーがきめる）
func suggest(person_id: String, dest: String) -> void:
	resume_id = person_id
	place_pick[person_id] = dest
	assign_pick[person_id] = dest
	rebuild()

func _person_page(area: Control, p: Dictionary) -> void:
	var s: Dictionary = G.state
	var r := right_panel(area)
	var ph := hbox(r, 0)
	ph.position = Vector2(18, 16)
	photo(ph, p, 104)
	UI.label(r, p.name, Vector2(140, 14), 26, UI.GOLD)
	UI.label(r, "%s　Lv%s　月給 %s魔貨" % [p.race, Core.js_str(p.level), Core.js_str(p.wage)], Vector2(140, 52), 17)
	UI.fit_label(UI.label(r, "けが：あと%sか月 休む" % Core.js_str(p.injury) if p.injury else job_text(p), Vector2(140, 80), 18, UI.BAD if p.injury else UI.TEXT), 460)
	UI.label(r, _gain_text(p) + ("" if p.level >= 10 else "　%d / %d" % [int(p.xp), Core.xpNeed(p)]), Vector2(140, 110), 16, UI.GOOD if p.gain.xp else UI.MUTED)
	if Core.nextRaise(p) > 0:
		UI.label(r, "Lv%dになると、月給が %s魔貨になる" % [int(p.level) + 1, Core.js_str(p.wage + Core.nextRaise(p))], Vector2(140, 134), 15, UI.MUTED)
	for i in Core.STAT_IDS.size():
		var k: String = Core.STAT_IDS[i]
		var v: int = Core.statOf(p, k)
		var line := hbox(r, 8)
		line.position = Vector2(620, 14 + i * 29)
		line.tooltip_text = Core.STATS[k].hint
		UI.icon_rect(line, UI.ICON_STATS.get(k, ""), 22)
		small(line, Core.STATS[k].name, 16).custom_minimum_size.x = 80
		bar(line, v, 10, 110)
		small(line, str(v), 17)
	var info := stack(r, Rect2(18, 168, RIGHT_W - 36, 60), 2)
	var lic := license_names(p)
	small(info, "好きな仕事：%s%s" % [Core.likeName(p.likes), "　　資格：" + lic if lic != "" else ""], 16)
	_path_line(info, p)
	# 置き場所：店か部をえらぶ → 店なら役をえらぶ
	var cur := _current_dest(p)
	var pick: String = assign_pick.get(p.id, cur)
	var place: String = place_pick.get(p.id, pick.split("|")[0])
	var dests := _destinations()
	UI.label(r, "どこで働く？", Vector2(18, 249), 16, UI.GOLD)
	var spots: Array = [["wait", "待機"]]
	for d in s.dungeons:
		spots.append([d.id, d.name])
	spots += dests.filter(func(x): return x[0] != "wait" and not String(x[0]).contains("|"))
	var many := spots.size() > 7
	var row1 := row(_at(r, Vector2(18, 272), RIGHT_W - 36), 6)
	row1.custom_minimum_size.x = RIGHT_W - 36
	for q in spots:
		choice(row1, q[1], place == q[0], _pick_place.bind(p.id, q[0]), 0, 34 if many else 40, 15 if many else 16)
	var roles: Array = dests.filter(func(x): return String(x[0]).begins_with(place + "|"))
	if roles.size():
		var row2 := row(_at(r, Vector2(18, 356 if many else 322), RIGHT_W - 36), 6)
		row2.custom_minimum_size.x = RIGHT_W - 36
		for q in roles:
			var role: String = String(q[0]).get_slice("|", 1)
			choice(row2, ROLES[role], pick == q[0], func(): assign_pick[p.id] = q[0]; rebuild(), 0, 40, 16)
	var before = _holder(pick)
	var note := ""
	if pick == cur:
		note = "いまの仕事です" if roles.is_empty() or pick.contains("|") else "役を選ぼう"
	elif before != null and before.id != p.id:
		note = "%sと交代する（%sは待機）" % [before.name, before.name]
	elif pick != "wait":
		note = "いまは あいている"
	if place != pick.split("|")[0]:
		note = "役を選ぼう"
	elif pick != cur and p.likes == (pick.get_slice("|", 1) if pick.contains("|") else pick):
		note += "　好きな仕事なので、よく働く"
	UI.label(r, note, Vector2(18, SHEET_H - 54), 16, UI.MUTED if pick == cur else UI.TEXT, 460)
	var foot := footer(r)
	var cost := Core.trainCost(p)
	var done: bool = p.trainTurn == s.turn
	var cap := Core.levelCap(s.lord.power)
	if p.level < 10:
		var tb := btn(foot, "研修（魔力不足）" if p.level >= cap else "今月は研修ずみ" if done else "研修 %d魔貨" % cost, func(): act(G.coreOp("train", [p.id])), 180, 50, 17)
		tb.disabled = locked() or done or p.level >= cap or s.maka < cost
		if p.level >= cap:
			tb.tooltip_text = "魔王（あなた）の魔力が大きくなると、もっと育つ"
	var go := UI.primary(btn(foot, "任命する", _assign.bind(p.id), 200, 50, 18))
	go.disabled = locked() or pick == cur or place != pick.split("|")[0]

func _at(parent: Control, pos: Vector2, w: float) -> VBoxContainer:
	return stack(parent, Rect2(pos, Vector2(w, 0)), 0)

func _pick_place(pid, id: String) -> void:
	place_pick[pid] = id
	if not Core.find_dungeon(G.state, id) is Dictionary:
		assign_pick[pid] = id
	else:
		var cur := _current_dest(Core.person(G.state, pid))
		assign_pick[pid] = cur if cur.begins_with(id + "|") else "%s|boss" % id
	rebuild()

# その役に、いま ついている人
func _holder(dest: String):
	var s: Dictionary = G.state
	if dest.contains("|"):
		var d = Core.find_dungeon(s, dest.get_slice("|", 0))
		return Core.person(s, d.get(dest.get_slice("|", 1) + "Id")) if d != null else null
	return Core.person(s, s.depts.get(dest)) if Core.DEPT_IDS.has(dest) else null

# ===== 探索（company_trip.gd）：左で行き先、右で行く人をえらんで出かける =====
func _trip(area: Control) -> void:
	var s: Dictionary = G.state
	var box := scroller(area, Rect2(0, 0, LIST_W, SHEET_H))
	for id in Core.TRIP_IDS:
		var P: Dictionary = Core.TRIP_PLACES[id]
		var b := pick_row(box, P.name, "%dか月・%s" % [P.months, "発見ずみ" if s.finds.has(P.find) else "発見 まだ"], trip_place == id, func(): trip_place = id; rebuild(), UI.tex(P.art), 78)
		b.disabled = s.trip != null
	var r := right_panel(area)
	if s.trip != null:
		var P: Dictionary = Core.tripSpot(s, s.trip.place)
		_head(r, "%sを探索中" % P.name, "あと%dか月で 帰ってきます" % s.trip.left, UI.tex(Core.TRIP_PLACES[s.trip.place].art))
		var who := hbox(r, 18)
		who.position = Vector2(20, 112)
		for id in s.trip.who:
			var v := vbox(who, 0, 4)
			photo(v, Core.person(s, id), 120)
			small(v, Core.person(s, id).name, 17)
		return
	trip_who = trip_who.filter(func(id): return Core.tripBlock(s, Core.person(s, id)) == "")
	var P: Dictionary = Core.TRIP_PLACES[trip_place]
	var stat: String = Core.STATS[P.stat].name
	_head(r, "%s（%dか月）" % [P.name, P.months], P.goods, UI.tex(P.art))
	UI.label(r, "行く人（2人まで）　%sが高い人が 向いている" % stat, Vector2(20, 104), 16, UI.GOLD)
	var pick_box := row(scroller(r, Rect2(18, 130, RIGHT_W - 36, 124)), 8)
	pick_box.custom_minimum_size.x = RIGHT_W - 44
	for p in s.people:
		var why := Core.tripBlock(s, p)
		var pid = p.id
		var b := choice(pick_box, "%s　%s%s\n%s" % [p.name, stat, Core.js_str(Core.statOf(p, P.stat)), why if why != "" else job_text(p)], trip_who.has(p.id), func(): _trip_pick(pid), 208, 58, 15)
		b.clip_text = true
		b.disabled = why != ""
	var info := stack(r, Rect2(20, 266, RIGHT_W - 40, 130), 6)
	if trip_who.size():
		var odds := Core.tripOdds(s, trip_place, trip_who)
		_wrap(info, "見こみ　[color=#ffd98a]大成功 %d%%[/color]　成功 %d%%　[color=#ef9a8a]失敗 %d%%[/color]" % [roundi(odds.great * 100), 100 - roundi(odds.great * 100) - roundi(odds.miss * 100), roundi(odds.miss * 100)], 20)
		_wrap(info, "大成功は、発見か 2倍の成果。失敗は、手ぶらか 1か月のけが。\n行っている あいだ、その人の席は あきます。", 16, RIGHT_W - 40, UI.MUTED)
	if s.finds.has(P.find):
		_wrap(info, "発見：[color=#ffd98a]%s[/color]　%s" % [Core.TRIP_FINDS[P.find].name, Core.TRIP_FINDS[P.find].effect], 16)
	elif s.tripLast != null:
		_wrap(info, "前の探索：%s" % UI.esc(s.tripLast.text), 16, RIGHT_W - 40, UI.MUTED)
	var cost: int = Core.tripCost(s, trip_place, trip_who)
	var go := UI.primary(btn(footer(r), "探索に出す（%d魔貨）" % cost if trip_who.size() else "探索に出す", func(): _trip_go(), 240, 50, 18))
	go.disabled = locked() or trip_who.is_empty() or s.maka < cost

func _trip_go() -> void:
	act(G.coreOp("startTrip", [trip_place, trip_who]))
	trip_who = []
	rebuild()

func _trip_pick(id) -> void:
	if trip_who.has(id):
		trip_who.erase(id)
	else:
		if trip_who.size() >= Core.TRIP_WHO:
			trip_who.pop_front()
		trip_who.append(id)
	rebuild()

# ===== 募集・面接：募集を出す → 次の月に面接 → 1人をやとう =====
const HIRE_STEPS := [["募集を出す", "今月"], ["3人が 面接に来る", "来月"], ["1人を やとう", "来月"], ["ボスや部に 置く", "来月から"]]

func _recruit_page(area: Control) -> void:
	var s: Dictionary = G.state
	var open := Core.recruitOpen(s)
	var pending := Core.recruitPending(s)
	var fee := Core.recruitFee(s)
	var post := func(parent: Control, w: int, main: bool) -> void:
		var b := btn(parent, "来月の募集は 出しました" if pending else "募集を出す（%s魔貨）" % Core.js_str(fee) if fee else "募集を出す（ただ）", func(): act(G.coreOp("postRecruit", [])), w, 50, 18 if main else 16)
		b.disabled = locked() or pending or s.maka < fee
		if main:
			UI.primary(b)
	if open:
		_candidates(area, post)
		return
	# 応募者がいない月：いま どこまで進んだかを、4つの絵で見せる（社員がなぜ要るかも、ここで言う）
	var at := 1 if pending else 0
	UI.label(area, "来月、3人が 面接に来ます" if pending else "新しいダンジョンには、ボスになる社員が 1人ずつ要ります", Vector2(0, 26), 24, UI.TEXT, SHEET_W).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in HIRE_STEPS.size():
		var on := i == at
		var p := UI.panel(area, Rect2(46 + i * 292, 92, 272, 210), UI.box(Color("#33254a") if on else Color("#221933"), UI.GOLD if on else UI.DIM_LINE, 3 if on else 1, 8))
		UI.label(p, HIRE_STEPS[i][1], Vector2(0, 14), 16, UI.GOLD if on else UI.MUTED, 272).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.icon_rect(p, ["btn_board", "btn_employees", "ui_agree", "btn_stores"][i], 84, Vector2(94, 46))
		UI.label(p, "%d　%s%s" % [i + 1, HIRE_STEPS[i][0], "　○" if i < at else ""], Vector2(0, 156), 19, UI.TEXT if i >= at else UI.GOOD, 272).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var mid := hbox(area, 0)
	mid.position = Vector2(SHEET_W / 2 - 180, 340)
	post.call(mid, 360, true)
	var races := _next_races_text()
	UI.label(area, "いまの魔力 %s：社員は Lv%dまで 育つ。%s" % [Core.js_str(s.lord.power), Core.levelCap(s.lord.power), races], Vector2(0, 418), 16, UI.MUTED, SHEET_W).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# 次に来るようになる種族（いちばん近い魔力の段の種族をまとめて）
func _next_races_text() -> String:
	var s: Dictionary = G.state
	var next_power := -1.0
	for c in Core.candidates:
		if c.power > s.lord.power and (next_power < 0 or c.power < next_power):
			next_power = c.power
	var next_races: Array = []
	for c in Core.candidates:
		if c.power == next_power:
			next_races.append(c.race)
	return "魔力%sで %sも 来るようになります。" % [Core.js_str(next_power), "・".join(next_races)] if next_races.size() else ""

# 応募者：左に候補、右にえらんだ候補の履歴書（見開き）
func _candidates(area: Control, post: Callable) -> void:
	var s: Dictionary = G.state
	var pool := Core.candidatePool(s)
	# はじめにえらんでおくのは、まだ雇っていない候補のうち、いまのお金で雇える最初の人
	if hire_pick < 0 or hire_pick >= pool.size() or Core.hireTaken(s, hire_pick):
		hire_pick = -1
		for i in pool.size():
			if not Core.hireTaken(s, i) and pool[i].cost <= s.maka:
				hire_pick = i
				break
		if hire_pick < 0:
			for i in pool.size():
				if not Core.hireTaken(s, i):
					hire_pick = i
					break
	var r := scroller(area, Rect2(0, 0, LIST_W, SHEET_H - 116))
	for i in pool.size():
		var c: Dictionary = pool[i]
		var taken := Core.hireTaken(s, i)
		var fact := "入社しました" if taken else "%s・月給 %s魔貨" % [c.race, Core.js_str(c.wage)]
		pick_row(r, "%s　Lv%s" % [c.name, Core.js_str(c.level)], fact + ("\n紹介：採用費が半分" if c.kind == "story" and not taken else ""), hire_pick == i, func(): hire_pick = i; rebuild(), Resume.photo_tex(str(c.race), str(c.get("who", ""))), 92 if c.kind == "story" and not taken else 76).disabled = taken
	var foot := stack(area, Rect2(0, SHEET_H - 108, LIST_W - 6, 108), 8)
	var sel_c = pool[hire_pick] if hire_pick >= 0 and hire_pick < pool.size() else null
	var can_afford: bool = sel_c != null and s.maka >= int(sel_c.cost)
	var hb_text := "みんな 入社しました" if sel_c == null else "%sをやとう（%s魔貨）" % [sel_c.name, Core.js_str(sel_c.cost)] if can_afford else "魔貨が足りない（%s魔貨）" % Core.js_str(sel_c.cost)
	var hb := UI.primary(btn(foot, hb_text, func():
		if sel_c == null:
			return
		var remain := int(s.maka) - int(sel_c.cost)
		ask("%s（%s Lv%s）をやといます。\n払う額 %d魔貨　→　残り %d魔貨\n毎月の月給は %s魔貨です。" % [sel_c.name, sel_c.race, Core.js_str(sel_c.level), int(sel_c.cost), remain, Core.js_str(sel_c.wage)], func(): act(G.coreOp("hire", [hire_pick]))), int(LIST_W) - 6, 50, 17))
	hb.disabled = locked() or hire_pick < 0 or not can_afford
	post.call(foot, int(LIST_W) - 6, false)
	if hire_pick >= 0:
		var hold := Control.new()
		hold.position = Vector2(SHEET_W - RIGHT_W, 0)
		area.add_child(hold)
		Resume.build(hold, pool[hire_pick], true, RIGHT_W, true, SHEET_H)

func _destinations() -> Array:
	var s: Dictionary = G.state
	var out := [["wait", "待機"]]
	for k in Core.DEPT_IDS:
		if G.deptOpen(k):
			out.append([k, "%s担当" % Core.DEPTS[k].name])
	if Core.generalOpen(s):
		out.append(["general", "総務部"])
	for d in s.dungeons:
		for role in ROLES:
			if role == "host" and not Core.hasInn(d):
				continue
			out.append(["%s|%s" % [d.id, role], "%s %s" % [d.name, ROLES[role]]])
	return out

func _current_dest(p: Dictionary) -> String:
	var job = Core.assignment(G.state, p.id)
	if job == null:
		return "wait"
	if job.get("dungeon") == null:
		return job.role
	return "%s|%s" % [job.dungeon.id, job.role]

# 先月どれだけ育ったか。育っていない人には、育て方を一言
func _gain_text(p: Dictionary) -> String:
	if p.level >= 10:
		return "Lv10まで育ちきった"
	if p.gain.xp:
		return "先月の経験 +%d（%s）" % [p.gain.xp, p.gain.why]
	if p.injury:
		return "けがで休む月は育たない。治ったら、また育つ"
	return "仕事につくと育つ" if Core.assignment(G.state, p.id) == null else "ダンジョンを開けて1か月 働くと育つ"

# 物語の3人：望み・悩みと、えらんだ道（道えらびの会話を「あとで決める」でとじた人は、ここからえらべる）
func _path_line(info: VBoxContainer, p: Dictionary) -> void:
	var s: Dictionary = G.state
	var who := Core.pathWho(s, p)
	if who == "" or not s.talksSeen.has(who + "Wish"):
		return
	var data: Dictionary = Core.PATHS[who]
	var path := Core.pathInfo(p)
	var worry: bool = s.talksSeen.has(who + "Worry")
	var top := hbox(info, 14)
	small(top, "望み：%s%s" % [data.wish, "　悩み：%s" % data.worry if worry else ""], 15, UI.MUTED)
	if path.size():
		small(info, "道：%s（%sの道具「%s」が使える。Lvが上がるほど よくきく）" % [path.name, p.name, String(Core.roomParts[path.parts[0]].name).trim_suffix(" →")], 15, Color("#8fe8ff"))
	elif Core.pathReady(s, p) and s.talksSeen.has(who + "Path"):
		var b := btn(top, "進む道を選ぶ", _open_path.bind(who), 160, 32)
		UI.primary(b)
		b.disabled = locked()
	elif worry and int(p.level) < int(data.level):
		small(info, "Lv%dになると、進む道を選べる" % int(data.level), 15, UI.GOLD)

func _open_path(who: String) -> void:
	var v := PathChoice.new()
	v.who = who
	v.closed.connect(v.queue_free)
	v.chosen.connect(func(m): v.queue_free(); act({"ok": true, "message": m}))
	add_child(v)

func _assign(id) -> void:
	var s: Dictionary = G.state
	var p = Core.person(s, id)
	var cur := _current_dest(p)
	var value: String = assign_pick.get(id, cur)
	var dungeon_id = null
	var role = null
	if value == "wait":
		pass
	elif Core.DEPT_IDS.has(value) or value == "general":
		role = value
	else:
		var parts := value.split("|")
		dungeon_id = parts[0]
		role = parts[1]
	if value == cur:
		act({"ok": true, "message": "すでにその役職に 任命されています。"})
		return
	var previous = null
	if role == "general":
		previous = null
	elif Core.DEPT_IDS.has(role):
		previous = s.depts.get(role)
	elif dungeon_id != null:
		var d = Core.find_dungeon(s, dungeon_id)
		previous = d.get(role + "Id") if d != null else null
	var go := func():
		assign_pick.erase(id)
		place_pick.erase(id)
		act(G.coreOp("assign", [id, dungeon_id, role]))
	if cur != "wait" or (previous != null and previous != id):
		ask("%sの仕事を かえます。%s\nボスが いなくなるダンジョンは、お休みになります。" % [p.name, "\n%sは 待機になります。" % Core.person(s, previous).name if previous != null and previous != id and Core.person(s, previous) != null else ""], go)
	else:
		go.call()

# ===== 資格 =====
# 左：ダンジョンと会社の2つの組と、その組の資格。右：えらんだ資格と、受ける人
const LICENSE_GROUPS := [["dungeon", "ダンジョンの資格"], ["company", "会社の資格"]]

static func license_group(id: String) -> String:
	return "company" if Core.LICENSES[id].has("place") else "dungeon"

func _licenses(area: Control) -> void:
	var s: Dictionary = G.state
	for i in LICENSE_GROUPS.size():
		var g: Array = LICENSE_GROUPS[i]
		var b := UI.button(area, g[1], Rect2(i * 159, 0, 155, 40), func(): license_tab = g[0]; license_id = ""; rebuild(), 15)
		b.toggle_mode = true
		b.button_pressed = license_tab == g[0]
	var list: Array = Core.LICENSE_IDS.filter(func(id): return license_group(id) == license_tab)
	if not list.has(license_id):
		license_id = list[0]
	var box := scroller(area, Rect2(0, 48, LIST_W, SHEET_H - 48), 6)
	for id in list:
		var have: Array = s.people.filter(func(p): return Core.hasLicense(p, id)).map(func(p): return p.name)
		pick_row(box, Core.LICENSES[id].name, "持っている：" + "・".join(have) if have.size() else "", license_id == id, func(): license_id = id; rebuild(), UI.icon(UI.ICON_LICENSES.get(id, "")), 60)
	_license_card(area, license_id)

func _license_card(area: Control, id: String) -> void:
	var s: Dictionary = G.state
	var L: Dictionary = Core.LICENSES[id]
	var who: Array = s.people.filter(func(p): return Core.examEligible(p, id))
	var r := right_panel(area)
	_head(r, L.name, L.yomi, UI.icon(UI.ICON_LICENSES.get(id, "")))
	var info := stack(r, Rect2(20, 100, RIGHT_W - 40, 110), 6)
	_wrap(info, L.hint, 18, RIGHT_W - 40)
	_wrap(info, "使えるとき：%s" % Core.licenseWhen(id), 16, RIGHT_W - 40, UI.MUTED)
	var using: Array = s.people.filter(func(p): return Core.hasLicense(p, id) and Core.assignment(s, p.id) != null and Core.assignment(s, p.id).role == str(L.get("place", "general"))).map(func(p): return p.name)
	if using.size():
		_wrap(info, "いま %sが 活かしている" % "・".join(using), 16, RIGHT_W - 40, UI.GOOD)
	if who.is_empty():
		if L.get("needs") and not s.people.any(func(p): return Core.hasLicense(p, L.needs)):
			UI.label(r, "先に「%s」を 取ろう" % Core.LICENSES[L.needs].name, Vector2(20, 230), 18, UI.GOLD)
		return
	var ready: Array = who.filter(func(p): return p.examTurn != s.turn and not p.injury)
	ready.sort_custom(func(a, b): return Core.examChance(b, id) < Core.examChance(a, id))
	var pick = exam_pick.get(id)
	if not ready.any(func(p): return p.id == pick):
		pick = ready[0].id if ready.size() else null
	UI.label(r, "だれが受ける？　筆記（かしこさ）・実技（%s）・面接（みりょく）" % Core.STATS[L.stat].name, Vector2(20, 220), 16, UI.GOLD)
	var many := row(scroller(r, Rect2(18, 248, RIGHT_W - 36, 126)), 8)
	many.custom_minimum_size.x = RIGHT_W - 44
	for p in who:
		var note := "今月は受験ずみ" if p.examTurn == s.turn else "お休み中" if p.injury else "合格 %s%%" % Core.js_str(Core.examChance(p, id))
		var b := choice(many, "%s\n%s" % [p.name, note], pick == p.id, func(): exam_pick[id] = p.id; rebuild(), 164, 56, 16)
		b.disabled = p.examTurn == s.turn or Core.truthy(p.injury)
	var taker = Core.person(s, pick)
	if taker != null and taker.licenses.is_empty():
		UI.label(r, "受かると、%sの月給が %s魔貨になる" % [taker.name, Core.js_str(taker.wage + 1)], Vector2(20, SHEET_H - 52), 16, UI.MUTED)
	var eb := UI.primary(btn(footer(r), "%s（%s魔貨）" % [G.workLabel("beginExam", [pick, id], "講習に出す" if not G.worksNow() else "試験を受ける"), Core.js_str(L.fee)], _begin_exam.bind(pick, id), 310, 50, 18))
	eb.disabled = pick == null or G.workOff("beginExam", s.maka < L.fee, [pick, id])

func _begin_exam(pid, id: String) -> void:
	var r: Dictionary = G.coreOp("beginExam", [pid, id])
	act(r)
	if r.ok and G.state.exam != null:
		open_exam()

# 試験の画面（途中でゲームをとじたときは、資格のページを開くと続きから）
func open_exam() -> void:
	if G.state.exam == null or exam_show != null:
		return
	exam_show = ExamShow.new()
	exam_show.finished.connect(func(m: String):
		exam_show.queue_free()
		exam_show = null
		act({"ok": true, "message": m}))
	add_child(exam_show)

# ===== 店舗：左で店・施設・まねっこ店をえらび、右で広げる・移転・解体・買う =====
func _facilities(area: Control) -> void:
	var s: Dictionary = G.state
	var all: Array = []  # [id, 名前, ようす, 絵, 右を作る関数]
	for d in s.dungeons:
		all.append([d.id, d.name, "★%.1f・%s" % [float(d.get("rating", 3.0)), "営業中" if d.opened else "お休み"], UI.icon(UI.ICON_KINDS.get(d.kind, "")), _store_page.bind(d)])
	for m in s.mines:
		all.append([m.id, m.name, "素材 毎月%s" % Core.js_str(m.yield), UI.tex("map_mine"), _site_page.bind(m, "mine", "毎月 素材が%s 入ります。" % Core.js_str(m.yield))])
	for f in s.farms:
		all.append([f.id, f.name, "お休み中" if f.breed == null else "%sを育てている" % G.monsterLabel(f.breed), UI.tex("map_farm"), _site_page.bind(f, "farm", "解体すると、育てている とちゅうの魔物は いなくなります。")])
	for f in s.pharmacies:
		all.append([f.id, f.name, "売店の薬が 半額", UI.tex("map_pharmacy"), _site_page.bind(f, "pharmacy", "売店の薬の仕入れが 半分の値段。どの店番でも 解毒薬を売れます。")])
	for c in s.copycats:
		all.append([c.id, c.name, "子会社" if c.owned else "まねっこダンジョン（他社）", UI.icon(UI.ICON_KINDS.get(c.kind, "")), _copy_page.bind(c)])
	if all.is_empty():
		UI.label(area, "まだダンジョンがありません。下の「建設」から 建てましょう。", Vector2(0, 180), 20, UI.MUTED, SHEET_W).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	if not all.any(func(q): return q[0] == place_id):
		var sel = s.get("selected")
		place_id = sel.id if sel is Dictionary and all.any(func(q): return q[0] == sel.id) else all[0][0]
	var box := scroller(area, Rect2(0, 0, LIST_W, SHEET_H))
	var r := right_panel(area)
	for q in all:
		pick_row(box, q[1], q[2], q[0] == place_id, func(): place_id = q[0]; rebuild(), q[3])
		if q[0] == place_id:
			_head(r, q[1], "", q[3])
			q[4].call(r)

# 大きな数を横にならべる：[[名前, 値, 色], ...]
func _numbers(r: Panel, y: float, cells: Array) -> void:
	var w := (RIGHT_W - 36.0 - (cells.size() - 1) * 10) / cells.size()
	for i in cells.size():
		var c := UI.panel(r, Rect2(18 + i * (w + 10), y, w, 74), UI.box(Color("#1a1226"), UI.DIM_LINE, 1, 6))
		UI.label(c, cells[i][0], Vector2(12, 8), 15, UI.MUTED)
		UI.label(c, cells[i][1], Vector2(12, 32), 22, cells[i][2] if cells[i].size() > 2 else UI.TEXT, w - 20)

func _store_page(r: Panel, d: Dictionary) -> void:
	var s: Dictionary = G.state
	var info: Dictionary = Core.dungeonSizes[Core.js_str(d.size)]
	var boss_name: String = d.bossState.name if d.bossState is Dictionary and d.bossState.has("name") else "なし"
	UI.label(r, "%s・%s（%s×%s）　ボス：%s" % [Core.dungeonKinds[d.kind].name, info.name, Core.js_str(info.cells), Core.js_str(info.cells), boss_name], Vector2(104, 52), 17)
	var fc := G.forecastMonth(d)
	var rev := int(round(float(fc.get("revenue", 0))))
	var cost := int(round(float(fc.get("expense", 0))))
	_numbers(r, 104, [["来月の もうけ（予想）", "%+d魔貨" % (rev - cost), UI.GOOD if rev >= cost else UI.BAD], ["魔物", "%d / %d匹" % [G.totalGarrison(d), G.dungeonCapacity(d)]], ["宝", "%s個" % Core.js_str(Core.chestCount(d))], ["人間の警戒", "%d%%" % int(round(float(d.get("threat", 0))))]])
	var max_scale := G.maxDungeonScale()
	var size: int = int(d.size)
	var foot := footer(r)
	btn(foot, "解体する", func(): ask("%sを解体します。素材%sがもどり、社員と魔物は 手持ちに戻ります。\n建物は消えます。%s" % [d.name, Core.js_str(Core.demolitionQuote(d)), "魔王城は、ただで建て直せます。" if Core.is_maou(d) else ""], func(): act(G.coreOp("demolish", [d.id, "dungeon"]))), 130, 50, 16).disabled = locked()
	if d.kind != "ruin":
		var mv := btn(foot, "移転する", func(): relocate.emit(d.id), 130, 50, 16)
		mv.disabled = locked()
		mv.tooltip_text = "社員・魔物・宝は そのまま、別の場所へ"
	btn(foot, "中を作る", func(): open_rooms.emit(d.id), 130, 50, 16).disabled = locked()
	if size >= Core.MAX_SIZE or d.kind == "ruin":
		UI.label(r, "これより 広くは できません", Vector2(20, 200), 16, UI.MUTED)
		return
	UI.label(r, "広げる（中の形は そのまま）", Vector2(20, 196), 16, UI.GOLD)
	var pick: int = expand_pick.get(d.id, size + 1)
	var line := hbox(r, 10)
	line.position = Vector2(18, 222)
	for n in range(size + 1, Core.MAX_SIZE + 1):
		var ni: Dictionary = Core.dungeonSizes[str(n)]
		var b := choice(line, "%s（%s×%s）\n%s" % [ni.name, Core.js_str(ni.cells), Core.js_str(ni.cells), "「%s」が要る" % Core.LICENSES[Core.sizeLicense(n)].name if n > max_scale else "来たい人 +%d%%" % int(round((float(ni.pull) / float(info.pull) - 1.0) * 100.0))], pick == n, func(): expand_pick[d.id] = n; rebuild(), 290, 66, 16)
		b.disabled = n > max_scale
	var quote = Core.expansionQuote(d, pick, max_scale)
	if quote == null:
		UI.label(r, "総務部に「%s」の社員がいると、広げられる" % Core.LICENSES[Core.sizeLicense(size + 1)].name, Vector2(20, 304), 16, UI.MUTED)
	else:
		UI.label(r, "素材 %s を使う（手持ち %s）" % [Core.js_str(quote), Core.js_str(s.material)], Vector2(20, 304), 17, UI.TEXT if s.material >= quote else UI.BAD)
	UI.primary(btn(foot, G.workLabel("expand", [d.id, pick], "広げる"), func(): act(G.coreOp("expand", [d.id, pick])), 220, 50, 18)).disabled = quote == null or G.workOff("expand", s.material < quote, [d.id])

func _site_page(r: Panel, f: Dictionary, kind: String, note: String) -> void:
	_wrap(stack(r, Rect2(20, 104, RIGHT_W - 40, 60)), note, 18, RIGHT_W - 40)
	btn(footer(r), "解体する", func(): ask("%sを解体します。素材%sが もどります。\n建物は消えます。" % [f.name, Core.js_str(Core.demolitionQuote(f))], func(): act(G.coreOp("demolish", [f.id, kind]))), 160, 50, 16).disabled = locked()

# M&A：まねっこダンジョン（他社）を買って子会社にする
func _copy_page(r: Panel, c: Dictionary) -> void:
	var s: Dictionary = G.state
	var from = Core.find_dungeon(s, c.from)
	UI.label(r, "「%s」を まねしたダンジョン（%dか月目から）" % [from.name if from != null else "もうないダンジョン", c.month], Vector2(104, 52), 17)
	var info := stack(r, Rect2(20, 196, RIGHT_W - 40, 190), 8)
	if c.owned:
		_numbers(r, 104, [["先月 とどいた もうけ", "%d魔貨" % c.lastIncome, UI.GOOD], ["買った月", "%dか月目" % c.bought], ["のれんの のこり", "%s魔貨" % Core.js_str(c.goodwillLeft)]])
		_wrap(info, "子会社です。毎月 もうけを送ってきます。冒険者も 取りません。", 18, RIGHT_W - 40)
		return
	var price := Core.copyPrice(c)
	_numbers(r, 104, [["月の もうけ", "約%d魔貨" % c.profit, UI.GOOD], ["買う値段", "%d魔貨" % price], ["もとが とれるまで", "約%dか月" % int(ceil(float(price) / maxi(1, c.profit)))]])
	_wrap(info, "買っていないと、まねされたダンジョンの 冒険者を 取られます。\n買うと 子会社になり、毎月 もうけを 送ってきます。", 18, RIGHT_W - 40)
	_wrap(info, "買う値段 %d魔貨 ＝ 純資産 %d ＋ のれん %d\nのれんは「このダンジョンが これから かせぐ力」の値段（月のもうけ×%dか月ぶん）。帳簿では、%dか月かけて 費用にします。" % [price, c.assets, c.goodwill, Core.GOODWILL_MONTHS, Core.GOODWILL_AMORT], 16, RIGHT_W - 40, UI.MUTED)
	UI.primary(btn(footer(r), "子会社にする（%d魔貨）" % price, func(): ask("%sを%d魔貨で買って、子会社にします。" % [c.name, price], func(): act(G.coreOp("buyCopycat", [c.id]))), 280, 50, 18)).disabled = locked() or s.maka < price

# ===== 目標：3つそろうと達成 =====
func _goals(area: Control) -> void:
	var s: Dictionary = G.state
	var goal := Core.goals(s)
	var config: Dictionary = goal.config
	var rank: Dictionary = Core.ranks[config.rank]
	var endless: bool = config.id == "endless"  # 魔王になったあと：目標は ぜんぶ達成ずみ。いまの数だけ見せる
	UI.label(area, config.name, Vector2(0, 0), 26, UI.TEXT)
	var by := UI.label(area, "%s・%dか月目" % [Core.yearsText(s.turn), s.turn] if endless else "めやす %s（いま %dか月目）" % [Core.yearsText(config.months), s.turn], Vector2(SHEET_W - 500, 6), 17, UI.MUTED)
	by.size.x = 500
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var cards := [
		["営業したダンジョン", "ui_open_shops", "%s / %s" % [Core.js_str(goal.stores), Core.js_str(config.stores)], float(goal.stores) / maxf(1, config.stores), goal.stores >= config.stores, "ダンジョンを建てて、開ける"],
		["もうけ", "ui_profit", "%s / %s" % [Core.js_str(goal.profit), Core.js_str(config.profit)], float(goal.profit) / maxf(1, config.profit), goal.profit >= config.profit, "この目標が はじまってからの 合計"],
		["称号「%s」" % rank.name, UI.rank_icon(config.rank), Core.ranks[s.lord.rank].name, float(s.lord.rank) / maxf(1, config.rank), goal.rank, "ヴィータを取りこみ、魔物と社員をふやす"]]
	if endless:
		cards = [["営業したダンジョン", "ui_open_shops", "%sつ" % Core.js_str(goal.stores), 1.0, false, "まだ増やせる"],
			["もうけ", "ui_profit", "%s魔貨" % Core.js_str(goal.profit), 1.0, false, "魔王になってからの 合計"],
			["称号", UI.rank_icon(config.rank), rank.name, 1.0, false, "いちばん上の称号"]]
	for i in cards.size():
		var c: Array = cards[i]
		var p := UI.panel(area, Rect2(i * 418, 48, 404, 190), UI.box(Color("#241a35"), UI.GOOD if c[4] else UI.DIM_LINE, 2 if c[4] else 1, 8))
		UI.icon_rect(p, c[1], 60, Vector2(18, 18))
		UI.label(p, c[0], Vector2(92, 18), 17, UI.MUTED)
		UI.label(p, c[2] + ("　達成" if c[4] else ""), Vector2(92, 42), 26, UI.GOOD if c[4] else UI.TEXT, 300)
		if not endless:
			_line(p, Rect2(18, 100, 368, 12), 1.0 if c[4] else c[3], c[4])
		UI.label(p, c[5], Vector2(18, 108 if endless else 128), 16, UI.MUTED, 368)
	var others: Array = []
	if s.books.policy != null:
		var plan = Rating.policyState(Core.interimReport(s, G.price_fn()))
		others.append(["今年の方針「%s」" % plan.name, Rating.POLICIES[plan.id].icon, plan.text.replace("/", " / "), plan.ok])
	if s.talksSeen.has("rivalAppear"):
		var rv := Core.rival(s)
		others.append(["ライバル %s" % rv.name, "ui_rival", rv.rankName, s.lord.rank > rv.rank])
	for i in others.size():
		var p := UI.panel(area, Rect2(i * 627, 256, 613, 84), UI.box(Color("#1f172e"), UI.DIM_LINE, 1, 8))
		UI.icon_rect(p, others[i][1], 48, Vector2(18, 18))
		UI.label(p, others[i][0], Vector2(82, 12), 16, UI.MUTED)
		UI.label(p, others[i][2] + ("　○" if others[i][3] else ""), Vector2(82, 38), 20, UI.GOOD if others[i][3] else UI.TEXT, 520)
	if s.debt > 0:
		UI.label(area, "あと払いが %s魔貨 残っている。0にすると達成できる" % Core.js_str(s.debt), Vector2(0, 356), 18, UI.BAD)
	elif s.turn == 1 and not s.dungeons.size() and not s.mines.size():
		UI.label(area, "最初の目標を 選べます", Vector2(0, 356), 16, UI.GOLD)
	elif not endless:
		UI.label(area, "称号には 魔力のほかに、配下も要ります。配下 ＝ ダンジョンに置いた魔物の数 ＋ ダンジョンで働く社員×10。\n上の称号では、ダンジョンの口コミ・もうけ・倒しすぎないこと（倒れる人 3〜30%）も見られます。", Vector2(0, 356), 16, UI.MUTED, SHEET_W)
	if s.turn == 1 and not s.dungeons.size() and not s.mines.size():
		var r := hbox(area, 8)
		r.position = Vector2(0, 384)
		for sc in Core.scenarios.values().filter(func(c): return c.id != "endless"):
			choice(r, "%s（めやす%s）" % [sc.name, Core.yearsText(sc.months)], config.id == sc.id, func(): G.state.scenarioId = sc.id; G.state.scenarioProfitStart = G.state.cumulativeProfit; act({"ok": true, "message": "チャレンジを選びました。"}), 0, 46, 16)
	if Core.truthy(s.outcome) and str(s.outcome).contains("目標達成") and Core.nextScenario(s) != "":
		UI.primary(UI.button(area, "続ける" if config.id == "master" else "次の目標へ", Rect2(SHEET_W - 260, SHEET_H - 58, 260, 52), func(): act(G.coreOp("continueScenario", [])), 19))

func _line(parent: Control, r: Rect2, rate: float, done: bool) -> void:
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.55)
	back.position = r.position
	back.size = r.size
	parent.add_child(back)
	var fill := ColorRect.new()
	fill.color = UI.GOOD if done else UI.LINE
	fill.size = Vector2(r.size.x * clampf(rate, 0, 1), r.size.y)
	back.add_child(fill)
