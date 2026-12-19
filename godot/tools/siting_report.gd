extends SceneTree
# 立地と客層の点検（ゲームの数字は変えない）。同じ作りの店（洞くつ・小・一本道のおてほん・宝は金貨3つ。魔物は倒れる人が1割前後になる数）を
# いろいろな場所に1つずつ建て、9か月 営業させて、4〜9か月目（はじめの月の Lv の上限がとれたあと）の客層と結果をくらべる。
# 外の土地も開いておく（地形と街の種類をふやすため）。乱数はゲームと同じなので、何度回しても同じ結果。
#   godot --headless --path . --script res://tools/siting_report.gd -- --seeds 6 --out ../tools/siting-report.md
const Core = preload("res://scripts/core/company_core.gd")
const G = preload("res://scripts/core/game_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const Story = preload("res://scripts/story/story.gd")

const MONTHS := 9
const MEASURE_FROM := 4
const MONSTERS := 8
const AIM := [0.06, 0.16]
const RESEARCH := 4

func _init() -> void:
	var args := {}
	var argv := OS.get_cmdline_user_args()
	for i in argv.size():
		if argv[i].begins_with("--"):
			args[argv[i].substr(2)] = argv[i + 1] if i + 1 < argv.size() and not argv[i + 1].begins_with("--") else "1"
	var seeds := int(args.get("seeds", "6"))
	var per_seed := int(args.get("sites", "40"))
	# --no-bias：街の種類による客層を切って測る（くらべる用）
	G.cityBiasOff = args.has("no-bias")
	var rows: Array = []
	var t0 := Time.get_ticks_msec()
	for seed in range(1, seeds + 1):
		var base: Dictionary = G.initialState(seed * 7919)
		G.state = base
		base.introSeen = true
		Core.openFrontier(base)
		G.saveReady = false
		var list := site_list(base, per_seed)
		for site in list:
			var r = run_site(base, site)
			if r != null:
				rows.append(r)
		printerr("seed %d: %d sites (%ds)" % [seed, list.size(), (Time.get_ticks_msec() - t0) / 1000])
	var text := report(rows, seeds)
	var out: String = args.get("out", "")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	print(text)
	quit()

# 建てる場所の候補：どの街のまわりにも、近い所から遠い所まで（道のりの5つの段階がそろうように）。60より近い候補は1つにする
func site_list(s: Dictionary, limit: int) -> Array:
	var out: Array = []
	var cities: Array = s.map.cities
	for ci in cities.size():
		var c: Dictionary = cities[ci]
		for rad in [110, 170, 240, 320, 420, 520]:
			for a in 6:
				var ang: float = (a + ci * 0.37 + rad * 0.01) / 6.0 * TAU
				var p := {"x": float(G.js_round(c.x + cos(ang) * rad)), "y": float(G.js_round(c.y + sin(ang) * rad))}
				if p.x < 60 or p.y < 60 or p.x > G.WORLD_W - 60 or p.y > G.WORLD_H - 60 or not G.isLand(p):
					continue
				if out.any(func(o): return G.distance(o, p) < 60) or cities.any(func(f): return G.distance(f, p) < 70):
					continue
				out.append(p)
	# 道のりの段階ごとに、同じくらいの数をとる（近い所ばかりにならないように）
	var by_grade := {}
	for p in out:
		var near = G.cityAccess(p.x, p.y)
		var g := G.siteGrade(near.d if near != null else null)
		if not by_grade.has(g):
			by_grade[g] = []
		by_grade[g].append(p)
	var pick: Array = []
	var each := int(ceil(limit / 5.0))
	for g in ["near", "watch", "good", "far", "none"]:
		var l: Array = by_grade.get(g, [])
		var step := maxf(1.0, float(l.size()) / each)
		var k := 0.0
		while int(k) < l.size() and pick.size() < limit + 5:
			pick.append(l[int(k)])
			k += step
	return pick

func run_site(base: Dictionary, p: Dictionary):
	var s: Dictionary = base.duplicate(true)
	s.map = base.map  # 地図は共有する（道の網を作り直さないため。地図は書きかえない）
	G.state = s
	G.lastSims = {}
	target = {}
	s.material = 99999
	s.maka = 99999
	s.build = {"type": "dungeon", "kind": "cave", "size": 1, "armed": true, "relocateId": null}
	G.buildAt(p)
	if s.dungeons.is_empty():
		return null
	var d: Dictionary = s.dungeons[0]
	# 魔物の種類の研究を4段まで（自動プレイの1年目と同じくらい）。強い魔物でないと、どこでも だれも倒れないため
	for i in 6:
		if int(s.research.monsterTypes) >= RESEARCH:
			break
		G.researchMonsters("type")
	G.coreOp("templateRooms", [d.id, "simple"])
	if not hire_boss(s, d):
		return null
	var near = G.cityAccess(d.x, d.y)
	var row := {"x": d.x, "y": d.y, "terrain": d.terrain, "dist": near.d if near != null else -1.0, "grade": G.siteGrade(near.d if near != null else null),
		"capital": near != null and Core.truthy(near.city.get("capital")), "kind": G.cityKind(near.city) if near != null else "none", "outer": not G.inHome(d), "pop": G.populationAt(d.x, d.y),
		"visitors": 0, "defeated": 0, "revenue": 0.0, "levels": [], "jobs": {}, "types": {}, "months": 0, "raids": 0, "rating": 0.0, "threat": 0.0}
	row.jobDead = {}
	for j in Sim.JOB_IDS:
		row.jobs[j] = 0
		row.jobDead[j] = 0
	for t in Sim.TYPE_IDS:
		row.types[t] = 0
	for m in range(1, MONTHS + 1):
		s.material = 99999
		s.maka = 99999
		refill(d)
		restock(s, d)
		talks(s)
		if not d.opened:
			G.openDungeon(d)
		G.lastSims = {}
		G.advanceMonth()
		if s.get("eventOpen") or G.pendingStoryEvent() != null:
			if not G.resolveStoryEvent(1):
				G.resolveStoryEvent(0)
			s.eventOpen = false
			G.advanceMonth()
		talks(s)
		G.finishSettlement()
		if s.settlement != null:
			G.autoSettle()
		if s.settlement != null:
			G.finishSettlement()
		if float(d.last.get("raidLoss", 0)) > 0:
			row.raids += 1
		if m < MEASURE_FROM:
			continue
		var sim = G.lastSims.get(str(d.id))
		if sim == null:
			continue
		row.months += 1
		row.visitors += int(sim.visitors)
		row.levels.append_array(sim.levels)
		for j in sim.byJob:
			for k in sim.byJob[j]:
				row.jobs[j] += int(sim.byJob[j][k])
				if k == "defeated":
					row.defeated += int(sim.byJob[j][k])
					row.jobDead[j] += int(sim.byJob[j][k])
		for t in sim.byType:
			for k in sim.byType[t]:
				row.types[t] += int(sim.byType[t][k])
		row.revenue += float(d.last.get("revenue", 0))
	row.rating = float(d.rating)
	row.threat = float(d.get("threat", 0))
	return row

# 出てくる会話を、自動プレイと同じように見たことにする（明かり・魔物の巣などのパーツが開く）
func talks(s: Dictionary) -> void:
	for i in 12:
		var t = Story.settlementTalk(s) if s.settlement != null else Story.pendingTalk(s)
		if t == null:
			return
		Story.finishTalk(s, t)

func hire_boss(s: Dictionary, d: Dictionary) -> bool:
	# 1か月目は応募者がいない（募集は次の月に来る）ので、はじめからいる社員（ポヨン）をボスにする
	for p in s.people:
		if Core.assignment(s, p.id) == null:
			Core.assign(s, p.id, d.id, "boss")
			if d.bossId != null:
				return true
	var pool := Core.candidatePool(s)
	for i in pool.size():
		var r = G.coreOp("hire", [i])
		if r.ok:
			Core.assign(s, r.person.id, d.id, "boss")
			return d.bossId != null
	return false

# 魔物は、いま買える中でいちばん強いもの。倒れる人の予想が AIM の はばに入るよう、毎月 数を2匹ずつ上げ下げする（自動プレイの奥引き込み型と同じ考え）
var target := {}
func restock(s: Dictionary, d: Dictionary) -> void:
	var ranks := G.monsterRanks()
	var key: String = ranks[0]
	for k in ranks:
		if G.monsterPower(k) > G.monsterPower(key):
			key = k
	var cap := G.dungeonCapacity(d)
	var t: int = int(target.get(str(d.id), MONSTERS))
	# 先月の数までうめてから予想を見て、はばに入るまで2匹ずつ足す・へらす（数回まで。へらすときは倉庫にもどす）
	for i in 12:
		var need := t - int(G.totalGarrison(d))
		if need > 0:
			var have := int(s.monsters.get(key, 0))
			if have < need:
				G.buyMonsters(key, need - have)
			G.deployMonsters(d, key, need)
		elif need < 0:
			var left := -need
			for k in d.garrison.keys():
				var n: int = mini(int(d.garrison[k]), left)
				if n > 0 and G.deployMonsters(d, k, n, true):
					left -= n
				if left <= 0:
					break
		var rate: float = float(G.forecastBattle(d).rate)
		if rate < AIM[0] and t < cap:
			t = mini(cap, t + 2)
		elif rate > AIM[1] and t > 2:
			t -= 2
		else:
			break
	target[str(d.id)] = t

func refill(d: Dictionary) -> void:
	var have := int(Core.chestGoods(d))
	if have < 3:
		G.coreOp("fillChest", [d.id, "coins", 3 - have])

# ===== 報告 =====
const JOB_NAMES := {"normal": "ノーマル", "warrior": "戦士", "mage": "魔法使い", "priest": "僧侶", "thief": "シーフ"}
const TYPE_NAMES := {"treasure": "宝好き", "fighter": "戦い好き", "explorer": "探検好き"}

static func pct(a: float, b: float) -> String:
	return "-" if b <= 0 else "%d%%" % int(round(a / b * 100.0))

func group_table(rows: Array, title: String, key: Callable, order: Array, names: Dictionary) -> String:
	var t := "### %s\n\n| %s | 店 | 来た人/月 | 平均Lv | ノーマル | 戦士 | 魔法使い | 僧侶 | シーフ | 倒れた割合 | 売上/月 | ★ | 討伐隊 |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|\n" % [title, title]
	for g in order:
		var rs: Array = rows.filter(func(r): return key.call(r) == g)
		if rs.is_empty():
			continue
		var months := 0
		var vis := 0
		var dead := 0
		var rev := 0.0
		var lv := 0.0
		var nlv := 0
		var jobs := {}
		var rating := 0.0
		var raids := 0
		for r in rs:
			months += int(r.months)
			vis += int(r.visitors)
			dead += int(r.defeated)
			rev += float(r.revenue)
			for x in r.levels:
				lv += float(x)
				nlv += 1
			for j in r.jobs:
				jobs[j] = jobs.get(j, 0) + int(r.jobs[j])
			rating += float(r.rating)
			raids += int(r.raids)
		var total := 0
		for j in jobs:
			total += int(jobs[j])
		t += "| %s | %d | %.1f | %.1f | %s | %s | %s | %s | %s | %s | %.0f | %.2f | %.2f |\n" % [names.get(g, str(g)), rs.size(), float(vis) / maxi(1, months), lv / maxi(1, nlv),
			pct(jobs.get("normal", 0), total), pct(jobs.get("warrior", 0), total), pct(jobs.get("mage", 0), total), pct(jobs.get("priest", 0), total), pct(jobs.get("thief", 0), total),
			pct(dead, vis), rev / maxi(1, months), rating / rs.size(), float(raids) / rs.size()]
	return t + "\n"

func report(rows: Array, seeds: int) -> String:
	var text := "# 立地と客層の点検（%s）\n\n" % ("街の種類の客層なし・くらべる用" if G.cityBiasOff else "いまのゲーム")
	text += "`godot/tools/siting_report.gd` で作った（ゲームの数字は変えていない）。近い街の種類（城下町・港町など）で職業の割合が変わる%s。種 %d つ・店 %d 軒。どの店も同じ作り（洞くつ・小・一本道のおてほん・宝は金貨3つ）。魔物は種類の研究を4段にして買える中でいちばん強いもので、倒れる人の予想が6〜16%%になるよう毎月 数を合わせる（はじめは%d匹）。%dか月 営業し、%d〜%dか月目をくらべた。外の土地も開いている。\n\n" % ["しくみを切って測った" if G.cityBiasOff else "しくみが入っている（倍率は game_core.gd の CITY_KINDS）", seeds, rows.size(), MONSTERS, MONTHS, MEASURE_FROM, MONTHS]
	text += "「討伐隊」は1軒あたり、討伐隊に攻められた月の数（%dか月のうち）。★は最後の月の評価。\n\n" % MONTHS
	text += group_table(rows, "街からの道のり", func(r): return r.grade, ["near", "watch", "good", "far", "none"], {"near": "145より近い", "watch": "145〜220", "good": "220〜340", "far": "340〜480", "none": "480より遠い"})
	text += group_table(rows, "地形", func(r): return r.terrain, G.TERRAIN.keys(), G.TERRAIN.keys().reduce(func(acc, k): acc[k] = G.TERRAIN[k].name; return acc, {}))
	text += group_table(rows, "近い街", func(r): return "capital" if r.capital else "town", ["capital", "town"], {"capital": "首都", "town": "ふつうの町"})
	text += group_table(rows, "近い街の種類", func(r): return r.kind, G.CITY_KINDS.keys() + ["none"], G.CITY_KINDS.keys().reduce(func(acc, k): acc[k] = G.CITY_KINDS[k].name; return acc, {"none": "道なし"}))
	text += group_table(rows, "人の多さ", func(r): return "high" if r.pop > 55 else "mid" if r.pop > 22 else "low", ["high", "mid", "low"], {"high": "多い", "mid": "ふつう", "low": "少ない"})
	text += group_table(rows, "土地", func(r): return "outer" if r.outer else "home", ["home", "outer"], {"home": "最初の土地", "outer": "外の土地"})
	# 職業ごとの倒れやすさ（どの店も同じ作りなので、職業の強さのちがいが出る）
	var jt := {}
	var jd := {}
	for r in rows:
		for j in r.jobs:
			jt[j] = jt.get(j, 0) + int(r.jobs[j])
			jd[j] = jd.get(j, 0) + int(r.jobDead[j])
	text += "### 職業ごとの倒れた割合（全部の店）\n\n" + " ・ ".join(Sim.JOB_IDS.map(func(j): return "%s %s（%d人）" % [JOB_NAMES[j], pct(jd.get(j, 0), jt.get(j, 0)), jt.get(j, 0)])) + "\n\n"
	# 好み（タイプ）の割合
	var types := {}
	var tt := 0
	for r in rows:
		for k in r.types:
			types[k] = types.get(k, 0) + int(r.types[k])
			tt += int(r.types[k])
	text += "### 冒険者の好み（全部の店）\n\n" + " ・ ".join(Sim.TYPE_IDS.map(func(k): return "%s %s" % [TYPE_NAMES[k], pct(types.get(k, 0), tt)])) + "\n"
	return text
