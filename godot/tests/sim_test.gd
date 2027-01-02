extends SceneTree
# 冒険者のシミュレーションのたしかめ：
#   ・ボスの横をすり抜けて、ボスのうしろの宝箱だけ取って帰れない（ボスに勝った人のあとは取れる）
#   ・ボスの手前の宝箱はふつうに取れる
#   ・ボスのうしろの宝箱は、シミュレーションの課題「ボスが守っている宝箱」になる
#   ・次の階：階段でつながり、楽しくて元気な客だけが進む
#   ・ネームド冒険者：倒すとヴィータ・口コミが落ちてもう来ない、満足させると宣伝・なかよし度が上がる
#   ・はやり（兆し→噂→ブーム→終わり）：種と月で決まり、ねだんと来る人の倍率に上限・下限がある
#   ・外の土地：はじめは雲の下で建てられず、1か月の売上が届いて会話を見ると一度だけ開く
#   ・ボスの交代：けがのボスのかわりに非番の魔族・サブボス・臨時の代役が入る（1人が2店をかけもちしない）。討伐隊の予告は種と月で決まる
# godot --headless --path godot --script res://tests/sim_test.gd
const FirstTry = preload("res://scripts/core/first_try.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const Tricks = preload("res://scripts/core/tricks.gd")
const G = preload("res://scripts/core/game_core.gd")
const Story = preload("res://scripts/story/story.gd")
const PatrolCore = preload("res://scripts/patrol_core.gd")
const W := 50

var ok := 0
var bad := 0

func check(pass_: bool, what: String) -> void:
	if pass_:
		ok += 1
	else:
		bad += 1
		print("だめ：", what)

# 入口から東へ通路、その先に部屋（rows 行の高さ）。ボスは部屋の左から2列目のまん中。
func layout(room_rows: int, chest_behind: bool) -> Dictionary:
	var g := Core.emptyRooms()
	var y := 5
	g[y * W + 0] = "entrance"
	for x in range(1, 7):
		g[y * W + x] = "path"
	for yy in range(y - (room_rows - 1) / 2, y - (room_rows - 1) / 2 + room_rows):
		for x in range(7, 12):
			g[yy * W + x] = "path"
	g[y * W + 8] = "boss"
	g[y * W + (11 if chest_behind else 3)] = "treasure"
	for x in range(2, 7, 2):
		g[y * W + x] = "torch"
	return {"kind": "tower", "size": 1, "rooms": g, "entranceWide": true}

func run(d: Dictionary, boss_power: float, seed: String) -> Dictionary:
	var chest := {"coins": 20}
	return Sim.run({"rooms": d.rooms, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": 120, "level": 3, "monsterPower": 0, "bossPower": boss_power, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": seed, "dark": false, "mix": null})

func _init() -> void:
	for rows in [2, 3]:
		var d := layout(rows, true)
		var strong := run(d, 9999, "boss-wall-%d" % rows)
		check(not strong.bossDown, "強いボスはたおされない（部屋の高さ %d）" % rows)
		check(int(strong.treasureTaken) == 0, "ボスの後ろの宝箱は、ボスに勝たないと取れない（部屋の高さ %d・持ち帰り %s）" % [rows, str(strong.treasureTaken)])
		var chest_cell: int = d.rooms.find("treasure")
		var sneaked := 0
		for a in strong.adventurers:
			for st in a.steps:
				if st.cell == chest_cell:
					sneaked += 1
					break
		check(sneaked == 0, "ボスの後ろの宝箱のマスに、だれも行かない（部屋の高さ %d・%d人）" % [rows, sneaked])
		var issues := Sim.issues(strong, d.rooms)
		check(issues.any(func(it): return it.kind == "guarded" and it.cell == chest_cell), "課題に「ボスが守っている宝箱」が出る（部屋の高さ %d）" % rows)
		var weak := run(d, 0.01, "boss-weak-%d" % rows)
		check(weak.bossDown and int(weak.treasureTaken) > 0, "ボスがたおされたあとは、後ろの宝箱も取れる（部屋の高さ %d・たおされた %s・持ち帰り %s）" % [rows, str(weak.bossDown), str(weak.treasureTaken)])
	var front := run(layout(2, false), 9999, "boss-front")
	check(int(front.treasureTaken) > 0, "ボスの手前の宝箱は取れる（持ち帰り %s）" % str(front.treasureTaken))
	# 階段：通り道に置いても歩ける。2つめを置くと前の階段は床になる
	var sd := layout(2, false)
	below_checks()
	trend_checks()
	named_checks()
	patron_checks()
	review_checks()
	trap_rate_checks()
	trap_kind_checks()
	dig_checks()
	stall_checks()
	chest_checks()
	inn_checks()
	farm_checks()
	castle_checks()
	growth_checks()
	copycat_checks()
	race_checks()
	race_help_checks()
	city_name_checks()
	job_checks()
	frontier_checks()
	estimate_checks()
	siting_checks()
	city_kind_checks()
	recruit_checks()
	math_checks()
	stand_in_checks()
	rank_checks()
	dull_checks()
	vita_checks()
	path_checks()
	ghost_checks()
	cause_checks()
	home_checks()
	gimmick_checks()
	risk_checks()
	try_checks()
	wish_checks()
	party_checks()
	rumor_checks()
	way_checks()
	lost_checks()
	print("シミュレーションの確かめ：%d 通った、%d だめ" % [ok, bad])
	quit(1 if bad > 0 else 0)

# はやり（流行り）と 魔導掲示板
func trend_checks() -> void:
	check(Core.trend(7, Core.TREND_FROM - 1).is_empty(), "はやりは%dか月目から" % Core.TREND_FROM)
	var phases: Array = []
	for m in range(Core.TREND_FROM, Core.TREND_FROM + 6):
		var t := Core.trend(7, m)
		phases.append("calm" if t.is_empty() else t.phase)
	check(phases == ["sign", "rumor", "boom", "boom", "end", "calm"], "兆し→噂→ブーム→ブーム→終わり→しずか の順（%s）" % [phases])
	check(Core.trend(7, 9).hash() == Core.trend(7, 9).hash(), "同じ種と月なら同じはやり")
	var targets := {}
	var kinds := {}
	for seed in range(1, 60):
		for m in range(Core.TREND_FROM, 40):
			var t := Core.trend(seed, m)
			if t.is_empty():
				continue
			kinds[t.kind] = true
			check(t.price >= 0.7 and t.price <= 1.45 and t.visit >= 0.85 and t.visit <= 1.35, "倍率は上限・下限の中")
			if t.cycle == 0 and t.kind == "monster":
				targets[t.target] = true
			if t.kind == "monster":
				check(t.target == Core.trend(seed, t.start).target, "1めぐりのあいだ、はやりの魔物は変わらない")
	check(kinds.has("monster") and kinds.has("dungeon"), "魔物のはやりと、作り方のはやりがある")
	check(targets.keys().all(func(k): return Core.MARKET_KINDS.find(k) < 3), "初めのはやりは安い魔物（%s）" % [targets.keys()])
	# ブームの魔物は高く、終わると安い
	var boom_seed := -1
	for seed in range(1, 200):
		var t := Core.trend(seed, Core.TREND_FROM + 2)
		if t.get("kind") == "monster":
			boom_seed = seed
			break
	var bt := Core.trend(boom_seed, Core.TREND_FROM + 2)
	check(Core.trendPrice(boom_seed, Core.TREND_FROM + 2, bt.target) == 1.45 and Core.trendPrice(boom_seed, Core.TREND_FROM + 4, bt.target) == 0.7, "ブームで仕入れ値×1.45、終わると×0.7")
	var other: String = "gargoyle" if bt.target != "gargoyle" else "slime"
	check(Core.trendPrice(boom_seed, Core.TREND_FROM + 2, other) == 1.0, "はやっていない魔物の仕入れ値は変わらない")
	# 来る人：はやりの魔物を置いている店だけ
	var s := {"seed": boom_seed, "turn": Core.TREND_FROM + 2, "depts": {}, "people": []}
	var with_m := {"kind": "cave", "garrison": {"%s:lv1" % bt.target: 3}}
	var without := {"kind": "cave", "garrison": {"%s:lv1" % other: 3}}
	check(Core.trendVisit(s, with_m) == 1.35 and Core.trendVisit(s, without) == 1.0, "ブームの魔物を置いた店だけ 来る人×1.35")
	# 兆しは、宣伝部の担当がいないと見えない
	s.turn = Core.TREND_FROM
	check(Core.trendKnown(s).now.is_empty() and Core.trendKnown(s).hidden, "兆しは、宣伝部がいないと気づけない")
	s.people = [{"id": "p1"}]
	s.depts = {"pr": "p1", "intel": "p1"}
	var k := Core.trendKnown(s)
	check(k.now.get("phase") == "sign" and k.next.get("phase") == "rumor", "宣伝部がいると兆しに、調査部がいると来月に気づける")
	# 投稿：はやりの投稿は段階ごとに増える
	var count := func(m): return Core.snsPosts(boom_seed, m).filter(func(p): return p.trend).size()
	check(count.call(Core.TREND_FROM) == 1 and count.call(Core.TREND_FROM + 2) == 6 and count.call(Core.TREND_FROM + 5) == 0, "はやりの投稿は 兆し1・ブーム6・しずか0")
	check(Core.snsPosts(boom_seed, 9) == Core.snsPosts(boom_seed, 9), "同じ月の投稿はいつも同じ")

# ネームド冒険者
# ワナの作動率：毎回（1）は今までと同じ結果。低くすると、ワナと落とし穴でけがをする人がへる
func trap_hits(sim: Dictionary) -> int:
	var n := 0
	for a in sim.adventurers:
		for st in a.steps:
			if st.event == "trap" or st.event == "pit" or (st.event == "fall" and (st.get("opponent") == "trap" or st.get("opponent") == "pit")):
				n += 1
	return n

func trap_rate_checks() -> void:
	var g := Core.simpleRooms()
	for x in [2, 3, 4]:
		g[9 * Core.GRID_W + x] = "trap"
	for x in [9, 10]:
		g[9 * Core.GRID_W + x] = "pit"
	var d := {"kind": "tower", "size": 1, "rooms": g, "entranceWide": true, "trapRate": Core.emptyTrapRate()}
	var chest := {"coins": 20}
	var base := {"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": 80, "level": 3, "monsterPower": 0, "bossPower": 50, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "trap-rate", "dark": false, "mix": null}
	var plain := Sim.run(base.duplicate(true))
	var every := base.duplicate(true)
	every.trapRate = {"trap": 1.0, "pit": 1.0}
	var same := Sim.run(every)
	check(trap_hits(plain) == trap_hits(same) and plain.counts == same.counts, "作動率が毎回なら、今までと同じ結果")
	var rare := base.duplicate(true)
	rare.trapRate = {"trap": 0.2, "pit": 0.2}
	var low := Sim.run(rare)
	check(trap_hits(plain) > 0 and trap_hits(low) < trap_hits(plain) * 0.5, "5回に1回にすると、ワナでけがをする人が減る（%d → %d）" % [trap_hits(plain), trap_hits(low)])
	var danger_all: int = Core.roomDanger(d).score
	d.trapRate = {"trap": 5, "pit": 5}
	check(Core.roomDanger(d).score < danger_all, "作動率を下げると、難しさの点も減る")
	check(Core.validTrapRate({"trap": 1, "pit": 5}) and not Core.validTrapRate({"trap": 4, "pit": 1}) and not Core.validTrapRate({"trap": 1}), "作動率は 毎回・1/2・1/3・1/5 だけ")
	check(Core.trapRateText(1) == "毎回" and Core.trapRateText(5) == "5回に1回", "作動率の言い方")

# 評価：直近50人の口コミ（★1〜5）の平均。倒しすぎは「こわい店」の★1、広報でへる
func review_checks() -> void:
	check(Core.reviewAverage([]) == Core.REVIEW_START, "口コミがなければ 初めの評価")
	var all_happy := Core.monthReviews({"satisfied": 10, "pinch": 0, "bored": 0, "stressed": 0, "defeated": 0}, 0, 0.0, "d1", 5)
	check(all_happy.size() == 10 and Core.reviewAverage(all_happy) == 5.0, "みんな満足なら★5")
	var mixed := Core.monthReviews({"satisfied": 2, "pinch": 2, "bored": 2, "stressed": 2, "defeated": 0}, 0, 0.0, "d1", 5)
	check(Core.reviewAverage(mixed) == 3.2, "帰り方ごとの★の平均（%s）" % Core.reviewAverage(mixed))
	var treasure := Core.monthReviews({"satisfied": 0, "pinch": 0, "bored": 2, "stressed": 0, "defeated": 0}, 1, 0.0, "d1", 5)
	check(treasure.has(2.6 + Core.REVIEW_TREASURE) and treasure.has(2.6), "宝を持ち帰った人は★+0.5")
	var harsh := Core.monthReviews({"satisfied": 2, "pinch": 0, "bored": 0, "stressed": 0, "defeated": 8}, 0, 0.0, "d1", 5)
	check(harsh.size() == 2 + 6 and harsh.count(Core.REVIEW_SCARY) == 6, "倒しすぎた分は「こわい店」の★1（%s）" % [harsh])
	var guarded := Core.monthReviews({"satisfied": 2, "pinch": 0, "bored": 0, "stressed": 0, "defeated": 8}, 0, Core.GUARD_MAX, "d1", 5)
	check(guarded.count(Core.REVIEW_SCARY) < harsh.count(Core.REVIEW_SCARY), "宣伝部の広報で「こわい」口コミが減る")
	var ok := Core.monthReviews({"satisfied": 8, "pinch": 0, "bored": 0, "stressed": 0, "defeated": 2}, 0, 0.0, "d1", 5)
	check(not ok.has(Core.REVIEW_SCARY), "倒すのが2割くらいなら「こわい」口コミはつかない")
	# 落とし物：ピンチで逃げた人は多く落とす。口コミの広がりは倒れる割合で変わる（1割前後がいちばん）
	check(Core.escapeDrops({"pinch": 2}, 6) > Core.escapeDrops({"satisfied": 2}, 6), "ピンチで逃げた人は、満足して帰った人より多く落とす")
	check(Core.thrillKind(0.0) == "dull" and Core.thrillKind(0.1) == "thrill" and Core.thrillKind(0.3) == "usual" and Core.thrillKind(0.6) == "scary", "倒れる割合で口コミの広がりが変わる")
	var d := {"rating": Core.REVIEW_START, "scores": []}
	for m in 6:
		Core.addReviews(d, Core.monthReviews({"satisfied": 20, "pinch": 0, "bored": 0, "stressed": 0, "defeated": 0}, 0, 0.0, "d1", m))
	check(d.scores.size() == Core.REVIEW_MAX and d.rating == 5.0, "口コミは直近%d人ぶんだけ" % Core.REVIEW_MAX)
	Core.addReviews(d, Core.monthReviews({"satisfied": 0, "pinch": 0, "bored": 0, "stressed": 25, "defeated": 0}, 0, 0.0, "d1", 9))
	check(d.rating == 3.0, "新しい口コミが半分になると、評価も半分ぶん変わる（%s）" % d.rating)
	check(Core.reviewPreview(d, [1.0]) <= d.rating and d.scores.size() == Core.REVIEW_MAX, "予想は口コミを足さない")

func named_checks() -> void:
	var s := {"seed": 3, "turn": Core.NAMED_FROM - 1, "dungeons": [{"id": "d1", "kind": "cave", "opened": true, "awareness": 50.0, "rating": Core.REVIEW_START, "scores": []}], "named": Core.emptyNamed(), "vita": 0}
	Core.planNamed(s)
	check(s.named.plan == null, "%dか月目より前は来ない" % Core.NAMED_FROM)
	var planned := 0
	for m in range(Core.NAMED_FROM, Core.NAMED_FROM + 40):
		s.turn = m
		Core.planNamed(s)
		if s.named.plan != null:
			planned += 1
			var n = Core.namedInfo(s.named.plan.id)
			check(n.level <= 3 + m / 2, "強すぎるネームドは早く来ない")
	check(planned > 8 and planned < 32, "ときどき来る（40か月で%d回）" % planned)
	s.dungeons[0].opened = false
	s.turn = 20
	for m in range(20, 40):
		s.turn = m
		Core.planNamed(s)
		check(s.named.plan == null, "公開した店がなければ来ない")
	s.dungeons[0].opened = true
	var d: Dictionary = s.dungeons[0]
	var fx := Core.applyNamed(s, d, "pico", "satisfied")
	check(fx.awareness > 0 and fx.rating > 0 and d.awareness > 50 and Core.namedMet(s, "pico").friend == 1, "満足して帰ると宣伝してくれて、なかよし度が上がる")
	var before := int(s.vita)
	fx = Core.applyNamed(s, d, "pico", "defeated")
	var after := int(s.vita)
	check(after == before + int(Core.namedInfo("pico").vita) and after > before and fx.awareness < 0 and Core.namedMet(s, "pico").gone, "倒すとヴィータがまとめて入り、口コミが落ち、もう来ない")
	for i in 30:
		Core.applyNamed(s, d, "gald", "defeated")
		Core.applyNamed(s, d, "lulu", "satisfied")
	check(d.rating >= 1 and d.rating <= 5 and d.awareness >= 0 and d.awareness <= 100, "人気と知名度は はばの中")
	check(Core.namedMet(s, "lulu").friend == Core.NAMED_FRIEND.size() - 1, "なかよし度は大ファンで止まる")
	for m in range(Core.NAMED_FROM, 80):
		s.turn = m
		Core.planNamed(s)
		if s.named.plan != null:
			check(not Core.namedMet(s, s.named.plan.id).gone, "倒したネームドはもう来ない")
	# あとつぎ：親が倒れて伝説になったあとにだけ来る（ピコ・ガルドは倒した、バルクは元気）
	var heirs := {}
	for m in range(Core.NAMED_FROM, 200):
		s.turn = m
		Core.planNamed(s)
		if s.named.plan != null and Core.namedInfo(s.named.plan.id).has("heirOf"):
			heirs[s.named.plan.id] = true
	check(heirs.has("miko") and heirs.has("sera") and not heirs.has("ganto"), "あとつぎは親が倒れたあとだけ来る（%s）" % str(heirs.keys()))
	check(Core.namedHeir("pico").id == "miko" and Core.namedHeir("lulu") == null, "あとつぎを引ける")
	for n in Core.NAMED:
		if n.has("heirOf"):
			check(Core.namedInfo(n.heirOf) != null and n.level >= Core.namedInfo(n.heirOf).level, "%sの親がいて、親より弱くない" % n.name)
	# 黒字でも現金がない：来月の支払いのめやすは、公開中の店の先月の維持費・給料と部署の給料
	var fc := {"dungeons": [{"opened": true, "integrity": 3, "last": {"upkeep": 12.0}}, {"opened": false, "integrity": 3, "last": {"upkeep": 10.0}}, {"opened": true, "integrity": 0, "last": {"upkeep": 99.0}}], "depts": Core.emptyDepts(), "people": [], "general": []}
	check(Core.fixedCosts(fc) == 22.0, "来月の支払いのめやすは、公開前もふくめた店の維持費・給料（こわれた店はのぞく）（%s）" % Core.fixedCosts(fc))
	# 街の店：開くのにお金・落とし物は棚へ・毎月すこしずつ高く売れる・売れすぎると目立つ・売れ残りは宝箱へ
	var ts := {"maka": 50.0, "settlement": null, "outcome": "", "townShop": Core.emptyTownShop(), "gold": 0, "dungeons": [{"id": "d1", "name": "t", "opened": true, "threat": 10.0, "dropPolicy": "shop", "chest": Core.emptyChest()}]}
	var du := Core.useDrops(ts.dungeons[0], 20.5, ts.townShop)
	check(du.cash == 20.5 and ts.townShop.stock == 0, "街の店を開く前は、落とし物は現金のまま")
	check(Core.openTownShop(ts).ok and ts.maka == 50.0 - Core.TOWN_SHOP.cost and ts.townShop.built and not Core.openTownShop(ts).ok, "街の店を開く（1回だけ）")
	du = Core.useDrops(ts.dungeons[0], 20.5, ts.townShop)
	check(du.cash == 0.5 and du.goods == 20 and ts.townShop.stock == 20 and Core.dropCash(ts.dungeons[0], 20.5) == 0.0, "落とし物は棚へ（はんぱは現金）")
	var sm := Core.townShopMonth(ts)
	check(ts.townShop.lastSold == 10 and ts.townShop.stock == 10 and sm.gold == int(Core.js_round(10 * Core.TOWN_SHOP.markup)) and ts.gold == sm.gold and ts.maka == 10.0 and sm.gain == sm.gold - 10 and sm.heat == 0.0, "棚の半分が%s倍で売れて、ゴールドで入る（%sゴールド）" % [Core.TOWN_SHOP.markup, sm.gold])
	# ゴールドのレートは波で動く
	var lo := 9.0
	var hi := 0.0
	var over := false
	for seed in 20:
		for m in range(1, 40):
			var r: float = Core.goldRate(seed, m)
			lo = minf(lo, r)
			hi = maxf(hi, r)
			if absf(Core.fxLevel("gold", seed, m + 1) / Core.fxLevel("gold", seed, m) - 1) > 0.25:
				over = true
	check(lo >= 0.7 and hi <= 1.4 and hi - lo > 0.4, "ゴールドのレートは0.7〜1.4で上がり下がりする（%s〜%s）" % [lo, hi])
	check(not over, "1か月で急に とびはねない（波に乗れる）")
	ts.townShop.stock = 1000
	sm = Core.townShopMonth(ts)
	check(ts.townShop.lastSold == Core.TOWN_SHOP.cap and sm.heat > 0 and ts.dungeons[0].threat == 10.0 + sm.heat, "売れすぎると目立って警戒が上がる（+%s）" % sm.heat)
	var st0: int = ts.townShop.stock
	check(Core.shopToChest(ts, "d1").ok and ts.townShop.stock < st0 and ts.townShop.stock < Core.chestItems.coins.cost and int(ts.dungeons[0].chest.potion) > 0, "売れ残りは宝箱へ（はんぱは棚に残る）")
	ts.townShop.stock = 60000
	ts.dungeons[0].chest.potion = 9998
	ts.dungeons[0].chest.coins = 9990
	Core.shopToChest(ts, "d1")
	check(int(ts.dungeons[0].chest.potion) <= 9999 and int(ts.dungeons[0].chest.coins) <= 9999 and ts.townShop.stock > 50000, "宝箱は9999個まで（入らない分は棚に残る）")
	var full_d := {"dropPolicy": "chest", "chest": {"potion": 9999, "coins": 9999}}
	check(Core.useDrops(full_d, 50.0).cash == 50.0 and full_d.chest.potion == 9999, "宝箱がいっぱいなら、落とし物は現金のまま")
	var bs_shop := {"soulLots": [], "monsters": {}, "dungeons": [], "material": 0, "maka": 0, "debt": 0, "gold": 12, "townShop": {"built": true, "stock": 7, "lastSold": 0}}
	var bs := Core.balanceSheet(bs_shop, func(_k): return 0.0)
	check(bs.chest == 7.0 and bs.gold == 12.0 and bs.assets == 19.0, "棚の回収品は商品、ゴールドは1ゴールド＝1魔貨の外貨")
	# お忍び：月に1回・お金がいる・兆しと来月の見通しがわかる。見つかると公開中の店の警戒が上がる
	var co := {"seed": 5, "turn": 3, "maka": 20.0, "incognitoMonth": 0, "settlement": null, "outcome": "", "talksSeen": [], "depts": Core.emptyDepts(), "people": [], "dungeons": [{"id": "d1", "opened": true, "threat": 10.0}, {"id": "d2", "opened": false, "threat": 10.0}]}
	check(not Core.trendKnown(co).sneak, "出かけていない月は、お忍びの見通しはない")
	var found_month := -1
	var safe_month := -1
	for t in range(1, 60):
		if Core.incognitoFound(co, t):
			found_month = t if found_month < 0 else found_month
		elif safe_month < 0:
			safe_month = t
	check(found_month > 0 and safe_month > 0, "見つかる月も、見つからない月もある")
	co.turn = safe_month
	var r: Dictionary = Core.goIncognito(co, co.turn)
	check(r.ok and co.maka == 20.0 - Core.INCOGNITO.cost and co.incognitoMonth == co.turn and co.dungeons[0].threat == 10.0, "見つからなければ警戒は そのまま")
	check(Core.trendKnown(co).sneak, "お忍びの月は、兆しと来月の見通しが分かる")
	check(not Core.goIncognito(co, co.turn).ok, "同じ月に2回は行けない")
	co.turn = found_month
	co.maka = 3.0
	check(not Core.goIncognito(co, co.turn).ok and co.maka == 3.0, "お金が足りないと行けない")
	co.maka = 20.0
	r = Core.goIncognito(co, co.turn)
	check(r.ok and co.dungeons[0].threat == 10.0 + Core.INCOGNITO.threat and co.dungeons[1].threat == 10.0, "見つかると公開中の店だけ警戒が上がる")

# 掘るお金：壁を1マス掘ると DIG_COST 魔貨。床の上に置くのはただ。お金がないと掘れない。元にもどすと返る
func dig_checks() -> void:
	var dd := {"id": "g1", "name": "テスト", "kind": "cave", "size": 1, "rooms": Core.emptyRooms(), "rocks": []}
	var co := {"dungeons": [dd], "material": 99, "maka": 3, "talksSeen": [], "remodeled": false, "unlocks": {"start": 1}, "settlement": null, "outcome": ""}
	var a := Core.placeRoom(co, "g1", 5 * Core.GRID_W + 5, "path")
	check(bool(a.ok) and co.maka == 3 - Core.DIG_COST and int(a.dig) == Core.DIG_COST, "壁を掘ると%d魔貨（残 %s）" % [Core.DIG_COST, str(co.maka)])
	var b := Core.placeRoom(co, "g1", 5 * Core.GRID_W + 5, "treasure")
	check(bool(b.ok) and co.maka == 3 - Core.DIG_COST and int(b.dig) == 0, "掘った床の上に置くのに魔貨はいらない")
	# 「動かす」：置いた物を、ただで べつの床へ。壁・置いた物の上・入口は だめ
	var at := 5 * Core.GRID_W + 5
	co.maka = 9
	Core.placeRoom(co, "g1", at + 1, "path")
	var money: float = co.maka
	check(Core.moveRoom(co, "g1", at, at + 1).ok and dd.rooms[at] == "path" and dd.rooms[at + 1] == "treasure" and co.maka == money and co.material == 99, "宝箱を、となりの床へ ただで動かせる")
	check(not Core.moveRoom(co, "g1", at + 1, at + 2).ok and not Core.moveRoom(co, "g1", at, at + 1).ok and dd.rooms[at + 1] == "treasure", "土の中へは動かせない。床だけの所は持ち上げられない")
	dd.rooms[at] = "trap"
	dd.trapKinds = {str(at): "weight"}
	dd.rooms[at + 1] = "path"
	check(Core.moveRoom(co, "g1", at, at + 1).ok and Core.trapKindAt(dd, at + 1) == "weight" and Core.trapKindsOf(dd).size() == 1, "ワナは、種類も いっしょに動く")
	dd.trapKinds = {}
	dd.rooms[at] = "treasure"
	dd.rooms[at + 1] = ""
	co.maka = 3 - Core.DIG_COST
	var before: Array = dd.rooms.duplicate()
	co.maka = 0
	var c := Core.placeRoom(co, "g1", 5 * Core.GRID_W + 6, "path")
	check(not bool(c.ok) and dd.rooms[5 * Core.GRID_W + 6] == "", "お金がないと掘れない")
	co.maka = 5
	Core.placeRoom(co, "g1", 5 * Core.GRID_W + 6, "path")
	Core.placeRoom(co, "g1", 5 * Core.GRID_W + 7, "path")
	check(not bool(Core.undoRooms(co, "g1", before, 0, 3).ok), "掘ったより多いお金はもどせない")
	var u := Core.undoRooms(co, "g1", before, 0, 2)
	check(bool(u.ok) and co.maka == 5 and dd.rooms == before, "元にもどすと掘ったお金がもどる（%s）" % u.message)
	check(Core.digCount(Core.emptyRooms(), Core.simpleRooms()) == Core.simpleRooms().filter(func(v): return v != "").size(), "おてほんの掘るマスの数")
	co.maka = 1
	check(not bool(Core.templateRooms(co, "g1", "simple").ok), "お金が足りないと、おてほんは使えない")

# 売店（ユーザー指示 2026-12-23）：弱った人ほど高くても買う・店番と仕入れ・泉があると売れない・巣のそばは売れない
func stall_run(cells: Array, stall: Dictionary, seed := "stall") -> Dictionary:
	var g: Array = preload("res://tools/layout_compare.gd").layouts(1000)["奥引き込み"].duplicate()
	for e in [[6, 5, "trap"], [6, 13, "trap"], [7, 13, "trap"]] + cells:
		g[e[1] * Core.GRID_W + e[0]] = e[2]
	var ch := {"coins": 8, "potion": 4, "sword": 3}
	return Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 150, "level": 4, "monsterPower": 30.0, "monsterCount": 24, "bossPower": 5.0,
		"chest": ch, "items": Core.chestItemsFor(ch), "forge": {}, "seed": seed, "dark": false, "mix": null, "stall": stall})

func stall_checks() -> void:
	var at := [[8, 13, "stall"]]
	var fair := stall_run(at, {"price": 1.0, "stock": 999, "skill": 1.0})
	var usual := stall_run(at, {"price": 3.0, "stock": 999, "skill": 1.0})
	var rip := stall_run(at, {"price": 6.0, "stock": 999, "skill": 1.0})
	check(fair.stall.sold > usual.stall.sold and usual.stall.sold > rip.stall.sold and rip.stall.sold > 0, "高いほど売れる数は減るが、ボッタクリでも弱った人は買う（%d・%d・%d）" % [fair.stall.sold, usual.stall.sold, rip.stall.sold])
	var hp_at := func(res: Dictionary) -> float:  # 買ったときの体力の割合の平均
		var sum := 0.0
		var n := 0
		for a in res.adventurers:
			for k in range(1, a.steps.size()):
				if a.steps[k].event in ["buy", "gouged"]:
					sum += float(a.steps[k].hp) / a.hpMax - Sim.STALL_HEAL
					n += 1
		return sum / maxi(1, n)
	check(hp_at.call(rip) < hp_at.call(fair), "ボッタクリで買うのは、もっと弱った人（体力 %.2f＜%.2f）" % [hp_at.call(rip), hp_at.call(fair)])
	check(rip.stall.gouged > 0 and rip.stall.kind == 0 and fair.stall.kind > 0 and fair.stall.gouged == 0, "ボッタクリはいやがられ、良心的な店は喜ばれる")
	check(stall_run(at, {}).stall.sold == 0, "店番がいなければ売れない")
	var few := stall_run(at, {"price": 1.0, "stock": 5, "skill": 1.0})
	check(few.stall.sold == 5 and few.stall.soldOut > 0, "仕入れた数より多くは売れない")
	# 1回だけだと たまたまの差にうもれるので、8回の合計でくらべる
	var sold := [0, 0]
	for k in 8:
		for q in 2:
			sold[q] += int(stall_run(at, {"price": 3.0, "stock": 999, "skill": [1.0, 1.4][q]}, "stall%d" % k).stall.sold)
	check(sold[1] > sold[0], "売るのがうまい店番なら、もっと売れる（8回の合計 %d → %d）" % sold)
	check(stall_run(at + [[7, 5, "spring"], [10, 14, "spring"]], {"price": 3.0, "stock": 999, "skill": 1.0}).stall.sold < usual.stall.sold, "ただの泉があると、回復薬は売れにくい")
	var scared := stall_run([[13, 9, "stall"]], {"price": 1.0, "stock": 999, "skill": 1.0})
	check(scared.stall.sold == 0 and scared.stall.scared > 0, "巣のそばの売店では、こわくて買えない")
	var m := Core.stallMonth({"pharmacies": []}, {"stallPrice": "rip"}, {"stall": {"sold": 5}})
	check(m.sales == 30.0 and m.cost == 3.0, "売上と仕入れの計算（%s・%s）" % [m.sales, m.cost])
	var one := {"id": 1, "race": "ゴブリン", "level": 3, "injury": 0, "stats": {"str": 4, "wis": 4, "cha": 7, "dex": 4, "agi": 6}, "licenses": [], "path": ""}
	var sd := {"id": "d", "clerkId": 1, "stallPrice": "fair", "rooms": Core.emptyRooms()}
	check(Core.stallInput({"people": [one], "pharmacies": []}, sd).is_empty(), "売店がなければ、店番がいても売らない")
	sd.rooms[60] = "stall"
	var inp := Core.stallInput({"people": [one], "pharmacies": []}, sd)
	check(inp.price == 1.0 and inp.stock == 26 and inp.skill > 1.0, "店番のすばやさで仕入れ、かわいさで売る力がきまる（%s）" % [inp])
	one.injury = 1
	check(Core.stallInput({"people": [one], "pharmacies": []}, sd).is_empty(), "けがの店番は休む")

