extends SceneTree
# 数か月かかる仕事（工事・研究・人）と、うわさの広がりのテスト。画面なし
#   godot --headless --path godot --script res://tests/works_test.gd
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Slack = preload("res://scripts/core/company_slack.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
var bad := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("だめ：", what)

# 帳簿：純資産（手元と建物）が、記帳した分とずれていないか
func equity() -> float:
	return Core.balanceSheet(G.state, G.price_fn()).equity

func month() -> void:
	G.advanceMonth()
	if G.state.get("eventOpen", false):
		G.resolveStoryEvent(1)
		G.advanceMonth()
	while G.state.settlement != null:
		if G.state.marketOpen:
			G.autoSettle()
		G.finishSettlement()

func fresh() -> Dictionary:
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	s.introSeen = true
	G.firstStore()
	s.maka = 3000
	s.material = 3000
	s.gold = 500
	s.vita = 500
	s.eventHistory = []
	return s

# 「おまかせ：足りない分だけ」は、ゴールドも 足りない分だけ かえる
func auto_checks() -> void:
	var s := fresh()
	s.tutorial.operated = true
	s.gold = 71
	s.vita = 0
	var one := G.goldFor(6)
	check(one > 0 and one < 71 and G.fxQuote("gold", "maka", one) >= 6 and (one == 1 or G.fxQuote("gold", "maka", one - 1) < 6), "6魔貨に いる分だけのゴールド（%d）" % one)
	check(G.goldFor(1000000) == 71, "足りないときは 全部")

func ops_checks() -> void:
	auto_checks()
	var s := fresh()
	var d: Dictionary = s.dungeons[0]
	G.researchMonsters("type")
	check(s.research.monsterTypes == 2 and s.works.study.now == null, "初めの3か月は、研究がすぐに終わる")
	s.turn = 5
	var had: int = s.material
	var worth := equity()
	var cost := G.monsterTypeResearchCost()
	G.researchMonsters("type")
	check(s.research.monsterTypes == 2 and s.material == had - cost and s.works.study.now.title == "新しい魔物", "4か月目からは、先にはらって2か月かかる")
	check(absf(worth - equity() - cost) < 0.01, "研究の費用は、始めた月に記帳")
	G.researchMonsters("type")
	check(s.works.study.next != null and s.material == had - cost, "うまっている列は、次の1つを予約（まだはらわない）")
	check(not G.startWork("research", ["level"]).ok, "予約は1つだけ")
	check(Core.workNow(s, "study").left == 2 and G.validCompany(s), "あと2か月（保存の形も正しい）")
	# 工事：宿・広げる。社員と資格
	s.people.append(Core.makePerson(s, {"name": "ゴブ", "race": "ゴブリン", "likes": "boss"}))
	var gen: Dictionary = s.people[-1]
	gen.licenses = ["architect", "architect1"]
	s.general = [gen.id]
	var size: int = d.size
	worth = equity()
	had = s.material
	var quote = Core.expansionQuote(d, size + 1, G.maxDungeonScale())
	check(G.coreOp("expand", [d.id, size + 1]).ok and d.size == size and s.material == had - quote, "広げる工事は、素材をはらって始まる（店はそのまま営業）")
	check(absf(worth - equity()) < 0.01 and Core.workAssets(s) == quote, "工事中の建物は、持ち物に数える（純資産はへらない）")
	check(G.coreOp("expand", [d.id, size + 2]).ok and s.works.build.next != null, "できたあとの、もう1段の広げを予約できる")
	G.cancelWork("build", true)
	check(s.works.build.next == null and s.material == had - quote, "予約はただでやめられる")
	s.build = {"type": "dungeon", "kind": "cave", "size": 1, "armed": true, "relocateId": null}
	var site = G.recommendedBuildSites()[0].pos
	for q in G.recommendedBuildSites():
		if G.distance(d, {"x": q.pos.x, "y": q.pos.y}) >= 60:
			site = q.pos
	G.buildAt({"x": site.x, "y": site.y})
	check(s.works.build.next != null and s.works.build.next.op == "buildAt" and not s.build.armed and s.dungeons.size() == 1 and Core.workSites(s).size() == 1, "2店目は、工事の列に予約される（%s）" % s.log[0])
	# 人：講習
	s.talksSeen.append_array(["generalDept", "general", "license", "tricks", "explore"])
	month()
	check(Core.workNow(s, "study").left == 1 and s.research.monsterTypes == 2, "1か月目は、まだできない")
	var res_cost := G.monsterTypeResearchCost()
	month()
	check(s.research.monsterTypes == 3 and s.works.study.now != null and s.works.study.next == null, "2か月目にできて、予約が始まる")
	check(d.size == size + 1 and s.works.build.now != null and s.works.build.now.op == "buildAt" and s.dungeons.size() == 1, "店が広がり、2店目の工事が始まる")
	check(s.works.news.size() == 2 and s.works.news.all(func(n): return n.ok) and G.monsterTypeResearchCost() != res_cost, "できた知らせが2つ")
	check(float(s.books.buildings.get(d.id, 0)) >= quote * 0.9, "できた分は、建物のねうちに入る")
	var blocked := {"x": s.works.build.now.args[0] + 10.0, "y": s.works.build.now.args[1]}
	var before: int = s.mines.size()
	s.build = {"type": "mine", "kind": "cave", "size": 1, "armed": true, "relocateId": null}
	G.buildAt(blocked)
	check(s.mines.size() == before, "工事中の場所のそばには、建てられない")
	s.build.armed = false
	month()
	month()
	check(s.dungeons.size() == 2 and not s.dungeons[1].opened and G.validCompany(s), "2か月で2店目ができる")
	# やめると、はらった分がもどる
	had = s.material
	worth = equity()
	check(G.startWork("research", ["level"]).ok or s.works.study.now != null, "研究を始める")
	G.cancelWork("study", false)
	check(s.works.study.now == null and G.validCompany(s), "進んでいる仕事をやめられる")
	# できる前に店がなくなったら、はらった分がもどる
	had = s.maka
	s.talksSeen.append("inn")
	d.opened = true
	check(G.coreOp("buildInn", [d.id]).ok and s.maka == had - Core.INN.cost and not d.inn.built, "宿は1か月かかる")
	d.inn.built = true  # べつの道で先にできていた
	var m0: float = s.maka
	G.worksMonth()
	check(s.maka == m0, "月が来るまでは動かない")
	s.turn += 1
	G.worksMonth()
	check(s.maka == m0 + Core.INN.cost and s.works.build.now == null and not s.works.news[-1].ok, "できなかった仕事は、はらった分がもどる（二重にはらわない）")

func money_checks() -> void:
	var s := fresh()
	s.turn = 6
	s.material = 5
	var r := G.startWork("research", ["type"])
	check(r.ok and s.works.study.now == null and s.works.study.next != null and s.material == 5, "素材が足りないときは「たまったら始める」予約になる")
	G.worksMonth()
	check(s.works.study.now == null and s.works.study.next != null, "たまるまで待つ")
	s.material = 900
	G.worksMonth()
	check(s.works.study.now != null and s.works.study.next == null and s.material < 900, "たまったら、月の初めに始まる")
	check(Core.workMonths(s, "buildCastle", []) == 3, "屋敷は3か月")
	s.castle = 1
	check(Core.workMonths(s, "buildCastle", []) == 4, "城は4か月")
	s.castle = 2
	check(Core.workMonths(s, "buildCastle", []) == 5, "魔王城は5か月")
	s.castle = 0
	for lane in Core.WORK_LANES:
		var ideas := G.workIdeas(lane)
		check(ideas.size() <= 3 and ideas.all(func(i): return i.title != "" and i.why != "" and i.months >= 1), "%sの候補は3つまで" % lane)
	check(s.works.study.next == null and s.research.monsterTypes == 1 and G.validCompany(s), "候補を見るだけでは、何も変わらない")

func people_checks() -> void:
	var s := fresh()
	s.turn = 6
	for t in Core.DEPT_IDS:
		s.talksSeen.append(Core.DEPTS[t].talk)
	s.talksSeen.append_array(["tricks", "explore", "generalDept", "licenses"])
	for r in ["ゴブリン", "魔女"]:
		s.people.append(Core.makePerson(s, {"name": r, "race": r, "likes": "boss"}))
	var p: Dictionary = s.people[-1]
	var q: Dictionary = s.people[-2]
	if not Core.licenseReady(s):
		for k in ["general", "generalOpen", "firstLicense"]:
			s.talksSeen.append(k)
	check(Core.licenseReady(s), "（試験を受けられる用意）")
	var had: float = s.maka
	check(G.coreOp("beginExam", [p.id, "trapper"]).ok and s.exam == null and s.maka == had - Core.LICENSES.trapper.fee, "講習は、受験料をはらって始まる（発表はまだ）")
	check(G.coreOp("startTrip", ["rock", [q.id]]).ok and s.trip == null and s.works.people.next.op == "startTrip", "講習のあいだは、探索は予約になる")
	month()
	check(s.exam != null and s.exam.person == p.id and s.maka <= had, "終わった月に、試験の発表")
	check(s.works.people.next != null, "発表がすむまで、次は始まらない")
	var out: Dictionary = G.coreOp("finishExam", [])
	check(out.ok and s.exam == null, "発表で決まる")
	month()
	check(s.trip != null and s.works.people.now == null and Core.workNow(s, "people").op == "startTrip" and G.validCompany(s), "次の月に、予約した探索へ出る")
	month()
	check(s.trip == null, "探索から帰る")
	# けがをすると、講習はお休み
	check(G.coreOp("beginExam", [q.id, "trapper"]).ok, "2人目の講習")
	q.injury = 5
	var end: int = s.works.people.now.end
	s.turn = end
	G.worksMonth()
	check(s.exam == null and s.works.people.now.end == end + 1, "けがの間は、講習がのびる")

func buzz_checks() -> void:
	var s := fresh()
	var d: Dictionary = s.dungeons[0]
	check(Core.buzzParts(20) == [5, 9, 6] and Core.buzzParts(1).reduce(func(a, b): return a + b) == 1 and Core.buzzParts(0) == [0, 0, 0], "うわさは3か月に分かれ、合計は同じ")
	d.awareness = 40
	Core.addBuzz(d, "rumor", 20)
	check(d.awareness == 45 and Core.buzzSum(Core.buzzAhead(d)[0]) == 9 and Core.buzzSum(Core.buzzAhead(d)[1]) == 6, "初めの月は+5。来月+9、再来月+6")
	Core.buzzSpread(d, Core.buzzDue(d))
	check(d.awareness == 54 and d.buzz.last == {"rumor": 9}, "次の月に+9")
	Core.addBuzz(d, "rumor", 20)
	check(Core.buzzSum(Core.buzzAhead(d)[0]) == 15, "続けると、波が重なる（6＋9）")
	Core.buzzSpread(d, Core.buzzDue(d))
	Core.buzzSpread(d, Core.buzzDue(d))
	check(d.awareness == 80 and d.buzz.waves.is_empty(), "3か月で、全部広まる")
	s.talksSeen.append(Core.DEPTS.pr.talk)
	d.awareness = 30
	check(G.coreOp("spreadRumor", [d.id, s.turn]).ok and d.awareness < 40 and G.validCompany(s), "噂を流しても、一度には広まらない")

func save_checks() -> void:
	var s := fresh()
	s.turn = 6
	G.startWork("research", ["type"])
	G.startWork("research", ["level"])
	Core.addBuzz(s.dungeons[0], "rumor", 20)
	check(G.validCompany(s), "進行中の仕事と、うわさの波がある保存")
	var raw := var_to_bytes({"version": Storage.VERSION, "state": s})
	var back = Storage.decode(raw, G.validCompany)
	check(back != null and back.state.works.study.now.title == s.works.study.now.title, "保存して読むと同じ")
	var keep: Dictionary = s.works.duplicate(true)
	for f in [func(w): w.erase("news"), func(w): w.study.now.op = "buildInn", func(w): w.study.now.end = 99, func(w): w.study.now.paid.maka = -1, func(w): w.study.next.args = ["x"], func(w): w.study.now.months = 9]:
		s.works = keep.duplicate(true)
		f.call(s.works)
		check(not G.validCompany(s), "おかしな仕事の保存はだめ")
	s.works = keep
	var d: Dictionary = s.dungeons[0]
	var buzz: Dictionary = d.buzz
	for w in [null, {"waves": []}, {"waves": [{"kind": "x", "left": [1]}], "last": {}}, {"waves": [{"kind": "rumor", "left": []}], "last": {}}]:
		d.buzz = w
		check(not G.validCompany(s), "おかしな うわさの保存はだめ")
	d.buzz = buzz
	var old: Dictionary = s.duplicate(true)
	old.erase("works")
	for x in old.dungeons:
		x.erase("buzz")
	var moved = Storage.decode(var_to_bytes({"version": 63, "state": old}), G.validCompany)
	check(moved != null and moved.state.works.build.now == null and moved.state.dungeons[0].buzz.waves.is_empty(), "version 63 のセーブは、仕事なしとして読める")

# 帳簿の「気になる行」：始まる・えらぶ・答え合わせ・ほうっておく（company_slack.gd）
func slack_checks() -> void:
	check(Slack.clear("gift", [60, 2, 180, 20, 14, 12, 9], [62, 2, 190, 20, 15, 12, 9]) and not Slack.clear("gift", [60, 2, 180, 20, 14, 12, 9], [62, 2, 190, 20, 40, 12, 9]) and not Slack.clear("spend", [5, 2, 180, 20, 14, 12, 9], [6, 2, 190, 20, 15, 12, 9]), "ふつうの月だけ、始まる")
	for how in ["fix", "keep", "leave"]:
		var s := fresh()
		s.turn = 12
		s.slack.next = 13
		var d: Dictionary = s.dungeons[0]
		var poyon: Dictionary = s.people.filter(func(p): return p.get("who", "") == "poyon")[0]
		if d.bossId != poyon.id:
			d.managerId = poyon.id
		var found := false
		for m in 40:
			s.maka = 5000
			d.opened = true
			d.awareness = 90
			d.chest.coins = 80
			d.garrison["slime:lv1"] = 30
			d.chest.potion = 20
			d.integrity = 3
			d.bossState.injury = 0
			month()
			check(Slack.valid(s), "%dか月目も 正しい状態" % s.turn)
			if Slack.ready(s) and s.slack.case.stage == "find" and not Slack.KINDS[s.slack.case.id].good:
				found = true
				break
			if Slack.ready(s):
				check(not G.chooseSlack("fix").ok and G.chooseSlack("ok").ok, "よい工夫は、聞くだけ")
		check(found, "社員の くせが 始まる（%s）" % how)
		if not found:
			return
		var c: Dictionary = s.slack.case
		check(d.slack.id == c.id and c.now[Slack.KINDS[c.id].row] != c.was[Slack.KINDS[c.id].row], "帳簿の行に 出る")
		check(Slack.profit(c.now) == roundf(d.last.profit), "7行の合計が、営業利益と同じ（%s・%s）" % [Slack.profit(c.now), d.last.profit])
		var moved = Storage.decode(Storage.encode(Storage.snapshot(s)), G.validCompany)
		check(moved != null and moved.state.slack == s.slack, "とちゅうで セーブしても のこる")
		var cost := Slack.fixCost(s)
		s.maka = cost - 1
		check(not G.chooseSlack("fix").ok, "お金が 足りないと、直せない")
		s.maka = 5000
		var worth := equity()
		check(G.chooseSlack(how).ok and s.maka == 5000 - (cost if how == "fix" else 0), "%s：お金" % how)
		check(absf(worth - equity() - (cost if how == "fix" else 0)) < 0.01, "%s：帳簿も 同じだけ動く" % how)
		check(not G.chooseSlack(how).ok, "2回は えらべない")
		check((d.slack.id == "") == (how != "leave") and (d.slack.keep != "") == (how == "keep"), "%s：続くか・生かすか" % how)
		if how == "keep":
			var k: Dictionary = Slack.KEEP[c.id]
			check(Slack.want(d) == k.want and Slack.cap(d) == k.cap and Slack.waste(s, d, 100.0)[c.id if c.id != "nap" else "gift"] == roundf(100 * k.cost), "生かした効き目")
		month()
		check(Slack.ready(s) and s.slack.case.stage == "result" and s.slack.case.how == how and G.chooseSlack("ok").ok and s.slack.case == null, "つぎの月に、答え合わせ（%s）" % how)
		if how == "fix":  # よい工夫は1年で終わり、そのダンジョンで また つぎが始まれる
			d.slack.merge({"who": "poyon", "id": "guard", "from": s.turn, "due": 0, "rate": 0.0}, true)
			Slack.plan(s)
			check(d.slack.id == "guard", "よい工夫が続く")
			s.turn += Slack.GOOD_FOR
			Slack.plan(s)
			check(d.slack.id == "", "よい工夫は、1年で終わる")
			s.turn -= Slack.GOOD_FOR
		if how == "leave":
			s.turn = d.slack.due
			check(Slack.due(s, d) and Slack.plan(s).is_empty(), "しばらくすると、また 話になる")
		if how == "keep":
			d.slack.by = "sora"
			Slack.plan(s)
			check(d.slack.keep == "", "その社員が いなくなると、生かした効き目も 終わる")
		var keep: Dictionary = d.slack.duplicate()
		for wrong in [{"id": "nazo", "who": "poyon"}, {"rate": 2.0}, {"who": "poyon", "id": ""}, {"keep": "guard", "by": "poyon"}]:
			d.slack.merge(wrong, true)
			check(not G.validCompany(s), "おかしな くせの保存はだめ（%s）" % [wrong])
			d.slack = keep.duplicate()

func _init() -> void:
	ops_checks()
	money_checks()
	people_checks()
	buzz_checks()
	save_checks()
	slack_checks()
	print("works_test：だめ %d件" % bad)
	quit(1 if bad else 0)
