extends "res://scripts/ui/dialog_view.gd"
# 社員と会社の小窓（company-ui.js の renderCompanyAdmin の書き写し）。
# ページ：社員リスト（名刺の札）・採用・任命・資格・店舗一覧・目標・セーブ。

signal relocate(id: String)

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
const LIST_W := 314.0         # 左の名前の一覧の幅
const RESUME_W := 760.0       # 右の見開きの履歴書の大きさ（小窓の中にスクロールなしで収まる）
const RESUME_H := 488.0

func before_build() -> void:
	title = "社員と会社"
	tabs = [["list", "社員リスト"], ["people", "採用・任命"]]
	if Core.licenseReady(G.state):
		tabs.append(["licenses", "資格"])
	if Core.tripOpen(G.state):
		tabs.append(["trip", "探索"])
	tabs += [["facilities", "店舗一覧"], ["goals", "目標"], ["saves", "セーブ"]]
	if not tabs.any(func(t): return t[0] == tab):
		tab = "people"
	if tab != "list":
		resume_id = null

func build(box: VBoxContainer) -> void:
	match tab:
		"list": _list(box)
		"people": _people(box)
		"licenses":
			_licenses(box)
			open_exam.call_deferred()
		"trip": _trip(box)
		"facilities": _facilities(box)
		"goals": _goals(box)
		"saves": _saves(box)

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
	var t: Texture2D = (UI.tex("id_" + race_key) if UI.tex("id_" + race_key) != null else UI.tex("face_" + race_key)) if race_key != "" else null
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