# できることがふえる資格（ユーザーの決定 2026-12-26）：広さ・階・ワナの種類・解毒薬
func boost_checks(_s: Dictionary, _p: Dictionary) -> void:
	check(Core.licenseProblems().is_empty(), "資格の表に、まちがいがない %s" % [Core.licenseProblems()])
	for id in Core.LICENSE_IDS:
		check(Story.storyLines("exam" + id[0].to_upper() + id.substr(1)).size() == 3, "試験「%s」のネタが3つある" % Core.LICENSES[id].name)
	var dd := layout(3, false)
	dd.merge({"id": "d1", "rocks": [], "name": "テスト", "terrain": "plains", "investedMaterials": 0, "trapKinds": {}, "garrison": {}})
	dd.size = 1
	var one := {"id": "p1", "licenses": []}
	var co := {"dungeons": [dd], "material": 9999, "maka": 999, "talksSeen": [], "remodeled": false, "unlocks": {"start": 1, "light": 1, "monsters": 1, "comfort": 1, "tricks": 1}, "settlement": null, "outcome": "", "people": [one], "general": ["p1"]}
	check(Core.maxScale(co) == 1 and not bool(Core.expand(co, "d1", 2).ok), "資格がないと、小のまま")
	one.licenses = ["architect"]
	check(Core.maxScale(co) == 2 and not bool(Core.expand(co, "d1", 3).ok) and bool(Core.expand(co, "d1", 2).ok) and dd.size == 2, "二級迷宮建築士で、中まで広げられる")
	check(not bool(Core.digBelow(co, "d1").ok), "二級では、階を増やせない")
	one.licenses = ["architect", "architect1"]
	check(Core.maxScale(co) == 3 and bool(Core.digBelow(co, "d1").ok) and bool(Core.expand(co, "d1", 3).ok), "一級迷宮建築士で、階を増やせて、大に広げられる")
	co.general = []
	check(Core.maxScale(co) == 1 and Core.floorsOf(dd) == 2 and dd.size == 3, "総務部を外れても、作った物は残る")
	co.general = ["p1"]
	var at: int = dd.rooms.find("path")
	one.licenses = ["trapper"]
	for k in Core.TRAP_KIND_IDS:
		check((Core.placeProblem(co, "d1", at, "trap", k) == "") == (k in ["arrow", "weight", "double"]), "わな設置免許だけのとき：%s" % Core.TRAP_KINDS[k].name)
	one.licenses = ["trapper", "poisonB", "seal", "herbalist"]
	check(Core.placeProblem(co, "d1", at, "trap", "ancient") != "", "古代のワナは、図面を見つけるまで置けない")
	co.finds = ["trap"]
	check(Core.TRAP_KIND_IDS.all(func(k): return Core.placeProblem(co, "d1", at, "trap", k) == ""), "乙種と封印施工管理技士と魔導薬師で、ぜんぶの種類を置ける")
	venom_checks()

func venom_run(kind: String, cells: Array, stall: Dictionary, job := "") -> Dictionary:
	var g: Array = preload("res://tools/layout_compare.gd").layouts(1000)["奥引き込み"].duplicate()
	var tk := {}
	for e in [[6, 5, "trap"], [6, 13, "trap"], [7, 13, "trap"]] + cells:
		g[e[1] * Core.GRID_W + e[0]] = e[2]
		if e[2] == "trap" and kind != "arrow":
			var k: Dictionary = Core.TRAP_KINDS[kind]
			tk[str(e[1] * Core.GRID_W + e[0])] = {"job": k.job, "hit": k.hit, "other": k.other, "noSpot": false, "weaken": 1.0, "venom": k.get("venom", 0), "numb": k.get("numb", 0)}
	var ch := {"coins": 8, "potion": 4, "sword": 3}
	return Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 150, "level": 4, "monsterPower": 0.0, "monsterCount": 0, "bossPower": 0.0,
		"chest": ch, "items": Core.chestItemsFor(ch), "forge": {}, "seed": "venom", "dark": false, "mix": null, "trapKinds": tk, "stall": stall})

func venom_checks() -> void:
	var plain := venom_run("arrow", [], {})
	var bad := venom_run("poison", [], {})
	var low := func(r: Dictionary) -> float: return r.adventurers.reduce(func(n, a): return n + float(a.low) / a.hpMax, 0.0) / r.adventurers.size()
	check(plain.poisoned == 0 and bad.poisoned > 0, "毒のワナで毒にかかる（%d人）" % bad.poisoned)
	check(low.call(bad) < low.call(plain), "長い道では、毒のほうが体力を減らす（%.2f＜%.2f）" % [low.call(bad), low.call(plain)])
	var falls := 0
	var priests := 0
	for a in bad.adventurers:
		for k in range(1, a.steps.size()):
			if a.steps[k - 1].get("venom", false) and a.steps[k].event == "walk" and a.steps[k].hp <= 0:
				falls += 1
			if a.job == "priest" and a.steps[k].get("venom", false):
				priests += 1
	check(falls == 0 and priests == 0, "毒だけでは倒れない。僧侶は毒にかからない")
	var shop := {"price": 3.0, "stock": 999, "skill": 1.0, "cure": 3.0}
	var sold := venom_run("poison", [[8, 13, "stall"]], shop)
	check(sold.stall.cures > 0, "毒の道の先の売店で、解毒薬が売れる（%d個）" % sold.stall.cures)
	check(venom_run("arrow", [[8, 13, "stall"]], shop).stall.cures == 0, "毒がなければ、解毒薬は売れない")
	shop.cure = 0.0
	check(venom_run("poison", [[8, 13, "stall"]], shop).stall.cures == 0, "魔導薬師でなければ、解毒薬は売れない")
	var m := Core.stallMonth({"pharmacies": []}, {"stallPrice": "normal"}, {"stall": {"sold": 2, "cures": 4}})
	check(m.sales == 18.0 and m.cost == 5.0 and m.cureSales == 12.0 and m.cureCost == 4.0, "解毒薬の売上と仕入れ %s" % [m])

# 薬の続き（ユーザーの決定 2026-12-27）：しびれ薬のワナ・強壮薬・薬湯
func medicine_checks() -> void:
	var plain := venom_run("arrow", [], {})
	var numb := venom_run("numb", [], {})
	var n := 0
	for a in numb.adventurers:
		n += a.steps.filter(func(st): return st.has("numb")).size()
	check(plain.numbed == 0 and numb.numbed > 0 and n == numb.numbed, "しびれ薬のワナで足がしびれる（%d人）" % numb.numbed)
	check(Sim.sample(numb).any(func(w): return w.steps.any(func(st): return st[1] == "trap:numb")), "巡回観察の記録に、しびれたことが残る")
	var keep: Dictionary = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	s.talksSeen.append("tricks")
	var d: Dictionary = G.newDungeon({"id": "d-med", "name": "薬の店", "x": 100, "y": 100, "terrain": "plains", "size": 1})
	d.opened = true
	d.garrison = {"slime:lv1": 10}
	s.dungeons = [d]
	s.maka = 200
	var p: Dictionary = s.people[0]
	s.general = [p.id]
	p.licenses = ["herbalist"]
	check(not Core.trapKindOpen(s, "numb"), "薬師だけでは、しびれ薬のワナは置けない")
	p.licenses = ["trapper", "poisonB"]
	check(not Core.trapKindOpen(s, "numb"), "毒の資格だけでも置けない")
	p.licenses = ["trapper", "poisonB", "herbalist", "onsen"]
	check(Core.trapKindOpen(s, "numb"), "2つそろうと、しびれ薬のワナを置ける")
	check(not G.coreOp("giveTonic", [d.id]).ok and s.maka == 200, "薬局がないと、強壮薬は作れない")
	s.pharmacies = [{"id": "pharmacy-1", "investedMaterials": 30, "name": "魔導薬局", "x": 100, "y": 200, "terrain": "plains"}]
	var base: float = G.dungeonPowers(d, 3).monster
	check(G.coreOp("giveTonic", [d.id]).ok and s.maka == 200 - Core.tonicCost(d), "薬局と2つの資格があると、強壮薬を飲ませられる")
	check(absf(G.dungeonPowers(d, 3).monster - base * Core.TONIC.on) < 0.01, "飲んだ月は、魔物が強い")
	check(not G.coreOp("giveTonic", [d.id]).ok and s.maka == 200 - Core.tonicCost(d), "同じ月に2回は飲めない")
	Core.tonicMonth(s)
	check(d.tonic == "tired" and absf(G.dungeonPowers(d, 3).monster - base * Core.TONIC.tired) < 0.01 and not G.coreOp("giveTonic", [d.id]).ok, "次の月はつかれて弱く、飲めない")
	Core.tonicMonth(s)
	check(d.tonic == "" and G.dungeonPowers(d, 3).monster == base, "その次の月には、もとにもどる")
	d.inn = {"built": true, "price": "normal", "spa": false, "herb": false}
	check(not G.coreOp("buildHerbBath", [d.id]).ok, "温泉がないと、薬湯は作れない")
	d.inn.spa = true
	var had: float = s.maka
	check(G.coreOp("buildHerbBath", [d.id]).ok and d.inn.herb and s.maka == had - Core.HERB_BATH.cost, "薬師と温泉鑑定士がいると、薬湯を作れる")
	check(not G.coreOp("buildHerbBath", [d.id]).ok and s.maka == had - Core.HERB_BATH.cost, "薬湯は1つだけ（二重にはらわない）")
	G.state = keep

# 社員の探索と、町のにぎわい（ユーザーの決定 2026-12-26）
func trip_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	var beasts: Array = G.MONSTERS.slice(0, 1)
	s.talksSeen.append("tricks")
	var d: Dictionary = G.newDungeon({"id": "d-trip", "name": "旅の店", "x": s.map.cities[0].x, "y": s.map.cities[0].y, "terrain": "plains", "size": 1})
	d.opened = true
	s.dungeons = [d]
	s.maka = 500
	for r in ["ゴブリン", "魔女", "ハーピー"]:
		s.people.append(Core.makePerson(s, {"name": r, "race": r, "likes": "boss"}))
	var ids: Array = s.people.map(func(p): return p.id)
	d.bossId = ids[0]
	d.clerkId = ids[1]
	s.general = [ids[2]]
	check(not G.coreOp("startTrip", ["rock", [ids[3]]]).ok, "会話を見るまで、探索には出られない")
	s.talksSeen.append("explore")
	check(not G.coreOp("startTrip", ["rock", [ids[0]]]).ok, "ボスは探索に行けない")
	check(not G.coreOp("startTrip", ["rock", [ids[1], ids[1]]]).ok and not G.coreOp("startTrip", ["rock", []]).ok and not G.coreOp("startTrip", ["rock", ids.slice(1)]).ok, "同じ人2回・0人・3人はだめ")
	var cost := Core.tripCost(s, "ruin", [ids[1], ids[2]])
	check(G.coreOp("startTrip", ["ruin", [ids[1], ids[2]]]).ok and s.maka == 500 - cost, "店番と総務部の2人を送り出せる（%d魔貨）" % cost)
	check(d.clerkId == null and s.general.is_empty() and Core.assignment(s, ids[1]).role == "trip" and Core.validTrip(s), "行っているあいだ、席は空く")
	check(not Core.assign(s, ids[1], d.id, "clerk").ok and not Core.canExam(s, s.people[1], "trapper").ok and not Core.train(s, ids[1]).ok, "探索中は、任命も試験も研修もできない")
	check(not G.coreOp("startTrip", ["rock", [ids[3]]]).ok and s.maka == 500 - cost, "1度に1組だけ")
	check(Core.workXp(s, s.people[1], {}).role == "trip" and Core.workXp(s, s.people[1], {}).xp > 0, "探索でも育つ")
	Core.tripMonth(s, beasts)
	check(s.trip != null and s.trip.left == 1, "遺跡は2か月かかる")
	s.general = [ids[3], "a", "b"]  # 総務部の席が、るすのあいだに うまった
	Core.tripMonth(s, beasts)
	check(s.trip == null and d.clerkId == ids[1] and not s.general.has(ids[2]) and Core.assignment(s, ids[2]) == null, "帰ると同じ席にもどり、うまっていれば待機する")
	s.general = []
	check(s.tripLast.turn == s.turn and s.tripLast.text != "" and Core.validTrip(s), "結果が残る")
	# 結果の分かれ方と、成果
	var seen := {}
	for t in range(1, 160):
		s.turn = t
		for place in Core.TRIP_IDS:
			var had := {"m": s.material, "g": s.gold, "n": s.monsters.values().reduce(func(a, b): return a + b, 0), "f": s.finds.size()}
			s.people[3].injury = 0
			s.finds = s.finds.filter(func(f): return f == Core.TRIP_PLACES[place].find)  # 毎月の分がまざらないように
			had.f = s.finds.size()
			s.trip = {"place": place, "who": [ids[3]], "left": 1, "start": t, "back": {ids[3]: null}}
			Core.tripMonth(s, beasts)
			var g: String = s.tripLast.grade
			seen[g] = int(seen.get(g, 0)) + 1
			var more: bool = s.material > had.m or s.gold > had.g or s.monsters.values().reduce(func(a, b): return a + b, 0) > had.n
			if had.f == 0 and more != (g in ["great", "good"]):
				check(false, "成果があるのは成功のときだけ（%s・%s）" % [place, g])
			if (s.people[3].injury > 0) != (g == "hurt"):
				check(false, "けがをするのは hurt のときだけ")
	check(seen.size() == 4, "大成功・成功・手ぶら・けがの4通りがある %s" % [seen])
	var one := Core.tripOdds(s, "rock", [ids[3]])
	var two := Core.tripOdds(s, "rock", [ids[3], ids[1]])
	check(two.miss < one.miss and two.great >= one.great, "2人のほうが、見こみがよい")
	# 町
	s.finds = []
	s.towns = {}
	var c: Dictionary = s.map.cities[0]
	var before: float = G.dungeonDemand(d.x, d.y, "plains", 10, 4, G.cityAccess(d.x, d.y))
	var near: Dictionary = G.cityAccess(d.x, d.y).city
	Core.townMonth(s, [near, near, near])
	check(s.towns[near.id] == Core.TOWN_MONTH, "1つの街は、1か月に%dまで" % Core.TOWN_MONTH)
	s.towns[near.id] = Core.TOWN_AT[1] - 1
	check(Core.townMonth(s, [near]).size() == 1 and Core.townLevel(s, near.id) == 1 and Core.townMonth(s, [near]).is_empty(), "点がたまると、町が育つ")
	check(absf(G.dungeonDemand(d.x, d.y, "plains", 10, 4, G.cityAccess(d.x, d.y)) - before * Core.TOWN_UP[1]) < 0.001 and G.capUp(d) == Core.TOWN_UP[1], "町が育つと、客と上限が増える")
	var lv: int = G._guest_level(d)
	s.towns[near.id] = Core.TOWN_AT[2]
	check(G._guest_level(d) == lv + 1, "大にぎわいの町からは、強い冒険者が来る")
	G.state = keep

# 人物表（ユーザーの決定 2026-12-27：社員は みんな1人だけの人物）
func roster_checks() -> void:
	var Resume = load("res://scripts/ui/resume.gd")
	var names := {}
	for id in Core.ROSTER:
		var r: Dictionary = Core.ROSTER[id]
		names[r.name] = true
		check(Core.raceStats.has(r.race) and Core.LIKE_IDS.has(r.likes) and (r.license == "" or Core.LICENSES.has(r.license)), "%sの種族・好きな仕事・資格" % r.name)
		check((r.good == "") == (r.bad == "") and (r.good == "" or Core.TRAITS.has(r.good) and Core.TRAITS.has(r.bad)), "%sの長所と短所" % r.name)
		check(Resume.lineOf(id) != "" and Resume.photo_tex(r.race, id) != null, "%sの自己紹介と写真" % r.name)
	check(names.size() == Core.ROSTER.size(), "同じ名前の人はいない")
	var keep: Dictionary = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	check(s.people[0].who == "poyon", "最初の社員はポヨン")
	# 応募：社員になった人は来ない。つづけて同じ顔ぶれにならない。ぜんいん いつかは来る
	s.lord.power = 99999
	var seen := {}
	var last: Array = []
	for t in range(1, 100):
		s.turn = t
		var ids: Array = Core.candidatePool(s).map(func(c): return c.who)
		if ids.size() != Core.CANDIDATE_COUNT or ids.any(func(id): return last.has(id) or id in ["poyon", "zukku", "meia"]):
			check(false, "%dか月目の応募者 %s" % [t, ids])
		last = ids
		for id in ids:
			seen[id] = true
	check(seen.size() == Core.ROSTER.size() - 3, "物語の3人のほかは、みんな応募に来る（%d人）" % seen.size())
	s.lord.power = 0
	check(Core.candidatePool(s).size() == 3, "初めから3人が応募に来る")
	# 雇う：その月は「入社ずみ」で残り、ほかの人の並びは変わらない。次の月からは来ない
	s.maka = 9000
	s.hired.posted = s.turn - 1
	var before: Array = Core.candidatePool(s).map(func(c): return c.who)
	check(G.coreOp("hire", [1]).ok and Core.hireTaken(s, 1) and not Core.hireTaken(s, 0), "2番目の人を雇える")
	check(Core.candidatePool(s).map(func(c): return c.who) == before and not G.coreOp("hire", [1]).ok, "雇っても並びは変わらず、2回は雇えない")
	s.turn += 1
	check(not Core.candidatePool(s).any(func(c): return c.who == before[1]), "社員になった人は、もう応募に来ない")
	# 紹介の2人は、同じ種族の ほかの人がいても来る
	var add := func(id): 
		var p := Core.makePerson(s, Core.applicant(id))
		s.people.append(p)
		return p
	var jii = add.call("nokojii")
	check(Core.storyPerson(s, "goblin") == null and Core.pathWho(s, jii) == "", "ノコじいは、物語のゴブリンにならない")
	s.talksSeen.append("goblinMeet")
	check(Core.candidatePool(s)[0].who == "zukku", "紹介のあとは、ズックがかならず来る")
	check(G.validCompany(s), "人物表の社員がいるセーブは正しい")
	# 長所と短所
	var plain := Core.makePerson(s, {"name": "x", "race": "竜族", "level": 7})
	var igni: Dictionary = Core.applicant("igni")
	check(Core.statOf(igni, "wis") - igni.stats.wis == 3 and Core.statOf(plain, "wis") - plain.stats.wis == 2, "大器は、Lvが上がると能力値がよく伸びる")
	var d: Dictionary = G.newDungeon({"id": "d-r", "name": "店", "x": s.map.cities[0].x, "y": s.map.cities[0].y, "terrain": "plains", "size": 1})
	s.dungeons = [d]
	d.opened = true
	var kiki = add.call("kiki")
	var ruga = add.call("ruga")
	kiki.level = 1
	ruga.level = 1
	jii.level = 1
	for p in s.people:
		p.level = 1
	var work := {"d-r": {"open": true, "level": 1, "hurt": false, "safe": 0, "fighter": ""}}
	d.clerkId = kiki.id
	var alone: int = Core.workXp(s, kiki, work).xp
	d.managerId = ruga.id
	check(alone == Core.js_round(Core.WORK_XP * 1.3) and Core.workXp(s, kiki, work).xp > alone and Core.workXp(s, ruga, work).xp == Core.js_round(Core.WORK_XP * 0.7), "のみこみ早い・育ちにくい・教え上手")
	d.managerId = null  # 店長の うでの差と まぜないように、副ボスでくらべる
	d.subBossId = ruga.id
	var cost0: float = G.monthUpkeep(d, 900)
	d.subBossId = jii.id
	check(G.monthUpkeep(d, 900) < cost0 + jii.wage - ruga.wage, "節約上手がいると、維持費が減る")
	var weak := {"level": 5, "stats": Core.PLAIN_STATS, "likes": "pr", "who": "zerii"}
	check(absf(Core.bossPower(weak) - 0.85 * (5 + (Core.statOf(weak, "str") - 5) * 0.2)) < 0.001, "戦い下手は、ボスにすると弱い")
	var haneko = add.call("haneko")
	var odds := Core.tripOdds(s, "forest", [haneko.id])
	check(absf(odds.great - 0.1 - clampf(0.06 * (Core.tripSkill(s, "forest", [haneko.id]) - 5), 0.03, 0.4)) < 0.001, "発見上手は、大成功しやすい")
	var lates := 0
	for t in range(1, 101):
		s.turn = t
		s.trip = {"place": "forest", "who": [haneko.id], "left": 1, "start": t, "back": {haneko.id: null}}
		Core.tripMonth(s, G.MONSTERS.slice(0, 1))
		if s.trip != null:
			lates += 1
			check(Core.validTrip(s), "おくれているあいだも、正しい記録")
			s.turn += 1
			Core.tripMonth(s, G.MONSTERS.slice(0, 1))
			check(s.trip == null, "おくれるのは1か月だけ")
	check(lates >= 18 and lates <= 42, "おくれやすい人は、ときどき1か月おくれる（100回のうち%d回）" % lates)
	# 入社したときの会話：やとった次の月から。探索に出ているあいだは待つ
	var St = load("res://scripts/story/story.gd")
	for m in St.JOIN_TALKS:
		var js2: Dictionary = G.initialState(1000)
		var jid: String = St.joinTalk(m[0])
		var jt: Dictionary = St.talks().filter(func(t): return t.id == jid)[0]
		js2.talksSeen = ["firstGuests", "rivalAppear"]
		js2.turn = 5
		var none: bool = jt.when.call(js2)
		var jp: Dictionary = Core.makePerson(js2, Core.applicant(m[0]))
		js2.people.append(jp)
		var same: bool = jt.when.call(js2)
		js2.turn = 6
		check(not none and not same and jt.when.call(js2), "%sは、入社の次の月に出る" % jid)
		js2.trip = {"who": [jp.id]}
		check(not jt.when.call(js2), "%sは、探索のあいだは待つ" % jid)
		var talkers: Array = St.storyLines(jid).map(func(l): return l.get("who", ""))
		check([m[0], "lord", "secretary"].all(func(w): return talkers.has(w)), "%sに本人とヴェルとミルカが出る" % jid)
	# はたらきはじめてからの会話：入社の会話を見た次の月から、その人の仕事が役に立った月に出る
	for who in St.WORK_TALKS:
		var ws: Dictionary = G.initialState(1000)
		var wid: String = St.workTalk(who)
		var wt: Dictionary = St.talks().filter(func(t): return t.id == wid)[0]
		ws.turn = 8
		ws.talksSeen = ["firstGuests"]
		var wp: Dictionary = Core.makePerson(ws, Core.applicant(who))
		ws.people.append(wp)
		G.state = ws
		G.firstStore()
		var wd: Dictionary = ws.dungeons[0]
		wd.opened = true
		wd.managerId = wp.id
		wd.golem = {"turn": 7, "n": 3}
		wd.inn = {"built": true, "price": "normal", "spa": true, "herb": false}
		wd.last.merge({"visitors": 9, "monsterLoss": 2, "innGuests": 3, "escaped": 6}, true)
		if who == "gantsu":  # 製作部で宝を作った
			wd.managerId = null
			ws.depts.craft = wp.id
			ws.crafted.append({})
		elif who == "vlad":  # ボスの役だけ
			wd.managerId = null
			wd.bossId = wp.id
		elif who == "nero":  # 経理部にいて、月の帳簿ができた
			wd.managerId = null
			ws.depts.finance = wp.id
			ws.books.monthly = {"turn": 8}
		elif who == "nox":  # 研究を終えた
			ws.research.dept = 1
		check(not wt.when.call(ws), "%sは、入社の会話の前には出ない" % wid)
		ws.talksSeen.append(St.joinTalk(who))
		ws.talkLog = {"turn": 8, "ids": [St.joinTalk(who)]}
		check(not wt.when.call(ws), "%sは、入社の会話と同じ月には出ない" % wid)
		ws.turn = 9
		check(wt.when.call(ws) and wt.scene, "%sは、次の月に全画面で出る" % wid)
		wp.injury = 1
		check(not wt.when.call(ws), "%sは、けがのあいだは待つ" % wid)
		wp.injury = 0
		wd.golem = {"turn": 0, "n": 0}
		wd.inn = Core.emptyInn()
		wd.last.merge({"visitors": 0, "monsterLoss": 0, "innGuests": 0, "escaped": 0}, true)
		ws.crafted.clear()
		if who == "lilim":  # 魔王になったあと（ミルカのひみつが明かされたあと）は出ない
			wd.last.visitors = 9
			ws.lord.rank = St.RANK_TALKS.size()
		ws.books.monthly = null
		ws.research.dept = 0
		check(not wt.when.call(ws), "%sは、仕事が役に立つまで出ない" % wid)
		var said: Array = St.storyLines(wid).map(func(l): return l.get("who", ""))
		check([who, "lord", "secretary"].all(func(w): return said.has(w)), "%sに本人とヴェルとミルカが出る" % wid)
	G.state = keep

# 三番勝負：見こみと本当の合格の割合が合う。応援は1回だけ。落ちても経験が入り、次は受かりやすい（ユーザー指示 2026-12-26）
func exam_checks(s: Dictionary, p: Dictionary) -> void:
	var wins := 0
	var want := 0.0
	var lost := {}
	p.licenses = []
	for t in 1500:
		s.turn = 1000 + t
		s.maka = 500.0
		p.tries = {}
		p.licenses = []
		want = Core.examChance(p, "boki3")
		var r := Core.takeExam(s, p.id, "boki3")
		wins += int(r.passed)
		if not r.passed:
			lost = p.tries.duplicate()
	check(absf(wins / 15.0 - want) < 4.0, "合格の見こみ%d%%と、1500回の結果%d%%が合う" % [int(want), int(wins / 15.0)])
	check(lost == {"boki3": 1}, "落ちた回数を覚える")
	p.licenses = []
	var before := Core.examChance(p, "boki1")
	p.tries = {"boki1": 2}
	check(Core.examChance(p, "boki1") > before, "落ちた資格は、次は受かりやすい")
	p.tries = {}
	# 応援：×の勝負に1回だけ。点は下がらない
	var seen := false
	for t in range(3000, 3200):
		s.turn = t
		s.maka = 500.0
		check(Core.beginExam(s, p.id, "poisonB").ok == false, "先に要る資格がないと受けられない") if t == 3000 else null
		if not Core.beginExam(s, p.id, "boki3").ok:
			break
		var low: Array = [0, 1, 2].filter(func(i): return not Core.examRound(s, i).win)
		if low.size() >= 2:
			var score: int = Core.examRound(s, low[0]).score
			check(s.maka == 500.0 - Core.LICENSES.boki3.fee and not Core.beginExam(s, p.id, "trapper").ok, "受験料は1回だけ。試験の途中で、べつの試験は 受けられない")
			check(Core.cheerExam(s, low[0]).ok and Core.examRound(s, low[0]).score >= score, "×の勝負を応援でやり直せる")
			check(not Core.cheerExam(s, low[1]).ok, "応援は1回だけ")
			seen = true
		Core.finishExam(s)
		if seen:
			break
	check(seen and s.exam == null and not Core.finishExam(s).ok, "結果は1度だけ出る")
	p.licenses = ["trapper"]
	check(Core.examEligible(p, "boki3") and Core.examEligible(p, "architect"), "1つ持っていても、ほかの資格を受けられる")

# 社員の成長：勝ち負けではなく働いたことで育ち、弱いほど追いつく（ユーザー指示 2026-12-25）
func growth_checks() -> void:
	var mk := func(id: String, lv: int) -> Dictionary:
		return {"id": id, "name": id, "race": "大スライム", "level": lv, "xp": 0, "injury": 0, "wage": 1, "trainTurn": 0, "gain": Core.emptyGain(), "tries": {}, "career": {}}
	var boss: Dictionary = mk.call("boss", 5)
	var pupil: Dictionary = mk.call("pupil", 1)
	var clerk: Dictionary = mk.call("clerk", 5)
	var idle: Dictionary = mk.call("idle", 1)
	var s := {"turn": 9, "maka": 100.0, "lord": {"power": 99999, "rank": 2}, "settlement": null, "outcome": "", "people": [boss, pupil, clerk, idle],
		"dungeons": [{"id": "a", "opened": true, "bossId": "boss", "subBossId": "pupil", "clerkId": "clerk"}], "depts": {}, "general": []}
	var month := func(fighter, level: int, hurt: bool, open := true) -> Dictionary:
		return {"a": {"open": open, "level": level, "hurt": hurt, "safe": 0, "fighter": fighter}}
	var xp := func(p: Dictionary, w: Dictionary) -> int: return Core.workXp(s, p, w).xp
	check(xp.call(clerk, month.call("boss", 5, false)) == Core.WORK_XP, "店番も、1か月 働けば育つ")
	check(xp.call(boss, month.call("boss", 5, false)) == Core.WORK_XP + Core.BOSS_XP, "ボスは、客を倒した数に関係なく育つ")
	check(xp.call(boss, month.call("boss", 8, false)) > xp.call(boss, month.call("boss", 5, false)), "自分より強い客と戦うと、多く育つ")
	check(xp.call(boss, month.call("boss", 5, true)) == Core.WORK_XP + Core.BOSS_XP + Core.LOSS_XP, "負けても経験になる")
	check(xp.call(pupil, month.call("boss", 5, false)) > xp.call(boss, month.call("boss", 5, false)), "Lvの低い見習い（サブボス）は、ボスより早く育つ")
	check(xp.call(idle, month.call("boss", 5, false)) == 0, "待機中は育たない")
	check(xp.call(clerk, month.call("boss", 5, false, false)) == 0, "店を開けない月は育たない")
	boss.injury = 1
	check(xp.call(boss, month.call("idle", 5, false)) == 0 and xp.call(idle, month.call("idle", 5, false)) > 0, "けがで休む人は育たず、代わりにボスを務めた人が育つ")
	boss.injury = 0
	# わざと負け続けても、得にならない：休む月は0なので、2か月（負け＋休み）は、ふつうに2か月 働くより少ない
	check((xp.call(pupil, month.call("pupil", 20, true))) < 2 * xp.call(pupil, month.call("pupil", 20, false)), "わざと負けても得にならない")
	Core.growMonth(s, month.call("boss", 5, false))
	check(boss.career == {"boss": 1} and pupil.career == {"subBoss": 1} and clerk.career == {"clerk": 1} and idle.career == {}, "経歴に、働いた役職の月が残る")
	check(pupil.level == 2 and pupil.gain.up == 1 and boss.xp == Core.WORK_XP + Core.BOSS_XP and idle.xp == 0, "月末に、働いた人だけ育つ")
	# 研修：月1回まで。1回で Lv1つ分とはかぎらない
	var maka: float = s.maka
	check(Core.train(s, "clerk").ok and clerk.level == 5 and s.maka == maka - Core.trainCost(clerk), "研修は、魔貨を払って経験が入る")
	check(not Core.train(s, "clerk").ok and s.maka == maka - Core.trainCost(clerk), "研修は、1人につき月1回まで（お金もへらない）")
	s.turn = 10
	check(Core.train(s, "clerk").ok, "次の月は、また研修を受けられる")
	# 上限：魔力がたりないあいだは、1つ分までためておける
	s.lord.power = 0
	idle.level = 3
	Core.addXp(s, idle, 999)
	check(idle.level == 3 and idle.xp == Core.xpNeed(idle), "上限のあいだは、経験がたまって待つ")
	s.lord.power = 99999
	check(Core.addXp(s, idle, 1) == 1 and idle.level == 4, "魔力が上がると、すぐに育つ")

# 建てる前の見こみと、魔物が客に合うか
func estimate_checks() -> void:
	var saved = G.state
	G.state = G.initialState(1000)
	var c: Dictionary = G.state.map.cities[0]
	var p = null
	for a in 32:
		var q := {"x": c.x + 180 * cos(a * TAU / 32), "y": c.y + 180 * sin(a * TAU / 32)}
		if p == null and G.isLand(q) and G.cityAccess(q.x, q.y) != null:
			p = q
	var e = G.siteEstimate(p.x, p.y, "cave", 1)
	var d := G.newDungeon({"id": "d", "name": "x", "x": p.x, "y": p.y, "terrain": G.terrainAt(p.x, p.y), "size": 1})
	d.chest.coins = 10
	d.operatingMonths = 9
	G.state.dungeons = [d]
	d.rooms = Core.defaultRooms()
	d.bossId = G.state.people[0].id
	d.garrison = {"slime:lv1": 10}
	d.opened = true
	G.prepareCompany()
	var f: Dictionary = G.forecastMonth(d)
	check(e.level == G.adventurerLevel(d) and absf(e.visitors - f.visitors) <= maxf(3.0, f.visitors * 0.25), "建てる前の見こみ（%d人・Lv%d）は、建てたあとの予想（%d人・Lv%d）に近い" % [e.visitors, e.level, f.visitors, G.adventurerLevel(d)])
	check(e.best > e.level, "いい宝だと、強い客が来る見こみ")
	check(G.monsterFit("slime:lv1", 2) == "fit" and G.monsterFit("gargoyle:lv1", 2) == "over" and G.monsterFit("slime:lv1", 9) == "weak", "合う・強すぎ・弱い")
	check(G.overMonsters(d).is_empty(), "初めの店のスライムは、強すぎない")
	d.garrison = {"slime:lv1": 5, "gargoyle:lv1": 3}
	check(G.overMonsters(d) == ["gargoyle:lv1"], "強すぎる魔物だけが分かる")
	d.garrison = {"gargoyle:lv1": 10}
	G.state.turn = 30
	var strong := 0.0
	var plain := 0.0
	for n in 6:
		G.state.turn = 30 + n
		d.garrison = {"gargoyle:lv1": 10}
		strong += G.forecastMonth(d).vita
		d.garrison = {"slime:lv1": 10}
		plain += G.forecastMonth(d).vita
	check(strong < plain, "強すぎる魔物だと、ヴィータが減る（%d < %d）" % [strong, plain])
	G.state = saved

