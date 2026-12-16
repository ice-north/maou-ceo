extends SceneTree
# レート・相場のグラフとニュースのたしかめ（写真は引数にフォルダーを渡したときだけ）。セーブは MemoryStorage。
# 使い方：godot --headless --path godot --script res://tests/ui_test_charts.gd
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const RateChart = preload("res://scripts/ui/rate_chart.gd")

var failures := 0
var passed := 0
var out := ""

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
		printerr("ちがう：" + what)

func find_named(node: Node, name: String) -> Node:
	for c in node.get_children():
		if String(c.name) == name:
			return c
		var f := find_named(c, name)
		if f != null:
			return f
	return null

func charts_in(node: Node, acc: Array = []) -> Array:
	for c in node.get_children():
		if c.get_script() == RateChart:
			acc.append(c)
		charts_in(c, acc)
	return acc

func buttons_in(node: Node, acc: Array = []) -> Array:
	for c in node.get_children():
		if c is Button:
			acc.append(c)
		buttons_in(c, acc)
	return acc

func close_talks(game) -> void:
	for n in 30:
		if game.talk_view == null:
			return
		game.talk_view.closed.emit()
		await process_frame

func shot(name: String) -> void:
	if out == "":
		return
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		out = args[0]
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app._on_slot(1)
	var game = app.screen
	await close_talks(game)
	var s: Dictionary = G.state

	# グラフの部品だけ
	var c = RateChart.make([10.0, 12.0, 9.0], 10.0, 11.0)
	var pts: Dictionary = c.chartPoints()
	check(pts.points.size() == 4, "来月の見通しがあると、点が1つふえる")
	check(pts.points[1].y < pts.points[0].y and pts.points[2].y > pts.points[0].y, "高いねだんほど上に出る")
	check(is_equal_approx(pts.baseY, pts.points[0].y), "いつものねだんの点線は、同じねだんの点と同じ高さ")
	check(RateChart.rateLevel([10.0, 10.5], 10.0)[0] == "high" and RateChart.rateLevel([9.5], 10.0)[0] == "low" and RateChart.rateLevel([10.2], 10.0)[0] == "usual", "いつもより高い・安い・いつもくらいを分ける")
	c.free()

	# 建てる
	game._on_guide()
	game._arm_build()
	var city: Dictionary = s.map.cities[0]
	for r in range(40, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if not s.dungeons.size() and G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game._on_build_point(p)
	check(s.dungeons.size() == 1, "ダンジョンを建てられる")
	await close_talks(game)
	var d: Dictionary = s.dungeons[0]

	# 相場が始まる前：店の詳細には、いつ始まるかの一言だけ
	s.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await close_talks(game)
	check(find_named(game.detail, "marketNote") != null and find_named(game.detail, "marketBoard") == null, "相場が始まる前は、始まる月の一言だけが出る")

	# 魔物のニュースがある月をさがして、その月にする
	var kinds: int = G.marketKinds()
	var news_month := 0
	for m in range(Core.MONSTER_MARKET_FROM, 60):
		if Core.monsterNews(s.seed, m, kinds) != null and Core.monsterNews(s.seed, m + 1, kinds) != null:
			news_month = m
			break
	check(news_month > 0, "魔物のニュースが2か月つづく月がある")
	s.turn = news_month
	game.refresh(false)
	await close_talks(game)
	var board := find_named(game.detail, "marketBoard")
	check(board != null and charts_in(board).size() == kinds, "相場が始まると、買える種類の数だけグラフが出る")
	if board != null:
		var ch: Array = charts_in(board)
		check(ch[0].buying and ch[0].ahead == null and ch[0].values.size() == mini(RateChart.RATE_MONTHS, s.turn), "担当がいないと来月の見通しはなく、この8か月ぶんの線")
		var cost := G.monsterCost("%s:lv1" % G.MONSTERS[0].id)
		check(is_equal_approx(ch[0].values[-1], Core.monsterMarket(s.seed, s.turn, G.MONSTERS[0].id, kinds) * cost) and is_equal_approx(ch[0].base, cost), "いまの点は今月の相場、点線は いつものねだん")
	check(find_named(game.detail, "monsterNewsNow") != null, "ニュースのある月は、魔物のニュースが出る")
	check(find_named(game.detail, "monsterNewsNext") == null, "担当がいないと、来月のニュースは出ない")
	var marked := 0
	for b in buttons_in(game.detail):
		if b.text.contains("１匹") and (b.text.contains("▲高い") or b.text.contains("▼安い") or b.text.contains("ふつう")):
			marked += 1
	check(marked == G.monsterRanks().size(), "魔物の札に、高い・安い・ふつうのしるしが出る")
	await shot("charts_01_detail")

	# 魔物管理部に担当を置くと、来月の見通しが出る
	s.depts.monster = s.people[0].id
	game.refresh(false)
	await close_talks(game)
	board = find_named(game.detail, "marketBoard")
	check(board != null and charts_in(board)[0].ahead != null, "魔物管理部の担当がいると、来月の見通し（白い丸）が出る")
	check(find_named(game.detail, "monsterNewsNext") != null, "担当がいると、来月のニュースも出る")
	if out != "" and game.detail_scroll != null:
		for i in 3:
			await process_frame
		game.detail_scroll.scroll_vertical = 620
	await shot("charts_02_detail_head")
	s.depts.monster = null
	s.selected = null

	# 両替所：品質ごとのグラフとニュース
	if not s.talksSeen.has("merchant"):
		s.talksSeen.append("merchant")
	var soul_month := 0
	for m in range(Core.SOUL_NEWS_FROM, 60):
		if Core.soulNews(s.seed, m) != null and Core.soulNews(s.seed, m - 1) != null:
			soul_month = m
			break
	check(soul_month > 0, "魂のニュースが2か月つづく月がある")
	s.turn = soul_month
	for lot in s.soulLots:
		lot.count = 3
	game._open_modal("market")
	game.refresh(false)
	await close_talks(game)
	check(game.modal != null, "両替所が開く")
	if game.modal != null:
		var sb := find_named(game.modal, "soulRateBoard")
		check(sb != null and charts_in(sb).size() == s.soulLots.size(), "両替所に、魂の品質ごとのグラフが出る")
		if sb != null:
			var sc: Array = charts_in(sb)
			check(not sc[0].buying and is_equal_approx(sc[0].values[-1], G.soulPrice(s.soulLots[0])) and is_equal_approx(sc[0].base, Core.soulType(s.soulLots[0].id).base), "魂のグラフのいまの点は今月のレート、点線は いつものねだん")
		check(find_named(game.modal, "soulNewsNow") != null and find_named(game.modal, "soulNewsPrev") != null, "ニュースのある月は、今月のニュースと先月のなごりが出る")
		await shot("charts_03_market")
	game._close_modal()

	# 月末のけっか：両替所を知っていればニュースが出る
	game._open_modal("report")
	game.refresh(false)
	await close_talks(game)
	check(game.modal != null and find_named(game.modal, "soulNewsNow") != null, "月のけっかにも、魂のニュースが出る")
	await shot("charts_04_report")
	game._close_modal()
	s.talksSeen.erase("merchant")
	game._open_modal("report")
	game.refresh(false)
	await close_talks(game)
	check(game.modal != null and find_named(game.modal, "soulNewsNow") == null, "両替商に会う前は、ニュースを出さない")

	if failures:
		printerr("グラフとニュースのたしかめ：%d件ちがいました（通った %d）" % [failures, passed])
	else:
		print("グラフとニュースのたしかめ：すべて通りました（%d）" % passed)
	quit(1 if failures else 0)