# ===== 社員リスト：左に名前の一覧、右にえらんだ社員の履歴書（見開き。スクロールしなくても全部見える） =====
func _list(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	if s.people.is_empty():
		text(box, "社員はまだいません。「採用・任命」で募集を出しましょう。")
		return
	if resume_id == null or Core.person(s, resume_id) == null:
		resume_id = s.people[0].id
	var wage := 0
	for p in s.people:
		if Core.assignment(s, p.id) != null:
			wage += int(p.wage)
	text(box, "社員 %d人（はたらいている人の月給 合計%d魔貨）。名前を押すと、右に履歴書が出ます。" % [s.people.size(), wage])
	var desk := hbox(box, 16)
	var r := vbox(desk, LIST_W, 8)
	for p in s.people:
		var pid = p.id
		var lines := "%s（%s Lv%s）\n%s%s" % [p.name, p.race, Core.js_str(p.level), job_text(p), "・けが" if p.injury else ""]
		var b := choice(r, lines, resume_id == pid, func(): resume_id = pid; rebuild(), LIST_W, 56, 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var status := "status_injured" if p.injury else ("status_waiting" if Core.assignment(s, pid) == null else "")
		if status != "":  # けが・待機中は 右はしにアイコン
			UI.set_icon(b, status, 28)
			b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if resume_id == pid:
			b.set_meta("pad_default", true)
	Resume.build(desk, Core.person(s, resume_id), false, RESUME_W, true, RESUME_H)

# ===== 探索（company_trip.gd）：行き先をえらぶ → 行く人をえらぶ → 出かける =====
func _trip(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	text(box, "社員を1人か2人、外の世界へ送ります。行っているあいだ席は空き、帰ると、空いていれば同じ席にもどります。")
	if s.tripLast != null:
		text(box, "[color=#f3dca0][b]前の探索[/b][/color]　%s" % UI.esc(s.tripLast.text))
	if s.trip != null:
		var c := card(box)
		var r := hbox(c, 14)
		for id in s.trip.who:
			photo(r, Core.person(s, id), 84)
		var info := vbox(r, 700, 6)
		small(info, "%sは「%s」を探索中" % [Core.tripNames(s, s.trip.who), Core.tripSpot(s, s.trip.place).name], 18, UI.GOLD)
		small(info, "あと%dか月で帰ってきます。" % s.trip.left, 15)
		_trip_finds(box)
		return
	trip_who = trip_who.filter(func(id): return Core.tripBlock(s, Core.person(s, id)) == "")
	heading(box, "1. 行き先")
	var places := hbox(box, 10)
	for id in Core.TRIP_IDS:
		var P: Dictionary = Core.TRIP_PLACES[id]
		var b := choice(places, "%s（%dか月）\n役立つ：%s\n%s" % [P.name, P.months, Core.STATS[P.stat].name, P.goods], trip_place == id, func(): trip_place = id; rebuild(), 264, 84, 14)
		b.icon = UI.tex(P.art)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 56)
	heading(box, "2. 行く人（2人まで。%sが高い人が向いている）" % Core.STATS[Core.TRIP_PLACES[trip_place].stat].name)
	var who := row(box, 6)
	for p in s.people:
		var why := Core.tripBlock(s, p)
		var on: bool = trip_who.has(p.id)
		var pid = p.id
		var b := choice(who, "%s　%s%s\n%s" % [p.name, Core.STATS[Core.TRIP_PLACES[trip_place].stat].name, Core.js_str(Core.statOf(p, Core.TRIP_PLACES[trip_place].stat)), why if why != "" else job_text(p)], on, func(): _trip_pick(pid), 176, 50, 13)
		b.disabled = why != ""
	var foot := hbox(box, 14)
	if trip_who.is_empty():
		text(foot, "[color=#b9aacd]行く人をえらぶと、見こみと したくの費用が出ます。[/color]", 15, 760)
	else:
		var odds := Core.tripOdds(s, trip_place, trip_who)
		text(foot, "見こみ：[color=#ffd98a]大成功 %d%%[/color]・成功 %d%%・[color=#ef9a8a]失敗 %d%%[/color]　　したく [b]%d魔貨[/b]（月給と手当）\n[color=#b9aacd]失敗は、手ぶらか軽いけが（1か月）。大成功は、発見か 2倍の成果。[/color]" % [roundi(odds.great * 100), 100 - roundi(odds.great * 100) - roundi(odds.miss * 100), roundi(odds.miss * 100), Core.tripCost(s, trip_place, trip_who)], 15, 760)
	var go := UI.primary(btn(foot, "探索に出す", func(): _trip_go(), 200, 46))
	go.disabled = locked() or trip_who.is_empty() or s.maka < Core.tripCost(s, trip_place, trip_who)
	_trip_finds(box)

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

# 大成功で見つかる4つの発見
func _trip_finds(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	heading(box, "発見 %d / %d" % [s.finds.size(), Core.TRIP_IDS.size()])
	var line: Array = Core.TRIP_IDS.map(func(id):
		var f: String = Core.TRIP_PLACES[id].find
		return "%s　%s" % [Core.TRIP_PLACES[id].name, "[color=#ffd98a][b]%s[/b][/color]：%s" % [Core.TRIP_FINDS[f].name, Core.TRIP_FINDS[f].effect] if s.finds.has(f) else "[color=#8f84a3]？？？（まだ見つけていない）[/color]"])
	for i in range(0, line.size(), 2):
		var r := hbox(box, 10)
		text(r, line[i], 14, 530)
		text(r, line[i + 1], 14, 530)

# ===== 採用・任命 =====
func _people(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var power = s.lord.power
	var cap := Core.levelCap(power)
	var nxt = Core.nextLevelCap(power)
	var next_text := _next_races_text()
	_candidates(box)
	heading(box, "社員名簿")
	text(box, "社員 %d人。交代した社員も待機名簿に残ります。配置中の社員に月給を払います。1か月 働くと育ちます。" % s.people.size())
	hint(box, "強い魔族は、魔王（あなた）の魔力が大きくないと来てくれません。いまの魔力%s：社員はLv%dまで育ちます%s。%s" % [Core.js_str(power), cap, "（魔力%sでLv%sまで）" % [Core.js_str(nxt.power), Core.js_str(nxt.level)] if nxt != null else "", next_text])
	for p in s.people:
		_person_row(box, p)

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
	return "魔力%sで%sも来るようになります。" % [Core.js_str(next_power), "・".join(next_races)] if next_races.size() else ""

# 応募者：左に候補のボタンと採用のボタン、右にえらんだ候補の履歴書（見開き）。開いてすぐ全部見えるように、募集の行のすぐ下に置く
func _candidates(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var pool := Core.candidatePool(s)
	_recruit(box)
	if not Core.recruitOpen(s):
		return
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
	var desk := hbox(box, 16)
	var r := vbox(desk, LIST_W, 8)
	heading(r, "今月の応募者", 16)
	for i in pool.size():
		var c: Dictionary = pool[i]
		var taken := Core.hireTaken(s, i)
		var who: Dictionary = Core.ROSTER[c.who]
		var note: String = who.note + ("\n紹介なので採用費が半分・道をえらべる" if c.kind == "story" else "\n長所 %s／短所 %s" % [Core.TRAITS[who.good].name, Core.TRAITS[who.bad].name] if who.good != "" else "\n%s" % ("資格：%s" % Core.LICENSES[c.license].name if c.license != null else "くせがなく、あつかいやすい"))
		if who.good == "" and c.license == null and Core.RACE_HELP.has(c.race):
			note = "%s\nわざ：%s" % [who.note, Core.RACE_HELP[c.race]]
		var lines := "%s（%s Lv%s）%s\n%s\n採用%s魔貨・月給%s魔貨　好き：%s" % [c.name, c.race, Core.js_str(c.level), "・入社ずみ" if taken else "", note, Core.js_str(c.cost), Core.js_str(c.wage), Core.likeName(c.likes)]
		var b := choice(r, lines, hire_pick == i, func(): hire_pick = i; rebuild(), LIST_W, 106 if pool.size() <= 3 else 78, 13)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = taken
	var sel_c = pool[hire_pick] if hire_pick >= 0 and hire_pick < pool.size() else null
	var can_afford: bool = sel_c != null and s.maka >= int(sel_c.cost)
	var hb_text := "現金が足りません（採用%s魔貨）" % Core.js_str(sel_c.cost) if sel_c != null and not can_afford else "えらんだ人を採用して待機"
	var hb := UI.primary(btn(r, hb_text, func():
		if sel_c == null:
			return
		var cost_i := int(sel_c.cost)
		var remain := int(s.maka) - cost_i
		ask("%s（%s Lv%s）を採用します。\n払う額：%d魔貨（月給%s魔貨）／残る現金：%d魔貨\n※採用は取り消せません。よろしいですか？" % [sel_c.name, sel_c.race, Core.js_str(sel_c.level), cost_i, Core.js_str(sel_c.wage), remain], func(): act(G.coreOp("hire", [hire_pick]))), LIST_W, 50, 15))
	hb.disabled = locked() or hire_pick < 0 or not can_afford
	hint(r, "配置の目安：ボス＝店を強化（けがに注意）／経理＝ヴィータの売値↑／宣伝＝認知↑・口コミ守り／製作＝宝とワナ強化", LIST_W)
	if hire_pick >= 0:
		Resume.build(desk, pool[hire_pick], true, RESUME_W, true, RESUME_H)

# 募集：出すと次の月に応募者が来る（今月の応募者がいても、来月の分を出せる）
func _recruit(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var open := Core.recruitOpen(s)
	var pending := Core.recruitPending(s)
	var state_text := "募集を出しました。来月、応募者がやって来ます。" if pending else ("今月は応募者が来ています。来月の分の募集も出せます。" if open else "いまは応募者がいません。募集を出すと、来月 応募者が%d人やって来ます。" % Core.candidateCount(s))
	var row := hbox(box, 16)
	var fee := Core.recruitFee(s)
	var b := btn(row, "募集を出す（%s魔貨）" % Core.js_str(fee) if fee else "募集を出す（ただ）", func(): act(G.coreOp("postRecruit", [])), LIST_W, 40, 15)
	b.disabled = locked() or pending or s.maka < fee
	var t := text(row, state_text, 15, BODY_W - LIST_W - 16)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER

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

func _person_row(box: VBoxContainer, p: Dictionary) -> void:
	var s: Dictionary = G.state
	var c := card(box)
	var top := hbox(c, 14)
	photo(top, p, 64)
	var info := vbox(top, 900, 3)
	small(info, "%s / %s Lv%s" % [p.name, p.race, Core.js_str(p.level)], 17, UI.GOLD)
	small(info, "%s / %s / 月給%s魔貨%s" % [job_text(p), "けが・あと%sか月" % Core.js_str(p.injury) if p.injury else "元気", Core.js_str(p.wage), "" if p.level >= 10 else "　経験 %d/%d" % [int(p.xp), Core.xpNeed(p)]], 14)
	small(info, _gain_text(p), 13, Color("#7fd38a") if p.gain.xp else UI.MUTED)
	stats_line(info, p)
	var lic := license_names(p)
	small(info, "好きな仕事：%s%s" % [Core.likeName(p.likes), "　資格：%s" % (lic if lic != "" else "まだない") if Core.licenseReady(s) or lic != "" else ""], 13, UI.MUTED)
	var skills: Array = Core.DEPT_IDS.filter(G.deptOpen).map(func(k): return "%s「%s」" % [Core.DEPTS[k].name, Core.deptSkill(k, p.race).name])
	small(info, "部の得意：%s" % ("・".join(skills) if skills.size() else "部ができると、ここに出ます"), 13, UI.MUTED)
	var career: Array = Core.careerList(p).slice(0, 5).map(func(c): return "%s%dか月" % [Core.careerName(c[0]), c[1]])
	if career.size():
		small(info, "経歴：%s" % "・".join(career), 13, UI.MUTED)
	_path_line(info, p)
	var cur := _current_dest(p)
	var pick: String = assign_pick.get(p.id, cur)
	var r := row(c, 5)
	for dest in _destinations():
		choice(r, dest[1], pick == dest[0], func(): assign_pick[p.id] = dest[0]; rebuild(), 0, 32, 13)
	var ar := hbox(c, 8)
	btn(ar, "任命する", _assign.bind(p.id), 140).disabled = locked()
	var cost := Core.trainCost(p)
	var done: bool = p.trainTurn == s.turn
	var cap := Core.levelCap(s.lord.power)
	var tb := btn(ar, "魔力が足りない" if p.level >= cap and p.level < 10 else "今月は研修ずみ" if done else "研修 %d魔貨" % cost, func(): act(G.coreOp("train", [p.id])), 170)
	tb.disabled = locked() or done or p.level >= cap or s.maka < cost
	if Core.nextRaise(p) > 0:
		small(ar, "Lv%dになると、月給が%s→%s魔貨に上がる" % [int(p.level) + 1, Core.js_str(p.wage), Core.js_str(p.wage + Core.nextRaise(p))], 13, UI.MUTED)

# 先月どれだけ育ったか。育っていない人には、育て方を一言
func _gain_text(p: Dictionary) -> String:
	if p.level >= 10:
		return "Lv10まで育ちきった"
	if p.gain.xp:
		return "先月の経験 +%d（%s）" % [p.gain.xp, p.gain.why]
	if p.injury:
		return "けがで休む月は育たない。治ったら、また育つ"
	return "仕事につくと育つ" if Core.assignment(G.state, p.id) == null else "店を開けて1か月 働くと育つ"

# 物語の3人：望み・悩みと、えらんだ道（道えらびの会話を「あとで決める」でとじた人は、ここからえらべる）
func _path_line(info: VBoxContainer, p: Dictionary) -> void:
	var s: Dictionary = G.state
	var who := Core.pathWho(s, p)
	if who == "" or not s.talksSeen.has(who + "Wish"):
		return
	var data: Dictionary = Core.PATHS[who]
	var path := Core.pathInfo(p)
	var worry: bool = s.talksSeen.has(who + "Worry")
	small(info, "望み：%s%s" % [data.wish, "　悩み：%s" % data.worry if worry else ""], 13, UI.MUTED)
	if path.size():
		small(info, "道：%s（%sの道具「%s」が使える。Lvが上がるほど よくきく）" % [path.name, p.name, String(Core.roomParts[path.parts[0]].name).trim_suffix(" →")], 13, Color("#8fe8ff"))
	elif Core.pathReady(s, p) and s.talksSeen.has(who + "Path"):
		var b := btn(info, "進む道をえらぶ", _open_path.bind(who), 200)
		b.disabled = locked()
	elif worry and int(p.level) < int(data.level):
		small(info, "Lv%dになると、進む道をえらべる" % int(data.level), 13, UI.GOLD)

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
		act({"ok": true, "message": "すでにその役職に任命されています。"})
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
		act(G.coreOp("assign", [id, dungeon_id, role]))
	if cur != "wait" or (previous != null and previous != id):
		ask("社員の配置を変えます。前任者は待機し、育ったレベルは残ります。ボスが不在になる店は休業します。よろしいですか？", go)
	else:
		go.call()

# ===== 資格 =====
# 上：ダンジョンと会社の2つの組と、その組の資格のボタン。下：えらんだ資格のくわしい札（1画面におさまる）
const LICENSE_GROUPS := [["dungeon", "ダンジョンの資格"], ["company", "会社の資格"]]

static func license_group(id: String) -> String:
	return "company" if Core.LICENSES[id].has("place") else "dungeon"

func _licenses(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	text(box, "試験は、筆記（かしこさ）・実技（資格の能力）・面接（みりょく）の三番勝負。2つ○なら合格です。×のとき、ヴェルが1回だけ応援できます。受験は1人 月1回。資格はいくつでも取れますが、使えるのは、その資格に合う仕事（ダンジョンの資格は総務部）をしているときだけです。")
	# 資格の多い社員（手放せない人材）。ミルカの1級もここに
	var rich: Array = s.people.filter(func(p): return p.licenses.size() > 0)
	rich.sort_custom(func(a, b): return a.licenses.size() > b.licenses.size() if a.licenses.size() != b.licenses.size() else s.people.find(a) < s.people.find(b))
	var stars: Array = rich.slice(0, 4).map(func(p): return "%s %dつ" % [p.name, p.licenses.size()])
	small(box, "資格の多い社員：%s　／　秘書のミルカ：%s" % ["・".join(stars) if stars.size() else "まだいない", Core.LICENSES[Core.SECRETARY.license].name], 14, UI.MUTED)
	var tabs_row := row(box, 6)
	for g in LICENSE_GROUPS:
		var ids: Array = Core.LICENSE_IDS.filter(func(id): return license_group(id) == g[0])
		var got: int = ids.filter(func(id): return s.people.any(func(p): return Core.hasLicense(p, id))).size()
		choice(tabs_row, "%s　%d/%d" % [g[1], got, ids.size()], license_tab == g[0], func(): license_tab = g[0]; license_id = ""; rebuild(), 0, 38, 15)
	var list: Array = Core.LICENSE_IDS.filter(func(id): return license_group(id) == license_tab)
	if not list.has(license_id):
		license_id = list[0]
	var grid := row(box, 6)
	for id in list:
		var have: bool = s.people.any(func(p): return Core.hasLicense(p, id))
		choice(grid, "%s%s" % ["○ " if have else "", Core.LICENSES[id].name], license_id == id, func(): license_id = id; rebuild(), 0, 36, 14)
	_license_card(box, license_id)

func _license_card(box: VBoxContainer, id: String) -> void:
	var s: Dictionary = G.state
	var L: Dictionary = Core.LICENSES[id]
	var who: Array = s.people.filter(func(p): return Core.examEligible(p, id))
	var holders: Array = []
	for p in s.people:
		if Core.hasLicense(p, id):
			var job = Core.assignment(s, p.id)
			holders.append("%s%s" % [p.name, "（活かしている）" if job != null and job.role == str(L.get("place", "general")) else ""])
	var c := card(box)
	var head := hbox(c, 12)
	UI.icon_rect(head, UI.ICON_LICENSES.get(id, ""), 34)
	var names := vbox(head, 0, 0)
	small(names, L.yomi, 12, UI.MUTED)
	small(names, L.name, 20, UI.GOLD)
	small(head, "実技は%s・受験料%s魔貨%s" % [Core.STATS[L.stat].name, Core.js_str(L.fee), "・%sのあと" % Core.LICENSES[L.needs].name if L.get("needs") else ""], 14, UI.MUTED)
	text(c, "%s：%s" % [Core.licenseWhen(id), L.hint], 16, 1060)
	small(c, "持っている：%s" % ("・".join(holders) if holders.size() else "まだいない"), 14)
	if who.size():
		var ready: Array = who.filter(func(p): return p.examTurn != s.turn and not p.injury)
		ready.sort_custom(func(a, b): return Core.examChance(b, id) < Core.examChance(a, id))
		var pick = exam_pick.get(id)
		if not ready.any(func(p): return p.id == pick):
			pick = ready[0].id if ready.size() else null
		var r := row(c, 5)
		for p in who:
			var note := "今月は受験ずみ" if p.examTurn == s.turn else "お休み中" if p.injury else "合格%s%%" % Core.js_str(Core.examChance(p, id))
			var b := choice(r, "%s　%s" % [p.name, note], pick == p.id, func(): exam_pick[id] = p.id; rebuild(), 0, 34, 13)
			b.disabled = p.examTurn == s.turn or Core.truthy(p.injury)
		var eb := UI.primary(btn(c, G.workLabel("beginExam", [pick, id], "講習に出す" if not G.worksNow() else "試験を受ける"), _begin_exam.bind(pick, id), 220))
		eb.disabled = pick == null or G.workOff("beginExam", s.maka < L.fee)
		var taker = Core.person(s, pick)
		if taker != null and taker.licenses.is_empty():
			small(c, "合格すると、%sの月給が%s→%s魔貨に上がる" % [taker.name, Core.js_str(taker.wage), Core.js_str(taker.wage + 1)], 13, UI.MUTED)
	elif L.get("needs") and not s.people.any(func(p): return Core.hasLicense(p, L.needs)):
		hint(c, "まず%sに受かろう。" % Core.LICENSES[L.needs].name)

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

# ===== 店舗一覧：広げる・移転・解体 =====
func _facilities(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	text(box, "移転では社員・魔物・宝を引き継ぎます。広げられる大きさは「建設の研究」で増えます。広げても中の形はそのままです。")
	var max_scale := G.maxDungeonScale()
	for d in s.dungeons:
		var c := card(box)
		var info: Dictionary = Core.dungeonSizes[Core.js_str(d.size)]
		var boss_name: String = d.bossState.name if d.bossState is Dictionary and d.bossState.has("name") else "なし"
		var fc := G.forecastMonth(d)
		var fc_souls := int(fc.get("vita", 0))
		var fc_rev := int(round(float(fc.get("revenue", 0))))
		var fc_cost := int(round(float(fc.get("expense", 0))))
		var fc_net := fc_rev - fc_cost
		var net_col := "#7fd38a" if fc_net >= 0 else "#ef7a6a"
		small(c, "%s（%s・%s %s×%s）　ボス：%s　口コミ：★%.1f　警戒：%d%%" % [d.name, Core.dungeonKinds[d.kind].name, info.name, Core.js_str(info.cells), Core.js_str(info.cells), boss_name, float(d.get("rating", 3.0)), int(round(float(d.get("threat", 0))))], 16, UI.GOLD)
		text(c, "予想収支：収入 %d魔貨（ヴィータ %d） − 支出 %d魔貨 ＝ [color=%s][b]%+d魔貨[/b][/color]　／　魔物 %d/%d匹・宝 %s個" % [fc_rev, fc_souls, fc_cost, net_col, fc_net, G.totalGarrison(d), G.dungeonCapacity(d), Core.js_str(Core.chestCount(d))], 14)
		var size: int = int(d.size)
		if size < Core.MAX_SIZE:
			var pick: int = expand_pick.get(d.id, size + 1)
			var r := row(c, 6)
			for n in [2, 3]:
				if n <= size:
					continue
				var ni: Dictionary = Core.dungeonSizes[str(n)]
				var b := choice(r, "%s %s×%sマス・来たい人＋%d%%%s" % [ni.name, Core.js_str(ni.cells), Core.js_str(ni.cells), int(round((float(ni.pull) / float(info.pull) - 1.0) * 100.0)), "（%s）" % Core.LICENSES[Core.sizeLicense(n)].name if n > max_scale else ""], pick == n, func(): expand_pick[d.id] = n; rebuild(), 0, 34)
				b.disabled = n > max_scale
			size = pick
		var quote = Core.expansionQuote(d, size, max_scale)
		hint(c, ("いちばん大きいダンジョンです。" if d.size >= Core.MAX_SIZE else "廃墟は広げられません。" if d.kind == "ruin" else "総務部に「%s」がいると、もっと大きくできます。" % Core.LICENSES[Core.sizeLicense(int(d.size) + 1)].name) if quote == null else "必要な素材 %s / 手持ち %s" % [Core.js_str(quote), Core.js_str(s.material)])
		var ar := hbox(c, 8)
		btn(ar, G.workLabel("expand", [d.id, size], "選んだ大きさに広げる"), func(): act(G.coreOp("expand", [d.id, size])), 260).disabled = quote == null or G.workOff("expand", s.material < quote)
		btn(ar, "廃墟は動かせない" if d.kind == "ruin" else "移転する", func(): relocate.emit(d.id), 170).disabled = locked() or d.kind == "ruin"
		btn(ar, "解体・素材回収", func(): ask("%sを解体します。素材%sを回収し、社員と魔物は手持ちに戻ります。建物は消えます。%sよろしいですか？" % [d.name, Core.js_str(Core.demolitionQuote(d)), "魔王城は、ただで建て直せます。" if Core.is_maou(d) else ""], func(): act(G.coreOp("demolish", [d.id, "dungeon"]))), 170).disabled = locked()
	for m in s.mines:
		var c := card(box)
		small(c, m.name, 18, UI.GOLD)
		small(c, "毎月の素材 %s個" % Core.js_str(m.yield), 14)
		btn(c, "工場を解体する", func(): ask("%sを解体します。素材%sを回収し、社員と魔物は手持ちに戻ります。建物は消えます。よろしいですか？" % [m.name, Core.js_str(Core.demolitionQuote(m))], func(): act(G.coreOp("demolish", [m.id, "mine"]))), 170).disabled = locked()
	for f in s.farms:
		var c := card(box)
		small(c, f.name, 18, UI.GOLD)
		small(c, "お休み中" if f.breed == null else "%sを育てている" % G.monsterLabel(f.breed), 14)
		btn(c, "飼育場を解体する", func(): ask("%sを解体します。素材%sを回収します。育てている途中の魔物はいなくなります。よろしいですか？" % [f.name, Core.js_str(Core.demolitionQuote(f))], func(): act(G.coreOp("demolish", [f.id, "farm"]))), 170).disabled = locked()
	for f in s.pharmacies:
		var c := card(box)
		small(c, f.name, 18, UI.GOLD)
		small(c, "売店の薬の仕入れが半分。どの店番でも解毒薬を売れる", 14)
		btn(c, "薬局を解体する", func(): ask("%sを解体します。素材%sを回収します。よろしいですか？" % [f.name, Core.js_str(Core.demolitionQuote(f))], func(): act(G.coreOp("demolish", [f.id, "pharmacy"]))), 170).disabled = locked()
	if not s.dungeons.size() and not s.mines.size():
		hint(box, "まだ店がありません。")
	_copycats(box)

# M&A：まねっこダンジョン（他社）を買って子会社にする
func _copycats(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	if s.copycats.is_empty():
		return
	small(box, "まねっこダンジョン（他社）とM&A", 18, UI.GOLD)
	text(box, "あなたの店のまねをした他社のダンジョンです。買っていないと、まねされた店の冒険者を取られます。お金をはらって買う（M&A）と、子会社になります。子会社は毎月もうけを送ってきて、冒険者も取らなくなります。")
	hint(box, "買う値段 ＝ 純資産（建物などのねうち）＋ のれん。のれんは「この店がこれからかせぐ力」のねだんで、月のもうけ×%dか月ぶん。のれんは目に見えないので、帳簿では%dか月かけて少しずつ費用にします（のれん償却）。" % [Core.GOODWILL_MONTHS, Core.GOODWILL_AMORT])
	for c in s.copycats:
		var cd := card(box)
		var from = Core.find_dungeon(s, c.from)
		small(cd, "%s（%s）%s" % [c.name, Core.dungeonKinds[c.kind].name, "　子会社" if c.owned else "　他社"], 18, UI.GOLD)
		small(cd, "まねした店：%s / できた月：%dか月目" % [from.name if from != null else "（もうない店）", c.month], 14)
		small(cd, "月の売上 %d魔貨 − 維持費 %d魔貨 ＝ 月のもうけ 約%d魔貨（月によって0.7〜1.3倍）" % [c.profit + c.upkeep, c.upkeep, c.profit], 14)
		if c.owned:
			small(cd, "%dか月目に買った / 先月のもうけ %d魔貨 / のれんののこり %s魔貨" % [c.bought, c.lastIncome, Core.js_str(c.goodwillLeft)], 14)
		else:
			small(cd, "純資産 %d魔貨 ＋ のれん %d魔貨 ＝ 買う値段 %d魔貨（もとがとれるまで 約%dか月）" % [c.assets, c.goodwill, Core.copyPrice(c), int(ceil(float(Core.copyPrice(c)) / maxi(1, c.profit)))], 14)
			var price := Core.copyPrice(c)
			btn(cd, "子会社にする（%d魔貨）" % price, func(): ask("%sを%d魔貨で買って、子会社にします。よろしいですか？" % [c.name, price], func(): act(G.coreOp("buyCopycat", [c.id]))), 260).disabled = locked() or s.maka < price

# ===== 目標 =====
func _goals(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var goal := Core.goals(s)
	var config: Dictionary = goal.config
	var rank: Dictionary = Core.ranks[config.rank]
	heading(box, config.name, 20)
	text(box, "めやすは%s。すぎても続けられます（ゲームは10年まで）。達成すると、すぐ次の目標へ進めます。" % Core.yearsText(config.months))
	# 目標：右の3つがそろうと達成。進みぐあいを線で出す
	var line := hbox(box, 12)
	_goal_card(line, "営業した店舗", "ui_open_shops", "%s / %s" % [Core.js_str(goal.stores), Core.js_str(config.stores)], float(goal.stores) / maxf(1, config.stores), goal.stores >= config.stores)
	_goal_card(line, "もうけ", "ui_profit", "%s / %s" % [Core.js_str(goal.profit), Core.js_str(config.profit)], float(goal.profit) / maxf(1, config.profit), goal.profit >= config.profit)
	_goal_card(line, "称号「%s」" % rank.name, UI.rank_icon(config.rank), "達成" if goal.rank else "いまは「%s」" % Core.ranks[s.lord.rank].name, float(s.lord.rank) / maxf(1, config.rank), goal.rank)
	if s.debt > 0:
		text(box, "[color=#ef7a6a]あと払いが %s魔貨 のこっている。0にすると達成できる[/color]" % Core.js_str(s.debt), 16)
	var others: Array = []
	if s.books.policy != null:
		var plan = Rating.policyState(Core.interimReport(s, G.price_fn()))
		others.append(["今年の方針「%s」" % plan.name, Rating.POLICIES[plan.id].icon, plan.text.replace("/", " / "), clampf(plan.now / plan.goal, 0, 1), plan.ok])
	if s.talksSeen.has("rivalAppear"):
		var rv := Core.rival(s)
		others.append(["ライバル %s" % rv.name, "ui_rival", rv.rankName, -1.0, s.lord.rank > rv.rank])
	if others.size():
		var line2 := hbox(box, 12)
		for o in others:
			_goal_card(line2, o[0], o[1], o[2], o[3], o[4])
	hint(box, "配下＝ダンジョンに置いた魔物の数＋店に任命した社員1人につき10（待機中の社員は数えません）。上の称号には、店の評判・会社のもうけ・倒れる割合のちょうどよさ（3〜30%）もいります")
	text(box, "次の目標では、前の目標を達成したあとからのもうけを数えます。")
	if Core.truthy(s.outcome) and str(s.outcome).contains("目標達成") and config.id != "master":
		UI.primary(btn(box, "今の会社で次の目標へ", func(): act(G.coreOp("continueScenario", [])), 0, 44))
	if s.turn == 1 and not s.dungeons.size() and not s.mines.size():
		heading(box, "最初の目標")
		var r := row(box, 6)
		for sc in Core.scenarios.values():
			choice(r, "%s（めやす%s）" % [sc.name, Core.yearsText(sc.months)], config.id == sc.id, func(): G.state.scenarioId = sc.id; G.state.scenarioProfitStart = G.state.cumulativeProfit; act({"ok": true, "message": "チャレンジを選びました。"}), 0, 40)

func _goal_card(line: Control, name_: String, icon: String, value: String, rate: float, done: bool) -> void:
	var c := card(line, 355)
	var h := hbox(c, 10)
	UI.icon_rect(h, icon, 36)
	var v := vbox(h, 270, 2)
	small(v, name_, 15, UI.MUTED)
	small(v, value + ("　○" if done else ""), 20, UI.GOOD if done else UI.TEXT)
	if rate >= 0:
		var back := ColorRect.new()
		back.color = Color(0, 0, 0, 0.55)
		back.custom_minimum_size = Vector2(325, 6)
		c.add_child(back)
		var bar := ColorRect.new()
		bar.color = UI.GOOD if done else UI.LINE
		bar.size = Vector2(325 * clampf(1.0 if done else rate, 0, 1), 6)
		back.add_child(bar)

# ===== セーブ：ひとつ前のセーブを読む =====
func _saves(box: VBoxContainer) -> void:
	text(box, "前のセーブを読むと、今の進行はその時点へ戻ります。")
	var r := hbox(box, 10)
	btn(r, "ひとつ前の自動セーブを読む", func(): _backup(false), 280, 44)
	btn(r, "ひとつ前の手動セーブを読む", func(): _backup(true), 280, 44)

func _backup(manual: bool) -> void:
	if not G.loadCompany(manual, true):
		G.addLog("読み込める前のセーブがありません。今の冒険はそのままです。")
	changed.emit()