# 本社：屋敷に建てかえると、客と上限が15％ふえ、けがの休みが1か月短くなる（ユーザー指示 2026-12-25）
func castle_checks() -> void:
	var s := {"castle": 0, "maka": 600.0, "lord": {"rank": 2}, "talksSeen": [], "dungeons": [], "settlement": null, "outcome": ""}
	check(not Core.buildCastle(s).ok, "相談の会話の前は、建てかえられない")
	s.talksSeen.append("manorPlan")
	check(not Core.buildCastle(s).ok and s.maka == 600.0, "「魔物の首領」になる前は、建てかえられない")
	s.lord.rank = 3
	s.maka = 499.0
	check(not Core.buildCastle(s).ok, "魔貨が足りないと、建てかえられない")
	s.maka = 600.0
	var before := Core.rankVisitFactor(s)
	check(Core.castleFactor(s) == 1.0 and Core.restMonths(s, 2) == 2, "小屋には、効き目がない")
	check(Core.buildCastle(s).ok and s.maka == 100.0 and s.castle == 1, "500魔貨で屋敷になる")
	check(absf(Core.rankVisitFactor(s) / before - 1.15) < 0.0001, "屋敷で、来たい客が15％増える")
	var d := {"size": 1, "kind": "cave"}
	check(Core.visitorCap(d, Core.castleFactor(s)) == Core.js_round(Core.visitorCap(d) * 1.15), "入れる上限も15％増える")
	check(Core.restMonths(s, 2) == 1 and Core.restMonths(s, 1) == 1, "けがの休みは2か月→1か月。1か月より 短くはならない")
	s.maka = 9999.0
	check(not Core.buildCastle(s).ok and s.maka == 9999.0, "2度は建たない（お金もへらない）。城は、相談の会話のあと")
	s.talksSeen.append("castlePlan")
	s.gold = 399
	s.lord.rank = 5
	check(not Core.buildCastle(s).ok, "「魔将」になる前は、城は建てられない")
	s.lord.rank = 6
	check(not Core.buildCastle(s).ok and s.maka == 9999.0 and s.gold == 399, "ゴールドが足りないと、城は建てられない（お金もへらない）")
	s.gold = 450
	check(Core.buildCastle(s).ok and s.maka == 8999.0 and s.gold == 50 and s.castle == 2 and absf(Core.castleFactor(s) - 1.3) < 0.0001, "1000魔貨と400ゴールドで城になり、合わせて30％増える")
	check(s.throne.level == 9 and Core.validThrone(s), "玉座の間ができて、ヴェルはLv9のボスになれる")
	s.talksSeen.append("maouPlan")
	s.maka = 3000.0
	s.gold = 1500
	check(not Core.buildCastle(s).ok, "「魔王候補」になる前は、魔王城は建てられない")
	s.lord.rank = 8
	check(not Core.maouSite(s) and Core.buildCastle(s).ok and s.maka == 500.0 and s.gold == 0 and Core.maouSite(s), "2500魔貨と1500ゴールドで魔王城になり、場所を選べる")
	check(Core.nextCastle(s) == null and not Core.buildCastle(s).ok, "魔王城のつぎはない")
	maou_checks()
	rating_checks()
	policy_checks()
	throne_checks()
	check(Core.rival({"seed": 7, "turn": 130}).rank == 8, "ゾルガは、10年たっても「魔王候補」で止まる")

# 決算発表会の格付け：決算書の数字だけで決まる。祝い金と手数料
func rating_checks() -> void:
	var Rating := preload("res://scripts/core/company_rating.gd")
	var make := func(sales: float, opr: float, net: float, open: float, cash: float, debt: float, months := 12) -> Dictionary:
		return {"year": 1, "from": 1, "to": months, "open": {"equity": open}, "close": {"cash": cash, "debt": debt}, "pl": {"sales": sales, "operating": opr, "net": net, "cost": -(sales - opr), "sga": 0.0}}
	var good = Rating.rate(make.call(1200.0, 600.0, 2000.0, 400.0, 400.0, 0.0))
	check(good.grade == "S" and good.weak == "good" and good.prize == 50, "3つともよければS。祝い金は 1か月の営業利益ぶん（%s）" % [good])
	var owed = Rating.rate(make.call(1200.0, 600.0, 2000.0, 400.0, 400.0, 10.0))
	check(owed.grade == "A" and owed.weak == "debt" and owed.prize == 25, "あと払いが残ると、1つ下がる")
	var poor = Rating.rate(make.call(1200.0, -100.0, -50.0, 400.0, 20.0, 5.0))
	check(poor.grade == "C" and poor.prize == 0, "赤字ならC。祝い金はなく、罰もない")
	check(Rating.rate(make.call(0.0, 0.0, 0.0, 400.0, 100.0, 0.0)) == null, "1つも売れていない期は、格付けしない")
	var half = Rating.rate(make.call(600.0, 300.0, 1000.0, 400.0, 400.0, 0.0, 6))
	check(half.grade == good.grade and half.axes[1].value == good.axes[1].value, "期の途中は、12か月ぶんに直して比べる")
	check(Rating.rate(make.call(1200.0, 600.0, 200.0, 4000.0, 400.0, 0.0)).weak == "work", "元手をためすぎると、お金を働かせる力が下がる")
	# 決算で祝い金が1回だけ入り、帳簿と合う
	var saved = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	check(Rating.current(s) == "" and G.fxFee() == Core.FX.fee, "決算の前は、格付けなし・手数料はふだんのまま")
	s.books.pl = {"soulGain": 1200.0, "upkeep": -200.0}
	s.maka += 1000.0
	s.turn = 13
	var cash: float = s.maka
	G.closeYear(12)
	var r = Rating.rate(s.books.reports[-1])
	check(r.prize > 0 and s.maka == cash + r.prize and s.books.pl.get("prize", 0) == r.prize and not s.books.pl.get("other", 0), "祝い金が1回だけ入り、次の期の帳簿にのる（%s）" % [r])
	check(Rating.current(s) == r.grade and G.fxFee() == Rating.FEE.get(r.grade, Core.FX.fee), "格付けで、両替の手数料が変わる")
	check(Core.validBooks(s.books), "祝い金のある帳簿も、セーブの検証に通る")
	check(Core.monthsToClose(9) == 3 and Core.monthsToClose(12) == 0 and Core.monthsToClose(13) == 11, "決算まで あと何か月か")
	G.state = saved

# 来年の方針と、ミルカの帳簿チェック
func policy_checks() -> void:
	var Rating := preload("res://scripts/core/company_rating.gd")
	var Quiz := preload("res://scripts/core/company_quiz.gd")
	var last := {"year": 1, "from": 1, "to": 12, "open": {"equity": 400.0}, "close": {"cash": 160.0, "debt": 0.0}, "pl": {"sales": 1200.0, "operating": 360.0, "net": 800.0, "cost": -840.0, "sga": 0.0}}
	check(Rating.policyGoal("profit", last) == 33 and Rating.policyGoal("cash", last) == 4 and Rating.policyGoal("grow", last) == 2400, "方針の目標は、前の年の数字から決まる")
	last.year = 2
	check(Rating.policyGoal("grow", last) == 1800, "広げる年の目標は、2年目だけ2倍、あとは1.5倍")
	var base = Rating.rate(last)
	var met := last.duplicate(true)
	met.merge({"policy": {"id": "profit", "goal": 30}, "checks": 9})
	var up = Rating.rate(met)
	check(up.bonus == Rating.BONUS and up.checks == Rating.CHECK_MAX and up.score == base.score + 15, "方針の達成と帳簿チェックで、点が増える（上限あり）")
	met.policy = {"id": "grow", "goal": 1800}
	met.checks = 0
	check(not Rating.rate(met).policy.ok and Rating.rate(met).score == base.score, "方針に届かなくても、点はへらない")
	var saved = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	check(not Core.policyOpen(s) and not Core.setPolicy(s, "profit").ok, "初めての決算の前は、方針を決められない")
	# 1か月ぶんの帳簿：もうけ − 魔貨の動き ＝ わけの合計
	s.books.pl = {"soulGain": 300.0, "monsterUse": -100.0, "upkeep": -40.0, "depreciation": -20.0, "salary": -10.0}
	s.vita += 25.0
	s.maka += 30.0
	Core.closeMonthBooks(s, 5, G.price_fn())
	var m: Dictionary = s.books.monthly
	var parts := 0.0
	for k in m.parts:
		parts += m.parts[k]
	check(absf(m.net - m.cash - parts) <= 3 and m.cash == 30 and m.parts.souls > 0, "もうけと魔貨のちがいは、わけの合計と合う（%s）" % [m])
	check(Core.validBooks(s.books), "月ごとの帳簿も、セーブの検証に通る")
	var kinds := {}
	for t in range(1, 41):
		m.turn = t
		var q = Quiz.make(s)
		kinds[q.id] = true
		check(q.options.size() == 3 and q.right >= 0 and q.options[0] != q.options[1] and q.options[1] != q.options[2] and q.options[0] != q.options[2], "三択は、みんなちがう答え（%s）" % [q])
		check(q == Quiz.make(s), "開き直しても、同じ問題")
		if q.id == "Gap":
			check(q.options[q.right] == Quiz.GAPS.souls[0], "ちがいのわけは、売らずに持つヴィータ")
		elif q.id == "Cost":
			check(q.options[q.right] == Core.bookAccounts.monsterUse.name, "いちばん大きい費用は、魔物消耗費")
		elif q.id == "Margin":
			check(q.options[q.right] == "約43魔貨", "残る割合は 130÷300（%s）" % [q])
	check(kinds.size() == 6, "6しゅるいの問題が出る（%s）" % [kinds.keys()])
	m.turn = 5
	var cash: float = s.maka
	var ask = Quiz.make(s)
	check(Core.answerCheck(s, ask.right).right and s.books.checks == 1 and s.maka == cash, "正解すると1点。お金は動かない")
	check(not Core.answerCheck(s, ask.right).ok and s.books.checks == 1, "同じ月の問題には、1回しか答えられない")
	m.turn = 6
	ask = Quiz.make(s)
	check(Core.answerCheck(s, (ask.right + 1) % 3).ok and s.books.checks == 1, "まちがえても、点はへらない")
	# 決算：正解の数が決算書にうつり、方針をえらべるようになる
	s.turn = 13
	G.closeYear(12)
	check(s.books.reports[-1].checks == 1 and s.books.checks == 0 and s.books.policy == null, "決算で、正解の数が決算書にうつる")
	check(Core.policyOpen(s) and Core.setPolicy(s, "cash").ok and not Core.setPolicy(s, "grow").ok, "方針は1年に1つだけ")
	check(Core.validBooks(s.books), "方針のある帳簿も、セーブの検証に通る")
	s.books.policy = null
	s.turn = 16
	check(not Core.policyOpen(s), "方針を決められるのは、年の初めの3か月だけ")
	G.state = saved

# 魔王城：地図に1つだけ建てる最後のダンジョン。ヴェルがボスで1か月守りきると、魔王の条件がそろう
func maou_checks() -> void:
	var saved = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	var c: Dictionary = s.map.cities[0]
	var spots: Array = []
	for a in 32:
		var q := {"x": round(c.x + 200 * cos(a * TAU / 32)), "y": round(c.y + 200 * sin(a * TAU / 32))}
		if G.isLand(q) and G.cityAccess(q.x, q.y) != null:
			spots.append(q)
	s.dungeons.append(G.newDungeon({"id": "dungeon-900", "name": "x", "x": spots[0].x, "y": spots[0].y, "terrain": "plains", "size": 1}))
	var arm := func(): s.build = {"type": "dungeon", "kind": "castle", "size": 3, "armed": true, "relocateId": null}
	arm.call()
	G.buildAt(spots[int(spots.size() / 2.0)])
	check(s.dungeons.size() == 1, "本社を建てかえる前は、魔王城を地図に置けない")
	s.castle = 3
	s.lord.rank = 8
	s.throne = Core.newThrone(s)
	s.material = 0
	arm.call()
	G.buildAt(spots[int(spots.size() / 2.0)])
	check(s.dungeons.size() == 2 and Core.is_maou(s.dungeons[1]) and s.dungeons[1].size == 3 and s.dungeons[1].name == "魔王城" and Core.roomStats(s.dungeons[1]).ok, "素材なしで、いちばん広い魔王城が建つ（初めの部屋つき）")
	check(s.build.kind == "cave" and not Core.maouSite(s), "建てたら、建設はふつうの洞くつにもどる")
	arm.call()
	G.buildAt(spots[int(spots.size() / 2.0) + 3])
	check(s.dungeons.size() == 2, "魔王城は1つだけ")
	s.build.kind = "cave"
	s.build.armed = false
	var d: Dictionary = s.dungeons[1]
	var twin: Dictionary = d.duplicate(true)
	twin.kind = "tower"
	check(G.guestLevelWith(d, 6.0) == G.guestLevelWith(twin, 6.0) + Core.MAOU_LEVEL, "魔王城の客は強い")
	check(Core.visitorCap(d) > Core.visitorCap(twin) and Core.sizePull(d) > Core.sizePull(twin), "遠くからも客が来て、たくさん入れる")
	var term := func(): return Core.rankNeeds(s, 9).filter(func(n): return n.id == "guard")[0]
	check(not term.call().ok, "建てただけでは、魔王の条件はそろわない")
	Core.assign(s, Core.LORD_ID, d.id, "boss")
	d.garrison = {"gargoyle:lv3": 60}
	d.chest.coins = 20
	check(d.operatingMonths >= Core.BEGINNER_MONTHS and G.adventurerLevel(d) > 1, "魔王城は、初めの月から強い客が来る")
	d.opened = true
	G.prepareCompany()
	G.testerLevel = 1
	check(G.simInput(d, 10, 5, 1).bossLives == 3 and G.simInput(s.dungeons[0], 10, 5, 1).bossLives == 1, "ヴェルは、魔王城でだけ2回まで立ち上がる")
	G.operatingMonth(d, func(): return 0.5)
	G.testerLevel = 0
	check(s.throne.months == 1 and s.throne.guard == 1 and term.call().ok, "ヴェルがボスで1か月守りきると、条件がそろう（%d・%d）" % [s.throne.months, s.throne.guard])
	d.last.bossDown = 1
	check(G.resultWhy(d).any(func(w): return w.result.begins_with("ヴェルが3回")), "守りきれなかった月は、直し方が出る")
	s.research.monsterTypes = 1
	s.research.monsterLevel = 1
	d.garrison = {"slime:lv1": 5}
	check(G.resultWhy(d)[0].go == "research", "いちばん強い魔物を置いているなら、研究をすすめる")
	s.research.monsterTypes = 2
	check(G.resultWhy(d)[0].go == "monster", "もっと強い魔物が買えるなら、入れかえをすすめる")
	G.state = saved

# 玉座の間：ヴェルを1つの店のボスに置く
func throne_checks() -> void:
	var saved = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	var c: Dictionary = s.map.cities[0]
	for id in ["a", "b"]:
		s.dungeons.append(G.newDungeon({"id": id, "name": id, "x": c.x + 150, "y": c.y, "terrain": "plain", "size": 1}))
	var d: Dictionary = s.dungeons[0]
	d.chest.coins = 10
	d.bossId = s.people[0].id
	check(not Core.assign(s, Core.LORD_ID, "a", "boss").ok, "城がないうちは、ヴェルをボスに置けない")
	s.castle = 2
	s.throne = Core.newThrone(s)
	var level: int = G.guestLevelWith(d, 6.0)
	check(Core.assign(s, Core.LORD_ID, "a", "boss").ok and d.bossId == Core.LORD_ID and Core.assignment(s, s.people[0].id) == null, "ヴェルがボスになり、前のボスは待機する")
	check(d.bossState.name == "ヴェル" and Core.salary(s, d) == 0 and Core.bossPower(Core.person(s, d.bossId)) > Core.bossPower(s.people[0]), "ヴェルは給料がいらず、初めの社員より強い")
	check(G.guestLevelWith(d, 6.0) == level + Core.LORD_LURE and G.guestLevelWith(s.dungeons[1], 6.0) == G.guestLevelWith(s.dungeons[1], 6.0), "ヴェルの店だけ、客のLvが上がる")
	check(Core.assign(s, Core.LORD_ID, "b", "boss").ok and d.bossId == null and s.dungeons[1].bossId == Core.LORD_ID, "座れる店は1つだけ")
	for role in ["clerk", "subBoss", "host"]:
		check(not Core.assign(s, Core.LORD_ID, "a", role).ok, "ヴェルは %s にはなれない" % role)
	check(not Core.assign(s, Core.LORD_ID, null, "pr").ok and not Core.assign(s, Core.LORD_ID, null, "general").ok, "部署と総務部にも入れない")
	check(s.dungeons[1].bossId == Core.LORD_ID, "ことわられても、席はそのまま")
	check(not Core.train(s, Core.LORD_ID).ok, "ヴェルは研修を受けない")
	s.throne.injury = 1
	check(not Core.throneHere(s, s.dungeons[1]) and G.guestLevelWith(s.dungeons[1], 6.0) == level, "けがで休む月は、客のLvも元にもどる")
	s.throne.injury = 0
	s.lord.rank = 7
	Core.derive(s)
	check(s.throne.level == 10 and s.dungeons[1].bossState.level == 10, "称号が上がると、ヴェルも強くなる")
	check(Core.assign(s, Core.LORD_ID, null, null).ok and s.dungeons[1].bossId == null, "休ませることもできる")
	G.state = saved

# 生還者の宿：けがをして帰った人だけが泊まり、宿代はゴールドで入る（ユーザー指示 2026-12-25）
func inn_checks() -> void:
	# ミルカの提案は、2店目が軌道に乗ってから（3か月以上営業して黒字の店が2つ）
	var ask = Story.talks().filter(func(t): return t.id == "inn")[0]
	var shop := func(months: int, profit: float) -> Dictionary: return {"opened": true, "operatingMonths": months, "last": {"profit": profit, "pinch": 5}}
	var co := {"talksSeen": ["merchant", "secondStore"], "dungeons": [shop.call(9, 80.0)], "turn": 13}
	check(not ask.when.call(co), "店が1つのうちは、宿の提案は出ない")
	co.dungeons.append(shop.call(2, 30.0))
	check(not ask.when.call(co), "2店目が2か月目なら、まだ出ない")
	co.dungeons[1] = shop.call(3, -5.0)
	check(not ask.when.call(co), "2店目が赤字なら、まだ出ない")
	co.dungeons[1] = shop.call(3, 30.0)
	check(ask.when.call(co), "2店目が軌道に乗ると、宿の提案が出る")
	co.turn = 12
	check(not ask.when.call(co), "1年目のうちは、宿の提案は出ない")
	# ゾルガがあせる話：追いこした次の月から、1か月に1つずつ。抜き返されても続く
	var by_id := {}
	for t in Story.talks():
		by_id[t.id] = t
	var race := {"seed": 7, "turn": 15, "talksSeen": ["rivalPass"], "talkLog": {"turn": 15, "ids": ["rivalPass"]}, "lord": {"rank": 9}, "dungeons": []}
	check(not by_id["rivalSpy"].when.call(race), "追いこした月には、お忍びの話は出ない")
	race.turn = 16
	check(by_id["rivalSpy"].when.call(race) and not by_id["rivalOffer"].when.call(race), "次の月に、お忍びの話だけが出る")
	race.talksSeen.append("rivalSpy")
	race.lord.rank = 0
	check(by_id["rivalOffer"].when.call(race) and not by_id["rivalAlone"].when.call(race), "抜き返されていても、引きぬきの話が出る")
	race.talksSeen.append("rivalOffer")
	check(by_id["rivalAlone"].when.call(race), "そのあと、だれも来ないねぐらの話が出る")
	var host := {"id": 1, "race": "ゴブリン", "level": 1, "injury": 0, "stats": {"str": 5, "wis": 5, "cha": 5, "dex": 5, "agi": 5}, "licenses": [], "path": ""}
	var s := {"people": [host]}
	var d := {"id": "d", "hostId": 1, "inn": {"built": true, "price": "normal", "spa": false, "herb": false}}
	var guest := func(hp: float, outcome := "pinch") -> Dictionary: return {"outcome": outcome, "hpMax": 100.0, "steps": [{"hp": hp}]}
	var sim := {"adventurers": [guest.call(10.0), guest.call(40.0, "satisfied"), guest.call(60.0, "stressed"), guest.call(70.0), guest.call(100.0, "satisfied"), guest.call(0.0, "defeated")]}
	var m := Core.innMonth(s, d, sim)
	check(m.guests == 3 and m.heavy == 1 and m.mid == 1 and m.light == 1 and m.gold == 2 and m.gouged == 0, "けがをして帰った3人だけが泊まる（%s）" % [m])
	d.inn.price = "rip"
	var rip := Core.innMonth(s, d, sim)
	check(rip.guests == 2 and rip.gold == 3 and rip.gouged == 2, "ボッタクリは、軽いけがの人が泊まらず、いやがられる（%s）" % [rip])
	d.inn.spa = true
	check(Core.innMonth(s, d, sim).relaxed == 0 and Core.innMonth(s, d, sim).guests == 2, "ボッタクリの温泉は、口コミが上がらない")
	d.inn.price = "normal"
	var spa := Core.innMonth(s, d, sim)
	check(spa.guests == 4 and spa.light == 2 and spa.relaxed == 4 and spa.gold > m.gold and Core.innUpkeep(d) == 2, "温泉があると、軽いけがの人も泊まり、口コミが上がる（%s）" % [spa])
	d.inn.herb = true
	check(Core.innMonth(s, d, {"adventurers": [guest.call(10.0), guest.call(10.0)]}).gold == 4 and spa.gold < Core.innMonth(s, d, sim).gold + 1, "薬湯があると、重いけがの人の宿代が上がる")
	d.inn.herb = false
	d.inn.spa = false
	var crowd := {"adventurers": []}
	for i in 30:
		crowd.adventurers.append(guest.call(10.0))
	var full := Core.innMonth(s, d, crowd)
	check(full.guests == Core.innHost(s, d).beds and full.full == 30 - full.guests, "店主が見られる人数まで泊まれる（%d人）" % full.guests)
	host.stats.cha = 9
	check(Core.innMonth(s, d, crowd).gold > full.gold, "みりょくのある店主なら、宿代が増える")
	host.injury = 1
	check(Core.innMonth(s, d, crowd).gold == 0, "けがの店主は休む")
	host.injury = 0
	spa_checks()
	pharmacy_checks()
	medicine_checks()
	trip_checks()
	roster_checks()
	d.inn.built = false
	check(Core.innMonth(s, d, crowd).gold == 0, "宿がなければ泊まれない")

# 温泉（ユーザーの決定 2026-12-27）：温泉鑑定士が総務部にいると、宿に作れる
func spa_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	var d: Dictionary = G.newDungeon({"id": "d-spa", "name": "湯の店", "x": 100, "y": 100, "terrain": "plains"})
	s.dungeons = [d]
	s.maka = 200
	s.general = []
	check(not G.coreOp("buildSpa", [d.id]).ok, "宿がないと、温泉は作れない")
	d.inn = {"built": true, "price": "normal", "spa": false, "herb": false}
	check(not G.coreOp("buildSpa", [d.id]).ok and s.maka == 200, "資格がないと、温泉は作れない")
	s.people[0].licenses = ["onsen"]
	s.general = [s.people[0].id]
	check(G.coreOp("buildSpa", [d.id]).ok and d.inn.spa and s.maka == 200 - Core.SPA.cost, "温泉鑑定士が総務部にいると、温泉を作れる")
	check(not G.coreOp("buildSpa", [d.id]).ok and s.maka == 200 - Core.SPA.cost, "温泉は1つだけ（二重にはらわない）")
	G.state = keep

# 魔導薬局（ユーザーの決定 2026-12-27）：地図に建て、売店の薬を安くし、どの店番でも解毒薬を売れる
func pharmacy_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	s.material = 500
	s.dungeons.clear()
	s.talksSeen.append("tricks")
	s.general = []
	var spot = null
	var town: Dictionary = s.map.cities[0]
	for r in range(100, 400, 30):
		for k in 16:
			var p := {"x": float(roundi(town.x + cos(k * TAU / 16) * r)), "y": float(roundi(town.y + sin(k * TAU / 16) * r))}
			if spot == null and G.isLand(p) and G.inOpenLand(p) and s.map.cities.all(func(f): return G.distance(f, p) >= 60):
				spot = p
	s.build = {"type": "pharmacy", "kind": "cave", "size": 1, "armed": true, "relocateId": null}
	G.buildAt(spot)
	check(s.pharmacies.is_empty() and s.material == 500, "資格がないと、薬局は建てられない")
	var shop := {"clerkId": s.people[0].id, "stallPrice": "normal", "rooms": ["stall"]}
	var sold := {"stall": {"sold": 10, "cures": 4}}
	var before := Core.stallMonth(s, shop, sold)
	check(not Core.sellsCure(s, s.people[0]), "薬局も資格もなければ、解毒薬は売れない")
	s.people[0].licenses = ["herbalist"]
	s.general = [s.people[0].id]
	s.build.armed = true
	G.buildAt(spot)
	check(s.pharmacies.size() == 1 and s.material == 500 - Core.PHARMACY.cost and s.selected.type == "pharmacy" and G.validCompany(s), "魔導薬師が総務部にいると、地図に建てられる")
	check(Core.pharmacyProblem(s) != "", "薬局は、会社に1つだけ")
	s.people[0].licenses = []
	s.general = []
	check(Core.sellsCure(s, s.people[0]), "薬局があれば、どの店番でも解毒薬を売れる")
	var after := Core.stallMonth(s, shop, sold)
	check(after.sales == before.sales and before.cost == 9.0 and after.cost == 5.0, "薬局があると、仕入れが半分になる（%s→%s）" % [before.cost, after.cost])
	s.settlement = null
	if s.pharmacies.size():
		G.coreOp("demolish", [s.pharmacies[0].id, "pharmacy"])
	check(s.pharmacies.is_empty() and G.validCompany(s), "薬局を解体できる")
	G.state = keep

# 魔物飼育場（ユーザーの決定 2026-12-26）：地図に建て、ヴィータをエサに魔物を育てる
func farm_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	s.material = 500
	var spot = null
	var town: Dictionary = s.map.cities[0]
	for r in range(100, 400, 30):
		for k in 16:
			var p := {"x": float(roundi(town.x + cos(k * TAU / 16) * r)), "y": float(roundi(town.y + sin(k * TAU / 16) * r))}
			if spot == null and G.isLand(p) and G.inOpenLand(p) and (s.dungeons + s.map.cities).all(func(f): return G.distance(f, p) >= 60):
				spot = p
	s.build = {"type": "farm", "kind": "cave", "size": 1, "armed": true, "relocateId": null}
	G.buildAt(spot)
	check(s.farms.is_empty() and s.material == 500, "資格がないと、飼育場は建てられない")
	s.talksSeen.append("tricks")
	s.people[0].licenses = ["beastkeeper"]
	s.dungeons.clear()
	s.general = [s.people[0].id]
	s.build.armed = true
	G.buildAt(spot)
	check(s.farms.size() == 1 and s.material == 500 - Core.FARM.cost and s.selected.type == "farm" and G.validCompany(s), "魔獣飼養管理士が総務部にいると、地図に建てられる")
	if s.farms.is_empty():
		G.state = keep
		return
	check(Core.farmProblem(s) != "", "飼育場は、会社に1つだけ")
	s.general = []
	var f: Dictionary = s.farms[0]
	s.research.monsterLevel = 5
	check(not G.setFarm(f.id, "slime:lv2"), "育つのは Lv1 だけ")
	s.research.monsterLevel = 1
	f.terrain = "swamp"
	check(not G.setFarm(f.id, "gargoyle:lv1") and G.setFarm(f.id, "slime:lv1"), "研究していない魔物は育てられない")
	var plan := G.farmPlan(f, "slime:lv1")
	f.terrain = "mountain"
	check(plan.fit and plan.count > G.farmPlan(f, "slime:lv1").count, "すきな土地だと、多く育つ")
	f.terrain = "swamp"
	check(G.farmPlan(f, "gargoyle:lv1").months > plan.months, "強い魔物ほど、時間がかかる")
	var had: int = int(s.monsters.get("slime:lv1", 0))
	s.vita = plan.feed - 1
	var r := Core.farmMonth(s, G.price_fn())
	check(f.grown == 0 and f.last.hungry and s.vita == plan.feed - 1 and r.feed == 0, "エサが足りない月は育たない")
	s.vita = plan.feed * plan.months + 3
	for i in plan.months:
		check(int(s.monsters.get("slime:lv1", 0)) == had, "育ちきるまでは、増えない")
		r = Core.farmMonth(s, G.price_fn())
	check(int(s.monsters["slime:lv1"]) == had + plan.count and s.vita == 3 and f.grown == 0 and f.last.count == plan.count and G.validCompany(s), "育つと手持ちに入り、エサの分のヴィータが減る")
	# 月をしめて、帳簿に「育てた魔物」と「エサ」がのり、ヴィータの獲得高はへらない
	s.vita = 500
	f.grown = plan.months - 1
	var pl0: Dictionary = s.books.pl.duplicate()
	G.advanceMonth()
	var pl: Dictionary = s.books.pl
	check(absf(pl.get("farmGain", 0) - pl0.get("farmGain", 0) - plan.count * G.monsterCost("slime:lv1")) < 0.01 and absf(pl.get("farmFeed", 0) - pl0.get("farmFeed", 0) + plan.feed * Core.VITA.base) < 0.01, "帳簿に、育てた魔物とエサがのる")
	check(absf(pl.get("soulGain", 0) - pl0.get("soulGain", 0)) < 0.01 and absf(pl.get("other", 0) - pl0.get("other", 0)) < 0.02, "ヴィータの獲得高は、エサの分でへらない（%s・%s）" % [pl.get("soulGain", 0), pl.get("other", 0)])
	check(G.validCompany(s), "飼育場のある会社は正しい")
	s.settlement = null
	f.grown = 1
	G.setFarm(f.id, "slime:lv1")
	check(f.grown == 1, "同じ魔物を選び直しても、育ちはもどらない")
	G.setFarm(f.id, null)
	check(f.grown == 0 and f.breed == null, "休ませると、育ちは初めから")
	G.coreOp("demolish", [f.id, "farm"])
	check(s.farms.is_empty() and G.validCompany(s), "飼育場を解体できる")
	G.state = keep

# 宝箱は、来た人それぞれが1度ずつ開けられる（ユーザー指示 2026-12-23）
func chest_checks() -> void:
	var g: Array = preload("res://tools/layout_compare.gd").layouts(1000)["奥引き込み"].duplicate()
	g[12 * Core.GRID_W + 13] = "path"  # 宝箱を1つだけにする
	check(g.count("treasure") == 1, "宝箱は1つ")
	var go := func(coins: int) -> Dictionary:
		var ch := {"coins": coins}
		return Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 40, "level": 4, "monsterPower": 30.0, "monsterCount": 24, "bossPower": 5.0,
			"chest": ch, "items": Core.chestItemsFor(ch), "forge": {}, "seed": "chest", "dark": false, "mix": null})
	var count := func(res: Dictionary, ev: String) -> int:
		return res.adventurers.filter(func(a): return a.steps.any(func(st): return st.event == ev)).size()
	var full: Dictionary = go.call(99)
	check(count.call(full, "loot") > 10 and count.call(full, "empty") == 0 and full.chestShort == 0, "宝箱が1つでも、宝があれば開けた全員が取れる（%d人）" % count.call(full, "loot"))
	check(Core.chestServings({"coins": 3}) == {"coins": 30} and Core.chestUsed({"coins": 3, "sword": 1}, {"coins": 19, "sword": 10}) == {"coins": 2, "sword": 0}, "宝1個で10人分。1人でも 開けた宝は 1個へる")
	var few: Dictionary = go.call(3)
	check(count.call(few, "loot") >= 3 and few.chestShort > 0 and few.chestShort == count.call(few, "empty"), "宝が3人分なら、残りの人は からっぽ（%d人）" % few.chestShort)

# M&A：まねっこは冒険者を取り、買うと子会社になって もうけを送り、のれんを償却する
func copycat_checks() -> void:
	var c := {"id": "copy-1", "name": "まねっこ洞くつ", "x": 100.0, "y": 100.0, "kind": "cave", "size": 1, "from": "d1", "month": 9, "owned": false, "bought": 0,
		"profit": 10, "upkeep": 5, "assets": 50, "goodwill": 10 * Core.GOODWILL_MONTHS, "goodwillLeft": 0.0, "lastIncome": 0}
	var d := {"id": "d1"}
	var s := {"seed": 5, "turn": 10, "maka": 100, "copycats": [c]}
	check(Core.validCopycats(s), "まねっこの記録は正しい")
	check(is_equal_approx(Core.copyFactor(s, d), Core.COPY_STEAL) and Core.copyFactor(s, {"id": "d2"}) == 1.0, "まねされた店だけ冒険者を取られる")
	check(Core.copyPrice(c) == 50 + 10 * Core.GOODWILL_MONTHS, "買う値段 ＝ 純資産＋のれん（%d）" % Core.copyPrice(c))
	var no := Core.buyCopycat(s, "copy-1")
	check(not no.ok and not c.owned and s.maka == 100, "お金が足りないと買えない")
	s.maka = 200
	var yes := Core.buyCopycat(s, "copy-1")
	check(yes.ok and c.owned and c.bought == 10 and s.maka == 200 - Core.copyPrice(c) and c.goodwillLeft == c.goodwill, "買うと子会社になる")
	check(Core.subsidiaryValue(s) == c.assets + c.goodwill, "子会社のねうち ＝ 純資産＋残りの のれん")
	check(Core.copyFactor(s, d) == 1.0, "子会社は冒険者を取らない")
	check(not Core.buyCopycat(s, "copy-1").ok, "二度は買えない")
	check(Core.validCopycats(s), "買ったあとも正しい")
	var same := Core.subsidiaryMonth(s, 10)
	check(same.income == 0 and same.amort == 0, "買った月は、まだもうけが来ない")
	var total := 0
	for m in range(11, 11 + Core.GOODWILL_AMORT + 5):
		var r := Core.subsidiaryMonth(s, m)
		total += r.income
		check(r.income >= int(c.profit * 0.7) - 1 and r.income <= int(c.profit * 1.3) + 1, "子会社のもうけは0.7〜1.3倍（%d）" % r.income)
	check(c.goodwillLeft == 0.0 and Core.subsidiaryValue(s) == c.assets, "のれんは%dか月で償却し終わる" % Core.GOODWILL_AMORT)
	check(total > 0, "子会社はもうけを送ってくる（合計%d）" % total)
	c.goodwillLeft = c.goodwill + 1.0
	check(not Core.validCopycats(s), "のれんの 残が のれんより多いのはだめ")
	c.goodwillLeft = 0.0
	c.owned = false
	check(not Core.validCopycats(s), "買っていないのに買った月があるのはだめ")

