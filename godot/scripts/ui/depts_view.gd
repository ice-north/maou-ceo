extends "res://scripts/ui/dialog_view.gd"
# 部署の小窓（depts-view.js の書き写し）。左に部の一覧、右にえらんだ部の札。
# 担当えらび（pick）と、宣伝部のページ（噂を流す・街の人の調査）もここ。

signal open_workshop
signal open_admin(page: String)

const BuzzChart = preload("res://scripts/ui/buzz_chart.gd")
const Rating = preload("res://scripts/core/company_rating.gd")
const Story = preload("res://scripts/story/story.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const DEPT_LEADS := {
	"craft": "宝を自作し、しかけをきたえる。担当の種族で 作れる物が決まる",
	"pr": "街の人を調査し、噂を流して、ダンジョンの知名度を高める。担当がいると 毎月も 広めてくれる",
	"finance": "お金とヴィータの係。来月のヴィータの 値段が分かり、担当の種族で 節約や 高値売りができる",
	"intel": "討伐隊の動きをさぐる。討伐隊の予報と ヴィータのニュースを 先に知らせ、人間の警戒を下げる",
	"monster": "魔物の世話係。やられた魔物を 手持ちからうめ、仕入れ値を安くする。担当の能力値で 得意が変わる",
}
const JOBS := Core.ROLE_NAMES

const PANE_W := RIGHT_W - 42  # 右の板の中身のはば

func _init() -> void:
	sheet = true
	title_icon = UI.ICON_COMMANDS.depts

func command() -> String:
	return "depts"

var sel := ""         # えらんでいる部（"general" か 部のid）
var pick := ""        # 担当をえらんでいる部（"" でなし）
var page := ""        # 開いている部のページ（"pr"）

static func any_open() -> bool:
	return G.deptOpenAny() or Core.generalOpen(G.state) or Core.castleKnown(G.state)

func before_build() -> void:
	tabs = []
	if pick != "":
		title = "総務部に入れる人" if pick == "general" else "%sの担当" % Core.DEPTS[pick].name
	elif page == "pr":
		title = "宣伝部"
	else:
		title = "部署"

func build_sheet(area: Control) -> bool:
	if pick == "" and page == "":
		_overview(area)
		return true
	return false

func build(box: VBoxContainer) -> void:
	if pick == "general":
		_general_pick(box)
	elif pick != "":
		dept_pick(self, box, pick)
	elif page == "pr":
		_pr_page(box)

func _overview(area: Control) -> void:
	var s: Dictionary = G.state
	var ids: Array = (["castle"] if Core.castleKnown(s) else []) + (["general"] if Core.generalOpen(s) else []) + Core.DEPT_IDS
	if not ids.has(sel) or (not ["general", "castle"].has(sel) and not G.deptOpen(sel)):
		sel = ""
		for k in ids:
			if ["general", "castle"].has(k) or G.deptOpen(k):
				sel = k
				break
		if sel == "":
			sel = ids[0]
	var nav := stack(area, Rect2(0, 0, LIST_W, SHEET_H), 6)
	var rh := 62 if ids.size() < 7 else (int(SHEET_H) - 6 * (ids.size() - 1)) / ids.size()
	for k in ids:
		var label := ""
		var open := true
		if k == "castle":
			label = "本社\n%s" % Core.CASTLES[Core.castleLevel(s)].name
		elif k == "general":
			label = "総務部\n%d/%d人" % [Core.generalMembers(s).size(), Core.GENERAL_SEATS]
		else:
			open = G.deptOpen(k)
			var head = Core.deptHead(s, k)
			label = "%s\n%s" % [Core.DEPTS[k].name, "まだない" if not open else head.name if head != null else "担当なし"]
		pick_row(nav, label.split("\n")[0], label.split("\n")[1], sel == k, func(): sel = k; _scroll = null; rebuild(), UI.icon(UI.ICON_DEPTS.get(k, "")), rh).disabled = not open
	var pane := scroller(right_panel(area), Rect2(18, 14, RIGHT_W - 30, SHEET_H - 28), 10)
	if sel == "castle":
		_castle_card(pane)
	elif sel == "general":
		_general_card(pane)
	else:
		_dept_card(pane, sel)
	if Core.deptWage(s):
		hint(pane, "部の担当の月給：毎月 %s魔貨" % Core.js_str(Core.deptWage(s)))