# 種族：採用候補の表の種族は、能力値・名前・製作・部の働きがそろい、効き目は上限と下限の中
# 冒険者の職業（ノーマル・戦士・魔法使い・僧侶・シーフ）：Lvで職業がつき、職業ごとに働きがちがう
# 魔物との戦い1回で、体力の何割をけずられたか（平均）。痛い人は倒れる前に帰るので、倒れた数ではくらべられない
func fight_pain(r: Dictionary) -> float:
	var sum := 0.0
	var n := 0
	for a in r.adventurers:
		for st in a.steps:
			if st.event in ["win", "fall"] and str(st.get("opponent", "")) in ["lair", "guard", "surprise", "ambush"]:
				sum += float(st.damage) / a.hpMax
				n += 1
	return sum / maxi(1, n)

func job_count(sim: Dictionary, ev: String) -> int:
	var n := 0
	for a in sim.adventurers:
		for st in a.steps:
			if st.event == ev:
				n += 1
	return n

# ワナで受けたきずの合計（倒れたときのきずもふくむ）
func trap_damage(r: Dictionary) -> float:
	var sum := 0.0
	for a in r.adventurers:
		for st in a.steps:
			if st.event == "trap" or (st.event == "fall" and st.get("opponent") == "trap"):
				sum += float(st.get("damage", 0.0))
	return sum

# ワナの種類を置く・かえる・うめる・もとにもどす
func trap_kind_checks() -> void:
	var W := Core.GRID_W
	var dd := layout(2, false)
	dd["id"] = "k1"
	dd["rocks"] = []
	dd["name"] = "テスト"
	dd["trapKinds"] = {}
	var co := {"dungeons": [dd], "material": 99, "maka": 99, "talksSeen": [], "remodeled": false, "unlocks": {"start": 1, "light": 1, "monsters": 1, "comfort": 1, "tricks": 1},
		"people": [{"id": "p1", "licenses": ["trapper", "seal"]}], "general": ["p1"]}
	var at := -1
	for i in dd.rooms.size():
		if dd.rooms[i] == "path":
			at = i
			break
	var r1 := Core.placeRoom(co, "k1", at, "trap", "weight")
	check(bool(r1.ok) and dd.rooms[at] == "trap" and dd.trapKinds == {str(at): "weight"} and co.material == 94, "ワナを種類つきで置ける（素材5）: %s" % r1.message)
	var r2 := Core.placeRoom(co, "k1", at, "trap", "seal")
	check(bool(r2.ok) and bool(r2.changed) and dd.trapKinds[str(at)] == "seal" and co.material == 94, "置いたワナの上に置くと種類だけ 変わる（素材なし）")
	var r3 := Core.placeRoom(co, "k1", at, "trap", "arrow")
	check(bool(r3.ok) and dd.trapKinds.is_empty() and dd.rooms[at] == "trap", "矢のワナにすると記録は消える")
	check(not bool(Core.placeRoom(co, "k1", at, "trap", "fire").ok), "ないワナの種類は置けない")
	Core.placeRoom(co, "k1", at, "trap", "curse")
	var before: Array = dd.rooms.duplicate()
	var kinds: Dictionary = Core.trapKindsOf(dd)
	Core.placeRoom(co, "k1", at, "path")
	check(dd.rooms[at] == "path" and dd.trapKinds.is_empty(), "ワナを床にすると種類の記録も消える")
	var u := Core.undoRooms(co, "k1", before, 0, 0, kinds)
	check(bool(u.ok) and Core.trapKindAt(dd, at) == "curse", "元にもどすと ワナの種類ももどる")
	check(not bool(Core.undoRooms(co, "k1", before, 0, 0, {"5": "fire"}).ok), "こわれたワナの記録では もどせない")
	check(Core.trapKindAt(dd, at - 1 if at > 0 else at + 1) == "arrow", "ワナでないマスは矢のワナあつかい")
	Core.resetRooms(co, "k1")
	check(dd.trapKinds.is_empty(), "全部うめると ワナの種類も消える")
	check(Core.monsterFoeText("slime").begins_with("戦士に強い") and Core.monsterFoeText("rat") == "", "魔物の説明の「○○に強い」")

func job_checks() -> void:
	var g := Core.simpleRooms()
	for x in [2, 3, 4]:
		g[9 * Core.GRID_W + x] = "trap"
	var d := {"kind": "tower", "size": 1, "rooms": g, "entranceWide": true}
	var chest := {"coins": 20, "mimic": 10}
	var base := {"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": 120, "level": 1, "monsterPower": 30, "bossPower": 50, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "jobs", "dark": false, "mix": null}
	var lv1 := Sim.run(base.duplicate(true))
	check(lv1.adventurers.all(func(a): return a.level > 1 or a.job == "normal") and lv1.adventurers.any(func(a): return a.level == 1), "Lv1の冒険者は みんなノーマル冒険者")
	var hi := base.duplicate(true)
	hi.level = 6
	var r6 := Sim.run(hi)
	var jobs := {}
	var sum := 0
	for j in Sim.JOB_IDS:
		for k in Sim.OUTCOMES:
			sum += int(r6.byJob[j][k])
	for a in r6.adventurers:
		jobs[a.job] = true
	check(jobs.size() == Sim.JOB_IDS.size() and sum == int(r6.visitors), "Lv6になると 5つの職業がそろって来る（%s）" % str(jobs.keys()))
	var walk := Sim.sample(r6)
	check(walk.all(func(a): return Sim.JOB_IDS.has(a.job)) and Sim.valid_walk(walk), "残す足取りに職業が入り、検証を通る")
	var bad_walk: Array = walk.duplicate(true)
	bad_walk[0].job = "ninja"
	check(not Sim.valid_walk(bad_walk), "知らない職業の足取りは不正")
	var forced := func(job: String, extra := {}) -> Dictionary:
		var inp: Dictionary = hi.duplicate(true)
		inp.job = job
		inp.merge(extra, true)
		return Sim.run(inp)
	var normal: Dictionary = forced.call("normal")
	var thief: Dictionary = forced.call("thief")
	check(job_count(thief, "spot:trap") > job_count(normal, "spot:trap") * 1.5, "シーフはワナをよく見ぬく（%d → %d）" % [job_count(normal, "spot:trap"), job_count(thief, "spot:trap")])
	check(job_count(thief, "spot:mimic") > job_count(normal, "spot:mimic"), "シーフはミミックをよく見ぬく")
	var warrior: Dictionary = forced.call("warrior")
	var mage: Dictionary = forced.call("mage")
	var pain := [0.0, 0.0, 0.0]  # 1回だけだと ゆれるので、8回の平均
	for k in 8:
		for q in 3:
			pain[q] += fight_pain(forced.call(["warrior", "normal", "mage"][q], {"seed": "pain%d" % k})) / 8
	check(pain[0] < pain[1] and pain[2] > pain[0] * 1.3, "戦士は1回の戦いが軽く、魔法使いは痛い（戦士%.2f・ふつう%.2f・魔法使い%.2f）" % pain)
	var priest: Dictionary = forced.call("priest")
	check(job_count(priest, "pray") > 0 and job_count(normal, "pray") == 0, "僧侶だけが ピンチでいのって回復する")
	var undead_n: Dictionary = forced.call("normal", {"undead": 1.0})
	var falls := func(extra: Dictionary) -> int:  # 種を4つ変えた合計（1つの種だけだと、たまたまで ひっくり返る）
		var n := 0
		for sd in 4:
			var ask: Dictionary = {"visitors": 150, "seed": "q%d" % sd}
			ask.merge(extra)
			n += int(forced.call("priest", ask).counts.defeated)
		return n
	var priest_plain: int = falls.call({"undead": 0.0})
	var undead_p: int = falls.call({"undead": 1.0})
	check(undead_p < priest_plain, "僧侶はゾンビ・スケルトン・ゴーストに強い（%d → %d）" % [priest_plain, undead_p])
	check(int(undead_n.counts.defeated) == int(normal.counts.defeated), "ノーマル冒険者には ゾンビなどの割合は関係ない")
	# 苦手な魔物（input.foe）：その職業の相手のときだけ魔物が強い
	var priest_same: Dictionary = forced.call("priest", {"undead": 0.0, "visitors": 400})
	var foe_p: Dictionary = forced.call("priest", {"foe": {"priest": 1.0}, "visitors": 400})
	check(fight_pain(foe_p) > fight_pain(priest_same) * 1.05, "僧侶は苦手な魔物（大グモ）が多いと、戦いが痛い（%.2f → %.2f）" % [fight_pain(priest_same), fight_pain(foe_p)])
	check(int(forced.call("normal", {"foe": {"priest": 1.0}}).counts.defeated) == int(normal.counts.defeated), "ほかの職業の苦手な魔物は関係ない")
	# ワナの種類（input.trapKinds）：ねらった職業に よくきき、ほかの人には弱い
	var kinds_of := func(kind: String) -> Dictionary:
		var out := {}
		var k: Dictionary = Core.TRAP_KINDS[kind]
		for x in [2, 3, 4]:
			out[str(9 * Core.GRID_W + x)] = {"job": k.job, "hit": k.hit, "other": k.other, "noSpot": k.get("noSpot", false), "weaken": k.get("weaken", 1.0)}
		return out
	var w_plain: float = trap_damage(forced.call("warrior", {"visitors": 300}))
	var w_weight: float = trap_damage(forced.call("warrior", {"visitors": 300, "trapKinds": kinds_of.call("weight")}))
	var n_weight: float = trap_damage(forced.call("normal", {"visitors": 300, "trapKinds": kinds_of.call("weight")}))
	var n_plain: float = trap_damage(forced.call("normal", {"visitors": 300}))
	check(w_weight > w_plain * 1.5, "重りの床は戦士に よくきく（きず %.0f → %.0f）" % [w_plain, w_weight])
	check(n_weight < n_plain * 0.8, "重りの床は ほかの人には弱い（きず %.0f → %.0f）" % [n_plain, n_weight])
	var m_plain: Dictionary = forced.call("mage", {"visitors": 300})
	var m_seal: Dictionary = forced.call("mage", {"visitors": 300, "trapKinds": kinds_of.call("seal")})
	check(fight_pain(m_seal) > fight_pain(m_plain) * 1.05, "魔封じの床にかかった魔法使いは、そのあとの戦いが痛い（%.2f → %.2f）" % [fight_pain(m_plain), fight_pain(m_seal)])
	var t_double: Dictionary = forced.call("thief", {"visitors": 300, "trapKinds": kinds_of.call("double")})
	var t_plain: Dictionary = forced.call("thief", {"visitors": 300})
	check(job_count(t_double, "spot:trap") < job_count(t_plain, "spot:trap"), "二重のワナはシーフに見ぬかれにくい（%d → %d）" % [job_count(t_plain, "spot:trap"), job_count(t_double, "spot:trap")])
	# 鍵の扉：鍵がないと ふつうの人は通れないが、シーフはあけて通る
	var gd := Core.simpleRooms()
	var door_at: int = -1
	for i in gd.size():
		if gd[i] == "path" and i % Core.GRID_W > 3:
			door_at = i
			break
	gd[door_at] = "door"
	var dinp: Dictionary = hi.duplicate(true)
	dinp.rooms = gd
	dinp.job = "thief"
	check(job_count(Sim.run(dinp), "pick") > 0, "シーフは鍵なしで鍵の扉をあける")
	dinp.job = "normal"
	check(job_count(Sim.run(dinp), "pick") == 0, "ノーマル冒険者は鍵がないと扉をあけない")
	var m := Core.monsterEffects({"garrison": {"zombie:lv1": 5, "slime:lv1": 5}}, 3, null, func(k): return 2.0)
	check(m.undead > 0.4 and m.undead < 0.6 and m.ghost == 0.0, "魔物の力のうち、ゾンビなどの割合が出る")
	for n in Core.NAMED:
		check(Sim.JOBS.has(n.get("job", "")), "ネームド冒険者%sに職業がある" % n.name)

# 街の名前：候補が足りていて重ならず、種で ちがう名前になる（ユーザー指示：種類をふやす）
func city_name_checks() -> void:
	var G = load("res://scripts/core/game_core.gd")
	var names: Array = G.cityNames(7)
	check(G.NAMES.size() >= G.CITY_COUNT * 3, "街の名前の候補が街の数の3倍以上ある")
	var uniq := {}
	for n in G.NAMES:
		uniq[n] = true
	check(uniq.size() == G.NAMES.size(), "街の名前の候補が重ならない")
	check(names.size() == G.NAMES.size() and names == G.cityNames(7), "街の名前のまぜかたは種で決まる")
	var firsts := {}
	for seed in 20:
		firsts[str(G.cityNames(seed).slice(0, G.CITY_COUNT))] = true
	check(firsts.size() >= 15, "種がちがうと 街の名前の組み合わせもちがう")
	var m: Dictionary = G.generateMap(12345)
	var used := {}
	for c in m.cities:
		used[c.name] = true
	check(used.size() == m.cities.size(), "地図の街の名前が重ならない")

# 募集：出すと採用費。次の月に応募者が来て、その月だけ採用できる
func recruit_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(13579)
	var s: Dictionary = G.state
	s.maka = 200
	check(not Core.recruitOpen(s) and not Core.recruitPending(s), "初めは応募者がいない")
	check(not bool(Core.hire(s, 0).ok), "募集を出す前は採用できない")
	var r := Core.postRecruit(s)
	check(bool(r.ok) and s.maka == 200 - Core.RECRUIT_FEE and Core.recruitPending(s) and not Core.recruitOpen(s), "募集を出すと採用費をはらい、今月は まだ応募者がいない")
	check(not bool(Core.postRecruit(s).ok) and s.maka == 200 - Core.RECRUIT_FEE, "同じ月に2回は出せない")
	check(not bool(Core.hire(s, 0).ok), "募集を出した月は、まだ採用できない")
	s.turn += 1
	check(Core.recruitOpen(s) and not Core.recruitPending(s), "次の月に応募者が来る")
	var h := Core.hire(s, 0)
	check(bool(h.ok), "応募者を採用できる: %s" % h.get("message", ""))
	check(bool(Core.postRecruit(s).ok) and Core.recruitPending(s), "応募者がいる月にも、来月の募集を出せる")
	s.hired.posted = s.turn - 1
	s.turn += 1
	check(not Core.recruitOpen(s), "応募者は来た月だけ（次の月にはいない）")
	s.maka = 0
	check(not bool(Core.postRecruit(s).ok), "お金が足りないと募集を出せない")
	G.state = keep

func city_kind_checks() -> void:
	# 職業のえらび方：倍率をつけるとその職業がふえ、chance を下げるとノーマルがふえる
	var count := func(bias: Dictionary) -> Dictionary:
		var c := {}
		for id in 2000:
			var j := Sim.Walker.pick_job("explorer", 5, 777, id, bias)
			c[j] = int(c.get(j, 0)) + 1
		return c
	var plain: Dictionary = count.call({})
	check(plain == count.call({}), "職業の選び方は種で決まる")
	var mage: Dictionary = count.call({"jobs": {"mage": 3.0}, "chance": 1.0})
	check(int(mage.get("mage", 0)) > int(plain.get("mage", 0)) * 1.5, "魔法の町の近くは魔法使いが増える（%s → %s）" % [plain.get("mage", 0), mage.get("mage", 0)])
	var calm: Dictionary = count.call({"jobs": {}, "chance": 0.5})
	check(int(calm.get("normal", 0)) > int(plain.get("normal", 0)) * 1.5, "村の近くはノーマルが増える（%s → %s）" % [plain.get("normal", 0), calm.get("normal", 0)])
	var keep: Dictionary = G.state
	G.state = G.initialState(24680)
	var home: Dictionary = G.cityKinds().duplicate()
	var kinds_home := {}
	for c in G.state.map.cities:
		check(G.CITY_KINDS.has(G.cityKind(c)), "街の種類は決まった中から（%s）" % G.cityKind(c))
		kinds_home[G.cityKind(c)] = true
		check(G.cityKind(c) == "castle" if Core.truthy(c.get("capital")) else G.cityKind(c) != "castle", "首都は城下町、ほかは城下町にならない")
	check(kinds_home.has("magic") and kinds_home.has("temple"), "最初の土地には魔法の町と神殿の町がある")
	check(is_same(G.cityKinds(), G.cityKinds()), "街の種類は地図が同じあいだ作り直さない")
	# 土地ごとの むずかしさ：開く前と後で同じ。どの種でも4つの段がそろう
	var lands_before := {}
	for c in G.state.map.outer.cities:
		lands_before[c.id] = [G.landOf(c).name, G.landOf(c).rank]
	check(G.state.map.cities.all(func(c): return G.landOf(c).rank == 0), "最初の土地は、みんな やさしい")
	for sd in [1000, 8919, 16838, 5, 77]:
		G.state = G.initialState(sd)
		var got := {}
		for c in G.state.map.outer.cities:
			got[G.landOf(c).rank] = true
		check(got.size() == 3 and not got.has(0), "種%dの外の土地に、3つの段がそろう（%s）" % [sd, got.keys()])
	G.state = G.initialState(24680)
	Core.openFrontier(G.state)
	check(G.state.map.cities.filter(func(c): return Core.truthy(c.get("outer"))).all(func(c): return lands_before[c.id] == [G.landOf(c).name, G.landOf(c).rank]), "外の土地が開いても、難しさは変わらない")
	for c in G.state.map.cities:
		var near0 := {"d": 150.0, "city": c}
		var easy := {"d": 150.0, "city": {"id": "none"}}
		check(absf(G.dungeonDemand(c.x, c.y, "plains", 20, 3, near0) - G.dungeonDemand(c.x, c.y, "plains", 20, 3, easy) * G.landRank(c).people) < 0.001, "難しい土地ほど、客が多い")
	var hard: Dictionary = G.state.map.cities.filter(func(c): return G.landOf(c).rank == 3)[0]
	for a in 32:
		var hp := {"x": hard.x + 150 * cos(a * TAU / 32), "y": hard.y + 150 * sin(a * TAU / 32)}
		var hr = G.cityAccess(hp.x, hp.y) if G.isLand(hp) else null
		if hr != null and hr.city.id == hard.id:
			var hd := G.newDungeon({"id": "d-land", "name": "外", "x": hp.x, "y": hp.y, "terrain": "plains", "size": 1})
			hd.operatingMonths = 9
			var lv3 := G.adventurerLevel(hd)
			hard.outer = false  # むずかしさのない土地とくらべる
			G._land_map = null
			var lv0 := G.adventurerLevel(hd)
			hard.outer = true
			G._land_map = null
			check(lv3 == lv0 + 3 or G.landOf(hard).rank != 3, "超難しい土地は、客のLvが3高い（%d→%d）" % [lv0, lv3])
			break
	Core.openFrontier(G.state)
	var changed := 0
	var kinds_outer := {}
	for c in G.state.map.cities:
		if home.has(str(c.id)) and home[str(c.id)] != G.cityKind(c):
			changed += 1
		if Core.truthy(c.get("outer")):
			kinds_outer[G.cityKind(c)] = true
	check(changed == 0, "外の土地を開いても、最初の土地の街の種類は変わらない")
	check(kinds_outer.has("magic") and kinds_outer.has("temple"), "外の土地にも魔法の町と神殿の町がある")
	var again: Dictionary = G.initialState(24680)
	Core.openFrontier(again)
	var first: Dictionary = G.cityKinds().duplicate()
	G.state = again
	check(G.cityKinds() == first, "同じ種なら、街の種類も同じ")
	var c0: Dictionary = G.state.map.cities[0]
	check(G.crowdText(c0).begins_with("冒険者：") and G.crowdText(null) == "", "客層の文")
	var d := {"x": c0.x + 200.0, "y": c0.y}
	var bias := G.jobBias(d)
	var route = G.cityAccess(d.x, d.y)
	check(route == null or bias.get("kind") == G.cityKind(route.city), "店の客層は、冒険者が来る街の種類で決まる")
	G.state = keep

func siting_checks() -> void:
	check(G.siteGrade(null) == "none" and G.siteGrade(0.0) == "near" and G.siteGrade(150.0) == "watch" and G.siteGrade(260.0) == "good" and G.siteGrade(400.0) == "far" and G.siteGrade(600.0) == "none", "立地のよさは街からの道のりで5つに分かれる")
	check(G.siteGradeText("good", true).begins_with("◎") and G.siteGradeText("none", false).contains("道がない") and G.siteGradeText("none", true).contains("遠すぎ"), "立地の札の文")
	var keep: Dictionary = G.state
	G.state = G.initialState(12345)
	var s: Dictionary = G.state
	var f: Dictionary = G.siteField()
	var grid: Dictionary = G.travelGrid()
	var same := 0
	var total := 0
	var counts := {}
	for i in range(0, grid.points.size(), 5):
		if not grid.land[i] or not G.inOpenLand(grid.points[i]):
			continue
		var p: Dictionary = grid.points[i]
		var near = G.cityAccess(p.x, p.y)
		var d: float = f.dist[i]
		var g := G.siteGrade(null if is_inf(d) else d)
		counts[g] = true
		total += 1
		if g == G.siteGrade(near.d if near != null else null):
			same += 1
	check(total > 50 and same >= total * 0.8, "地図の色の目安は、本当の道のりの判定とおおむね同じ（%d / %d）" % [same, total])
	check(counts.has("good") and counts.has("near"), "最初の土地には、ちょうどよい所と近すぎる所がある")
	check(is_same(G.siteField(), f), "立地の目安は、地図が同じあいだ作り直さない")
	var talk = Story.armedTalk(s)
	check(talk == null, "建設の場所選びの前は、選び方の会話は出ない")
	s.introSeen = true
	s.build.armed = true
	s.build.type = "dungeon"
	talk = Story.armedTalk(s)
	check(talk != null and talk.id == "firstSite", "1店目の場所えらびでは、光る場所の説明が出る")
	s.talksSeen.append("firstSite")
	check(Story.armedTalk(s) == null, "説明は1回だけ。2店目用の選び方の会話は出ない")
	s.dungeons.append({})
	talk = Story.armedTalk(s)
	check(talk != null and talk.id == "siting", "2店目の場所選びで、選び方の会話が出る")
	s.dungeons.pop_back()
	ten_year_checks()
	treasure_rank_checks()
	first_store_checks()
	G.state = s
	s.build.type = "mine"
	check(Story.armedTalk(s) == null, "工場の場所選びでは、選び方の会話は出ない")
	G.state = keep

# 次の階（ユーザー指示 2026-12-24）：階をふやす・階段・客が進むかどうか
func below_checks() -> void:
	var F := Core.GRID_CELLS
	var dd := layout(3, false)
	dd.merge({"id": "d1", "rocks": [], "name": "テスト", "terrain": "plains", "investedMaterials": 0, "trapKinds": {}, "garrison": {}})
	var co := {"dungeons": [dd], "material": 999, "maka": 999, "talksSeen": [], "remodeled": false, "unlocks": {"start": 1, "light": 1, "monsters": 1, "comfort": 1, "tricks": 1}, "settlement": null, "outcome": "", "people": [{"id": "p1", "licenses": ["architect", "architect1"]}], "general": ["p1"]}
	check(Core.belowQuote(dd) == null and not bool(Core.digBelow(co, "d1").ok), "小さい店では階を増やせない")
	check(not bool(Core.placeRoom(co, "d1", 5 * W + 4, "stairs").ok), "階を増やすまで階段は置けない")
	dd.size = 2
	var cost: int = Core.belowQuote(dd)
	var made := Core.digBelow(co, "d1")
	check(bool(made.ok) and co.material == 999 - cost and Core.floorsOf(dd) == 2, "中の店で、素材をはらって階を増やせる")
	Core.placeRoom(co, "d1", 5 * W + 4, "stairs")
	Core.placeRoom(co, "d1", 5 * W + 6, "stairs")
	check(dd.rooms.count("stairs") == 1 and dd.rooms.count("landing") == 1 and dd.rooms[5 * W + 4] == "path" and dd.rooms[5 * W + 6 + F] == "landing" and dd.rooms[5 * W + 4 + F] == "path", "階段は1組だけ。動かすと、出口もいっしょに動く")
	check(not bool(Core.placeRoom(co, "d1", 5 * W + 6 + F, "path").ok) and not bool(Core.placeRoom(co, "d1", 5 * W + 9 + F, "stairs").ok), "階段の出口は、次の階では動かせない")
	check(not bool(Core.placeRoom(co, "d1", F, "entrance").ok), "入口は、初めの階だけ")
	# ボスを次の階へ：はじめの階から、階段だけでつながる
	for x in range(7, 14):
		Core.placeRoom(co, "d1", 5 * W + x + F, "path")
	Core.placeRoom(co, "d1", 5 * W + 13 + F, "boss")
	Core.placeRoom(co, "d1", 5 * W + 12 + F, "treasure")
	var st := Core.roomStats(dd)
	check(bool(st.ok) and dd.rooms.count("boss") == 1 and int(st.boss) == 5 * W + 13 + F and int(st.bossDist) == 14, "ボスを次の階へ動かせて、道のりは階段をこえて数える（%s・%d）" % [st.problem, st.bossDist])
	check(Core.validRooms(dd.rooms) and Core.insideArea(dd), "2つの階の方眼紙は正しい")
	var broken: Array = dd.rooms.duplicate()
	broken[5 * W + 6 + F] = "path"
	check(not Core.validRooms(broken) and not Core.validRooms(dd.rooms.slice(0, F + 10)), "階段の片方だけ・半ぱな長さの方眼紙は正しくない")
	var sim := func(d: Dictionary, monsters := 0.0) -> Dictionary:
		var chest := {"coins": 200}
		return Sim.run({"rooms": d.rooms, "cols": 30, "rows": 30, "comfort": Core.roomComfort(d), "visitors": 120, "level": 3, "monsterPower": monsters, "bossPower": 0.01, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "below", "dark": false, "mix": null})
	var r: Dictionary = sim.call(dd)
	var went: Array = r.adventurers.filter(func(a): return a.steps.any(func(q): return int(q.cell) >= F))
	check(int(r.downs[0].get("go", 0)) > 0 and went.size() == int(r.downs[0].go), "階段で進むと決めた人だけが、次の階を歩く（%d人・%s）" % [went.size(), str(r.downs)])
	check(went.all(func(a): return a.outcome == "defeated" or (int(a.back[-1]) if a.back.size() else int(a.steps[-1].cell)) == 5 * W), "次の階から、入口まで歩いて帰ってくる")
	check(Sim.valid_walk(Sim.sample(r)), "2つの階の足どりを記録できる")
	# 作りかたで変わる：はじめの階が暗いと、つかれて進まない
	var dark: Dictionary = dd.duplicate(true)
	dark.kind = "cave"
	for x in range(1, 7):
		if dark.rooms[5 * W + x] == "torch":
			dark.rooms[5 * W + x] = "path"
	var calm: Dictionary = Core.roomComfort(dd)
	var tired: Dictionary = Core.roomComfort(dark)
	check(float(tired.stress[5 * W + 4]) > float(calm.stress[5 * W + 4]), "暗い道は、階段までにつかれる")
	var w: Sim.Walker = Sim.Walker.new()
	w.cell = 0; w.hp = 10; w.hp_max = 10; w.stress = 0; w.stress_limit = 20; w.joy = 10; w.goal = 10; w.nerve = 1.0
	check(w.down_choice() == "go", "楽しくて元気なら進む")
	w.hp = 5
	check(w.down_choice() == "hurt", "けがをしていると進まない")
	w.hp = 10; w.stress = 15
	check(w.down_choice() == "tired", "つかれていると進まない")
	w.stress = 0; w.joy = 1
	check(w.down_choice() == "dull", "つまらないと進まない")
	# 4つの階まで（ユーザー指示）。階段を1つずつ下りて、いちばん下のボスまで
	Core.digBelow(co, "d1")
	Core.digBelow(co, "d1")
	check(Core.floorsOf(dd) == 4 and Core.belowQuote(dd) == null and not bool(Core.digBelow(co, "d1").ok), "階は4つまで")
	check(dd.rooms[5 * W + 6] == "stairs" and dd.rooms[5 * W + 6 + F] == "landing", "階を増やしても、前の階の階段は残る")
	check(not bool(Core.placeRoom(co, "d1", 5 * W + 6 + F, "stairs").ok), "階段の出口の上に、次の階段は置けない")
	check(not bool(Core.placeRoom(co, "d1", 5 * W + 9 + F * 3, "stairs").ok), "最後の階に階段は置けない")
	for q in [[10, 1], [7, 2]]:
		Core.placeRoom(co, "d1", 5 * W + q[0] + F * q[1], "stairs")
		for x in range(7, 11):
			Core.placeRoom(co, "d1", 5 * W + x + F * (q[1] + 1), "path")
	Core.placeRoom(co, "d1", 5 * W + 10 + F * 3, "boss")
	Core.placeRoom(co, "d1", 5 * W + 9 + F * 3, "treasure")
	st = Core.roomStats(dd)
	check(bool(st.ok) and dd.rooms.count("stairs") == 3 and dd.rooms.count("landing") == 3 and int(st.boss) / F == 3 and Core.validRooms(dd.rooms), "4つの階が階段でつながり、ボスまで道がある（%s）" % st.problem)
	var deep: Dictionary = sim.call(dd)
	var bottom: Array = deep.adventurers.filter(func(a): return a.steps.any(func(q): return int(q.cell) >= F * 3))
	check(deep.downs.size() == 3 and bottom.size() > 0 and bottom.size() == int(deep.downs[2].get("go", 0)), "地下4階まで行く人がいる（%s）" % str(deep.downs))
	check(bottom.all(func(a): return a.outcome == "defeated" or (int(a.back[-1]) if a.back.size() else int(a.steps[-1].cell)) == 5 * W), "地下4階から、入口まで歩いて帰ってくる")
	check(Sim.valid_walk(Sim.sample(deep)), "4つの階の足どりを記録できる")
	var twice: Array = dd.rooms.duplicate()
	twice[5 * W + 8 + F] = "stairs"
	check(not Core.validRooms(twice) and not Core.validRooms(dd.rooms + Core.emptyRooms()), "出口のない階段・5つ目の階は正しくない")
	Core.placeRoom(co, "d1", 5 * W + 6, "path")
	check(dd.rooms.count("stairs") == 2 and dd.rooms.count("landing") == 2 and not bool(Core.roomStats(dd).ok), "初めの階の階段をなくすと、その出口だけなくなり、道が切れたと分かる")

# ゲームの長さ：めやすをすぎても続き、達成した月に次へ進める。10年でおしまい
func ten_year_checks() -> void:
	var end_month := func(month: int, won: bool, id := "starter") -> String:
		G.state = G.initialState(1000)
		G.firstStore()
		G.state.scenarioId = id
		G.state.turn = month + 1
		if won:
			G.state.cumulativeProfit = 5000
			G.state.lord.rank = Core.scenarios[id].rank
			for i in Core.scenarios[id].stores:
				if i >= G.state.dungeons.size():
					var d: Dictionary = G.state.dungeons[0].duplicate(true)
					d.id = "copy%d" % i
					G.state.dungeons.append(d)
				G.state.dungeons[i].operatingMonths = 3
		G.state.settlement = {"month": month}
		G._finish_settlement()
		return str(G.state.outcome)
	check(end_month.call(12, false) == "" and end_month.call(50, false) == "", "めやすの月をすぎても終わらない")
	check(end_month.call(7, true).contains("目標達成") and Core.nextScenario(G.state) == "growth", "達成した月に、次の目標へ進める")
	check(bool(Core.continueScenario(G.state).ok) and G.state.scenarioId == "growth" and not Core.truthy(G.state.outcome), "次の目標へ進むと続きができる")
	# 魔王になったら：区切りは最終話だけ。見おわると、同じ会社のまま期限なしで続く（ユーザー指示 2026-12-30）
	var last_talk: Dictionary = Story.talks().filter(func(t): return t.id == "rankMaou")[0]
	for month in [60, Core.LIMIT_MONTHS]:
		check(end_month.call(month, true, "master") == "" and G.state.settlement == null and last_talk.when.call(G.state), "%dか月目に魔王になっても、おしまいにせず最終話を出す" % month)
	var kept := {"maka": G.state.maka, "stores": G.state.dungeons.size(), "people": G.state.people.size()}
	G.state.introSeen = true
	Story.finishTalk(G.state, last_talk)
	check(G.state.scenarioId == "endless" and G.state.outcome == "" and G.state.maka == kept.maka and G.state.dungeons.size() == kept.stores and G.state.people.size() == kept.people, "最終話のあとも、お金・店・社員はそのまま")
	check(Story.pendingTalk(G.state).id == "afterMaou", "続きは、ミルカの説明から始まる")
	Story.finishTalk(G.state, Story.pendingTalk(G.state))
	var again = Story.pendingTalk(G.state)
	check(again == null or again.id != "afterMaou", "ミルカの説明は1回だけ")
	G.state.settlement = {"month": 150}
	G.state.turn = 151
	G._finish_settlement()
	check(G.state.outcome == "" and Core.goals(G.state).won == false, "10年をすぎても、おしまいにならない")
	G.booksCloseMonth = null  # 上で 精算の中身だけを直に呼んだ分が、帳簿の記録に残っている
	G.booksMonthEnd = 0
	G.state = G.initialState(1000)
	G.firstStore()
	G.state.introSeen = true
	G.state.lord.rank = 9
	G.state.lord.power = 25000
	G.state.lord.celebrated = 9
	G.state.maka = 5000
	G.state.cashOpening = 5000
	G.state.turn = 119
	Core.startEndless(G.state)
	G.openDungeon(G.state.dungeons[0])
	for i in 5:
		var ev = G.pendingStoryEvent()
		if ev != null:
			G.state.eventHistory.append({"month": G.state.turn, "id": ev.id, "choice": 0})
		G.advanceMonth()
		check(G._validator().call(G.state), "%dか月目のセーブも読める" % G.state.turn)
		G.finishSettlement()
	check(G.state.turn == 124 and G.state.outcome == "" and G.state.settlement == null and G._validator().call(G.state), "10年の終わりをまたいで、月を進められる（%d・%s）" % [G.state.turn, G.state.outcome])
	G.state.debt = 60
	G.state.maka = 0
	G.state.vita = 0
	G.state.gold = 0
	G.state.settlement = {"month": 124}
	G.state.turn = 125
	G._finish_settlement()
	check(str(G.state.outcome).begins_with("経営破綻"), "魔王になっても、あと払いが たまれば つぶれる")
	check(end_month.call(Core.LIMIT_MONTHS, false, "master").contains("10年"), "10年でおしまい")
	G.state = G.initialState(1000)
	G.prepareCompany()
	G.state.turn = 100
	G.state.lastCashReport = {"month": 99, "opening": 10, "income": 5, "spent": 3, "closing": 12, "change": 2}
	G.state.eventHistory = [{"month": 99, "id": G.STORY_EVENTS[0].id, "choice": 0}]
	check(G._validator().call(G.state), "100か月目のセーブも読める")

# 宝のランク → 客のLv → 強い魔物が要る
func treasure_rank_checks() -> void:
	var lv: Array = ["coins", "potion", "sword", "blade", "relic"].map(func(k): return int(G.js_round(Core.lureLevel(Core.chestItems[k].lure))))
	check(lv == [2, 3, 5, 7, 11], "宝が上がると客のLvも上がる %s" % str(lv))
	check(Core.monsterReach(G.monsterPower("slime:lv1")) == 4 and Core.monsterReach(G.monsterPower("slime:lv3")) == 9 and Core.monsterReach(G.monsterPower("gargoyle:lv1")) == 16, "魔物ごとに相手にできるLvがある")
	G.state = G.initialState(1000)
	G.firstStore()
	var d: Dictionary = G.state.dungeons[0]
	d.operatingMonths = 6
	d.garrison = {"slime:lv1": 12}
	d.chest.coins = 5
	check(G.defenceOutlook(d).ok, "銀貨の客なら、スライム12匹で守れる")
	d.chest.coins = 0
	d.chest.relic = 5
	var weak := G.defenceOutlook(d)
	check(not weak.ok and weak.weak == ["slime:lv1"], "秘宝の客には、スライムでは力が足りない")
	d.garrison = {"slime:lv1": 30}
	check(not G.defenceOutlook(d).ok, "スライムは数をそろえても、秘宝の客を止められない")
	d.garrison = {"gargoyle:lv1": 12}
	check(G.defenceOutlook(d).ok, "強い魔物なら止められる")
	check(G.toughFactor(d) < 0.3, "強い魔物は やられにくい")
	d.garrison = {"slime:lv1": 5}
	check(G.toughFactor(d) == 1.0, "スライムのやられ方は そのまま")
	check(Core.vitaLevel(3) == 3.0 and Core.vitaLevel(11) > 17, "Lv4からの客は、ヴィータが上乗せされる")
	d.operatingMonths = 1
	check(G.adventurerLevel(d) == 2 and G.defenceOutlook(d).soon == 2 and G.defenceOutlook(d).level >= 11, "初心者の時期は弱い客。見通しは そのあとのLvと時期")

# 先月へった分を まとめて入れ直す（2026-12-31）
func restock_checks() -> void:
	var keep: Dictionary = G.state
	G.state = keep.duplicate(true)
	var s: Dictionary = G.state
	var d: Dictionary = s.dungeons[0]
	var key: String = G.monsterRanks()[0]
	d.opened = true
	d.garrison = {key: 1}
	s.monsters[key] = 1
	s.maka = 1000.0
	s.material = 1000.0
	d.last["lost_" + key] = 3
	d.last["used_coins"] = 2
	var coins := int(d.chest.coins)
	var plan := G.restockPlan()
	check(plan.ok and plan.monsters == 3 and plan.goods == 2 and plan.maka == 2 * G.monsterBuyPrice(key), "へった分の数と、足りない分だけの値段が出る")
	s.maka = 0.0
	check(not G.restockPlan().ok and not G.restockAll() and int(d.garrison[key]) == 1, "お金が足りなければ、入れ直さない")
	s.maka = 1000.0
	G.placeTreasure(d, "coins", 1)
	check(G.restockPlan().goods == 1, "手で足した分は、引いてある")
	check(G.restockAll() and int(d.garrison[key]) == 4 and int(d.chest.coins) == coins + 2 and s.maka == 1000.0 - 2 * G.monsterBuyPrice(key), "1回で、へった分がもどる")
	check(G.restockPlan().rows.is_empty() and not G.restockAll(), "2回は入れ直せない")
	G.state = keep

# 2つめからの場所：光の柱は、緑の中でも冒険者が多い所（2026-12-31）
func next_site_checks() -> void:
	var s: Dictionary = G.state
	var keep: Dictionary = s.build.duplicate(true)
	check(G.nextSites().is_empty(), "建設をえらぶまでは、光らない")
	s.build = {"type": "dungeon", "kind": "cave", "size": 1, "armed": true, "relocateId": null}
	var lit := G.nextSites()
	check(lit.size() >= 1 and lit.all(func(q): return G.siteGrade(G.cityAccess(q.pos.x, q.pos.y).d) == "good" and s.dungeons.all(func(d): return G.distance(d, q.pos) >= G.NEXT_SITE_GAP)), "光るのは「ちょうどよい」はなれで、自分のダンジョンから はなれた所")
	check(lit.all(func(q): return G.siteEstimate(q.pos.x, q.pos.y, "cave", 1).visitors >= G.SITE_THIN), "光る所は、冒険者が多く来る")
	s.build = keep

# はじめの30分（2026-12-24）：ミルカの見つけた洞くつ・宝を奥へ・会話は1か月に2場面まで
func first_store_checks() -> void:
	for seed in [1000, 5, 777]:
		G.state = G.initialState(seed)
		G.prepareCompany()
		G.state.introSeen = true
		var sites := G.firstSites()
		check(G.firstPicking() and sites.size() == 3, "1店目の場所が3つ光る（種%d・%d）" % [seed, sites.size()])
		for q in sites:
			var way = G.cityAccess(q.pos.x, q.pos.y)
			check(way != null and G.siteGrade(way.d) == "good" and G.inOpenLand(q.pos) and is_same(G.firstSiteAt({"x": q.pos.x + 20, "y": q.pos.y}), q), "どこも「ちょうどよい」はなれで、近くを押せば選べる（種%d）" % seed)
			check(sites.all(func(o): return is_same(o, q) or G.distance(o.pos, q.pos) >= G.FIRST_SITE_GAP), "光る所どうしは、はなれている（種%d）" % seed)
		check(not G.firstStore({"x": 20, "y": 20}) and G.state.dungeons.is_empty(), "光っていない所は選べない（種%d）" % seed)
		check(G.firstStore(sites[-1].pos if seed == 5 else null) and G.state.dungeons.size() == 1 and not G.firstPicking(), "選んだ所が1店目になる（種%d）" % seed)
		if G.state.dungeons.is_empty():
			continue
		var d: Dictionary = G.state.dungeons[0]
		var near = G.cityAccess(d.x, d.y)
		check(near != null and G.siteGrade(near.d) == "good" and G.inOpenLand(d), "その場所は「ちょうどよい」はなれ（種%d）" % seed)
		check(d.bossId != null and Core.roomStats(d).ok and G.chestShallow(d) and d.rocks.all(func(i): return d.rooms[i] == ""), "ボスがいて道がつながり、宝箱は手前。岩と重ならない（種%d）" % seed)
		check(not G.firstStore() and G.validCompany(G.state), "2度は建たず、状態は正しい（種%d）" % seed)
	# ミルカと掘る（lesson）：入口だけ → おまかせ → ボスの会話 → ボスの部屋
	G.state = G.initialState(1000)
	G.prepareCompany()
	G.state.introSeen = true
	G.firstStore(null, true)
	var ld: Dictionary = G.state.dungeons[0]
	check(ld.bossId == null and Core.lessonStep(G.state, ld) == "", "案内 built を見るまでは、始まらない")
	G.state.talksSeen.append("built")
	check(Core.lessonStep(G.state, ld) == "dig" and Core.freeDigs(G.state, ld) == Core.LESSON_FREE - 1 and Core.lessonGuide(ld).all(func(i): return not ld.rocks.has(i)), "道から掘る。見本の道は、岩と重ならない")
	check(G.coreOp("lessonRooms", [ld.id]).ok and Core.lessonStep(G.state, ld) == "talk" and not ld.rooms.has("boss") and not G.coreOp("lessonRooms", [ld.id]).ok, "おまかせで、ボスの部屋のほかが できる")
	Story.finishTalk(G.state, {"id": "firstBoss", "kind": "op"})
	check(ld.bossId != null and Core.lessonStep(G.state, ld) == "boss", "会話のあと、ボスの部屋を置く")
	check(G.coreOp("placeRoom", [ld.id, Core._at(14, 9), "boss"]).ok and Core.lessonStep(G.state, ld) == "" and Core.freeDigs(G.state, ld) == 0 and G.validCompany(G.state), "ボスの部屋を置いたら おわり")
	G.state = G.initialState(777)
	G.prepareCompany()
	G.state.introSeen = true
	G.firstStore()
	var s: Dictionary = G.state
	var d0: Dictionary = s.dungeons[0]
	restock_checks()
	next_site_checks()
	var deep: Dictionary = d0.duplicate(true)
	deep.rooms[Core._at(5, 6)] = "path"
	deep.rooms[Core._at(13, 8)] = "treasure"
	check(not G.chestShallow(deep), "宝箱をボスの部屋へ動かすと、手前ではなくなる")
	var fixed: Dictionary = d0.duplicate(true)
	check(Core.mendChests(d0) == [Core._at(5, 6)] and Core.mendSpots(d0).size() > 3 and Core.mendChests(deep).is_empty(), "直す宝箱と、動かす先が分かる")
	check(G.coreOp("mendRooms", [d0.id]).ok and not G.chestShallow(d0) and Core.roomStats(d0).ok and d0.rooms.count("treasure") == fixed.rooms.count("treasure") and not G.coreOp("mendRooms", [d0.id]).ok, "おまかせで、宝箱が奥へ動く（1回だけ）")
	d0.ranRooms = Core.packRooms(fixed.rooms)
	var gain := G.reachChange(d0, 1)
	check(int(gain.get("reachNow", 0)) > int(gain.get("reachWas", 0)), "動かすと、ボスの部屋まで来る人がふえる（%s）" % [gain])
	d0.rooms = fixed.rooms
	d0.ranRooms = fixed.ranRooms
	# 落とし物を落とす所：逃げる人は走りだしてすぐ、ふつうに帰る人は入口の近く。倒れた人は落とさない
	var vis := func(n: int, flee_from: int) -> Array:
		return range(n).map(func(i): return {"cell": i, "arrive": float(i), "flee": i >= flee_from})
	var spots := PatrolCore.dropSpots({"adventurers": [{"fate": "escaped", "job": "mage", "visits": vis.call(12, 4)}, {"fate": "escaped", "job": "mage", "visits": vis.call(12, 99)}, {"fate": "defeated", "visits": vis.call(12, 99)}, {"fate": "escaped", "visits": vis.call(12, 10)}]})
	check(spots.size() == 3 and spots[0].big and spots[0].cell == 7 and spots[0].item == "secret_orb" and not spots[1].big and spots[1].item == "silver_coin" and spots[1].cell == 8 and not spots[2].big, "落とし物の場所と品（%s）" % [spots])
	# ヴィータのうかぶ所：けがは少し、倒れたら大きい。足すと その月の数になる
	var hv := func(hps: Array) -> Array:
		return range(hps.size() - 1).map(func(i): return {"cell": i, "leave": float(i + 1), "hpBefore": hps[i], "hpAfter": hps[i + 1]})
	var folk := {"adventurers": [{"fate": "escaped", "end": 9.0, "visits": hv.call([1.0, 0.6, 0.6, 0.59, 0.9, 0.5])}, {"fate": "defeated", "end": 3.0, "visits": hv.call([1.0, 0.7, 0.4, 0.0])}, {"fate": "escaped", "end": 5.0, "visits": hv.call([1.0, 1.0])}]}
	var orbs := PatrolCore.vitaSpots(folk, 23, 6)
	check(orbs.reduce(func(n, x): return n + x.n, 0) == 23 and orbs.all(func(x): return x.who != 2) and orbs.filter(func(x): return x.big).size() == 1 and orbs.filter(func(x): return x.big)[0].n > 6, "ヴィータは、けがと倒れた所から出て、合計が合う（%s）" % [orbs])
	check(range(1, orbs.size()).all(func(i): return orbs[i].t >= orbs[i - 1].t) and PatrolCore.vitaSpots(folk, 0, 0).is_empty(), "時刻の順。0の月は出ない")
	folk.adventurers[1].fate = "escaped"
	check(PatrolCore.vitaSpots(folk, 23, 6).reduce(func(n, x): return n + x.n, 0) == 23, "倒れた人が見えていない月も、合計は合う")
	# 中を変えた効き目：先月の形と、同じ客でくらべる
	G.state = G.initialState(1000)
	G.firstStore()
	var rs: Dictionary = G.state.dungeons[0]
	G.buyMonsters("slime:lv1", 5)
	G.deployMonsters(rs, "slime:lv1", 5)
	G.coreOp("fillChest", [rs.id, "coins", 3])
	check(G.reachChange(rs, 2).is_empty(), "まだ営業していない店は、比べる形がない")
	rs.ranRooms = Core.packRooms(rs.rooms)
	check(Core.unpackRooms(rs.ranRooms, rs.rooms.size()) == rs.rooms, "先月の形は、もとの形にもどせる")
	check(G.reachChange(rs, 2).is_empty(), "形が同じなら、比べない")
	G.coreOp("placeRoom", [rs.id, 5 + 6 * Core.GRID_W, "path"])
	G.coreOp("placeRoom", [rs.id, 13 + 8 * Core.GRID_W, "treasure"])
	var before_state := var_to_bytes(rs)
	var reach := G.reachChange(rs, 2)
	check(reach.reachNow >= reach.reachWas + 15 and reach == G.reachChange(rs, 2), "宝を奥へ動かすと、ボスの部屋まで 来る人が増える。何度でも同じ（%s）" % [reach])
	check(var_to_bytes(rs) == before_state, "比べても、店は変わらない")
	# どの直しが効いたか：その直しだけを元にもどしてくらべる。効いた直しの名前と、マスが分かる
	var top_diff: Dictionary = reach.change.diff[0]
	check(reach.change.diff.any(func(x): return x.id == "reach" and x.good and x.what == "宝箱を奥へ動かした" and x.cells == [13 + 8 * Core.GRID_W]), "ふえたわけは、宝箱を動かしたこと（%s）" % [reach.change.diff])
	check(G.changeLine({"change": reach.change, "vita": 30}, true)[0].what == top_diff.what and not str(G.changeLine({"change": reach.change, "vita": 30}, true)).contains("奥まで"), "人の絵が出る月は、同じ数をくり返さない")
	var two: Array = rs.rooms.duplicate()
	two[two.find("path")] = "decor"
	two[two.rfind("path")] = ""
	check(Core.roomChanges(rs.rooms, two).map(func(c): return c.text) == ["かざりを足した", "道をうめた"] and Core.roomChanges(two, two).is_empty(), "直したことは、パーツごとと 道とに分ける")
	var same := G.shapeScore(rs, rs.rooms, 2)
	check(G.scoreDiff(same, same).is_empty() and G.closeScore(same) == G.closeScore(G.shapeScore(rs, rs.rooms, 2)), "同じ形なら、何も変わったと言わない。何度でも同じ数")
	var flat := {"runs": [], "n": 1}
	var jumpy := {"runs": [], "n": 1, "deep": 1}
	for k in 12:
		flat.runs.append({"reach": 50, "vita": 1.0, "down": 30, "score": 50})
		jumpy.runs.append({"reach": 50 + (60 if k == 0 else -3), "vita": 1.0, "down": 30, "score": 50})
	check(G.scoreDiff(flat, jumpy).is_empty(), "1回だけの ゆれは、効いたと言わない")
	check(G.reachTop([{}, {"reachWas": 40, "reachNow": 55}, {"reachWas": 70, "reachNow": 40}]) == 2 and G.reachTop([{}]) == -1, "報告に出すのは、いちばん変わった1店")
	G.openDungeon(rs)
	G.advanceMonth()
	check(rs.last.get("reachNow") != null and G.state.monthReport[0].get("reachNow") == rs.last.reachNow and rs.ranRooms == Core.packRooms(rs.rooms) and G.validCompany(G.state), "営業した月の報告にのり、その形を覚える")
	var why_cards := G.resultWhy(rs)
	check(rs.last.change.diff.size() and why_cards.size() <= G.WHY_MAX and why_cards.any(func(c): return c.has("change") and c.why == rs.last.change.diff[0].what and c.cells.size() > 0), "「なぜこうなった？」に、直したことが わけとして出る（%s）" % [why_cards])
	var kept: Dictionary = JSON.parse_string(JSON.stringify(rs.last.change))
	check(str(G.changeLine({"change": kept, "vita": 30})) == str(G.changeLine({"change": rs.last.change, "vita": 30})), "保存して読んでも、同じ文になる")
	s.introSeen = true
	var ids: Array = []
	var take := func() -> void:
		for n in 20:
			var t = Story.pendingTalk(s)
			if t == null:
				return
			ids.append(t.id)
			Story.finishTalk(s, t)
	take.call()
	check(ids == ["built"], "初めは、操作の案内だけが出る（%s）" % [ids])
	d0.opened = true
	d0.last = {"visitors": 20}
	s.turn = 2
	ids.clear()
	take.call()
	check(ids == ["firstGuests", "chestDeep"], "1か月目のあとは、第1話と「宝を奥へ」（%s）" % [ids])
	for turn in range(3, 9):
		s.turn = turn
		ids.clear()
		take.call()
		var capped := ids.filter(func(id): return Story._kind(id) in ["guide", "story"])
		check(capped.size() <= Story.TALKS_A_MONTH and not ids.any(func(id): return String(id).begins_with("boki")), "会話は1か月に 2場面まで。豆知識は自動で出ない（%dか月目 %s）" % [turn, ids])
	# 順番（2026-12-30）：説明する月と、使える月・始まる月がそろう。発表会を知ってから練習。短いお知らせは月2つに入れない
	var ord: Dictionary = s.duplicate(true)
	ord.talksSeen = ["firstGuests"]
	ord.books.monthly = {"turn": 9}
	var when := func(id, turn) -> bool:
		ord.turn = turn
		return Story.talks().filter(func(t): return t.id == id)[0].when.call(ord)
	check(not when.call("market", Core.MONSTER_MARKET_FROM - 1) and when.call("market", Core.MONSTER_MARKET_FROM) and not when.call("sns", Core.TREND_FROM - 1) and when.call("sns", Core.TREND_FROM), "相場とはやりは、始まる月に説明する")
	check(not when.call("bookCheck", 10) and when.call("closingSoon", 9), "練習は、発表会のお知らせを見てから")
	ord.talkLog = {"turn": 9, "ids": []}
	ord.turn = 9
	Story.finishTalk(ord, Story.talks().filter(func(t): return t.id == "closingSoon")[0])
	check(ord.talkLog.ids.is_empty() and not when.call("bookCheck", 9) and when.call("bookCheck", 10) and not when.call("bookCheck", 13) and when.call("bookCheck", 22), "短いお知らせは 月2つの数に入れない。練習は次の月から")
	check(not when.call("prDept", 10) and not when.call("goblinMeet", 10), "宣伝部と紹介の人は、社員をやとう話のあと")
	# 攻略記事の話：宣伝部を先月までに見て、2年目で、有名なダンジョンがあるとき
	ord.talksSeen = ["firstGuests", "prDept"]
	ord.talkLog = {"turn": 13, "ids": ["prDept"]}
	for od in ord.dungeons:
		od.opened = true
		od.awareness = 60.0
	check(not when.call("whyGuide", 12) and not when.call("whyGuide", 13) and when.call("whyGuide", 14), "攻略記事の話は、宣伝部の次の月から、2年目に")
	for od in ord.dungeons:
		od.awareness = 59.0
	check(not when.call("whyGuide", 14), "有名なダンジョンがなければ、攻略記事の話は出ない")
	# ひまな月の小ばなし：ほかの会話がない月にだけ、1つずつ
	var calm: Dictionary = s.duplicate(true)
	calm.talksSeen = Story.talks().filter(func(t): return t.kind != "chat").map(func(t): return t.id)
	calm.lord.celebrated = calm.lord.rank
	var told: Array = []
	for turn in range(30, 30 + Story.CHATS.size() + 3):
		calm.turn = turn
		var c0 = Story.pendingTalk(calm)
		if c0 != null:
			check(c0.kind == "chat" and Story.pendingTalk(calm).id == c0.id, "ひまな月には小ばなしが出て、何度きいても同じ（%s）" % c0.id)
			Story.finishTalk(calm, c0)
			told.append(c0.id)
			check(Story.pendingTalk(calm) == null, "小ばなしは1か月に1つだけ")
	check(told.size() == Story.CHATS.size() - 2 and not told.has("chatTidy") and not told.has("chatOldest"), "いない社員の出る小ばなしは出ない（%d）" % told.size())
	calm.talksSeen.erase("chatCape")
	calm.talksSeen.erase("books")
	calm.books.reports = [{}]
	calm.turn += 1
	check(Story.pendingTalk(calm).id == "books", "ほかに出せる会話があれば、そちらが先")
	Story.finishTalk(calm, Story.pendingTalk(calm))
	check(Story.pendingTalk(calm) == null, "ほかの会話が出た月には、小ばなしは出ない")
	s.turn = 9
	s.debt = 5
	s.talkLog = {"turn": 9, "ids": ["built", "firstGuests"]}
	check(Story.pendingTalk(s) != null and Story.pendingTalk(s).id == "bank", "できごとの会話は、2場面を見た月にも出る")
	check(Story.notes().size() == 15 and Story.notes().any(func(n): return n.id == "bokiBuilding" and n.when.call(s)), "簿記の豆知識は、条件がそろうと読める")

func frontier_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(12345)
	var s: Dictionary = G.state
	var m: Dictionary = s.map
	check(m.open == false and m.cities.size() == G.HOME_CITIES and m.outer.cities.size() == G.OUTER_CITIES, "初めは最初の土地の街%dだけ（外の土地に%d）" % [m.cities.size(), m.outer.cities.size()])
	check(m.cities.filter(func(c): return Core.truthy(c.get("capital"))).size() == 2 and m.outer.cities.filter(func(c): return Core.truthy(c.get("capital"))).size() == 2, "首都は最初の土地に2つ、外の土地にも2つ")
	check((m.cities + m.resources + m.ruins).all(func(x): return G.inHome(x) and not Core.truthy(x.get("outer"))), "見えている街・資源・廃墟は、どれも最初の土地にある")
	check((m.outer.cities + m.outer.resources + m.outer.ruins).all(func(x): return not G.inHome(x) and Core.truthy(x.get("outer"))), "しまってある街・資源・廃墟は、どれも外の土地にある")
	check(m.outer.resources.size() == G.OUTER_RESOURCES and m.outer.ruins.size() == G.OUTER_RUINS, "外の土地に資源%d・廃墟%d" % [m.outer.resources.size(), m.outer.ruins.size()])
	check(m.lands.all(func(land): return land.all(func(p): return G.inHome(p) == G.inHome(land[0]))), "最初の土地と外の土地は海でへだてられている（陸が両方にまたがらない）")
	var lairs: Array = Core.rival(s).lairs.map(func(l): return l.id)
	check(not Core.frontierReady(s), "初めは外の土地は開かない")
	check(not Core.frontierReady({"lord": {"rank": 3}, "map": {"open": false}}), "「魔物の首領」では、まだ開かない")
	check(Core.frontierReady({"lord": {"rank": 4}, "map": {"open": false}}) and Core.ranks[4].name == "魔界の開拓者", "「魔界の開拓者」になると開く")
	# 雲の下には建てられない（資源のそばの鉱山で、街からいちばん遠い所）
	var far: Dictionary = m.outer.resources[0]
	for r in m.outer.resources:
		var near := INF
		var near_far := INF
		for c in m.cities + m.outer.cities:
			near = minf(near, G.distance(c, r))
			near_far = minf(near_far, G.distance(c, far))
		if near > near_far:
			far = r
	s.build = {"type": "mine", "kind": "cave", "size": 1, "armed": true, "relocateId": null}
	G.buildAt({"x": far.x, "y": far.y})
	check(s.mines.is_empty() and String(s.log[0]).contains("雲"), "雲の向こうの土地には建てられない")
	check(not G.inOpenLand(far) and G.inOpenLand(m.cities[0]), "建ててよい所は、開くまで最初の土地だけ")
	# 会話を見おえると開く（一度だけ）
	var talk: Dictionary = Story.talks().filter(func(t): return t.id == "frontier")[0]
	Story.finishTalk(s, talk)
	check(m.open == true and m.cities.size() == G.HOME_CITIES + G.OUTER_CITIES and m.outer.cities.is_empty() and m.outer.resources.is_empty() and m.outer.ruins.is_empty(), "会話を見おえると外の土地が開き、街が地図に出る")
	check(not Core.openFrontier(s) and m.cities.size() == G.HOME_CITIES + G.OUTER_CITIES, "外の土地は二度は開かない（街が増えない）")
	check(not Core.frontierReady(s), "開いたあとは、もう会話の条件にならない")
	check(Core.rival(s).lairs.map(func(l): return l.id) == lairs, "外の土地が開いても、ゾルガのねぐらは動かない")
	check(G.inOpenLand(far), "開いたあとは外の土地にも建てられる")
	var outer_city: Dictionary = m.cities[m.cities.size() - 1]
	var access = G.cityAccess(outer_city.x + 60, outer_city.y)
	check(access == null or Core.truthy(access.city.get("outer")), "外の土地の店に来るのは、外の土地の街の冒険者（海はこえない）")
	check(G.validCompany(s), "開いたあとの会社の状態も正しい")
	m.outer.cities.append(m.cities[0].duplicate())
	check(not G.validCompany(s), "開いたあとに しまってある街が残っているのはだめ")
	m.outer.cities.pop_back()
	# テスト用：雲でかくす（外の土地に店があるときは、かくさない）
	s.mines.append({"id": 999, "x": far.x, "y": far.y})
	check(not G.closeFrontier().ok and m.open == true, "外の土地に鉱山があるときは雲でかくせない")
	s.mines.clear()
	check(G.closeFrontier().ok and m.open == false and m.cities.size() == G.HOME_CITIES and m.outer.cities.size() == G.OUTER_CITIES and G.validCompany(s), "雲でかくすと、外の街・資源・廃墟がしまわれる")
	check(not G.closeFrontier().ok, "雲の下のときは、もう一度はかくせない")
	check(s.talksSeen.has("frontier"), "かくした月は、会話 frontier をまた出さない")
	G.advanceMonth()
	check(not s.talksSeen.has("frontier") and m.open == false, "次の月をしめると、称号が届いていれば会話からまた開けるようになる")
	G.state = keep

# 種族のわざ（ゴーレム・オーク・ミイラ・ネクロマンサー）
func race_help_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(1000)
	var s: Dictionary = G.state
	s.introSeen = true
	G.firstStore()
	var d: Dictionary = s.dungeons[0]
	for who in ["iwao", "dongo", "toto", "yomi"]:
		s.people.append(Core.makePerson(s, Core.applicant(who)))
	var id := func(race): return s.people.filter(func(p): return p.race == race)[0].id
	d.kind = "cave"
	d.rocks = []
	s.maka = 100
	check(Core.freeDigs(s, d) == 0, "ゴーレムがいない店は、掘るのにお金がいる")
	d.managerId = id.call("ゴーレム")
	check(Core.freeDigs(s, d) == 10, "ゴーレムがいる店は、10マスまで ただ")
	d.rooms = Core.emptyRooms()
	var before: Array = d.rooms.duplicate()
	var spot: Array = range(before.size()).filter(func(i): return Core.placeProblem(s, d.id, i, "path") == "")
	for i in 12:
		check(G.coreOp("placeRoom", [d.id, spot[i], "path"]).ok, "掘れる")
	check(s.maka == 98 and Core.freeDigs(s, d) == 0 and G.validCompany(s), "12マス掘ると、2マス分だけはらう（%s）" % s.maka)
	check(G.coreOp("undoRooms", [d.id, before, 0, 2]).ok and s.maka == 100 and Core.freeDigs(s, d) == 10, "もとにもどすと、お金と ただの分がもどる")
	d.golem = {"turn": int(s.turn), "n": 10}
	s.turn += 1
	check(Core.freeDigs(s, d) == 10, "次の月は、また10マス")
	s.maka = 0
	check(Core.placeProblem(s, d.id, spot[0], "path") == "", "お金がなくても、ただの分は掘れる")
	Core.person(s, d.managerId).injury = 1
	check(Core.freeDigs(s, d) == 0, "けがの間は、ただにならない")
	d.golem = {"turn": 99, "n": 0}
	check(not G.validCompany(s), "おかしな掘った数の保存はだめ")
	d.golem = {"turn": 0, "n": 0}
	check(Core.shopRest(s, d, "x", 3) == 3, "オークがいない店")
	d.managerId = id.call("オーク")
	check(Core.shopRest(s, d, "x", 3) == 2 and Core.shopRest(s, d, "x", 1) == 1 and Core.shopRest(s, d, d.managerId, 3) == 3, "オークがいると 1か月早い。1か月は休む。自分のけがには効かない")
	# 取りもどす数は、ならすと2割で、なくなった数をこえない
	var got := 0
	for t in 400:
		s.turn = t + 1
		var r := Core.savedItems(s, d, {"a": 3, "b": 1}, 0.2, "x")
		got += int(r.get("a", 0)) + int(r.get("b", 0))
		if int(r.get("a", 0)) > 3 or int(r.get("b", 0)) > 1:
			check(false, "取りもどしすぎ")
	check(absf(got / 1600.0 - 0.2) < 0.02, "ならすと2割（%.3f）" % (got / 1600.0))
	check(Core.savedItems(s, d, {}, 0.2, "x").is_empty(), "なくなっていなければ、もどらない")
	G.state = keep

func race_checks() -> void:
	var races: Array = []
	for c in Core.candidates:
		races.append(c.race)
	check(races.size() == 24, "採用できる種族は24（%d）" % races.size())
	var tiers := {}
	for c in Core.candidates:
		tiers[c.power] = true
		var rs = Core.raceStats.get(c.race)
		check(rs is Dictionary and Core.STAT_IDS.all(func(k): return rs.has(k) and rs[k] >= 1 and rs[k] <= 10), "%sの生まれつきの能力値" % c.race)
		var total := 0
		for k in Core.STAT_IDS:
			total += int(rs[k])
		check(total >= 18 and total <= 30, "%sの能力値の合計は18〜30（%d）" % [c.race, total])
		check(Core.ROSTER.values().filter(func(r): return r.race == c.race).size() == 2, "%sは2人いる" % c.race)
		var cs: Dictionary = Core.craftSkill(c.race)
		check(cs.has("name") and cs.shapes.size() >= 1 and cs.shapes.all(func(x): return Core.craftShapes.has(x)) and cs.forge.all(func(x): return Core.forgeParts.has(x)), "%sの製作の得意" % c.race)
		check(levelOk(c), "%sの採用の値段とLvが魔力の段に合う" % c.race)
	check(tiers.keys().all(func(pw): return Core.levelCaps.any(func(l): return l.power == pw)), "種族の魔力の段は、社員のLv上限の段と同じ")
	for dept in Core.RACE_PERKS:
		for race in Core.RACE_PERKS[dept]:
			check(races.has(race) and Core.deptSkills[dept].has(race), "%sの%sの働きに名前がある" % [race, dept])
	# どの種族を部の担当にしても、効き目は上限と下限の中
	var p := {"id": "person-1", "name": "テスト", "race": "", "level": 10, "injury": 0, "likes": "boss", "licenses": [], "stats": {"str": 10, "wis": 10, "cha": 10, "dex": 10, "agi": 10}}
	var s := {"people": [p], "depts": {"pr": "person-1", "finance": "person-1", "intel": "person-1", "monster": "person-1"}, "research": {"dept": 3}}
	var fine := true
	for race in races:
		p.race = race
		for lv in [1, 10]:
			p.level = lv
			var pr := Core.deptEffect(s, "pr")
			var fi := Core.deptEffect(s, "finance")
			var it := Core.deptEffect(s, "intel")
			var mo := Core.deptEffect(s, "monster")
			if pr.visitors < 0.9 or pr.visitors > 1.25 or pr.rumor < 1 or pr.rumor > 1.5:
				fine = false
				print("  宣伝部 %s Lv%d %s" % [race, lv, pr])
			if fi.upkeep < 0.75 or fi.upkeep > 1 or fi.soul < 1 or fi.soul > 1.2:
				fine = false
				print("  経理部 %s Lv%d %s" % [race, lv, fi])
			if it.threat < 0.6 or it.threat > 1:
				fine = false
				print("  調査部 %s Lv%d %s" % [race, lv, it])
			if mo.power < 1 or mo.power > 1.3 or mo.buy < 0.7 or mo.buy > 1.15 or mo.refill < 0 or mo.refill > 1:
				fine = false
				print("  魔物管理部 %s Lv%d %s" % [race, lv, mo])
	check(fine, "どの種族の部の働きも、上限と下限の中")

func levelOk(c: Dictionary) -> bool:
	# 魔力が高い段ほど、Lv・採用費・月給が下がらない（同じ段の中はほぼ同じ）
	for o in Core.candidates:
		if o.power < c.power and (o.level > c.level or o.cost > c.cost * 1.25 or o.wage > c.wage):
			return false
	return true