# ===== 本社：小屋 → 屋敷 =====
signal place_maou  # 魔王城の場所えらびへ（地図）

func _castle_card(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var now: Dictionary = Core.CASTLES[Core.castleLevel(s)]
	_dept_heading(box, "castle", "本社")
	text(box, "建てかえるたびに、会社の新しいことができる", 16, PANE_W)
	var c := card(box)
	small(c, "今：%s" % now.name, 20, UI.GOLD)
	text(c, now.hint, 16, PANE_W - 30)
	if s.throne != null:
		_throne_card(box)
	if Core.castleLevel(s) >= Core.MAOU_CASTLE:
		var m := card(box)
		if Core.maouSite(s):
			small(m, "魔王城の場所を、地図で選ぼう", 20, UI.GOLD)
			UI.primary(btn(m, "魔王城の場所を選ぶ", func(): place_maou.emit(), 400)).disabled = locked()
		else:
			small(m, "魔王城を守りきった月：%dか月" % int(s.throne.guard), 16, UI.GOLD if s.throne.guard else UI.MUTED)
	var nxt = Core.nextCastle(s)
	if nxt == null or not Core.castleReady(s):
		return
	var n := card(box)
	small(n, "次：%s" % nxt.name, 20, UI.GOLD)
	text(n, nxt.hint, 16, PANE_W - 30)
	var rank_ok: bool = int(s.lord.rank) >= int(nxt.rank)
	var need := "%s 称号「%s」　%s %s魔貨（手元 %s）" % ["○" if rank_ok else "×", Core.ranks[nxt.rank].name, "○" if s.maka >= nxt.maka else "×", Core.js_str(nxt.maka), Core.js_str(Core.js_round(s.maka))]
	var price := "%s魔貨" % Core.js_str(nxt.maka)
	if nxt.gold:
		need += "　%s %sゴールド（手元 %s。両替所でかえられる）" % ["○" if s.gold >= nxt.gold else "×", Core.js_str(nxt.gold), Core.js_str(s.gold)]
		price += "＋%sゴールド" % Core.js_str(nxt.gold)
	text(n, need, 16, PANE_W - 30)
	var b := UI.primary(btn(n, G.workLabel("buildCastle", [], "%sに建てかえる（%s）" % [nxt.name, price]), func(): act(G.coreOp("buildCastle", [])), 400))
	b.disabled = not rank_ok or G.workOff("buildCastle", s.maka < nxt.maka or s.gold < nxt.gold)

# 玉座の間：ヴェルをボスに置く店をえらぶ
func _throne_card(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var t: Dictionary = s.throne
	var c := card(box)
	small(c, "玉座の間：ヴェル Lv%d" % int(t.level), 20, UI.GOLD)
	text(c, "ボスになるダンジョンを選ぼう。給料はいらない。ダンジョンの冒険者は Lv+%d になるので、魔物も強くしよう。見習い（サブボス）は、ヴェルを見て早く育つ。" % Core.LORD_LURE, 16, PANE_W - 30)
	var job = Core.assignment(s, Core.LORD_ID)
	var here: String = job.dungeon.id if job != null else ""
	var r := row(c, 6)
	choice(r, "休む", here == "", _seat.bind(null), 0, 38, 15)
	for d in s.dungeons:
		var boss = Core.person(s, d.bossId)
		choice(r, "%s（今：%s）" % [d.name, "ヴェル" if d.id == here else "%s Lv%d" % [boss.name, int(boss.level)] if boss != null else "ボスなし"], d.id == here, _seat.bind(d.id), 0, 38, 15)
	small(c, "けがで休み中。あと%dか月（ダンジョンは代わりの 魔族が開ける）" % int(t.injury) if t.injury else "ボスを務めた月：%dか月" % int(t.months), 14, UI.BAD if t.injury else UI.MUTED)

func _seat(id) -> void:
	var s: Dictionary = G.state
	var job = Core.assignment(s, Core.LORD_ID)
	var now = job.dungeon.id if job != null else null
	if locked() or Core.js_str(now) == Core.js_str(id):
		return
	var go := func(): act(G.coreOp("assign", [Core.LORD_ID, id, "boss" if id != null else null]))
	var lines: Array = []
	if id != null and Core.person(s, Core.find_dungeon(s, id).bossId) != null:
		lines.append("今のボスの%sは 待機になります。" % Core.person(s, Core.find_dungeon(s, id).bossId).name)
	if job != null and job.dungeon.opened:
		lines.append("%sはボスがいなくなり、次のボスを 決めるまで 休業します。" % job.dungeon.name)
	if lines.is_empty():
		go.call()
	else:
		ask("%s\nヴェルの席をかえますか？" % "\n".join(lines), go)

# ===== 総務部 =====
func _general_card(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var members := Core.generalMembers(s)
	_dept_heading(box, "general", "総務部")
	text(box, "資格を持つ魔族を置くと、会社でできることが増える", 16, PANE_W)
	var seats := hbox(box, 10)
	for i in Core.GENERAL_SEATS:
		var c := card(seats, 270, i >= members.size())
		if i >= members.size():
			small(c, "空き席", 16, UI.MUTED)
			continue
		var p: Dictionary = members[i]
		small(c, p.name, 17, UI.GOLD)
		small(c, "%s Lv%s・月給%s魔貨" % [p.race, Core.js_str(p.level), Core.js_str(p.wage)], 13, UI.MUTED)
		var lic := license_names(p)
		small(c, lic if lic != "" else "資格なし", 14, UI.TEXT if lic != "" else UI.MUTED)
		btn(c, "待機にもどす", func(): act(G.coreOp("assign", [p.id, null, null])), 0, 34).disabled = locked()
	var can: Array = Core.LICENSE_IDS.filter(func(id): return not Core.LICENSES[id].get("place") and Core.generalLicensed(s, id)).map(func(id): return Core.LICENSES[id].name)
	text(box, "今できる：%s" % "／".join(can) if can.size() else "まだ資格を持つ 魔族がいません。", 15, PANE_W)
	var r := hbox(box, 8)
	btn(r, "総務部に入れる", func(): pick = "general"; rebuild(), 200).disabled = locked() or members.size() >= Core.GENERAL_SEATS
	UI.primary(btn(r, "資格の試験へ", func(): open_admin.emit("licenses"), 200))

func _general_pick(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	text(box, "総務部の席は%dつ。資格は「社員と会社」の「資格」で試験を 受けると持てます。ほかの役職から移すと、その役職は空きます。" % Core.GENERAL_SEATS)
	var any := false
	for p in s.people:
		if s.general.has(p.id):
			continue
		any = true
		var c := card(box)
		var r := hbox(c, 14)
		var info := vbox(r, 760, 2)
		small(info, "%s　%s Lv%s" % [p.name, p.race, Core.js_str(p.level)], 16, UI.GOLD)
		small(info, "%s・月給%s魔貨・資格：%s" % [job_text(p), Core.js_str(p.wage), license_names(p) if license_names(p) != "" else "なし"], 13, UI.MUTED)
		var job = Core.assignment(s, p.id)
		btn(r, "ここから移す" if job != null else "総務部に入れる", func(): _assign(p.id, "general"), 200).disabled = locked()
	if not any:
		text(box, "総務部に 入れられる 社員がいません。")
	btn(box, "もどる", func(): pick = ""; rebuild(), 140)

func _assign(id, dept: String) -> void:
	var r = G.coreOp("assign", [id, null, dept])
	if r.ok:
		pick = ""
	act(r)

# ===== 部の札 =====
static func stat_text(dept: String, p: Dictionary) -> String:
	var k: String = Core.DEPT_STAT[dept]
	var extra := "・ちから%s・みりょく%s" % [Core.js_str(Core.statOf(p, "str")), Core.js_str(Core.statOf(p, "cha"))] if dept == "monster" else ""
	return "%s%s%s%s" % [Core.STATS[k].name, Core.js_str(Core.statOf(p, k)), extra, "・好きな仕事（Lv+1）" if Core.likesJob(p, dept) else ""]

# 担当の札（部署の画面と製作部の画面で同じ）
static func dept_head(v, box: Control, dept: String) -> void:
	var head = Core.deptHead(G.state, dept)
	var c: VBoxContainer = v.card(box)
	if head == null:
		v.small(c, "担当がいません", 16, UI.GOLD)
		UI.primary(v.btn(c, "担当を選ぶ", func(): v.pick = dept; v.rebuild(), 180))
		return
	var k: Dictionary = Core.deptSkill(dept, head.race)
	var r: HBoxContainer = v.hbox(c, 14)
	var info: VBoxContainer = v.vbox(r, 560, 2)
	v.small(info, "担当　%s　%s Lv%s　月給%s魔貨" % [head.name, head.race, Core.js_str(head.level), Core.js_str(head.wage)], 16, UI.GOLD)
	v.small(info, stat_text(dept, head), 13, UI.MUTED)
	v.text(info, "[b]%s[/b]　%s" % [k.name, k.hint], 14, 560)
	v.btn(r, "担当を変える", func(): v.pick = dept; v.rebuild(), 160)

# 担当えらび：社員ごとに、その部での得意を出す
static func dept_pick(v, box: Control, dept: String) -> void:
	var s: Dictionary = G.state
	var lead := "担当の魔族の種族で、作れる形と きたえられるしかけが 決まります。レベルが上がると、たくさんのヴィータを こめられます（Lv1で10・Lv3で30・Lv5で120・Lv7で1000）。宝を作るほど、担当の腕が上がります。" if dept == "craft" else "担当の魔族の種族で、得意なことがちがいます。レベルと能力値が 高いほど、よく効きます。"
	v.text(box, lead + "ほかの役職から移すと、その役職は空きます。担当には毎月 月給を払います。")
	for p in s.people:
		var job = Core.assignment(s, p.id)
		var k: Dictionary = Core.deptSkill(dept, p.race)
		var detail: String = k.hint
		if dept == "craft":
			var shapes := "・".join(k.shapes.map(func(x): return Core.craftShapes[x].name))
			var forge: String = "・".join(k.forge.map(func(x): return Core.forgeParts[x].name))
			var soul_top = null
			for x in Core.CRAFT_SOUL_LEVELS:
				if x != "none" and p.level + Core.statBonus(p, "dex") >= Core.CRAFT_SOUL_LEVELS[x]:
					soul_top = x
			detail = "作れる形：%s　きたえる：%s　こめる量：%s" % [shapes, forge if forge != "" else "なし", "%sまで" % Core.craftSouls[soul_top].name if soul_top != null else "まだ こめられない"]
		var here: bool = job != null and job.role == dept and job.get("dungeon") == null
		var c: VBoxContainer = v.card(box)
		var r: HBoxContainer = v.hbox(c, 14)
		var info: VBoxContainer = v.vbox(r, 880, 2)
		v.small(info, "%s　%s Lv%s　%s" % [p.name, p.race, Core.js_str(p.level), stat_text(dept, p)], 16, UI.GOLD)
		v.small(info, "%s・月給%s魔貨・好き：%s%s" % [v.job_text(p), Core.js_str(p.wage), Core.likeName(p.likes), "・%s" % v.license_names(p) if p.licenses.size() else ""], 13, UI.MUTED)
		v.text(info, "[b]%s[/b]　%s" % [k.name, detail], 14, 880)
		var b: Button = v.btn(r, "担当中" if here else "ここから移す" if job != null else "担当にする", func(): v._assign_dept(p.id, dept), 170)
		b.disabled = here or v.locked()
	var foot: HBoxContainer = v.hbox(box, 8)
	v.btn(foot, "社員を雇う（社員の画面へ）", func(): v.open_admin.emit("people"), 280)
	if Core.deptHead(s, dept) != null:
		v.btn(foot, "もどる", func(): v.pick = ""; v.rebuild(), 140)

func _assign_dept(id, dept: String) -> void:
	_assign(id, dept)

static func pct(x: float) -> String:
	var n := G.js_round((x - 1) * 100)
	return "%s%d%%" % ["+" if n > 0 else "", n]

static func raid_chance(d: Dictionary) -> float:
	return G.raidChance(d)

# 部の見出し（アイコンつき）
func _dept_heading(box: VBoxContainer, k: String, name: String) -> void:
	var h := hbox(box, 8)
	UI.icon_rect(h, UI.ICON_DEPTS.get(k, ""), 32)
	heading(h, name, 20)

func _dept_card(box: VBoxContainer, k: String) -> void:
	_dept_heading(box, k, Core.DEPTS[k].name)
	if not G.deptOpen(k):
		hint(box, "まだ ありません。会社が育つと、ミルカが作ってくれます。")
		return
	text(box, DEPT_LEADS[k], 16, PANE_W)
	dept_head(self, box, k)
	_effects(box, k)
	if k == "craft":
		UI.primary(btn(box, "製作部を開く", func(): open_workshop.emit(), 260, 44)).disabled = Core.deptHead(G.state, "craft") == null
	elif k == "pr":
		UI.primary(btn(box, "宣伝部を開く（噂・調査）", func(): page = "pr"; rebuild(), 320, 44))

func _li(box: Control, items: Array) -> void:
	if items.size():
		text(box, "\n".join(items.map(func(t): return "・" + t)), 16, PANE_W)

func _effects(box: VBoxContainer, dept: String) -> void:
	var s: Dictionary = G.state
	var e: Dictionary = Core.deptEffect(s, dept)
	var head = Core.deptHead(s, dept)
	var milka := "相談役：秘書の%s（%s）。経理部に 魔商簿記を 持つ魔族を置くと、ヴィータが高く売れる" % [Core.SECRETARY.name, Core.LICENSES[Core.SECRETARY.license].name] if dept == "finance" else ""
	if head == null:
		if dept == "pr":
			hint(box, "担当がいなくても、噂を流す・街の 人の調査はできます。倒しすぎたときに 口コミを守るのは、担当の仕事です。", PANE_W)
		if milka != "":
			hint(box, milka, PANE_W)
		return
	match dept:
		"craft":
			var k: Dictionary = Core.craftSkill(head.race)
			var forge: String = "・".join(k.forge.map(func(x): return Core.forgeParts[x].name))
			_li(box, ["作れる形：%s" % "・".join(k.shapes.map(func(x): return Core.craftShapes[x].name)), "きたえる：%s" % (forge if forge != "" else "なし")])
		"pr":
			var items := ["毎月、公開中のダンジョンの知名度 +%s" % Core.js_str(e.auto)]
			if e.visitors != 1:
				items.append("来る冒険者 %s" % pct(e.visitors))
			if e.level:
				items.append("来る冒険者のLv +%s（ヴィータが多い）" % Core.js_str(e.level))
			if e.rumor != 1:
				items.append("「噂を流す」の効き目 ×%s" % Core.js_str(e.rumor))
			items.append("広報：倒しすぎて「こわいダンジョン」の口コミがつくとき、その数 −%d%%（%d%%まで）" % [G.js_round(e.guard * 100), G.js_round(Core.GUARD_MAX * 100)])
			_li(box, items)
		"finance":
			var month := G.vitaMonth()
			small(box, "来月のヴィータの値段%s" % ("" if e.foresight == "exact" else "（担当Lv3か魔商簿記で数字が分かる）"), 14, UI.GOLD)
			var r := row(box, 18)
			var now := G.vitaPrice(month) * 10
			var nxt := G.vitaPrice(month + 1) * 10
			var shown := "%.1f" % nxt if e.foresight == "exact" else "上がりそう" if nxt > now else "下がりそう" if nxt < now else "変わらない"
			var col := "#7fd38a" if nxt > now else "#ef7a6a" if nxt < now else "#efe4ff"
			text(r, "10ヴィータ [b]%.1f魔貨[/b] → [color=%s][b]%s[/b][/color]" % [now, col, shown], 15, 400)
			var items := []
			if e.upkeep != 1:
				items.append("ダンジョンの維持費 %s" % pct(e.upkeep))
			if e.drops != 1:
				items.append("落とし物 %s" % pct(e.drops))
			if e.soul != 1:
				items.append("ヴィータを売る値段 %s" % pct(e.soul))
			if e.get("books"):
				items.append("%sのおかげで、ヴィータが%d%%高く売れる%s" % [Core.LICENSES[["", "boki3", "boki2", "boki1"][e.books]].name, G.js_round(Core.BOOKS_SALE[e.books] * 100), "・維持費−5%" if e.books >= 3 else ""])
			_li(box, items)
			_rating_preview(box, int(e.get("books", 0)))
			hint(box, milka, PANE_W)
		"intel":
			small(box, "来月の予報%s" % ("" if e.forecast == "exact" else "（担当Lv3で数字が分かる）"), 14, UI.GOLD)
			var lines := []
			for d in s.dungeons:
				if not d.opened:
					continue
				var c := raid_chance(d)
				var shown := "%d%%" % G.js_round(c * 100) if e.forecast == "exact" else "低い" if c < 0.1 else "ふつう" if c < 0.3 else "高い"
				lines.append("%s：次の月 %s・警戒からの来やすさ [color=%s][b]%s[/b][/color]・来る冒険者 Lv%d" % [d.name, UI.icon_bb("ui_raid", 18) + "[color=#ef7a6a][b]討伐隊が来る（予告）[/b][/color]" if G.raidComing(d) else "討伐隊は来ない", "#ef7a6a" if c >= 0.3 else "#efe4ff", shown, G.adventurerLevel(d)])
			text(box, "\n".join(lines) if lines.size() else "公開中のダンジョンがありません", 16, PANE_W)
			_li(box, ["人間の警戒 毎月 %s" % pct(e.threat), _news_preview(e)])
		"monster":
			var items := ["やられた魔物を、手持ちから %d%% うめる" % G.js_round(e.refill * 100)]
			if e.buy != 1:
				items.append("魔物の仕入れ値 %s" % pct(e.buy))
			if e.power != 1:
				items.append("魔物の強さ %s" % pct(e.power))
			if e.loss != 1:
				items.append("やられる魔物 %s" % pct(e.loss))
			if e.get("keeper"):
				items.append("魔獣飼養管理士の資格で、補充と仕入れがさらによい")
			_li(box, items)
			hint(box, "うめるには、倉庫に同じ 魔物の手持ちが 要ります。")

func _news_preview(e: Dictionary) -> String:
	var out: Array = []
	for cur in ["vita", "gold"] if G.fxOpen() else ["vita"]:
		var nxt = Core.fxNews(cur, G.state.seed, G.vitaMonth() + 1)
		if nxt != null:
			out.append("%s「%s」" % [Core.FX_NAMES[cur], nxt.text] if e.forecast == "exact" else "%sの流れが変わりそう" % Core.FX_NAMES[cur])
	return "来月の相場のニュース：%s" % ("・".join(out) if out.size() else "まだ動きはなさそう")

# ===== 宣伝部：噂を流す・街の人の調査 =====
func _pr_page(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var e: Dictionary = Core.deptEffect(s, "pr")
	var r: Dictionary = Core.rumor
	var sv: Dictionary = Core.survey
	dept_head(self, box, "pr")
	var cols := hbox(box, 20)
	var left := vbox(cols, 540, 8)
	heading(left, "噂を流す")
	hint(left, "ダンジョンごとに月1回。知名度 +%d が、3か月かけて広がる（+%d → +%d → +%d）。続けると、重なって大きな波になる。" % ([G.js_round(r.gain * e.rumor)] + Core.buzzParts(r.gain * e.rumor)), 540)
	for d in s.dungeons:
		var done: bool = d.get("rumorMonth") == s.turn
		var full: bool = d.awareness >= 100
		var line := hbox(left, 8)
		var nm := vbox(line, 170, 0)
		small(nm, d.name, 15, UI.GOLD)
		small(nm, "公開中" if d.opened else "公開前", 12, UI.MUTED)
		var wave := BuzzChart.new()
		wave.dungeon = d
		wave.custom_minimum_size = Vector2(190, 96)
		line.add_child(wave)
		btn(line, "今月は流した" if done else "知れわたった" if full else "噂を流す %s魔貨" % Core.js_str(r.cost), func(): act(G.coreOp("spreadRumor", [d.id, G.state.turn])), 170, 36).disabled = done or full or locked() or s.maka < r.cost
	if not s.dungeons.size():
		hint(left, "ダンジョンがありません。")
	var right := vbox(cols, 540, 8)
	heading(right, "街の人の調査")
	var surveyed: bool = s.surveyMonth == s.turn
	UI.primary(btn(right, "今月は調査しました" if surveyed else "調査する %s魔貨" % Core.js_str(sv.cost), func(): act(G.coreOp("surveyTown", [G.state.turn])), 260, 42)).disabled = surveyed or locked() or s.maka < sv.cost
	if surveyed:
		var any := false
		for d in s.dungeons:
			if not d.opened:
				continue
			any = true
			var c := card(right, 540)
			small(c, d.name, 15, UI.GOLD)
			text(c, "\n".join(survey_voices(d).map(func(v): return UI.esc(v))), 14, 500)
		if not any:
			hint(right, "公開中のダンジョンが ありません。")
	else:
		hint(right, "街で冒険者や 人びとに 話を聞きます。先月 来た人の感想と、タイプごとの好みが 分かります。聞いて回るうちに、公開中のダンジョンの知名度も +%s。" % Core.js_str(sv.gain), 540)
	btn(box, "部署にもどる", func(): page = ""; rebuild(), 180)

static func survey_voices(d: Dictionary) -> Array:
	var s: Dictionary = G.state
	var tenth := G.js_round(d.awareness / 10.0)
	if not d.opened:
		return ["「%s？　まだ聞いたことないなあ」" % d.name]
	var voices: Array = ["「%s？　知らない人はいないよ」" % d.name if tenth >= 10 else "「%s？　ほとんど知られてないなあ」" % d.name if tenth <= 0 else "「%s？　%d割くらいの人が知ってるよ」" % [d.name, tenth]]
	var L: Dictionary = d.get("last", {})
	if not L.get("visitors", 0):
		voices.append("「行ったって人は、まだいないなあ」")
	else:
		var counts := {"satisfied": L.get("satisfied", 0), "pinch": L.get("pinch", 0), "stressed": L.get("stressed", 0), "bored": L.get("bored", 0), "defeated": L.get("souls", 0)}
		var top := "satisfied"
		for k in counts:
			if counts[k] > counts[top]:
				top = k
		voices.append({"satisfied": "「ちょうどいい手ごたえだったって！　また行きたいってさ」", "pinch": "「ぎりぎり帰れた、スリル満点だったって」", "stressed": "「暗くて こわくて、へとへとになったって……」", "bored": "「すぐ終わっちゃって、ものたりないってさ」", "defeated": "「帰ってこない人が多いって、こわい噂だよ……」"}[top])
		if L.get("taken") is float or L.get("taken") is int:
			if L.taken > 0:
				voices.append("「宝を持ち帰った人が、酒場で自慢してたよ」")
	var f := G.forecastBattle(d)
	var want := {"treasure": "宝探しの人「宝箱が もっと見たいな」", "fighter": "腕だめしの人「もっと魔物と戦いたい！」", "explorer": "探検ずきの人「行き止まりはいやだ。ぐるっと回れる道がいい」"}
	var pcts: Array = []
	for i in Sim.TYPE_IDS.size():
		var t: String = Sim.TYPE_IDS[i]
		var c: Dictionary = f.sim.byType[t]
		var n := 0.0
		for k in Sim.OUTCOMES:
			n += c[k]
		pcts.append({"t": t, "p": c.satisfied / n if n else 1.0, "i": i})
	pcts.sort_custom(func(a, b): return a.p < b.p if a.p != b.p else a.i < b.i)
	if pcts[0].p < 0.7:
		voices.append(want[pcts[0].t])
	if pcts[pcts.size() - 1].p >= 0.7:
		voices.append("%sの人には 人気みたい" % Sim.TYPES[pcts[pcts.size() - 1].t].name)
	var spot := {"deadEnd": "「行き止まりばっかりで、がっかりしたって」", "stressed": "「せまくて暗い道で、へとへとになったって」", "trap": "「ワナにひっかかって、ひどい目にあったって」", "defeated": "「魔物が強すぎて、仲間がたくさん倒れたって」", "bored": "「すぐ見終わっちゃって、ものたりないって」", "bossDown": "「ボスを倒した冒険者が、酒場で大いばりしてたよ」"}
	for issue in Sim.issues(f.sim, d.rooms, 4):
		if spot.has(issue.kind):
			voices.append(spot[issue.kind])
			break
	if s.talksSeen.has("rivalAppear") and L.get("visitors", 0) and Core.rivalLair(s, d) != null:
		voices.append("「%sのねぐらより、こっちのほうが楽しかったって」" % Core.RIVAL.name if Core.rivalFactor(s, d) > 1 else "「%sのねぐらのほうが、口コミいいみたいだよ」" % Core.RIVAL.name)
	return voices

# 決算発表会の格付けの見こみ：3級で格付け、2級で3つの点、1級で直し方までわかる
func _rating_preview(box: Control, level: int) -> void:
	var left := Core.monthsToClose(int(G.state.turn))
	small(box, "決算発表会まで：%s" % ("あと%dか月" % left if left else "今月の終わり"), 14, UI.GOLD)
	if level < 1:
		small(box, "担当が魔商簿記を持っていると、格付けの見こみが分かる", 14, UI.MUTED)
		return
	var r = Rating.rate(Core.interimReport(G.state, G.price_fn()))
	if r == null:
		small(box, "まだ、この期の売上がない", 14, UI.MUTED)
		return
	var line := "今決算をしたら [b][color=#f3dca0]%s[/color][/b]" % r.grade
	if level >= 2:
		for i in 3:
			line += "　%s %s" % [Rating.AXES[i].name, r.axes[i].mark]
	text(box, line, 16, PANE_W)
	if level >= 3:
		text(box, "ミルカ：%s" % UI.esc(Story.plain(str(Story.storyLines("ratingTip" + str(r.weak).capitalize())[0].text)).replace("\n", "")), 15, PANE_W)