# どの機械でも同じ答えにする log・pow（ゾルガの魔力に使う）
func math_checks() -> void:
	var M = load("res://scripts/core/js_math.gd")
	check(M.js_log(1.0) == 0.0 and absf(M.js_log(2.718281828459045) - 1.0) < 1e-15 and absf(M.js_log(1000.0) - log(1000.0)) < 1e-12, "js_log がふつうの log と同じ答え")
	check(M.js_pow_pos(0.0, 1.45) == 0.0 and absf(M.js_pow_pos(4.0, 0.5) - 2.0) < 1e-15 and absf(M.js_pow_pos(10.0, 1.45) - pow(10.0, 1.45)) < 1e-12, "js_pow_pos がふつうの pow と同じ答え")
	var s := {"seed": 7, "turn": 13, "map": {"cities": []}}
	check(Core.rival(s).power == Core.js_round((3.4 + (Core.hashText("rival|7") % 1000) / 1000.0 * 0.5) * pow(12.0, 1.45) * 10.0), "ゾルガの魔力（ヴィータの目盛り）")

# ボスの交代と討伐隊の予告
func stand_in_checks() -> void:
	var mk := func(id: String, lv: int) -> Dictionary: return {"id": id, "name": id, "level": lv, "injury": 0, "stats": {"str": 5, "wis": 5, "cha": 5, "dex": 5, "agi": 5}, "likes": "boss"}
	var b1: Dictionary = mk.call("b1", 3)
	var b2: Dictionary = mk.call("b2", 3)
	var sub: Dictionary = mk.call("sub", 2)
	var free: Dictionary = mk.call("free", 4)
	var d1 := {"id": "d1", "opened": true, "bossId": "b1", "subBossId": "sub"}
	var d2 := {"id": "d2", "opened": true, "bossId": "b2", "subBossId": null}
	var s := {"people": [b1, b2, sub, free], "dungeons": [d1, d2], "depts": {}, "general": []}
	check(Core.standIn(s, d1) == null, "ボスが元気なら、代わりはいない")
	b1.injury = 2
	var c1 = Core.standIn(s, d1)
	check(c1 != null and c1.person == free and not c1.sub, "けがのボスの代わりは、非番の魔族（役職のない社員）")
	b2.injury = 1
	var c2 = Core.standIn(s, d2)
	check(c2 != null and c2.person == null and c2.power == Core.STAND_IN_POWER, "非番の魔族は 1つの店だけ。2つ目の店は臨時の代役")
	free.injury = 1
	c1 = Core.standIn(s, d1)
	check(c1 != null and c1.person == sub and c1.sub, "非番の魔族がいなければ、サブボスが上がる")
	var closed := {"id": "d3", "opened": false, "bossId": "free", "subBossId": null}
	free.injury = 0
	s.dungeons.append(closed)
	check(Core.standIn(s, d1).person == free, "まだ公開していない店のボスは非番として代われる")
	# 公開していない店のボスがけがでも、代わりの魔族をとらない（公開中の店にまわす）
	var b3: Dictionary = mk.call("b3", 3)
	b3.injury = 2
	s.people.append(b3)
	var closed2 := {"id": "d4", "opened": false, "bossId": "b3", "subBossId": null}
	s.dungeons.push_front(closed2)
	check(Core.standIn(s, closed2) == null, "公開していない店には代わりを出さない")
	check(Core.standIn(s, d1).person == free, "公開していない店が前にあっても、非番の魔族は公開中の店へ")
	s.dungeons.erase(closed2)
	# 移転：広げた世界のまん中（はじめの陸地）にも動かせる（上限は世界の広さ）
	check(Core.RELOCATE_W == G.WORLD_W and Core.RELOCATE_H == G.WORLD_H, "移転の上限は世界の広さと同じ")
	# 討伐隊の予告：同じ種・月・警戒なら同じ答え、警戒が低いと来ない、公開していない店には来ない
	var saved: Dictionary = G.state
	G.state = {"seed": 11, "turn": 5}
	var t := {"id": "d1", "opened": true, "threat": 0.0, "terrain": "plains"}
	check(not G.raidComing(t), "警戒が低いと討伐隊は来ない")
	t.threat = 100.0
	var hits := 0
	for m in 40:
		G.state.turn = m
		var a: bool = G.raidComing(t)
		check(a == G.raidComing(t), "討伐隊の予告は同じ月なら同じ（%d月）" % m)
		hits += 1 if a else 0
	check(hits > 0 and hits < 40, "警戒が高いと、ときどき予告が出る（40か月で%d回）" % hits)
	t.opened = false
	check(not G.raidComing(t), "公開していない店には討伐隊は来ない")
	G.state = saved

# 称号：魔力と配下のほかに、上の称号は 店の評判・会社のもうけ・倒れる割合のちょうどよさ がいる
func rank_checks() -> void:
	var d := {"id": "d1", "opened": true, "rating": 4.2, "garrison": {"slime:lv1": 300}, "bossId": null, "subBossId": null, "managerId": null}
	var s := {"lord": {"power": 999, "rank": 0}, "people": [], "dungeons": [d], "depts": {}, "general": [], "cumulativeProfit": 999, "stats": {"visitors": 100, "souls": 10}}
	s.lord.power = 99999
	check(Core.rankFor(s) == 8, "魔王城を守りきるまでは、魔王候補まで")
	s.throne = {"guard": 1}
	check(Core.rankFor(s) == 9, "条件がそろえば魔王")
	s.stats.souls = 60
	check(Core.rankFor(s) == 6, "倒しすぎ（60%%）だと魔将まで（%d）" % Core.rankFor(s))
	s.stats.souls = 0
	check(Core.rankFor(s) == 6, "まったく倒さないと魔将まで")
	s.stats.souls = 10
	d.rating = 3.0
	check(Core.rankFor(s) == 2, "評判が★3だと ダンジョンの主まで")
	d.rating = 4.2
	s.cumulativeProfit = 100
	check(Core.rankFor(s) == 4, "もうけが少ないと 魔界の開拓者まで")
	# 10にふやしても、前の6つと同じ魔力の所では 効き目が同じ
	check([0, 1, 3, 5, 7, 9].map(func(r): return Core.rankStep(r)) == [0.0, 1.0, 2.0, 3.0, 4.0, 5.0], "称号の効き目の合計は、前と同じ")
	check(Core.recruitFee({"lord": {"rank": 0}}) == Core.RECRUIT_FEE and Core.recruitFee({"lord": {"rank": 1}}) == 0, "「うわさの魔族」から、募集はただ")
	check(Core.candidateCount({"lord": {"rank": 4}}) == 3 and Core.candidateCount({"lord": {"rank": 5}}) == 4, "「エリート魔族」から、応募は4人")
	check(Core.rankNeeds(s, 9).any(func(n): return n.id == "profit" and not n.ok), "足りない条件が分かる")
	s.lord.power = 0
	check(Core.growthPreview(s).size() > 0, "取り込むと近づくものが分かる")

# 道だけが長いと不満：長い一本道は、とちゅうに休けい所（見どころ）があるとストレスがへる
func dull_checks() -> void:
	var mk := func(rest: bool) -> Dictionary:
		var g := Core.emptyRooms()
		var y := 5
		g[y * W] = "entrance"
		for x in range(1, 19):
			g[y * W + x] = "path"
		for x in range(1, 19):
			g[(y + 1) * W + x] = "path" if x == 18 else ""
		for yy in range(6, 18):
			g[yy * W + 18] = "path"
		g[17 * W + 18] = "treasure"
		if rest:
			for x in [6, 12]:
				g[y * W + x] = "bench"
			g[11 * W + 18] = "bench"
		return {"kind": "tower", "size": 1, "rooms": g, "entranceWide": true}
	var plain := run(mk.call(false), 9999, "dull")
	var rested := run(mk.call(true), 9999, "dull")
	check(float(plain.avgStress) > float(rested.avgStress), "長い一本道は、見どころがないとストレスがたまる（%s → %s）" % [plain.avgStress, rested.avgStress])
	# 入口の近くの強い魔物：倒れる前に出口へ逃げ出す人が出る（倒したぶんの上乗せはなく、落とし物と★2の口コミ）
	var g2 := Core.simpleRooms()
	var dd := {"kind": "tower", "size": 1, "rooms": g2, "entranceWide": true}
	var ch := {"coins": 20}
	var near := Sim.run({"rooms": g2, "cols": 20, "rows": 20, "comfort": Core.roomComfort(dd), "visitors": 120, "level": 3, "monsterPower": 400, "bossPower": 5, "chest": ch, "items": Core.chestItemsFor(ch), "forge": {}, "seed": "early", "dark": false, "mix": null})
	check(int(near.earlyFled) > 0, "入口の近くの強い魔物からは、逃げ出す人が出る（%d人）" % int(near.earlyFled))
	var fled: Array = near.adventurers.filter(func(a): return a.earlyFled)
	check(fled.size() == int(near.earlyFled) and fled.all(func(a): return a.outcome == "pinch"), "逃げ出した人は、そのままピンチで帰る（僧侶のいのりでも奥へ進まない）")
	# 倒れた人のヴィータは その場でとれる（ヴィータ変換器は 2027-01-01 になくした）
	var g3 := Core.simpleRooms()
	var run3 := func(rooms: Array) -> Dictionary:
		var dd3 := {"kind": "tower", "size": 1, "rooms": rooms, "entranceWide": true}
		var ch3 := {"coins": 40}
		return Sim.run({"rooms": rooms, "cols": 20, "rows": 20, "comfort": Core.roomComfort(dd3), "visitors": 120, "level": 2, "monsterPower": 60, "bossPower": 30, "chest": ch3, "items": Core.chestItemsFor(ch3), "forge": {}, "seed": "carry", "dark": false, "mix": null})
	var fell: Dictionary = run3.call(g3)
	check(int(fell.counts.defeated) > 0, "倒れる人がいる")
	check(int(fell.carry.carried) + int(fell.carry.rescued) == int(fell.counts.defeated), "ヴィータをとれた人＋助けられた人＝倒れた人")
	var boss_i: int = g3.find("boss")
	var spot := -1
	for o in [1, -1, Core.GRID_W, -Core.GRID_W]:
		if boss_i + o >= 0 and boss_i + o < g3.size() and g3[boss_i + o] == "path":
			spot = boss_i + o
			break
	check(spot >= 0, "ボスのとなりに床がある")
	if spot >= 0:
		# 奥で倒れた人のヴィータ（配置くらべの案3）：入口から DEEP_SOUL_STEPS 歩より奥で倒れた人は、ときどき1.5倍とれる。
		# おてほんのボス（入口から14歩）では上がらず、ボスを奥（18歩）へ動かすと上がる
		check(int(fell.carry.upgraded) == 0, "入口から近いボスで倒れても、ヴィータは増えない")
		var g5: Array = g3.duplicate()
		g5[boss_i] = "path"
		for x in [15, 16, 17]:
			g5[9 * Core.GRID_W + x] = "path"
		g5[9 * Core.GRID_W + 18] = "boss"
		var ch5 := {"coins": 40}
		# 魔物は弱く、ボスは強く（倒れるのは ほとんどボスの前＝入口から18歩）
		var deep: Dictionary = Sim.run({"rooms": g5, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "tower", "size": 1, "rooms": g5, "entranceWide": true}), "visitors": 120, "level": 2, "monsterPower": 3, "bossPower": 90, "chest": ch5, "items": Core.chestItemsFor(ch5), "forge": {}, "seed": "carry", "dark": false, "mix": null})
		check(int(deep.carry.upgraded) > 0 and int(deep.carry.upgraded) <= int(deep.carry.carried), "奥で倒れた人のヴィータが増える（%d/%d人）" % [int(deep.carry.upgraded), int(deep.carry.carried)])
	# 勘定科目の札（試作）：札がなければ結果は同じ。従業員の札を魔物の近くに置くと、倒れる人がふえる
	var cg: Array = g3.duplicate()
	var cbase: Dictionary = run3.call(cg)
	var lair_i: int = cg.find("lair")
	var cin := {"rooms": cg, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "tower", "size": 1, "rooms": cg, "entranceWide": true}), "visitors": 120, "level": 2, "monsterPower": 60, "bossPower": 30, "chest": {"coins": 40}, "items": Core.chestItemsFor({"coins": 40}), "forge": {}, "seed": "carry", "dark": false, "mix": null}
	cin.cards = {}
	check(Sim.run(cin).counts == cbase.counts, "札がなければ、歩いた結果は いつもと同じ")
	cin.cards = {str(lair_i): "staff"}
	var cstaff: Dictionary = Sim.run(cin)
	var hurt := func(r: Dictionary) -> float: return r.adventurers.reduce(func(n, a): return n + a.steps[a.steps.size() - 1].hp, 0.0)
	print("札の点検：残体力の合計 %.1f → %.1f、帰り方 %s → %s" % [hurt.call(cbase), hurt.call(cstaff), cbase.counts, cstaff.counts])
	check(not is_equal_approx(hurt.call(cstaff), hurt.call(cbase)), "従業員の札を巣に置くと、戦いの結果が変わる")
	cin.cards = {str(cg.find("entrance")): "debt"}
	check(Sim.run(cin).counts == cbase.counts, "負債の札は歩き方には効かない")
	# 性格とパーティ（改善指示4）：性格は種と人で決まり、臆病な人ほど早く逃げる
	check(Sim.Walker.pick_trait(5, 3) == Sim.Walker.pick_trait(5, 3), "性格は種と人で決まる")
	var tcount := {}
	for i in 400:
		var t: String = Sim.Walker.pick_trait(9, i)
		tcount[t] = int(tcount.get(t, 0)) + 1
	check(tcount.size() == 4 and int(tcount.usual) > int(tcount.coward), "性格は4つ（ふつうがいちばん多い）%s" % str(tcount))
	check(float(Sim.TRAITS.coward.pinch) > float(Sim.TRAITS.usual.pinch) and float(Sim.TRAITS.brave.pinch) < float(Sim.TRAITS.usual.pinch), "臆病は早く、勇敢はぎりぎりまで逃げない")
	var by_trait := {}
	for a in fell.adventurers:
		var bt: Dictionary = by_trait.get(a["trait"], {"n": 0, "pinch": 0})
		bt.n += 1
		bt.pinch += 1 if a.outcome == "pinch" else 0
		by_trait[a["trait"]] = bt
	check(by_trait.has("coward") and by_trait.has("brave"), "冒険者に性格がつく")
	var smp: Array = Sim.sample(fell)
	check(smp.size() and smp.all(func(a): return Sim.TRAITS.has(a["trait"])) and Sim.valid_walk(smp), "見本の冒険者にも性格が入り、セーブの検証を通る")
	var bad_smp: Array = smp.duplicate(true)
	bad_smp[0]["trait"] = "angry"
	check(not Sim.valid_walk(bad_smp), "知らない性格はセーブの検証で落とす")
	# しかけ（改善指示5）：有料の回復泉は料金が入る。記念撮影スポットは帰る人が写真をとる
	if spot >= 0:
		var g5: Array = g3.duplicate()
		var ent: int = g5.find("entrance")
		var near_e := -1
		for o in [1, -1, Core.GRID_W, -Core.GRID_W]:
			if ent + o >= 0 and ent + o < g5.size() and g5[ent + o] != "" and g5[ent + o] != "entrance":
				near_e = ent + o
				break
		for i in g5.size():
			if g5[i] == "path" and i % 3 == 0:
				g5[i] = "paidspring"
		if near_e >= 0:
			g5[near_e] = "photo"
		check(Core.roomStats({"kind": "tower", "size": 1, "rooms": g5, "entranceWide": true}).ok, "泉を並べても道はつながる")
		var r5: Dictionary = run3.call(g5)
		check(float(r5.springFees) > 0 and int(float(r5.springFees) / Sim.PAID_SPRING_FEE) <= int(r5.visitors), "有料の回復泉で料金が入る（%s魔貨）" % r5.springFees)
		check(near_e >= 0 and int(r5.photos) > 0 and int(r5.photos) <= int(r5.visitors) - int(r5.counts.defeated), "出口の記念撮影で、生きて帰る人が写真をとる（%d人）" % int(r5.photos))
	var ph := Core.monthReviews({"satisfied": 0, "pinch": 0, "bored": 3, "stressed": 0, "defeated": 0}, 0, 0.0, "d1", 1, 0, 0, 2)
	check(ph.count(Core.REVIEW_SCORE.bored + Core.REVIEW_PHOTO) == 2, "記念撮影をした人の口コミは★+0.5")
	check(Core.dropCash({"dropPolicy": "sell"}, 15.0) == 15.0 and Core.dropCash({"dropPolicy": "return"}, 15.0) == 0.0 and Core.dropCash({"dropPolicy": "chest"}, 17.0) == 2.0, "予想の落とし物の現金も、店の扱いにあわせる")
	check(String(Core.roomParts.photo.get("short", "")) == "写真" and String(Core.roomParts.paidspring.get("short", "")) == "有料泉", "長いパーツ名には3列用の短い名前がある")
	var seen_rv := Core.monthReviews({"satisfied": 4, "pinch": 0, "bored": 0, "stressed": 0, "defeated": 0}, 0, 0.0, "d1", 1, 0, 2)
	check(seen_rv.count(Core.REVIEW_SEEN) == 2 and seen_rv.size() == 4, "ボッタクリにあった人の口コミは下がる（人数は変わらない）")
	var rv := Core.monthReviews({"satisfied": 0, "pinch": 3, "bored": 0, "stressed": 0, "defeated": 0}, 0, 0.0, "d1", 1, 2)
	check(rv.count(Core.REVIEW_EARLY) == 2, "いきなり襲われて逃げた人の口コミは★2")

# ヴィータ（人間の生命力）：ダメージだけでも集まり、奥でこわい思いをさせるほど多く、倒すとさらに上乗せ。すぐ帰った人は0
func vita_checks() -> void:
	var quick := {"level": 5, "cells": 4, "stepCount": 8, "low": 30, "lowAt": 2, "hpMax": 30, "earlyFled": false}
	check(Core.vitaRich(quick) == 0.0 and Core.vitaFear(quick) == 0.0, "すぐ帰った人からはヴィータは集まらない")
	var shallow := {"level": 5, "cells": 30, "stepCount": 60, "low": 15, "lowAt": 12, "hpMax": 30}
	var deep := {"level": 5, "cells": 40, "stepCount": 90, "low": 15, "lowAt": 34, "hpMax": 30}
	check(Core.vitaFear(shallow) > 0, "ダメージを受けて帰った人からもヴィータが集まる")
	check(Core.vitaFear(deep) > Core.vitaFear(shallow), "奥でこわい思いをさせたほうが多い")
	var unhurt := deep.duplicate()
	unhurt.low = 30
	check(Core.vitaFear(unhurt) == 0.0, "ダメージを受けなかった人からは集まらない")
	var strong := deep.duplicate()
	strong.level = 10
	check(Core.vitaFear(strong) > Core.vitaFear(deep), "強い冒険者ほど多い")
	check(Core.vitaKill(deep) > 0, "倒すと上乗せがある")
	for f in 4:
		var low: Dictionary = deep.duplicate()
		low.steps = [{"cell": 5}, {"cell": 5 + Core.GRID_CELLS * f}, {"cell": 5}]
		check(is_equal_approx(Core.vitaFear(low), Core.vitaFear(deep) * [1.0, 1.6, 2.2, 2.8][f]), "%dつ目の階まで行った客のヴィータは%.1f倍" % [f + 1, [1.0, 1.6, 2.2, 2.8][f]])
	check(Core.vitaWarn(0.10) == 1.0 and Core.vitaWarn(0.30) < 1.0 and Core.vitaWarn(0.99) >= Core.VITA_RULE.warnFloor, "倒しすぎ（18%%より上）は人間が警戒して、とれる量が減る")
	var lo := 99.0
	var hi := 0.0
	for m in range(1, 49):
		var r := Core.vitaRate(7, m)
		lo = minf(lo, r)
		hi = maxf(hi, r)
	check(lo > 0 and hi > lo, "ヴィータの相場は月ごとに動く（%.3f〜%.3f）" % [lo, hi])
	fx_checks()
	check(Core.craftVita(Core.craftItem(Core.craftId("ring", "gold", "red"))) == int(Core.VITA_TIER.gold) and Core.craftVita(Core.craftItem(Core.craftId("ring", "none", "red"))) == 0, "自作の宝は、こめたヴィータの量を使う")
	check(Core.validVita(0) and Core.validVita(1200) and not Core.validVita(-1) and not Core.validVita("x"), "ヴィータの数の確かめ")

# 3つのお金：ニュースは波のはじまりに出て、だいたい当たる。同じ月に行き来しても ふえない
func fx_checks() -> void:
	var hit := 0
	var all := 0
	for seed in 60:
		for cur in ["vita", "gold"]:
			for m in range(1, 100):
				var n = Core.fxNews(cur, seed, m)
				if n == null:
					continue
				var w := Core._fxWave(cur, seed, m)
				all += 1
				hit += 1 if (Core.fxLevel(cur, seed, int(w[1][0])) > Core.fxLevel(cur, seed, m)) == n.up else 0
				if Core.fxLastNews(cur, seed, int(w[1][0]) - 1) != n:
					check(false, "波のあいだは、同じニュースが見える（種%d %s %d）" % [seed, cur, m])
	check(all > 800 and hit > all * 0.7 and hit < all * 0.92, "ニュースは8割くらい当たる（%d／%d）" % [hit, all])
	var old = G.state
	G.state = G.initialState(4321)
	G.state.talksSeen.append("merchant")
	G.state.talksSeen.append("fx")
	var bad_loop := ""
	for seed in 12:
		G.state.seed = seed * 77 + 5
		for turn in [3, 14, 40]:
			G.state.turn = turn
			for path in [["maka", "gold", "maka"], ["gold", "maka", "gold"]]:
				for amount in [1, 7, 50, 60]:
					var n: int = amount
					for i in path.size() - 1:
						n = G.fxQuote(path[i], path[i + 1], n)
					if n > amount:
						bad_loop = "%s %d→%d" % [path, amount, n]
	check(bad_loop == "", "同じ月に両替をくり返しても、増えない %s" % bad_loop)
	G.state.turn = 14
	G.state.maka = 1000
	G.state.vita = 100
	G.state.gold = 0
	check(not G.exchange("maka", "vita", 50).ok and not G.exchange("gold", "vita", 50).ok and G.fxQuote("maka", "vita", 50) == 0 and G.state.vita == 100, "お金でヴィータは買えない（人間からだけ）")
	check(G.exchange("maka", "gold", 500).ok and G.state.gold > 0 and G.state.maka <= 500, "魔貨でゴールドを買える")
	check(G.exchange("vita", "gold", 50).ok and absf(float(G.state.books.pl.get("other", 0))) < 0.01, "ヴィータをゴールドにかえられ、帳簿も合う")
	check(not G.exchange("gold", "gold", 5).ok and not G.exchange("gold", "maka", 0).ok and not G.exchange("gold", "maka", 999999).ok, "おかしな両替はできない")
	G.state = old

# 連携（追いうち・ゆだん・勝ちとった宝・命びろい）と、社員の道・道具
func tool_run(put: Array, seed := "tool", boss := 5.0) -> Dictionary:
	var g: Array = Core.defaultRooms()
	for i in g.size():
		if g[i] == "treasure" or g[i] == "lair":
			g[i] = "path"
	for e in [[11, 17, "treasure"], [13, 12, "treasure"], [10, 16, "lair"], [12, 10, "lair"]] + put:
		g[e[1] * W + e[0]] = e[2]
	var chest := {"coins": 12, "potion": 6}
	return Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 120, "level": 4, "monsterPower": 30.0, "bossPower": boss, "chest": chest,
		"items": Core.chestItemsFor(chest), "forge": {}, "seed": seed, "dark": false, "mix": null, "toolLv": {"sticky": 4, "plaza": 4, "wind_r": 4, "wind_l": 4, "stage": 4, "mirage": 4, "warp": 4}})

# 気持ちの吹き出し：形を変えると、出る気持ちが変わる
func mood_plan(put: Array, kind := "cave") -> Dictionary:
	var g: Array = Core.emptyRooms()
	for e in put:
		for y in range(e[1], e[1] + e[3]):
			for x in range(e[0], e[0] + e[2]):
				g[y * W + x] = e[4]
	var chest := {"coins": 40}
	var res := Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": kind, "size": 3, "rooms": g, "entranceWide": false}), "visitors": 60, "level": 4, "monsterPower": 0.0, "bossPower": 0.0, "chest": chest,
		"items": Core.chestItemsFor(chest), "forge": {}, "seed": "mood", "dark": false, "mix": null, "toolLv": {}})
	var walk := Sim.sample(res, 8)
	check(Sim.valid_walk(walk), "気持ちの入った足取りも、セーブの形の検査を通る")
	return PatrolCore.plan({"rooms": g, "roomCols": 20, "roomRows": 20, "roomWidth": W, "walk": walk})

func mood_checks() -> void:
	# 入口から まっすぐ16マスの細い道、その先に宝
	var long_way := [[1, 10, 1, 1, "entrance"], [2, 10, 16, 1, "path"], [18, 10, 1, 1, "treasure"]]
	var a := PatrolCore.moodCounts(mood_plan(long_way))
	check(a.get("long", 0) > 0 and a.get("dark", 0) > 0 and not a.has("room"), "暗くて長い細道だけなら「長い細道」「暗い」が出て「新しい部屋」は出ない（%s）" % str(a))
	check(a.get("treasure", 0) > 0, "宝を手に入れた人は「宝」（%s）" % str(a))
	var bright := PatrolCore.moodCounts(mood_plan(long_way, "tower"))
	check(not bright.has("dark"), "明るいダンジョンなら「暗い」は出ない（%s）" % str(bright))
	var roomy := PatrolCore.moodCounts(mood_plan(long_way + [[5, 9, 3, 3, "path"], [12, 9, 3, 3, "path"]], "tower"))
	check(roomy.get("room", 0) > 0 and roomy.get("long", 0) < bright.get("long", 0), "とちゅうに部屋があると「新しい部屋」が出て「長い細道」が減る（%s → %s）" % [str(bright), str(roomy)])
	var fork := PatrolCore.moodCounts(mood_plan(long_way + [[8, 5, 1, 5, "path"], [12, 11, 1, 5, "path"]], "tower"))
	check(fork.get("deadend", 0) > 0, "行き止まりがあると「行き止まり」が出る（%s）" % str(fork))
	var p := mood_plan(long_way)
	for ad in p.adventurers:
		for i in ad.moods.size():
			check(Core.MOODS.has(ad.moods[i].id) and (i == 0 or ad.moods[i].t >= ad.moods[i - 1].t), "気持ちは決まった種類で、時刻の順")

func path_checks() -> void:
	var plain := tool_run([])
	check(int(plain.chains.stagger) == 0 and int(plain.chains.relax) == 0 and int(plain.againstWind) == 0, "ワナも休む所もなければ、追いうち・ゆだんは決まらない")
	check(plain.tools.values().all(func(n): return int(n) == 0), "道具がなければ、道具の人数は0")
	check(int(tool_run([[10, 14, "trap"], [13, 7, "trap"]]).chains.stagger) > 0, "魔物の手前のワナで「追いうち」が決まる")
	var spring := tool_run([[9, 13, "bench"], [13, 11, "spring"]])
	check(int(spring.chains.relax) > 0 and int(spring.chains.relief) > 0, "休む所で「ゆだん」と「命びろい」が決まる（%s）" % str(spring.chains))
	check(int(plain.chains.spoils) > 0, "魔物のあとの宝で「勝ちとった宝」が決まる")
	for a in spring.adventurers:
		for id in a.chains:
			if a.steps.filter(func(st): return st.event == "chain:" + id).size() != 1:
				check(false, "連携は1人に1回だけ")
	for e in [["sticky", [[10, 14, "sticky"]]], ["plaza", [[4, 11, "plaza"]]], ["stage", [[7, 8, "stage"]]], ["mirage", [[12, 9, "mirage"]]], ["warp", [[7, 9, "warp"], [9, 17, "warp"]]], ["wind", [[8, 5, "wind_r"], [8, 13, "wind_l"]]]]:
		var r := tool_run(e[1])
		check(int(r.tools[e[0]]) > 0, "%s：客が道具を通る" % e[0])
		check(str(r.counts) == str(tool_run(e[1]).counts), "%s：同じ種なら同じ結果" % e[0])
	var far := tool_run([[4, 11, "plaza"]])
	var near := tool_run([[9, 15, "plaza"]])
	var scared := func(r): return r.adventurers.any(func(a): return a.steps.any(func(st): return st.event == "scared"))
	check(not scared.call(far) and scared.call(near), "ふれあい広場は、巣の近くだとこわい")
	check(int(tool_run([[7, 9, "warp"]]).tools.warp) == 0, "魔法陣が1つだけなら、とばない")
	check(int(tool_run([[8, 5, "wind_r"], [8, 13, "wind_l"]]).againstWind) == 0, "ぐるっと回れる風の道なら、逆らって帰る人はいない")
	var shut := tool_run([[8, 5, "wind_r"], [8, 13, "wind_r"]])
	check(int(shut.againstWind) > 0 and int(shut.counts.stressed) > int(plain.counts.stressed), "帰り道のない風の道は、つかれて帰る人が増える")
	mood_checks()
	motion_checks()
	# 道えらび
	G.state = G.initialState(5)
	var s: Dictionary = G.state
	var po = Core.storyPerson(s, "slime")
	check(po != null and Core.pathWho(s, po) == "slime" and po.path == "", "ポヨンは 初め道を選んでいない")
	check(not Core.partKnown(s, "sticky"), "道を選ぶ前は、ねばねば床を置けない")
	po.level = 3
	check(not Core.choosePath(s, po.id, "guard").ok, "悩みの会話を見る前は、道を選べない")
	s.talksSeen.append("slimeWorry")
	check(not Core.choosePath(s, po.id, "wind").ok, "ほかの人の道は選べない")
	var wage0: float = po.wage
	check(Core.choosePath(s, po.id, "guard").ok and Core.partKnown(s, "sticky") and not Core.partKnown(s, "plaza"), "選んだ道の道具だけが置ける")
	check(po.wage == wage0 + 1, "道を選ぶと、月給が1上がる")
	check(not Core.choosePath(s, po.id, "host").ok, "道は選びなおせない")
	# 月給：Lvが上がるときの上がり方は、採用候補の月給とそろう
	for c in Core.candidates:
		check(Core.levelWage(c.level) == int(c.wage), "Lv%dの月給の目やすが、採用候補とそろう（%s）" % [int(c.level), c.race])
	var gr := {"level": 1, "wage": 1}
	for l in range(2, 11):
		gr.level = l
		Core.raiseForLevel(gr)
	check(gr.wage == 5 and Core.nextRaise(gr) == 0, "Lv10まで育てると、月給は1から5になる")
	var tr := Core.makePerson(s, {"name": "テスト", "race": "ゴブリン", "level": 2, "wage": 1})
	s.people.append(tr)
	s.maka = 500.0
	s.lord.power = 5000
	check(Core.nextRaise(tr) == 1 and Core.addXp(s, tr, 24) == 1 and tr.wage == 2, "働いてLv3になると、月給が2になる")
	check(Core.nextRaise(tr) == 0 and Core.addXp(s, tr, 36) == 1 and tr.wage == 2, "Lv4では、月給は変わらない")
	# 試験：はじめての資格だけ、月給が上がる
	var got := 0
	var turn0 = s.turn
	s.talksSeen.append("tricks")
	for t in range(1, 40):
		s.turn = 100 + t
		var lic := "" if tr.licenses.is_empty() else str(tr.licenses.back())
		var want: String = Core.LICENSE_IDS[0] if lic == "" else str(Core.LICENSE_IDS.filter(func(i): return Core.LICENSES[i].get("needs") == lic).front())
		if want == "<null>" or got == 2:
			break
		s.maka = 500.0
		if not Core.takeExam(s, tr.id, want).get("passed", false):
			continue
		got += 1
		check(tr.wage == 3, "初めての資格で月給が3に、2つ目からは3のまま（%d回目の合格）" % got)
	check(got == 2 and tr.licenses.size() == 2 and Core.topLicenses(tr) == [tr.licenses[1]], "資格はいくつも持てる（見せるのは上の級だけ）")
	boost_checks(s, tr)
	exam_checks(s, tr)
	s.turn = turn0
	s.talksSeen.erase("tricks")
	s.people.erase(tr)
	check(int(Core.toolLevels(s).sticky) == 3, "道具のききめは、その社員のLv")
	# 紹介の応募者：会話のあと、同じ種族がいなければ かならず来る
	var has := func(race): return Core.candidatePool(s).any(func(c): return c.race == race and c.kind == "story")
	check(not has.call("ゴブリン"), "紹介の会話の前は、紹介の応募者はいない")
	s.talksSeen.append("goblinMeet")
	check(has.call("ゴブリン"), "紹介の会話のあと、ゴブリンが応募してくる")
	check(Core.candidatePool(s).filter(func(c): return c.race == "ゴブリン" and c.kind == "story")[0].cost == 15, "紹介の応募者の採用費は半分")
	s.people.append(Core.makePerson(s, {"name": "ズック", "race": "ゴブリン", "level": 2, "wage": 4}))
	check(not has.call("ゴブリン"), "入社したら、もう紹介では来ない")
	# 月末のひとこと
	s.talksSeen.append("firstGuests")
	s.monthReport = [{"name": "t", "profit": -5}]
	Story.load_story()
	var voice = null
	for p in s.people:
		p.injury = 0
	po.injury = 2
	voice = Story.monthVoice(s)
	check(voice is Dictionary and voice.name == po.name and not str(voice.text).contains("｛"), "けがをした社員が、月末にひとこと話す（%s）" % str(voice))
	for who in Core.PATH_IDS:
		var kinds := ["Good", "Bad", "Hurt"]
		for path in Core.PATHS[who].paths:
			kinds.append(String(path).capitalize())
		for k in kinds:
			check(Story.STORY.has("voice" + String(who).capitalize() + k), "ひとことの台本がある：%s %s" % [who, k])

# 巡回の動き：1歩ごとに止まらない・魔物を素通りしない・打ち合いで結果は変わらない
func motion_checks() -> void:
	var g: Array = Core.emptyRooms()
	for e in [[0, 9, 1, 1, "entrance"], [1, 9, 4, 1, "path"], [5, 7, 4, 4, "path"], [9, 9, 9, 1, "path"], [17, 3, 1, 6, "path"], [9, 3, 8, 1, "path"], [5, 2, 4, 3, "path"], [5, 2, 1, 1, "treasure"], [12, 10, 1, 4, "path"], [14, 13, 3, 3, "path"], [12, 13, 2, 1, "path"], [15, 15, 1, 1, "boss"], [8, 7, 1, 1, "lair"], [13, 4, 1, 1, "lair"], [16, 9, 1, 1, "guard"]]:
		for y in range(e[1], e[1] + e[3]):
			for x in range(e[0], e[0] + e[2]):
				g[y * W + x] = e[4]
	var out_now := {}
	var most_out := 0
	var pops := 0
	var too_soon := 0
	var passed_by := 0
	var met := 0
	var clashes := 0
	var stops := 0
	var jumps := 0
	for n in 6:
		var chest := {"coins": 40}
		var res := Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 40, "level": 3, "monsterPower": 20.0, "bossPower": 30.0, "chest": chest,
			"items": Core.chestItemsFor(chest), "forge": {}, "seed": "motion%d" % n, "dark": false, "mix": null, "toolLv": {}})
		var walk := Sim.sample(res, 8)
		var p := PatrolCore.plan({"rooms": g, "roomCols": 20, "roomRows": 20, "roomWidth": W, "walk": walk, "garrison": {"slime:lv1": 8}, "monsterTotal": 8, "monsterLoss": 6, "bossName": "ポヨン", "actual": {"visitors": 40}})
		for i in walk.size():
			var a: Dictionary = p.adventurers[i]
			clashes += a.visits.filter(func(v): return v.event == "clash").size()
			var hp_end: float = a.visits[a.visits.size() - 1].hpAfter
			if a.reason != walk[i].outcome or not is_equal_approx(hp_end, walk[i].steps[walk[i].steps.size() - 1][2] / 100.0):
				stops += 1000
			for v in a.visits:
				if v.event == "clash" and (v.hpBefore != v.hpAfter or not str(v.opponent).begins_with("m")):
					stops += 1000
		for m in p.monsters:
			pops += 1 if m.bornAt > 0 and m.bornAt < INF else 0
			for f in p.fights.get(m.id, []):
				too_soon += 1 if f.arrive < m.bornAt or m.bornAt == INF else 0
		var at_cell := func(c: int) -> Vector2: return Vector2(c % W, c / W)
		var near := {}
		var last := {}
		var t := 0.0
		while t < p.duration:
			for a in p.adventurers:
				var w := PatrolCore.adventurerAt(a, t)
				if w.is_empty():
					continue
				out_now = {}  # 1人ずつ数え直す
				var pos: Vector2 = at_cell.call(w.a).lerp(at_cell.call(w.b), w.p)
				var v: Dictionary = a.visits[w.index]
				if not w.staying and last.has(a.id) and not v.get("jump", false):
					var moved: float = pos.distance_to(last[a.id][0])
					if moved > 0.5:
						jumps += 1
					if moved < 0.02 and not last[a.id][1]:
						stops += 1
				last[a.id] = [pos, w.staying]
				for m in p.monsters:
					if not PatrolCore.monsterOut(m, t):
						continue
					out_now[m.home] = out_now.get(m.home, 0) + 1
					most_out = maxi(most_out, out_now[m.home])
					var s := PatrolCore.monsterAt(m, t)
					var mp: Vector2 = Vector2(p.map.rooms[s.a].x, p.map.rooms[s.a].y).lerp(Vector2(p.map.rooms[s.b].x, p.map.rooms[s.b].y), s.p)
					var key := "%s%s" % [a.id, m.id]
					if pos.distance_to(mp) < 0.6:
						if not near.has(key):
							near[key] = false
						# その前後 2.5秒に その人が魔物と打ち合っていれば、素通りではない
						if a.visits.any(func(x): return ["win", "fall", "clash", "hide"].has(x.event) and x.arrive < t + 2.5 and x.leave > t - 2.5):
							near[key] = true
			t += 0.05
		for k in near:
			met += 1
			if not near[k]:
				passed_by += 1
	print("巡回の動き：出会い %d、うち何もせず同じマスを通った %d、すれちがいの打ち合い %d" % [met, passed_by, clashes])
	check(stops == 0 and jumps == 0, "歩くあいだは止まらず、とばない。打ち合いは体力も 結果も変えない（%d・%d）" % [stops, jumps])
	check(most_out == PatrolCore.POST_OUT, "1つの持ち場から同時に出ている魔物は2匹まで（%d）" % most_out)
	check(pops > 0 and too_soon == 0, "やられると 次の魔物が 出てくる（%d匹）。出てくる前には戦わない（%d）" % [pops, too_soon])
	check(clashes > 0 and passed_by * 4 <= met, "魔物を素通りすることが少ない（%d / %d）" % [passed_by, met])

# シミュレーション（魔物なしで一般人の動きを見る）：だれも倒れず、状態を変えず、掘りかけでも歩ける
func ghost_checks() -> void:
	var keep: Dictionary = G.state
	G.state = G.initialState(12345)
	var city: Dictionary = G.state.map.cities[0]
	var d := layout(2, true)
	d.merge({"id": "ghost", "x": city.x + 40, "y": city.y, "operatingMonths": 0, "opened": false, "rating": 3.0, "chest": {}, "garrison": {}})
	d.rooms[d.rooms.find("path")] = "trap"
	d.rooms[d.rooms.find("path")] = "lair"
	var before := [G.state.hash(), d.hash()]
	var r := G.ghostWalk(d, 10)
	check([G.state.hash(), d.hash()] == before, "シミュレーションは状態を変えない")
	check(r.visitors == 10 and int(r.counts.defeated) == 0 and int(r.counts.pinch) == 0 and int(r.wins) == 0, "だれも倒れず、戦わない（%s）" % str(r.counts))
	check(r.adventurers.all(func(a): return a.job == "normal" and a.steps.size() > 5), "みんな ふつうの人で、中を歩く")
	check(str(G.ghostWalk(d, 10).adventurers) == str(r.adventurers) and str(G.ghostWalk(d, 10, 1).adventurers) != str(r.adventurers), "同じ回は同じ動き、次の回は ちがう人が来る")
	check(G.ghostIssues(r, d).any(func(it): return it.kind == "guarded" and it.cell == d.rooms.find("treasure")), "ボスに勝たないと取れない宝箱を教える")
	d.rooms[d.rooms.find("boss")] = ""
	check(not Core.roomStats(d).ok and G.canGhostWalk(d) and G.ghostWalk(d, 10).adventurers.size() == 10, "ボスのいない掘りかけの形でも歩ける")
	for i in d.rooms.size():
		if d.rooms[i] != "entrance":
			d.rooms[i] = ""
	check(not G.canGhostWalk(d), "入口だけでは歩けない")
	G.state = keep

# 人が止まった所（気づき）・置き方のわけ・試すと効きそうなこと・早見表（B・C改善指示書 2027-01-01）
func cause_checks() -> void:
	var keep = G.state
	G.state = G.initialState(12345)
	G.firstStore()
	G.state.talksSeen.append("chestDeep")
	var d: Dictionary = G.state.dungeons[0]
	d.garrison = {"slime:lv1": 6}
	d.chest.coins = 20
	d.opened = true
	var rooms: Array = Core.simpleRooms()
	d.rooms = rooms
	# 1つの帰り方につき1か所。人数は、まわり2マスまでの合計
	var spot := G.crowdSpot({rooms.find("entrance"): 1, rooms.find("boss"): 4}, rooms)
	check(spot.cell == rooms.find("boss") and spot.count == 4, "人がいちばん集まっている所を出す（%s）" % [spot])
	var hash0 := [G.state.hash(), d.hash()]
	var sim: Dictionary = G.forecastBattle(d).sim
	var spots := G.tripSpots(sim, d)
	check([G.state.hash(), d.hash()] == hash0, "気づきを出しても、状態は変わらない")
	check(spots.size() > 0 and spots.all(func(x): return x.count >= 4 and x.count <= x.visitors and Core.walkable(rooms[x.cell])), "人が止まった所は、1割より多い所だけ（%s）" % [spots])
	var deep: int = sim.adventurers.filter(func(a): return a.steps.any(func(q): return Core.bossSide(rooms).has(int(q.cell)))).size()
	var short: int = spots.filter(func(x): return x.kind in ["empty", "grabbed"]).reduce(func(n, x): return n + x.count, 0)
	check(short <= sim.visitors - deep, "引き返した人に、奥まで来た人は入れない（引き返した %d・奥まで %d）" % [short, deep])
	check(G.roomIssues(G.ghostWalk(d, 10), d).size() <= G.ISSUE_MAX, "気づきは%dか所まで" % G.ISSUE_MAX)
	# 赤字のわけ：置き方を先に、2つまで。同じことを2回言わない
	d.last = {"visitors": 20, "souls": 1, "bossReached": 2, "quickLeft": 12, "satisfied": 14, "pinch": 3, "stressed": 1, "bored": 1, "satisfaction": 80, "profit": -9, "monsterCost": 5, "treasureCost": 6, "upkeep": 9, "avgLevel": 1, "vita": 3, "reason": "満足度80"}
	var causes := G.placeCauses(d)
	check(causes.any(func(x): return x.id == "easy"), "無傷で帰った人が多い（%s）" % [causes.map(func(x): return x.id)])
	check(not causes.any(func(x): return x.id == "shallow"), "巡回の記録がなければ、「宝が手前」とは言わない")
	d.lastWalk = [{"outcome": "satisfied", "back": [], "steps": [[rooms.find("entrance"), "walk", 100, 0]]}]
	check(G.deepShare(d) == 0.0 and G.placeCauses(d).any(func(x): return x.id == "shallow") == G.chestShallow(d), "奥まで来ない人が多く、宝が手前なら言う")
	d.lastWalk = []
	var cards := G.resultWhy(d)
	check(cards[0].result == "もうけ -9" and cards[0].why.begins_with(causes[0].result) and cards.size() == G.WHY_MAX, "赤字のわけは、置き方から（%s）" % [cards])
	d.last.souls = 9
	check(G.placeCauses(d)[0].id == "deadly" and G.placeCauses(d)[0].fix != "", "倒しすぎが、いちばん先")
	d.last.merge({"souls": 2, "quickLeft": 0, "bossReached": 18, "profit": -9}, true)
	check(G.placeCauses(d).is_empty() and G.resultWhy(d)[0].why.contains("魔貨が重い"), "置き方に困りごとがなければ、いちばん重い費用を言う（%s）" % [G.resultWhy(d)[0]])
	# 試すと効きそうなこと：使えるようになって、まだ置いていない物だけ
	d.last.profit = 20
	d.lastWalk = Sim.sample(sim)
	check(G.tryIdea(d).is_empty(), "まだ使えない部品は すすめない（%s）" % [G.tryIdea(d)])
	G.state.unlocks.monsters = 1
	var idea := G.tryIdea(d)
	check(idea.get("part") == "ambush" and d.rooms[idea.cell] == "path" and not G.nearEntrance(d, idea.cell), "帰り道の床に、伏兵の巣をすすめる（%s）" % [idea])
	d.last.souls = 9
	check(G.tryIdea(d).is_empty(), "倒しすぎのダンジョンには すすめない")
	# 早見表：知っているパーツの行だけ
	var all: int = Tricks.PAGES.reduce(func(n, p): return n + Tricks.ROWS[p[0]].size(), 0)
	var few: int = Tricks.PAGES.reduce(func(n, p): return n + Tricks.rows(G.state, p[0]).size(), 0)
	check(few > 0 and few < all and Tricks.ROWS.values().all(func(l): return l.size() <= 7 and l.all(func(x): return Core.roomParts.has(x[0]) and (x[2] != "" or x[3] != ""))), "早見表は、知っているパーツの分だけ（%d／%d行）" % [few, all])
	G.state = keep

# 持ち場から出るのは2匹まで・帰り道のしかけ（ユーザー指示 2026-12-23）
func home_checks() -> void:
	var g: Array = Core.emptyRooms()
	for e in [[0, 9, 1, 1, "entrance"], [1, 9, 8, 1, "path"], [9, 7, 5, 5, "path"], [12, 9, 1, 1, "treasure"], [13, 11, 1, 1, "boss"]]:
		for y in range(e[1], e[1] + e[3]):
			for x in range(e[0], e[0] + e[2]):
				g[y * W + x] = e[4]
	var d := {"kind": "tower", "size": 1, "rooms": g, "entranceWide": true, "garrison": {"slime:lv1": 5}}
	var go := func(rooms: Array, x: Dictionary) -> Dictionary:
		var dd: Dictionary = d.duplicate()
		dd.rooms = rooms
		var chest := {"coins": 60}
		var inp := {"rooms": rooms, "cols": 20, "rows": 20, "comfort": Core.roomComfort(dd), "visitors": 120, "level": 3, "monsterPower": 40.0, "monsterCount": 8, "bossPower": 0, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "home", "dark": false, "mix": null}
		inp.merge(x, true)
		return Sim.run(inp)
	var put := func(cells: Dictionary) -> Array:
		var r := g.duplicate()
		for c in cells:
			r[c] = cells[c]
		return r
	var hurt := func(r: Dictionary) -> float:
		var n := 0.0
		for a in r.adventurers:
			n += 1.0 - float(a.low) / a.hpMax
		return n / r.adventurers.size()
	# 出るのは2匹まで：同じ強さの魔物を8匹から40匹にしても、1つの巣の戦いは強くならない
	var nest: Array = put.call({8 * W + 10: "lair"})
	var few: Dictionary = go.call(nest, {"monsterPower": 40.0, "monsterCount": 8})
	var many: Dictionary = go.call(nest, {"monsterPower": 200.0, "monsterCount": 40})
	check(absf(hurt.call(few) - hurt.call(many)) < 0.02 and int(few.wins) > 0, "魔物を5倍にしても、1つの巣の強さは同じ（%.2f・%.2f）" % [hurt.call(few), hurt.call(many)])
	var two: Dictionary = go.call(put.call({8 * W + 10: "lair", 11 * W + 10: "lair"}), {"monsterPower": 80.0, "monsterCount": 16})
	var power := func(cells: Dictionary, n: int) -> float:  # すべての持ち場の強さの合計
		var w := Sim.Walker.new()
		w.map = Sim.Grid.new({"rooms": put.call(cells), "cols": 20, "rows": 20, "monsterCount": n})
		w.input = {"monsterPower": 5.0 * n, "monsterCount": n}
		w.shared = {"left": {}}
		w.posts = w.map.lairs.size()
		return w.map.lairs.reduce(func(acc, c): return acc + w.post_power(c), 0.0)
	var p1: float = power.call({8 * W + 10: "lair"}, 16)
	var p2: float = power.call({8 * W + 10: "lair", 11 * W + 10: "lair"}, 16)
	check(p2 >= p1 * 2 and is_equal_approx(p1, power.call({8 * W + 10: "lair"}, 40)), "むかえうつ強さは巣の数で増え、1つの巣に魔物を足しても増えない（%.0f → %.0f）" % [p1, p2])
	check(int(two.wary) > int(few.wary), "巣が2つ見えると、引き返す人が増える（%d → %d）" % [int(few.wary), int(two.wary)])
	var one: Dictionary = go.call(nest, {"monsterPower": 5.0, "monsterCount": 1})
	check(int(one.emptied) == 1 and int(many.emptied) == 0, "控えがいない巣は とちゅうで空になる")
	check(int(go.call(nest, {"monsterPower": 5.0, "monsterCount": 1, "subPower": 5.0}).wins) > 0, "魔物がやられても、サブボスの力は残る")
	# 帰りのワナ：行きには動かず、帰りに動く。それだけでは だれも倒れない
	var plain: Dictionary = go.call(g, {"monsterPower": 0.0, "monsterCount": 0})
	var bt: Dictionary = go.call(put.call({9 * W + 5: "backtrap", 9 * W + 6: "backtrap", 9 * W + 7: "backtrap"}), {"monsterPower": 0.0, "monsterCount": 0})
	check(int(plain.homeTraps) == 0 and int(bt.homeTraps) > 60 and int(bt.counts.defeated) == 0, "帰りのワナが動き、だれも倒れない（%d回）" % int(bt.homeTraps))
	check(hurt.call(bt) > hurt.call(plain) + 0.3, "帰りのワナで、元気に帰るはずの人が こわい思いをする（%.2f → %.2f）" % [hurt.call(plain), hurt.call(bt)])
	var early := 0
	for a in bt.adventurers:
		for i in a.steps.size():
			if a.steps[i].event == "hometrap" and i <= int(a.turn):
				early += 1
	check(early == 0, "行きの人には動かない")
	check(Core.vitaFromSim(bt).hurt > Core.vitaFromSim(plain).hurt * 1.3, "帰りのワナでヴィータが増える")
	check(int(go.call(put.call({9 * W + 5: "backtrap"}), {"monsterPower": 0.0, "monsterCount": 0, "trapRate": {"trap": 0.0, "pit": 1.0}}).homeTraps) == 0, "作動率が0なら、帰りのワナも動かない")
	# 伏兵の巣：行きは戦わず、見えもしない。帰りにおそう
	var am: Dictionary = go.call(put.call({10 * W + 10: "ambush"}), {})
	check(int(am.homeFights) > 0 and int(am.lurks.size()) == 1, "伏兵が帰る人をおそう（%d回）" % int(am.homeFights))
	early = 0
	for a in am.adventurers:
		for i in a.steps.size():
			if str(a.steps[i].get("opponent", "")) in ["lair", "lurk"] and i <= int(a.turn):
				early += 1
	check(early == 0, "伏兵は、行きの人をおそわない")
	# 宝の数・人数のつじつま、足取りの保存の形、体力の線
	for r in [bt, am, two]:
		var sum := 0
		for k in r.counts:
			sum += int(r.counts[k])
		var fell: int = r.adventurers.filter(func(a): return a.steps[a.steps.size() - 1].hp <= 0).size()
		check(sum == 120 and fell == int(r.counts.defeated) and int(r.chestLeft.coins) + int(r.treasureTaken) == 60, "人数・倒れた人・宝のつじつまが合う")
		check(Sim.valid_walk(JSON.parse_string(JSON.stringify(Sim.sample(r)))), "足取りは保存できる形")
		var c := Sim.hpCurve(r)
		check(c.avg.size() == Sim.HP_POINTS * 2 and is_equal_approx(c.avg[0], 1.0) and c.fallsIn + c.fallsHome == int(r.counts.defeated), "体力の線：入口では満タン、倒れた人の数も合う")
		check(range(c.avg.size()).all(func(i): return c.lo[i] <= c.hi[i] and c.avg[i] >= 0 and c.avg[i] <= 1), "体力の線は0〜1の中")
	var cb := Sim.hpCurve(bt)
	check(cb.avg[cb.avg.size() - 1] < cb.avg[Sim.HP_POINTS - 1] - 0.2, "帰りのワナで、線の右半分が下がる")
	# 持ち場の数え方は、経営・巡回・シミュレーションで同じ
	var three: Array = put.call({8 * W + 10: "lair", 10 * W + 10: "ambush", 7 * W + 13: "guard"})
	var dd := d.duplicate()
	dd.rooms = three
	var posts := Core.postMonsters(dd)
	var stock := Sim.Grid.new({"rooms": three, "cols": 10, "rows": 10, "monsterCount": 5}).stock
	var area := Core.roomArea(dd)
	stock = Sim.Grid.new({"rooms": three, "cols": area.cols, "rows": area.rows, "monsterCount": 5}).stock
	check(posts == stock and PatrolCore.monsterPosts(three, area.cols, area.rows, W).size() == posts.size(), "持ち場ごとの魔物の数が同じ（%s・%s）" % [str(posts), str(stock)])
	# 巡回：伏兵は戦うときだけ すがたを見せる
	var fight_n := 0
	var hidden := 0
	for k in 4:
		var res: Dictionary = go.call(put.call({10 * W + 10: "ambush", 9 * W + 6: "backtrap"}), {"seed": "lurk%d" % k})
		var p := PatrolCore.plan({"rooms": put.call({10 * W + 10: "ambush", 9 * W + 6: "backtrap"}), "roomCols": 20, "roomRows": 20, "roomWidth": W, "walk": Sim.sample(res, 8), "garrison": {"slime:lv1": 5}, "monsterTotal": 5, "monsterLoss": 2, "actual": {"visitors": 120}})
		for m in p.monsters:
			hidden += 0 if PatrolCore.monsterOut(m, 0.1) else 1
			for f in p.fights.get(m.id, []):
				fight_n += 1
				check(PatrolCore.monsterOut(m, (f.arrive + f.leave) / 2.0), "戦っている伏兵は見える")
	check(hidden == 20 and fight_n > 0, "初め、伏兵はみんな かくれている（%d・戦い%d）" % [hidden, fight_n])

# かんたんなしかけ4つ（ユーザー指示 2026-12-24）：1マス置くだけで動く
func gimmick_checks() -> void:
	# 入口の部屋 → 通路2本（上と下）→ 奥の部屋に巣と宝
	var g: Array = Core.emptyRooms()
	g[10 * W + 1] = "entrance"
	for r in [[2, 8, 5, 11], [14, 8, 17, 11], [6, 10, 13, 10], [6, 8, 13, 8]]:
		for y in range(r[1], r[3] + 1):
			for x in range(r[0], r[2] + 1):
				g[y * W + x] = "path"
	g[9 * W + 15] = "lair"
	g[8 * W + 17] = "treasure"
	g[11 * W + 4] = "torch"
	var put := func(parts: Dictionary) -> Array:
		var out: Array = g.duplicate()
		for c in parts:
			out[c] = parts[c]
		return out
	var go := func(rooms: Array, more: Dictionary) -> Dictionary:
		var inp := {"rooms": rooms, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 1, "rooms": rooms, "entranceWide": false}), "visitors": 120, "level": 4, "monsterPower": 20.0, "bossPower": 0.0, "chest": {"coins": 200},
			"items": Core.chestItemsFor({"coins": 200}), "forge": {}, "seed": "gim", "dark": false, "mix": null}
		inp.merge(more, true)
		return Sim.run(inp)
	var count := func(res: Dictionary, ev: String) -> int: return res.adventurers.reduce(func(n, a): return n + a.steps.filter(func(st): return st.event == ev).size(), 0)
	var none: Dictionary = go.call(g, {})
	check(none.gims.values().all(func(n): return int(n) == 0), "置いていなければ、しかけの人数は0")
	# おどかし像：けがはしない。勇敢な人は楽しく、臆病な人はこわい
	var boo: Dictionary = go.call(put.call({10 * W + 9: "scare", 8 * W + 9: "scare"}), {"monsterPower": 0.0})
	check(int(boo.gims.boo) > 60, "そばを通った人がおどろく（%d人）" % int(boo.gims.boo))
	var seen := {}
	for a in boo.adventurers:
		for i in a.steps.size():
			if a.steps[i].event == "boo":
				var old: Dictionary = a.steps[i - 1]
				check(a.steps[i].hp == old.hp, "おどかし像では けがをしない")
				seen[a.trait] = [a.steps[i].joy - old.joy, a.steps[i].stress - old.stress]
	check(seen.has("brave") and seen.has("coward") and seen.brave[0] > 0 and seen.brave[1] == 0 and seen.coward[0] == 0 and seen.coward[1] > 0, "勇敢な人は楽しみ、臆病な人はこわがる（%s）" % str(seen))
	# よびがね：鳴らすと魔物が来る。1人1回。魔物がいなければ来ない
	var bell_rooms: Array = put.call({10 * W + 11: "bell", 8 * W + 11: "bell"})
	var bell: Dictionary = go.call(bell_rooms, {})
	check(int(bell.gims.bell) > 40 and bell.adventurers.any(func(a): return range(a.steps.size() - 1).any(func(i): return a.steps[i].event == "bell" and a.steps[i + 1].event in ["win", "fall"])), "かねを鳴らすと、その場で戦いになる（%d人）" % int(bell.gims.bell))
	check(int(go.call(bell_rooms, {"monsterPower": 0.0}).wins) == 0, "魔物がいなければ、鳴っても来ない")
	var far := Sim.Grid.new({"rooms": put.call({10 * W + 16: "guard"}), "cols": 20, "rows": 20})
	check(far.near_posts(10 * W + 13, Sim.BELL_RANGE)[0] in [9 * W + 15, 10 * W + 16] and far.near_posts(10 * W + 13, Sim.BELL_RANGE).size() == 2 and far.near_posts(10 * W + 3, Sim.BELL_RANGE).is_empty(), "かねが聞こえるのは、8歩いないの巣と見張り")
	var known: Dictionary = go.call(bell_rooms, {"rumors": {str(10 * W + 11): ["bell", 100], str(8 * W + 11): ["bell", 100]}, "regulars": 1.0})
	check(count.call(known, "knew:bell") > 0 and int(known.gims.bell) < int(bell.gims.bell), "うわさで知っている人は、かねをよける")
	# 一方通行の扉：もどれないので、帰りは別の道
	var door: Dictionary = go.call(put.call({10 * W + 10: "gate_r", 8 * W + 10: "gate_l"}), {})
	check(int(door.gims.shut) > 40 and int(door.againstWind) == 0, "扉を通っても、別の道で帰れる（%d人）" % int(door.gims.shut))
	check(door.adventurers.all(func(a): return a.outcome == "defeated" or (a.back + a.steps.slice(int(a.turn) + 1).map(func(st): return st.cell)).all(func(c): return int(c) != 10 * W + 10)), "帰りに、入ってきた扉は通らない")
	check(int(door.lost) > int(none.lost), "帰りが知らない道になり、迷う人が増える（%d → %d）" % [int(none.lost), int(door.lost)])
	# 帰りに消えるあかり：行きは たいまつと同じ明るさ、帰りは暗い
	var fork := {10 * W + 9: "torch", 6 * W + 10: "path", 7 * W + 10: "path", 9 * W + 10: "path", 5 * W + 10: "path", 4 * W + 10: "path"}
	var lit: Array = put.call(fork)
	var fade: Array = lit.duplicate()
	fade[10 * W + 9] = "fadelight"
	var c1 := Core.roomComfort({"kind": "cave", "size": 1, "rooms": lit, "entranceWide": false})
	var c2 := Core.roomComfort({"kind": "cave", "size": 1, "rooms": fade, "entranceWide": false})
	check(c1.lit == c2.lit and str(c1.stress) == str(c2.stress) and c1.fade.is_empty(), "行きの明るさと つかれは、たいまつと同じ")
	check(c2.fade[10 * W + 9] and c2.fade[9 * W + 10] and not c2.fade[11 * W + 4] and not c2.fade[10 * W + 1], "帰りに暗くなるのは、ほかの火が届かない所だけ")
	var l1: Dictionary = go.call(lit, {"monsterPower": 5.0})
	var l2: Dictionary = go.call(fade, {"monsterPower": 5.0})
	check(int(l2.gims.fade) > 40 and int(l2.lost) > int(l1.lost), "帰りにあかりが消えて、迷う人が増える（%d → %d）" % [int(l1.lost), int(l2.lost)])
	for res in [boo, bell, door, l2]:
		var walk := Sim.sample(res)
		check(Sim.valid_walk(JSON.parse_string(JSON.stringify(walk))), "しかけの入った足取りも保存できる形")
		var pl := PatrolCore.plan({"rooms": g, "roomCols": 20, "roomRows": 20, "roomWidth": W, "walk": walk, "garrison": {"slime:lv1": 5}, "monsterTotal": 5, "monsterLoss": 1, "actual": {"visitors": 120}})
		check(pl.adventurers.size() == walk.size(), "巡回観察でも見られる")
	# 置けない所：帰れなくなる置き方は、わけを出してことわる
	var d := {"id": "g1", "name": "テスト", "kind": "cave", "size": 1, "rooms": g.duplicate(), "rocks": []}
	var s := {"dungeons": [d], "people": [], "general": [], "material": 99, "maka": 99, "talksSeen": [], "remodeled": false, "unlocks": {"start": 1, "tricks": 1}, "settlement": null, "outcome": ""}
	check(Core.placeProblem(s, d.id, 10 * W + 10, "bell") == "" and Core.placeProblem(s, d.id, 10 * W + 10, "gate_r").contains("使えません"), "一方通行の扉は、ダンジョン建築士がいると使える")
	check(Core.strandedCells(put.call({10 * W + 10: "gate_r"})) == 0 and Core.homeProblem(g, 10 * W + 10, "gate_r") == "", "別の道があれば置ける")
	var one: Array = put.call({8 * W + 10: ""})
	check(Core.homeProblem(one, 10 * W + 10, "gate_r").contains("帰れません"), "一本道の とちゅうには置けない")
	check(Core.homeProblem(put.call({10 * W + 10: "gate_r"}), 8 * W + 10, "").contains("帰れなくなります"), "扉があるとき、帰り道をふさげない")
	check(Core.homeProblem(put.call({10 * W + 10: "gate_r"}), 8 * W + 10, "door") != "" and Core.homeProblem(put.call({10 * W + 10: "gate_r"}), 8 * W + 10, "gate_r") != "" and Core.homeProblem(put.call({10 * W + 10: "gate_r"}), 8 * W + 10, "gate_l") == "", "帰り道に 鍵の扉・逆向きの扉は 置けない。帰る向きの扉なら置ける")
	check(Core.homeProblem(one, 8 * W + 9, "wind_r") == "", "扉がなければ、これまでどおり置ける")

# 冒険者の損得かんじょう（ユーザー指示 2026-12-23「独自の判断で、リスクとリターンを考えながら行動する」）
# ためしのほら穴（最初の遊び）：巣が入口だと7人とも逃げてヴィータ0、奥ならどこに置いても 同じ7人が奥まで来て、ヴィータがふえる
# 台本の「7人とも 逃げました。ヴィータは、ゼロ」「同じ 7人です」が、本当のしくみの結果であること
func try_checks() -> void:
	var front := FirstTry.run(FirstTry.FRONT)
	var a := FirstTry.result(front)
	check(a.n == 7 and a.fled == 7 and a.vita == 0 and a.deep == 0, "ためし：巣が入口だと、7人とも逃げて ヴィータは0（%s）" % str(a))
	for c in FirstTry.DEEP:
		var deep := FirstTry.run(c)
		var b := FirstTry.result(deep)
		check(b.deep >= 6 and b.vita >= 4 and b.down <= 1, "ためし：巣を奥へ動かすと、奥まで来て ヴィータがふえる（%s）" % str(b))
		for i in 7:
			var x: Dictionary = front.adventurers[i]
			var y: Dictionary = deep.adventurers[i]
			check(x.type == y.type and x.job == y.job and x.level == y.level and x.trait == y.trait, "ためし：前と同じ人（%d人目）" % (i + 1))
		check(FirstTry.patrol(c, deep).walk.size() == 7, "ためし：7人とも画面に出る")
		check(FirstTry.rooms(c).count("lair") == 1 and FirstTry.rooms(c).count("path") == FirstTry.rooms(FirstTry.FRONT).count("path"), "ためし：動いたのは巣だけ")

func risk_checks() -> void:
	var g: Array = Core.emptyRooms()
	for e in [[0, 9, 1, 1, "entrance"], [1, 9, 8, 1, "path"], [9, 7, 5, 5, "path"], [12, 9, 1, 1, "treasure"]]:
		for y in range(e[1], e[1] + e[3]):
			for x in range(e[0], e[0] + e[2]):
				g[y * W + x] = e[4]
	var walker := func(trait_: String, hp: float) -> Sim.Walker:
		var w := Sim.Walker.new()
		w.map = Sim.Grid.new({"rooms": g, "cols": 20, "rows": 20, "monsterCount": 4})
		w.input = {"monsterPower": 20.0, "monsterCount": 4, "rooms": g}
		w.shared = {"chestLeft": 2, "bossDown": false, "left": {}, "emptied": 0}
		w.like = Sim.TYPES.treasure
		w.trait_id = trait_
		w.nerve = Sim.NERVE[trait_]
		w.hp_max = 40
		w.hit_base = 40.0
		w.hp = hp
		w.pressure = 40
		w.cell = 9 * W + 9
		w.note_hit(12.0)
		return w
	var full: float = walker.call("usual", 40.0).risk()
	var half: float = walker.call("usual", 20.0).risk()
	check(full < half and half < 1, "体力が減るほど、危ないと感じる（%.2f → %.2f）" % [full, half])
	var u: Sim.Walker = walker.call("usual", 20.0)
	check(walker.call("coward", 20.0).patience(10.0, "", false) < u.patience(10.0, "", false) and u.patience(10.0, "", false) < walker.call("brave", 20.0).patience(10.0, "", false), "臆病はがまんが少なく、勇敢は多い")
	check(u.patience(10.0, "", true) > u.patience(10.0, "", false) and u.patience(10.0, "coins", false) < u.patience(10.0, "", false), "宝が見えると がまんが増え、宝を持つと「宝があるらしい」分だけ 減る")
	var scared: Sim.Walker = walker.call("usual", 20.0)
	check(scared.give_up(10.0, "") and scared.steps[0].event == "wary", "危なければ、自分で引き返す")
	var lured: Sim.Walker = walker.call("usual", 22.0)
	lured.known_chests = {9 * W + 12: true}
	var not_lured: Sim.Walker = walker.call("usual", 22.0)
	check(not_lured.give_up(10.0, "") and not lured.give_up(10.0, "") and lured.tempted, "同じ体力でも、宝が見えていれば つられて進む")
	check(not walker.call("usual", 40.0).give_up(10.0, ""), "元気なら進む")
	# 気分で見まちがえる（欲）：いい気分だと「まだ、いける」と進み、こわい気分だと元気なのに帰る
	var bold: Sim.Walker = walker.call("usual", 20.0)
	bold.feel(Sim.MOOD_LOOT)
	check(not bold.give_up(10.0, "") and bold.dared and bold.steps[0].event == "dare", "いい気分だと、同じ危なさでも進む")
	bold.mood = 0.0
	check(bold.give_up(10.0, "") and bold.steps[-1].event == "wary", "気分がさめると、引き返す")
	var shaken: Sim.Walker = walker.call("usual", 26.0)
	check(not shaken.give_up(10.0, ""), "ふつうの気分なら、まだ進む体力")
	shaken.feel(Sim.MOOD_TRAP)
	check(shaken.give_up(10.0, "") and shaken.doomed and shaken.steps[-1].event == "doom", "こわい目にあったあとだと、同じ体力で帰る")
	var low: Sim.Walker = walker.call("usual", 10.0)
	low.feel(Sim.MOOD_LOOT)
	check(not low.feels_pinch(), "いい気分だと、ピンチに気づかない")
	low.dared = true
	low.mood = 0.0
	check(low.feels_pinch() and low.steps[-1].event == "oops", "さめると、体力がないことに気づく")
	low = walker.call("usual", 10.0)
	low.input = low.input.duplicate()
	low.input["noMood"] = true
	low.feel(Sim.MOOD_LOOT)
	check(low.feels_pinch(), "noMood なら見まちがえない")
	# 店ぜんたい：入口に大勢だと すぐ引き返されて ヴィータが少ない。奥に置くとふえる
	var run := func(cells: Dictionary) -> Dictionary:
		var rooms := g.duplicate()
		for c in cells:
			rooms[c] = cells[c]
		var chest := {"coins": 60}
		var d := {"kind": "tower", "size": 1, "rooms": rooms, "entranceWide": true}
		return Sim.run({"rooms": rooms, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": 120, "level": 3, "monsterPower": 40.0, "monsterCount": 12, "bossPower": 0, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "risk", "dark": false, "mix": null})
	var front: Dictionary = run.call({9 * W + 2: "lair", 9 * W + 4: "lair"})
	var deep: Dictionary = run.call({8 * W + 12: "lair", 10 * W + 12: "lair"})
	check(int(front.wary) > 0 and int(front.sour) > int(deep.sour), "入口に大勢だと、楽しむ前に引き返す人が増える（%d人・奥なら%d人）" % [int(front.sour), int(deep.sour)])
	var gain := func(r: Dictionary) -> float: return Core.vitaFromSim(r).hurt + Core.vitaFromSim(r).kill
	check(gain.call(deep) > gain.call(front), "奥でむかえるほうが、ヴィータが集まる（%.0f・%.0f）" % [gain.call(front), gain.call(deep)])
	check(int(deep.greed) > 0 and int(deep.fooled) <= int(deep.greed) and Sim.sample(deep).any(func(w): return w.steps.any(func(st): return st[1] in ["dare", "tempt"])), "欲が出た人がいれば、巡回の見本に入る（%d人）" % int(deep.greed))
	for r in [front, deep]:
		for a in r.adventurers:
			if a.wary and a.outcome == "pinch" and a.calm:
				check(a.steps[int(a.turn)].event in ["wary", "doom"], "引き返した所に しるしが残る")
				break
		check(int(r.calm) <= int(r.counts.pinch) and int(r.sour) <= int(r.wary), "引き返した人の数のつじつま")
		check(Sim.valid_walk(JSON.parse_string(JSON.stringify(Sim.sample(r)))), "足取りは保存できる形（引き返す人）")
	check(Core.escapeDrops({"pinch": 4}, 6, 4) < Core.escapeDrops({"pinch": 4}, 6), "落ち着いて帰る人は、あわてた落とし物をしない")

# 目当て：好みごとに ほしい物がちがい、かなわないと満足しない。性格で動きがちがう
func wish_checks() -> void:
	const HC := preload("res://tools/home_compare.gd")
	var base := HC.build("fork", HC.PLANS["奥に巣2つ"])
	var run := func(g: Array, power: float) -> Array:
		var out: Array = []
		for k in 5:
			var chest := {"coins": 40}
			out.append_array(Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 60, "level": 4, "monsterPower": power, "monsterCount": 16, "bossPower": 5.0, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "wish%d" % k, "dark": false, "mix": null}).adventurers)
		return out
	var happy := func(list: Array, type: String) -> float:
		var l := list.filter(func(a): return a.type == type)
		return float(l.filter(func(a): return a.outcome == "satisfied").size()) / l.size()
	var usual: Array = run.call(base, 30.0)
	var no_chest: Array = run.call(base.map(func(p): return "path" if p == "treasure" else p), 30.0)
	var no_monster: Array = run.call(base, 0.0)
	check(happy.call(no_chest, "treasure") < happy.call(usual, "treasure") * 0.7, "宝がないと、宝探しは満足しない（%.2f → %.2f）" % [happy.call(usual, "treasure"), happy.call(no_chest, "treasure")])
	check(happy.call(no_monster, "fighter") < 0.2 and happy.call(usual, "fighter") > 0.4, "魔物がいないと、腕だめしは満足しない（%.2f → %.2f）" % [happy.call(usual, "fighter"), happy.call(no_monster, "fighter")])
	check(happy.call(no_monster, "explorer") > 0.7, "魔物がいなくても、探検ずきは見て回れば満足")
	var part := func(tr: String, f: Callable) -> float:
		var l := usual.filter(func(a): return a.trait == tr)
		return float(l.filter(f).size()) / l.size()
	var pinch := func(a): return a.outcome == "pinch"
	var boss := func(a): return a.steps.any(func(s): return s.get("opponent", "") == "boss")
	check(part.call("coward", pinch) > part.call("brave", pinch) + 0.1, "臆病な人は、勇敢な人より早く帰る（%.2f・%.2f）" % [part.call("coward", pinch), part.call("brave", pinch)])
	check(part.call("brave", boss) > part.call("usual", boss) + 0.05, "勇敢な人は、ボスにいどむ（%.2f・%.2f）" % [part.call("brave", boss), part.call("usual", boss)])
	check(G.wishMissed({"wishes": {"treasure": [10, 2], "fighter": [10, 1], "explorer": [2, 0]}}) == "fighter" and G.wishMissed({"wishes": {"treasure": [10, 8]}}) == "", "いちばん かなっていない目当てを知らせる")

# 仲間で行動するパーティ（ユーザー指示 2026-12-23）
func party_checks() -> void:
	var HC = load("res://tools/home_compare.gd")
	var go := func(more: Dictionary, put := {}) -> Dictionary:
		var g: Array = HC.build("snake", HC.PLANS["奥に巣2つ"])
		for c in put:
			g[c] = put[c]
		var chest := {"coins": 8, "potion": 4, "sword": 3}
		var inp := {"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 60, "level": 4, "monsterPower": 30.0, "monsterCount": 16, "bossPower": 5.0, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "team", "dark": false, "mix": null}
		inp.merge(more, true)
		return Sim.run(inp)
	var r: Dictionary = go.call({})
	check(int(r.parties) > 3 and int(r.covers) > 0 and int(r.healed) > 0, "パーティが来て、かばう・回復が起きる（%s組・%s回・%s回）" % [r.parties, r.covers, r.healed])
	for off in [{"solo": true}, {"citizen": true}, {"dark": true}]:
		check(int(go.call(off).parties) == 0, "パーティなし：%s" % [off])
	var same := true
	var home := true
	for p in int(r.parties):
		var team: Array = r.adventurers.filter(func(a): return a.party == p and not a.parted and a.outcome != "defeated")
		if team.size() != 3 or r.adventurers.any(func(a): return a.party == p and a.parted):
			continue
		var paths: Array = team.map(func(a):
			var out: Array = []
			for i in int(a.turn) + 1:
				if out.is_empty() or out[out.size() - 1] != a.steps[i].cell:
					out.append(a.steps[i].cell)
			return out)
		same = same and paths[0] == paths[1] and paths[1] == paths[2]
		home = home and team.any(func(a): return a.steps.any(func(st): return st.event in ["leadhome", "wary"]))
	check(same, "はぐれていない組は、3人とも同じ道を歩いて、同じ所から帰る")
	check(home, "組は、リーダーの一言で帰る")
	# 見本と保存
	var walk: Array = Sim.sample(r)
	var team3: Array = walk.filter(func(a): return a.has("party"))
	check(walk.size() == 8 and team3.size() == 3, "見本の8人に、1組が3人そろって入る（%d人）" % team3.size())
	check(Sim.valid_walk(JSON.parse_string(JSON.stringify(walk))), "組の入った足取りも保存できる形")
	var bad: Array = walk.duplicate(true)
	bad[0]["party"] = "x"
	check(not Sim.valid_walk(bad), "おかしな組の番号は、セーブの検証で落とす")
	# 巡回観察：いっしょに入り、同じマスに そろって着く
	var g: Array = HC.build("snake", HC.PLANS["奥に巣2つ"])
	var plan := PatrolCore.plan({"rooms": g, "roomCols": 20, "roomRows": 20, "roomWidth": 50, "walk": walk, "garrison": {"slime:lv1": 8}, "monsterTotal": 8, "monsterLoss": 4, "actual": {"visitors": 60}})
	var pt: Array = plan.adventurers.filter(func(a): return a.party >= 0)
	var sync := pt.size() == 3
	for k in 12:
		for j in [1, 2]:
			if sync and pt[j].visits.size() > k and pt[0].visits.size() > k and pt[j].visits[k].cell == pt[0].visits[k].cell:
				sync = absf(pt[j].visits[k].arrive - pt[0].visits[k].arrive - j * PatrolCore.PARTY_LAG) < 0.001
	check(sync, "巡回観察でも、仲間は足なみをそろえて歩く")
	var order_ok: bool = plan.adventurers.all(func(a):
		var t := -1.0
		for v in a.visits:
			if v.arrive < t - 0.001 or v.leave < v.arrive:
				return false
			t = v.leave
		return a.end >= t - 0.001)
	check(order_ok, "足なみをそろえても、時間の順はくずれない")
	# 入口からは、1人・1組ずつ間をあけて入る（人数が多いときは少しつめる）
	var comes := func(list: Array) -> Array:
		return list.filter(func(a): return a.slot == 0).map(func(a): return a.visits[0].arrive)
	var ins: Array = comes.call(plan.adventurers)
	check(ins.size() == 6 and range(1, 6).all(func(i): return ins[i] - ins[i - 1] >= PatrolCore.GAP - 0.01), "巡回では、1組ずつ間をあけて入ってくる（%s）" % [ins])
	var solo: Array = []
	for i in 12:
		var one: Dictionary = walk.filter(func(a): return not a.has("party"))[i % 5].duplicate(true)
		solo.append(one)
	var many: Array = comes.call(PatrolCore.plan({"rooms": g, "roomCols": 20, "roomRows": 20, "roomWidth": 50, "walk": solo, "garrison": {}, "monsterTotal": 0, "monsterLoss": 0, "actual": {"visitors": 60}}).adventurers)
	check(many.size() == 12 and many[11] <= PatrolCore.GAP_ALL + 0.01, "人数が多いときは、最後の人を待たせすぎない（%s）" % [many[-1]])
	# 魔法陣は1人だけをとばし、組を分ける
	var path_cells: Array = []
	for a in r.adventurers:
		if a.steps.size() > 8 and path_cells.is_empty():
			path_cells = [a.steps[3].cell, a.steps[8].cell]
	var w: Dictionary = go.call({}, {path_cells[0]: "warp", path_cells[1]: "warp"})
	check(int(w.parted) > 0 and w.adventurers.any(func(a): return a.parted and a.steps.any(func(st): return st.event == "alone")), "転移の魔法陣が、組を分ける（%s人）" % w.parted)
	var h: Dictionary = go.call({}, {path_cells[1]: "pit"})
	check(h.adventurers.any(func(a): return a.steps.any(func(st): return st.event == "rejoin")), "落とし穴ではぐれた人は、仲間を探して合流する")
	# 広い所では力を合わせやすい・リーダーは いちばん Lvが高い人
	var ws: Array = [Sim.Walker.new(), Sim.Walker.new(), Sim.Walker.new()]
	for i in 3:
		ws[i].level = [2, 5, 3][i]
		ws[i].number = i
	Sim.Walker.team_up(ws)
	check(ws[0].level == 5 and ws[0].mates.size() == 3, "いちばん Lvの高い人がリーダーになる")
	for x in ws:
		x.mates = []
		x.lead = null

# 育つ常連（ユーザー指示 2026-12-24）：歩き方・育つ・あきる・はなれる・倒れる・なかま入り
func patron_checks() -> void:
	var g: Array = Core.emptyRooms(2)
	for x in range(0, 12):
		g[5 * W + x] = "path"
	for y in range(3, 8):
		for x in range(6, 12):
			g[y * W + x] = "path"
			g[y * W + x + Core.GRID_CELLS] = "path"
	g[5 * W + 0] = "entrance"
	g[5 * W + 10] = "stairs"
	g[5 * W + 10 + Core.GRID_CELLS] = "landing"
	g[3 * W + 6] = "treasure"
	g[3 * W + 6 + Core.GRID_CELLS] = "treasure"
	var d := {"id": "dungeon-1", "kind": "cave", "size": 3, "rooms": g, "entranceWide": false, "patrons": [], "patronMap": {}, "patronNews": [], "operatingMonths": 1}
	var go := func(patrons: Array) -> Dictionary:
		return Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": 12, "level": 3, "monsterPower": 0.0, "monsterCount": 0, "bossPower": 0.0, "chest": {"coins": 20}, "items": Core.chestItems, "trapRate": {"trap": 1.0, "pit": 1.0}, "seed": "patron", "dark": false, "patrons": patrons})
	var jack := {"name": "ジャック", "type": "fighter", "job": "warrior", "trait": "usual", "level": 9, "visits": 3, "deep": 0, "tired": 0, "cold": 0}
	var plain: Dictionary = go.call([])
	check(plain.adventurers.all(func(a): return not a.has("patron")), "常連がいない店の結果には、常連の印がない")
	var r: Dictionary = go.call([jack])
	var a: Dictionary = r.adventurers[0]
	check(a.get("patron") == "ジャック" and a.level == 9 and a.type == "fighter" and a.job == "warrior" and a.regular and r.visitors == 12, "常連は、いつもの職業とLvで、来る人数の中に入って来る")
	check(a.steps.any(func(st): return int(st.cell) >= Core.GRID_CELLS), "常連は、次の階へ下りに行く")
	var tired: Dictionary = jack.duplicate()
	tired.tired = 6
	check(int(go.call([tired]).adventurers[0].goal) == int(a.goal) + (6 - Sim.PATRON_FREE) * Sim.PATRON_TIRED, "同じ作りが続くと、満足しにくくなる")
	var walk: Array = Sim.sample(r)
	check(walk.any(func(w): return w.get("patron", "") == "ジャック") and Sim.valid_walk(walk), "常連は、巡回の見本にかならず入る")
	walk[0]["patron"] = 3
	check(not Sim.valid_walk(walk), "おかしな常連の名前は落とす")
	# 月のあと：帰り方だけを変えて、育ち方を見る
	var s := {"seed": 5, "turn": 9, "dungeons": [d]}
	var month := func(p: Dictionary, outcome: String, low: float, cell: int, rescued := false) -> Array:
		d.patrons = [p.duplicate()]
		return Core.patronMonth(s, d, {"adventurers": [{"patron": p.name, "outcome": outcome, "low": low, "hpMax": 100, "rescued": rescued, "steps": [{"cell": cell}]}]})
	d.patronMap = Core.patronLook(g)
	check(d.patronMap.size() == 2, "見なれた作りは、宝箱やしかけの場所（床や階段は数えない）")
	month.call(jack, "satisfied", 60.0, 5)
	check(d.patrons[0].level == 10 and d.patrons[0].visits == 4 and d.patrons[0].tired == 1, "手ごたえのある月は、Lvが上がる")
	month.call(jack, "satisfied", 100.0, 5)
	check(d.patrons[0].level == 9 and d.patrons[0].tired == 1, "手ごたえがないと、Lvは上がらない")
	var news: Array = month.call(tired, "satisfied", 100.0, Core.GRID_CELLS + 5)
	check(d.patrons[0].level == 10 and d.patrons[0].deep == 1 and d.patrons[0].tired == 0 and news[0].contains("地下2階"), "初めての階へ行くと、Lvが上がって、あきが消える（%s）" % [news])
	month.call(jack, "bored", 100.0, 5)
	check(d.patrons.size() == 1 and d.patrons[0].cold == 1 and Core.patronMood(d, d.patrons[0]).tone == "bad" and Core.patronNeed(d) == 3, "楽しめない月が1回なら、まだ来る")
	month.call(d.patrons[0], "stressed", 100.0, 5)
	check(d.patrons.is_empty(), "楽しめない月が2回続くと、もう来ない")
	month.call(jack, "defeated", 0.0, 5, true)
	check(d.patrons.size() == 1 and d.patrons[0].level == 9, "仲間に助けられた常連は、また来る")
	news = month.call(jack, "defeated", 0.0, 5)
	check(d.patrons.is_empty() and news[0].contains("もう来ない"), "倒れた常連は、もう来ない")
	# 置き場所を3か所変えると、新しく感じる
	d.patrons = [tired]
	check(Core.patronInput(d)[0].tired == 6, "同じ作りのままなら、あきたまま")
	g[4 * W + 8] = "trap"
	g[6 * W + 8] = "lair"
	check(Core.patronInput(d)[0].tired == 6 and Core.patronNeed(d) == 1, "2か所だけでは、まだ足りない")
	g[6 * W + 9] = "spring"
	check(Core.patronInput(d)[0].tired == 0 and Core.patronNeed(d) == 0, "3か所変えると、あきが消える")
	# なかま入り：初心者の時期のあと、満足した中でLvのいちばん高い人
	d.patrons = []
	Core.patronMonth(s, d, r)
	check(d.patrons.is_empty(), "開店したばかりの店には、まだ常連がつかない")
	d.operatingMonths = 6
	var joined := false
	for m in range(5, 30):
		s.turn = m
		Core.patronMonth(s, d, {"adventurers": plain.adventurers})
		joined = joined or d.patrons.size() > 0
		check(d.patrons.size() <= Sim.PATRON_MAX, "常連は3人まで")
	check(d.patrons.size() == Sim.PATRON_MAX and Core.validPatrons(d), "満足した人が、常連になる")
	check(d.patrons[0].name != d.patrons[1].name and d.patrons[1].name != d.patrons[2].name, "常連の名前は、かさならない")

# うわさと常連（ユーザー指示 2026-12-24）
func rumor_checks() -> void:
	var g: Array = Core.emptyRooms()
	g[5 * W + 0] = "entrance"
	for x in range(1, 14):
		g[5 * W + x] = "path"
	g[5 * W + 4] = "trap"
	g[5 * W + 9] = "backtrap"
	g[5 * W + 13] = "treasure"
	var go := func(rooms: Array, more: Dictionary) -> Dictionary:
		var chest := {"coins": 20}
		var inp := {"rooms": rooms, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": rooms, "entranceWide": false}), "visitors": 90, "level": 3, "monsterPower": 0.0, "monsterCount": 0, "bossPower": 0.0, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "rumor", "dark": false, "mix": null}
		inp.merge(more, true)
		return Sim.run(inp)
	var hits := func(r: Dictionary, ev: String) -> int:
		return r.adventurers.filter(func(a): return a.steps.any(func(st): return st.event == ev)).size()
	var t := str(5 * W + 4)
	var b := str(5 * W + 9)
	var fresh: Dictionary = go.call(g, {})
	check(int(fresh.knew) == 0 and int(fresh.duped) == 0 and int(fresh.regulars) == 0, "うわさがなければ、だれも知らない")
	check(int(fresh.told.get(int(t), 0)) > 0 and int(fresh.told.get(int(b), 0)) > 0 and int(fresh.told.get(5 * W + 13, 0)) > 0, "生きて帰った人が、ワナと宝の場所を話す")
	var all := {t: ["trap", 100], b: ["backtrap", 100]}
	var known: Dictionary = go.call(g, {"rumors": all, "regulars": 1.0})
	check(int(known.regulars) == 90 and hits.call(known, "trap") == 0 and hits.call(known, "hometrap") == 0 and hits.call(known, "knew:trap") > 60, "うわさを知りつくした常連は、ワナにかからない")
	var some: Dictionary = go.call(g, {"rumors": all, "regulars": 0.0})
	check(hits.call(some, "trap") > 0 and hits.call(some, "trap") < hits.call(fresh, "trap"), "初めての人は、一部だけが知っている（%d → %d）" % [hits.call(fresh, "trap"), hits.call(some, "trap")])
	var moved: Array = g.duplicate()
	moved[5 * W + 4] = "path"
	moved[5 * W + 6] = "trap"
	var plain: Dictionary = go.call(moved, {})
	var fooled: Dictionary = go.call(moved, {"rumors": all, "regulars": 1.0})
	check(int(fooled.duped) > 0 and hits.call(fooled, "spot:trap") < hits.call(plain, "spot:trap"), "ワナを動かすと、うわさを信じた人は見ぬきにくい（見ぬいた人 %d → %d）" % [hits.call(plain, "spot:trap"), hits.call(fooled, "spot:trap")])
	check(int(go.call(g, {"rumors": all, "regulars": 1.0, "citizen": true}).knew) == 0, "シミュレーションの市民は、うわさを知らない")
	# うわさの広まりと、うすれ方
	var r1 := Sim.spreadRumor({}, g, fresh.told)
	check(r1.has(t) and r1[t][0] == "trap" and int(r1[t][1]) <= Sim.RUMOR_STEP and Sim.validRumors(r1), "ひと月に広まるのは上限まで")
	var r2 := Sim.spreadRumor(r1, g, fresh.told)
	check(int(r2[t][1]) > int(r1[t][1]), "同じ場所のままだと、もっと広まる")
	check(int(Sim.spreadRumor(r2, moved, {})[t][1]) == int(r2[t][1]) - Sim.RUMOR_OLD, "動かすと、古いうわさは うすれていく")
	check(int(Sim.spreadRumor(r2, g, {})[t][1]) == int(r2[t][1]) - Sim.RUMOR_FADE, "だれも見なければ、少しずつ忘れられる")
	check(not Sim.validRumors({"5": ["trap", 0]}) and not Sim.validRumors({"x": ["trap", 5]}) and not Sim.validRumors({"5": ["path", 5]}) and not Sim.validRumors({"5": ["trap", 101]}) and not Sim.validRumors(null), "おかしな うわさは、検証で落とす")
	var walk: Array = Sim.sample(known)
	check(walk.all(func(a): return a.get("regular", false)) and Sim.valid_walk(JSON.parse_string(JSON.stringify(walk))), "見本に常連の印が入り、保存できる形")
	var bad: Array = walk.duplicate(true)
	bad[0].regular = 1
	check(not Sim.valid_walk(bad), "おかしな常連の印は落とす")
	# 経営の側：知られた しかけの数と、次の一手
	var d := {"rooms": moved, "rumors": all, "last": {"visitors": 10, "satisfied": 5}}
	var rs := G.rumorState(d)
	check(rs.all == 2 and rs.known == [int(b)] and rs.old == 1, "知られたしかけと、古いうわさを数える")
	check(is_equal_approx(G.regularShare(d), 0.25) and G.regularShare({"last": {"visitors": 0}}) == 0.0, "常連は、先月 満足した人の割合の半分")

# 帰り道と迷子：入口の部屋（下）と奥の部屋（上）を、近い道（左）と遠い道（右）でつなぐ
func lost_checks() -> void:
	var g: Array = Core.emptyRooms()
	for y0 in [3, 12]:
		for k in 9:
			g[(y0 + k / 3) * W + 5 + k % 3] = "path"
	g[14 * W + 6] = "entrance"
	for y in range(6, 12):
		g[y * W + 5] = "path"  # 近い道
	for x in range(8, 12):
		g[4 * W + x] = "path"
		g[13 * W + x] = "path"
	for y in range(5, 13):
		g[y * W + 11] = "path"  # 遠い道
	g[3 * W + 6] = "treasure"
	var input := func(rooms: Array, more := {}) -> Dictionary:
		var inp := {"rooms": rooms, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": rooms, "entranceWide": false}), "visitors": 400, "level": 3, "monsterPower": 0.0, "monsterCount": 0, "bossPower": 0.0, "chest": {"coins": 400}, "items": Core.chestItemsFor({"coins": 1}), "forge": {}, "seed": "lost", "dark": false, "mix": null}
		inp.merge(more, true)
		return inp
	# 1人だけ作って、おぼえている道を決めて帰らせる
	var home := func(regular: bool, num: int) -> Dictionary:
		var inp: Dictionary = input.call(g)
		var map := Sim.Grid.new(inp)
		map.find_ways(inp.comfort.easy)
		var w := Sim.Walker.new()
		w.map = map
		w.input = inp
		w.rng = Sim.Rng.new(5)
		w.job_seed = 5
		w.shared = {"homes": {}, "lostAt": {}, "knew": 0}
		w.setup(num)
		w.regular = regular
		w.memo = {}
		w.cell = 4 * W + 7
		for x in range(7, 12):
			w.visited[4 * W + x] = true
			w.visited[13 * W + x] = true
		for y in range(5, 13):
			w.visited[y * W + 11] = true
		w.visited[13 * W + 6] = true
		return w.plan_home()
	var plain := []
	for k in 40:
		plain.append(home.call(false, k))
	var straight: Array = plain.filter(func(h): return h.wrong.is_empty())
	check(straight.size() > 20 and straight.all(func(h): return h.path.has(8 * W + 11) and not h.path.has(8 * W + 5)), "歩いた道だけで帰る（知らない近道は使わない。迷わなかった %d人）" % straight.size())
	check(plain.any(func(h): return h.wrong.size() > 0), "分かれ道で、ちがう道へ入る人がいる")
	check(home.call(true, 3).path.has(8 * W + 5), "常連は、近道を知っている")
	check(plain.all(func(h): return h.path[h.path.size() - 1] == 14 * W + 6), "迷っても、最後は出口に着く")
	var linked := func(a: Dictionary) -> bool:
		var line: Array = [a.steps[a.turn].cell] + a.steps.slice(int(a.turn) + 1).map(func(st): return st.cell) + a.back
		for k in line.size() - 1:
			var d := absi(line[k] % W - line[k + 1] % W) + absi(line[k] / W - line[k + 1] / W)
			if d > 1:
				return false
		return line[line.size() - 1] == 14 * W + 6
	var r: Dictionary = Sim.run(input.call(g))
	check(int(r.lost) > 0 and r.lostAt.size() > 0 and r.adventurers.all(linked), "帰り道は1マスずつつながっている（迷った %d人）" % int(r.lost))
	check(r.adventurers.filter(func(a): return a.lost > 0).all(func(a): return a.steps.filter(func(st): return st.event == "lost").size() == a.lost and a.lost <= Sim.LOST_TIMES), "迷った回数だけ「あれ、こっちだっけ？」が残る")
	var by := func(res: Dictionary, f: Callable) -> float:
		var grp: Array = res.adventurers.filter(f)
		return float(grp.filter(func(a): return a.lost > 0).size()) / maxf(1, grp.size())
	var many: Dictionary = Sim.run(input.call(g, {"visitors": 2400, "chest": {"coins": 2400}, "solo": true}))
	check(by.call(many, func(a): return a.type == "explorer") < by.call(many, func(a): return a.type != "explorer") * 0.7, "探検ずきは迷いにくい（%d%%・ほか%d%%）" % [roundi(by.call(many, func(a): return a.type == "explorer") * 100), roundi(by.call(many, func(a): return a.type != "explorer") * 100)])
	var regs: Dictionary = Sim.run(input.call(g, {"visitors": 2400, "chest": {"coins": 2400}, "solo": true, "regulars": 1.0}))
	check(int(regs.lost) * 2 < int(many.lost), "常連は迷いにくい（%d人・初めて%d人）" % [int(regs.lost), int(many.lost)])
	var lit: Array = g.duplicate()
	lit[3 * W + 5] = "torch"
	lit[3 * W + 7] = "torch"
	var post: Array = g.duplicate()
	post[5 * W + 6] = "sign"
	var bright: Dictionary = Sim.run(input.call(lit, {"visitors": 2400, "chest": {"coins": 2400}, "solo": true}))
	var signed: Dictionary = Sim.run(input.call(post, {"visitors": 2400, "chest": {"coins": 2400}, "solo": true}))
	check(int(bright.lost) < int(many.lost) and int(signed.lost) < int(many.lost), "たいまつ・看板のそばでは迷いにくい（何もなし%d・たいまつ%d・看板%d）" % [int(many.lost), int(bright.lost), int(signed.lost)])
	check(int(Sim.run(input.call(g, {"noLost": true})).lost) == 0 and int(Sim.run(input.call(g, {"dark": true})).lost) == 0, "前の歩き方・まっ暗なときは、迷わない")
	for p in range(0, r.adventurers.size()):
		var a: Dictionary = r.adventurers[p]
		if a.party >= 0 and not a.parted and p + 1 < r.adventurers.size() and r.adventurers[p + 1].party == a.party and not r.adventurers[p + 1].parted and a.at == r.adventurers[p + 1].at and a.lost != r.adventurers[p + 1].lost:
			check(false, "仲間は、いっしょに迷う（%d番）" % p)
			break
	check(Sim.valid_walk(Sim.sample(r)), "迷ったできごとも、残す足取りの検証を通る")

# 分かれ道：入口の部屋から左右に1マス幅の道。左の部屋と右の部屋に置く物で、だれがどちらへ行くか
func way_checks() -> void:
	var base: Array = Core.emptyRooms()
	base[13 * W + 10] = "entrance"
	for x0 in [2, 9, 16]:
		for k in 9:
			base[(10 + k / 3) * W + x0 + k % 3] = "path"
	for x in [5, 6, 7, 8, 12, 13, 14, 15]:
		base[11 * W + x] = "path"
	var left := "%d-%d" % [11 * W + 9, 11 * W + 8]
	var right := "%d-%d" % [11 * W + 11, 11 * W + 12]
	var go := func(put: Dictionary, more := {}) -> Dictionary:
		var g: Array = base.duplicate()
		for c in put:
			g[c] = put[c]
		var chest := {"coins": 40}
		var inp := {"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 240, "level": 3, "monsterPower": 12.0, "monsterCount": 6, "bossPower": 0.0, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "way", "dark": false, "mix": null}
		inp.merge(more, true)
		return Sim.run(inp)
	var share := func(r: Dictionary, key: String, type := "") -> float:
		var n := 0.0
		var all := 0.0
		for t in r.forks.get(key, {}):
			if type == "" or t == type:
				n += r.forks[key][t][0]
				all += r.forks[key][t][1]
		return n / maxf(1, all)
	var L := 11 * W + 3
	var R := 11 * W + 17
	var same: Dictionary = go.call({L: "treasure", R: "treasure"})
	check(same.forks.has(left) and same.forks.has(right) and absf(share.call(same, left) - 0.5) < 0.1 and same.wayWhy.is_empty(), "同じ見た目の2本の道は、半分ずつ（左%d%%）" % roundi(share.call(same, left) * 100))
	var split: Dictionary = go.call({L: "treasure", R: "lair"})
	var many: Dictionary = go.call({L: "treasure", R: "lair"}, {"visitors": 2400})  # 240人だと腕だめしが60人ほどしかいず、±6%ゆれる
	check(share.call(many, left, "treasure") > 0.8 and share.call(many, right, "fighter") > 0.55, "宝探しは宝が見える道へ（%d%%）、腕だめしは魔物の道へ（%d%%）" % [roundi(share.call(many, left, "treasure") * 100), roundi(share.call(many, right, "fighter") * 100)])
	check(int(split.wayWhy.get("loot", 0)) > 0 and int(split.wayWhy.get("fight", 0)) > 0 and int(split.wayWhy.get("safe", 0)) > 0, "選んだわけが分かる（%s）" % [split.wayWhy])
	check(split.adventurers.any(func(a): return a.steps.any(func(st): return st.event == "waygood")), "見こみどおりの物が見つかると喜ぶ")
	check(Sim.valid_walk(Sim.sample(split)), "分かれ道のできごとも、残す足取りの検証を通る")
	var light: Dictionary = go.call({L: "treasure", R: "treasure", 11 * W + 6: "torch"})
	check(share.call(light, left) > 0.55, "明るい道がえらばれやすい（%d%%）" % roundi(share.call(light, left) * 100))
	var trap: Dictionary = {L: "treasure", R: "treasure", 11 * W + 6: "trap"}
	var told: Dictionary = go.call(trap, {"rumors": {str(11 * W + 6): ["trap", 100]}, "regulars": 1.0})
	check(absf(share.call(go.call(trap), left) - 0.5) < 0.1 and share.call(told, left) < 0.35, "知らないワナは 道選びに出ない。うわさで知っていると さける（%d%%）" % roundi(share.call(told, left) * 100))
	var hidden: Dictionary = go.call({L: "treasure", R: "treasure", 11 * W + 3 + W: "ambush"})
	check(absf(share.call(hidden, left) - 0.5) < 0.1, "伏兵の巣は見えないので、道選びに出ない")
	check(go.call({L: "treasure", R: "lair"}, {"dark": true}).forks.is_empty() and go.call({L: "treasure", R: "lair"}, {"noWays": true}).forks.is_empty(), "まっ暗なときは、のぞいて選べない")
	var one: Array = base.duplicate()
	for x in [12, 13, 14, 15]:
		one[11 * W + x] = ""
	one[L] = "treasure"
	var single: Dictionary = go.call({}, {"rooms": one, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": one, "entranceWide": false})})
	check(single.forks.is_empty(), "道が1本なら、分かれ道にならない")
	check(Core.wayText({"loot": 3, "fight": 9, "light": 5}) == "魔物のいる道を9回・明るい道を5回" and Core.wayText({}) == "", "えらばれた道を多い順に書く")
