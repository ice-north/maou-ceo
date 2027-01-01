extends "res://scripts/ui/dialog_view.gd"
# 仕入れ（ユーザー指示 2026-12-23：魔物を買う・宝を買うのコマンドがわかりにくい）。
# 左で種類をえらび、右で数を決めて、大きなボタンを1回押すだけ。魔物は「買う」と「置く」を分けず、
# 手持ちを先に使い、足りないぶんだけ買って店に置く（G.stockMonsters）。宝は素材で作って宝箱に入れる（G.placeTreasure）。

signal go(where: String)  # "resources"＝素材のお店、"opened"＝公開した

const RateChart = preload("res://scripts/ui/rate_chart.gd")
const Story = preload("res://scripts/story/story.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")
const LEFT_W := 800.0
const SIDE := Rect2(832, 0, 408, SHEET_H)

var dungeon_id := ""
var monster := ""
var mq := 0  # 0＝まだ決めていない（はじめの数を入れる）
var item := "coins"
var tq := 0
var charts := false
var buy_btn: Button
var talk: Control  # はじめて開いたページの、ミルカの説明（ユーザー指示 2026-12-29）
const TALKS := {"monster": "stockMonster", "chest": "stockChest"}
# ミルカが払うものの話をしているあいだ、上の帯のその箱を赤く囲む（ユーザー指示 2027-01-01）
const POINTS := {"monster": "魔貨", "chest": "素材"}
var chip_at := Callable()  # 箱の名前 → 画面の中の場所（game_screen._status_chip）
var mark: Panel

func _init() -> void:
	sheet = true
	title_icon = UI.ICON_COMMANDS.stock

func command() -> String:
	return "stock"

func d() -> Dictionary:
	var x = Core.find_dungeon(G.state, dungeon_id)
	return x if x is Dictionary else G.state.dungeons[0]

func setup(id = null, page := "") -> void:
	if id != null and Core.find_dungeon(G.state, id) != null:
		dungeon_id = id
	else:
		dungeon_id = G.state.dungeons[0].id
		for x in G.state.dungeons:  # 足りない物がある店から
			if not G.totalGarrison(x) or not Core.chestGoods(x):
				dungeon_id = x.id
				break
	tab = page if page != "" else ("chest" if G.totalGarrison(d()) and not Core.chestGoods(d()) else "monster")

# 案内から来たとき：すすめた宝を えらんでおく
func choose(id: String, n := 0) -> void:
	item = id
	tq = n
	rebuild()

func before_build() -> void:
	title = "仕入れ"
	tabs = [["monster", "魔物　%d / %d匹" % [G.totalGarrison(d()), G.dungeonCapacity(d())]], ["chest", "宝箱　%s個" % Core.js_str(Core.chestCount(d()))]]

func build_sheet(area: Control) -> bool:
	var top := 0.0
	# 店が2つ以上あるとき：どの店に入れるかを、上のボタンでえらぶ
	var n: int = G.state.dungeons.size()
	if n > 1:
		var w := minf(200.0, (LEFT_W - 6.0 * (n - 1)) / n)
		for i in n:
			var x: Dictionary = G.state.dungeons[i]
			var b := UI.button(area, x.name, Rect2(i * (w + 6), 0, w, 38), func(): dungeon_id = x.id; mq = 0; tq = 0; _scroll = null; rebuild(), 15)
			b.toggle_mode = true
			b.button_pressed = x == d()
			b.clip_text = true
		top = 48.0
	var box := scroller(area, Rect2(0, top, LEFT_W + 6, SHEET_H - top), 8)
	var side := UI.panel(area, SIDE, UI.box(Color("#241a35"), UI.DIM_LINE, 1, 8))
	if tab == "chest":
		_chest(box, side)
	else:
		_monsters(box, side)
	_next_step(side)
	_explain.call_deferred()
	return true

# ページをはじめて開いたとき、買い方・置き方を ひととおり話す（1つのページにつき 1回だけ）
func _explain() -> void:
	var id: String = TALKS[tab]
	if talk != null or not is_inside_tree() or not G.state.introSeen or G.state.talksSeen.has(id):
		return
	talk = Control.new()
	talk.size = Vector2(1280, 720)
	talk.z_index = 40
	talk.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(talk)
	talk.global_position = Vector2.ZERO
	var v := TalkView.new()
	v.state = G.state
	v.scene = false  # 仕入れの画面を見せたまま話す
	v.lines = Story.talkLines({"id": id}, G.state)
	mark = UI.panel(talk, Rect2(), UI.box(Color(0, 0, 0, 0), Color("#ff4a3d"), 4, 8))
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.visible = false
	v.turned.connect(_point.bind(POINTS[tab]))
	v.closed.connect(func():
		Story.finishTalk(G.state, {"id": id, "kind": "op"})
		talk.queue_free()
		talk = null)
	talk.add_child(v)
	talk.move_child(v, 0)  # 囲みは、会話より上

func _point(line: Dictionary, what: String) -> void:
	var r: Rect2 = chip_at.call(what) if chip_at.is_valid() and str(line.text).contains(what) else Rect2()
	mark.visible = r.has_area()
	mark.position = r.position - Vector2(4, 4)
	mark.size = r.size + Vector2(8, 8)

# ===== 魔物 =====
func _monsters(box: VBoxContainer, side: Control) -> void:
	var s: Dictionary = G.state
	var keys := G.monsterRanks()
	if not keys.has(monster):
		monster = keys[0]
	text(box, "[color=#f3dca0][b]１ 魔物を選ぶ[/b][/color]　[color=#b9aacd]ダンジョンで冒険者と戦う。倒されると減るので、買いたす[/color]", 15, LEFT_W)
	_defence(box)
	var guest := _guest()
	_fit_line(box, guest)
	var marked: bool = s.turn >= Core.MONSTER_MARKET_FROM
	var grid := _grid(box)
	for key in keys:
		var id: String = G.parseMonsterKey(key).monster.id
		var mark := _mark(G.monsterMarket(key)) if marked else ""
		var here := int(d().garrison.get(key, 0))
		var b := _pick(grid, UI.ICON_MONSTERS.get(id, ""), G.monsterLabel(key), "1匹 %d魔貨%s" % [G.monsterBuyPrice(key), "　" + mark if mark != "" else ""], "Lv%dの冒険者まで" % Core.monsterReach(G.monsterPower(key)), monster == key, func(): monster = key; mq = 0; rebuild())
		b.tooltip_text = str(Core.monsterRoles[id])
		var fit := G.monsterFit(key, guest)
		if fit == "weak":
			b.get_child(b.get_child_count() - 1).add_theme_color_override("font_color", UI.BAD)
		if here:
			var have := UI.label(b, "%d匹" % here, Vector2(204, 11), 14, UI.TEXT, 46)
			have.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			have.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge := UI.label(b, FIT_MARK[fit][0], Vector2(196, 62), 14, FIT_MARK[fit][1], 56)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var more: Array = G.MONSTERS.slice(s.research.monsterTypes)
	if more.size() and not charts:  # グラフを見るあいだは しまって、グラフを画面におさめる
		hint(box, "研究で増える魔物：%s" % "・".join(more.map(func(m): return m.name)), LEFT_W)
	if marked:
		_news(box)
		btn(box, "値段のグラフをとじる" if charts else "値段のグラフを見る", func(): charts = not charts; rebuild(), 220)
		if charts:
			_charts(box)
	else:
		hint(box, "魔物の値段は、%sか月目から 月ごとに 上がり下がりします（相場）。" % Core.js_str(Core.MONSTER_MARKET_FROM), LEFT_W)
	# 右：数と、買って置くボタン
	var info: Dictionary = G.parseMonsterKey(monster).monster
	var price := G.monsterBuyPrice(monster)
	var stock := int(s.monsters.get(monster, 0))
	var room := G.dungeonCapacity(d()) - G.totalGarrison(d())
	var most := mini(room, stock + int(s.maka / maxi(1, price)))
	if mq == 0:
		mq = clampi(5, 1, maxi(1, most))
	_side_head(side, UI.ICON_MONSTERS.get(info.id, ""), G.monsterLabel(monster), str(Core.monsterRoles[info.id]) + ("\n" + Core.monsterFoeText(info.id) if Core.monsterFoeText(info.id) != "" else ""))
	_amount(side, "匹", mq, "置けるだけ", most, func(n): mq = n; rebuild())
	var buy := maxi(0, mq - stock)
	var cost := G.stockCost(monster, mq)
	_move(side, info.id, stock, buy, room)
	if buy:
		UI.rich(side, Rect2(20, 312, 368, 24), 15).text = "魔貨 [b]%s[/b] → [b][color=%s]%s[/color][/b]" % [Core.js_str(s.maka), "#ef7a6a" if cost > s.maka else "#7fd38a", Core.js_str(s.maka - cost)]
	var why := "今は仕入れできません" if locked() else "このダンジョンはもう満員です" if room <= 0 else "空きが足りません（あと%d匹まで）" % room if mq > room else "魔貨が足りません（あと%s）" % Core.js_str(cost - s.maka) if cost > s.maka else ""
	_go_button(side, "買って置く（%d匹・%d魔貨）" % [mq, cost] if buy else "手持ちから置く（%d匹）" % mq, why, func():
		# 1つめのダンジョンでは、魔物を置いたら そのまま宝箱のページへ（「次：」を さがさせない。ユーザー指示 2027-01-01）
		if G.stockMonsters(d(), monster, mq) and G.setupOn() and not Core.chestGoods(d()):
			tab = "chest"
			_scroll = null
		mq = 0
		act(null))
	var here := int(d().garrison.get(monster, 0))
	if here:
		var back := mini(mq, here)
		UI.button(side, "%d匹を 手持ちにもどす" % back, Rect2(20, 392, 368, 32), func(): G.deployMonsters(d(), monster, back, true); mq = 0; act(null), 14).disabled = locked()

# 手持ち → ダンジョン（ユーザー指示 2026-12-29：文ではなく、数がどう動くかで見せる）。
# 大きい数は「いま → 置いたあと」。買うぶんは、手持ちの下に「買う」と書く
func _move(side: Control, id: String, stock: int, buy: int, room: int) -> void:
	var here := int(d().garrison.get(monster, 0))
	var put := mq <= room and mq > 0
	var boxes := [["手持ち", stock, maxi(0, stock - mq)], ["ダンジョン", here, here + mq]]
	for i in 2:
		var p := UI.panel(side, Rect2(20 + i * 206, 236, 162, 70), UI.box(Color("#140c1f"), UI.LINE if i == 1 else UI.DIM_LINE, 1, 6))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.label(p, boxes[i][0], Vector2(10, 5), 13, UI.GOLD, 142)
		UI.icon_rect(p, UI.ICON_MONSTERS.get(id, ""), 32, Vector2(8, 30))
		var same: bool = boxes[i][1] == boxes[i][2] or not put
		var n := UI.rich(p, Rect2(46, 32, 114, 32), 18)
		n.text = "[b]%d匹[/b]" % boxes[i][1] if same else "%d → [b][color=%s]%d匹[/color][/b]" % [boxes[i][1], "#7fd38a" if i == 1 else "#f3dca0", boxes[i][2]]
	if buy:
		UI.label(side, "＋%d匹 買う" % buy, Vector2(94, 241), 13, UI.GOOD, 88).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var arrow := UI.label(side, "→", Vector2(184, 250), 28, UI.GOLD, 40)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# ===== 宝 =====
func _chest(box: VBoxContainer, side: Control) -> void:
	var s: Dictionary = G.state
	text(box, "[color=#f3dca0][b]１ 宝を選ぶ[/b][/color]　[color=#b9aacd]素材で作って、宝箱に入れる。冒険者は宝を 目あてに来る[/color]", 15, LEFT_W)
	_defence(box)
	var grid := _grid(box)
	for id in Core.CHEST_IDS:
		var t: Dictionary = Core.chestItems[id]
		var n := int(Core.or0(d().chest.get(id)))
		_pick(grid, UI.ICON_CHEST.get(id, ""), t.name, "1個 素材%s" % Core.js_str(t.cost), ("Lv%dの冒険者が来る" % G.guestLevelWith(d(), t.lure) if not t.get("mimic", false) else "") + ("・%d個" % n if n and not t.get("mimic", false) else "今%d個" % n if n else ""), item == id, func(): item = id; tq = 0; rebuild()).tooltip_text = t.hint
	if Core.chestGoods(d()):
		text(box, "今の中身：[b]%s[/b]" % Core.chestText(d().chest), 15, LEFT_W)
	var need: Array = G.chestNeed(d())
	if need[0] > 0:
		text(box, "来月の予想：宝箱を開ける人 [b]約%d人[/b]　%s" % [need[0], "[color=#f3dca0]全員分には あと%d個[/color]" % need[1] if need[1] else "[color=#7fd38a]全員分ある[/color]"], 15, LEFT_W)
	hint(box, "宝は1個で%d人分。いい宝ほど 強い冒険者が 来るので、先に魔物を そろえましょう。" % Core.CHEST_SERVE, LEFT_W)
	var it: Dictionary = Core.chestItems[item]
	var most := int(s.material / maxf(1, it.cost))
	if tq == 0:
		tq = clampi(3, 1, maxi(1, most))
	_side_head(side, UI.ICON_CHEST.get(item, ""), it.name, "【%s】%s" % [it.kind, it.hint])
	_amount(side, "個", tq, "作れるだけ", mini(most, 999), func(n): tq = n; rebuild(), need[1])
	var cost: float = it.cost * tq
	UI.rich(side, Rect2(20, 246, 368, 60), 18).text = "素材 [b]%s[/b] → [b][color=%s]%s[/color][/b]" % [Core.js_str(s.material), "#ef7a6a" if cost > s.material else "#7fd38a", Core.js_str(s.material - cost)]
	var short: bool = cost > s.material
	_go_button(side, "作って宝箱に入れる（%d個・素材%s）" % [tq, Core.js_str(cost)], "今は仕入れできません" if locked() else "素材が足りません（あと%s）" % Core.js_str(cost - s.material) if short else "", func():
		G.placeTreasure(d(), item, tq)
		tq = 0
		act(null))
	if short and not locked():
		UI.button(side, "素材のお店へ", Rect2(20, 392, 368, 32), func(): go.emit("resources"), 14)

# この店の客のLv（宝がまだないときは、古びた銀貨を入れたときで見る）
func _guest() -> int:
	return G.defenceOutlook(d()).level if Core.chestGoods(d()) else G.guestLevelWith(d(), Core.chestItems.coins.lure)

# 魔物の札の右下のしるし：この店の客に合うか
const FIT_MARK := {"fit": ["◎合う", UI.GOOD], "over": ["強すぎ", Color("#ffb35c")], "weak": ["弱い", UI.BAD]}

# えらんだ魔物が、この店の客に合うか（強すぎても弱すぎても損をするわけ）
func _fit_line(box: VBoxContainer, guest: int) -> void:
	var tail := {"fit": "[color=#7fd38a]ちょうどいい強さです[/color]", "over": "[color=#ffb35c]強すぎます。奥へ行く前に逃げます[/color]", "weak": "[color=#ef7a6a]弱いです。口コミが下がります[/color]"}
	text(box, "%sLv[b]%d[/b]の冒険者に、%sは %s" % ["" if Core.chestGoods(d()) else "（安い宝なら）", guest, G.monsterLabel(monster), tail[G.monsterFit(monster, guest)]], 15, LEFT_W)

# 客のLvと守り（宝を上げたら、魔物も強くする）
func _defence(box: VBoxContainer) -> void:
	var o := G.defenceOutlook(d())
	if not Core.chestGoods(d()):
		return
	var tail := "[color=#ffb35c]強すぎる魔物がいて、冒険者が逃げやすい[/color]" if o.ok and G.overMonsters(d()).size() else "[color=#7fd38a]足りている[/color]" if o.ok else "[color=#ef7a6a]%s[/color]" % ("弱い魔物が多い。強い魔物に入れかえよう" if o.weak.size() else "足りない。魔物を増やそう")
	text(box, "%s [b]Lv%d[/b]　守り [b]%d[/b]／要る守り [b]%d[/b]　%s" % ["この宝で、%dか月後に来る冒険者" % o.soon if o.soon else "この宝で来る冒険者", o.level, int(floor(o.have)), o.need, tail], 15, LEFT_W)

# つぎの案内がないとき（上の見出しと同じことは書かない）：線も消す
func _no_step(side: Control) -> void:
	side.get_child(side.get_child_count() - 1).queue_free()

# ===== 右の下：つぎにやること =====
func _next_step(side: Control) -> void:
	var line := ColorRect.new()
	line.color = UI.DIM_LINE
	line.position = Vector2(20, 428)
	line.size = Vector2(368, 1)
	side.add_child(line)
	var x := d()
	if not G.totalGarrison(x):
		if tab == "chest":
			UI.button(side, "次：魔物を置く", Rect2(20, 432, 368, 38), func(): _on_tab("monster"), 16)
			return
		_no_step(side)
	elif not Core.chestGoods(x):
		if tab == "monster":
			var to_chest := UI.button(side, "次：宝箱に宝を入れる", Rect2(20, 432, 368, 38), func(): _on_tab("chest"), 16)
			if _next_gold():
				UI.primary(to_chest)
			return
		_no_step(side)
	elif not x.opened and G.openChecklist(x).all(func(c): return c.ok):
		UI.primary(UI.button(side, "準備ができた！ ダンジョンを公開する", Rect2(20, 432, 368, 38), func(): go.emit("open:%s" % x.id), 16)).disabled = locked()
	elif not x.opened:
		UI.label(side, "あとは：" + "・".join(G.openChecklist(x).filter(func(c): return not c.ok).map(func(c): return c.label)), Vector2(20, 440), 14, UI.MUTED, 368)
	else:
		UI.label(side, "営業中です。減ったぶんを 買いたしましょう", Vector2(20, 440), 15, UI.MUTED, 368)

# ===== 部品 =====
func _grid(box: Control) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	box.add_child(g)
	return g

# えらぶ札：絵・名前・ねだん・いまの数。大きさは いつも同じ
func _pick(grid: Control, icon: String, name: String, price: String, now: String, on: bool, on_press: Callable) -> Button:
	var b := choice(grid, "", on, on_press, 261, 92)
	b.set_meta("pad_text", name)
	UI.icon_rect(b, icon, 56, Vector2(10, 18))
	UI.label(b, name, Vector2(78, 9), 17, UI.GOLD)
	UI.label(b, price, Vector2(78, 36), 15, UI.TEXT)
	UI.label(b, now, Vector2(78, 61), 15, UI.TEXT)
	for c in b.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _side_head(side: Control, icon: String, name: String, about: String) -> void:
	UI.icon_rect(side, icon, 56, Vector2(20, 10))
	UI.label(side, name, Vector2(90, 22), 22, UI.GOLD)
	UI.label(side, about, Vector2(20, 72), 15, UI.MUTED, 368)

# 数えらび（ユーザー指示 2026-12-30）：どのボタンも、いまの数から 押した分だけ ふえる・へる。
# 下の段は、いちどで決めたいとき：1つにもどす・全員分（宝）・置けるだけ。それぞれの数を、先に見せる
func _amount(side: Control, unit: String, now: int, all_name: String, most: int, on_set: Callable, need := 0) -> void:
	UI.label(side, "２ 数を決める", Vector2(20, 132), 16, UI.GOLD)
	var top := maxi(1, most)
	var x := 20.0
	for step in [-5, -1, 0, 1, 5]:
		if step == 0:
			var l := UI.label(side, "%d%s" % [now, unit], Vector2(x, 161), 22, UI.TEXT)
			l.size = Vector2(120, 32)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			x += 124
			continue
		var b := UI.button(side, ("＋%d" if step > 0 else "−%d") % absi(step), Rect2(x, 158, 57, 38), func(): on_set.call(clampi(now + step, 1, maxi(top, now) if step < 0 else top)), 17)
		b.disabled = now >= top if step > 0 else now <= 1
		x += 61
	var picks := [["1%s" % unit, 1], ["%s %d%s" % [all_name, top, unit], top]]
	if need > 1 and need < top:
		picks.insert(1, ["全員分 %d%s" % [need, unit], need])
	var w := (368.0 - 7 * (picks.size() - 1)) / picks.size()
	for i in picks.size():
		var b := UI.button(side, picks[i][0], Rect2(20 + i * (w + 7), 200, w, 30), func(): on_set.call(picks[i][1]), 14)
		b.disabled = now == picks[i][1]

# 下の「次：」を金にするか（魔物がいて宝がない・もう公開できる）
func _next_gold() -> bool:
	var x := d()
	if not G.totalGarrison(x) or x.opened:
		return false
	return tab == "monster" if not Core.chestGoods(x) else G.openChecklist(x).all(func(c): return c.ok)

# 大きな決定ボタン。押せないときは、わけをボタンに書く
func _go_button(side: Control, label: String, why: String, on_press: Callable) -> void:
	buy_btn = UI.button(side, label if why == "" else why, Rect2(20, 338, 368, 50), on_press, 17)
	if not _next_gold():  # 金は1つ。次へ進めるときは、下の「次：」が金
		UI.primary(buy_btn)
	buy_btn.disabled = why != ""
	buy_btn.set_meta("pad_default", true)

func _mark(rate: float) -> String:
	return "▲高い" if rate >= 1.1 else "▼安い" if rate <= 0.9 else "ふつう"

func _monster_name(id: String) -> String:
	for m in G.MONSTERS:
		if m.id == id:
			return m.name
	return "魔物"

func _pct(n: Dictionary, half: bool) -> String:
	return "%s%d%%" % ["+" if n.up else "−", int(G.js_round(n.size * (50 if half else 100)))]

# 魔物のニュース：今月・先月のなごり・魔物管理部の見通し（monsterNewsHTML）。仕入れは上がる＝赤・下がる＝緑
func _news(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var k := G.marketKinds()
	var now = Core.monsterNews(s.seed, s.turn, k)
	var prev = Core.monsterNews(s.seed, s.turn - 1, k)
	var next = Core.monsterNews(s.seed, s.turn + 1, k) if Core.deptHead(s, "monster") != null else null
	var say := func(n): return String(n.text).replace("{m}", _monster_name(n.id))
	var lines := []
	if now != null:
		lines.append("[b]魔物のニュース[/b]「%s」[color=%s]%s %s[/color]" % [say.call(now), RateChart.MK_UP if now.up else RateChart.MK_DOWN, _monster_name(now.id), _pct(now, false)])
	if prev != null:
		lines.append("[color=#9d90b4]先月のニュースのなごり：「%s」%s %s（来月には消える）[/color]" % [say.call(prev), _monster_name(prev.id), _pct(prev, true)])
	if next != null:
		lines.append("[color=#e8e2d0]魔物管理部の見通し：来月「%s」%s %s[/color]" % [say.call(next), _monster_name(next.id), _pct(next, false)])
	if lines.size():
		text(box, "\n".join(lines), 14, LEFT_W)

# 今月の魔物の相場：種類ごとに この8か月の相場のグラフ（monsterMarketHTML）
func _charts(box: VBoxContainer) -> void:
	var s: Dictionary = G.state
	var head = Core.deptHead(s, "monster")
	text(box, "[b]今月の魔物の相場[/b]　[color=#b9aacd]点線はいつもの値段。%s[/color]" % ("白い丸は来月の見通し（魔物管理部）" if head != null else "魔物管理部の担当がいると、来月の見通しも出ます"), 14, LEFT_W)
	var kinds := []
	for key in G.monsterRanks():
		var id: String = G.parseMonsterKey(key).monster.id
		if not kinds.has(id):
			kinds.append(id)
	var grid := GridContainer.new()
	grid.columns = 3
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
		var t := text(v, "%s%s [b][color=#f3dca0]×%.2f[/color][/b]\n[color=#b9aacd]Lv1 いつも%s → 今%d魔貨[/color]" % [UI.icon_bb(UI.ICON_MONSTERS.get(id, ""), 20), _monster_name(id), rate.call(s.turn), Core.js_str(cost), G.monsterBuyPrice("%s:lv1" % id)], 12)
		t.custom_minimum_size.x = 200
		v.add_child(RateChart.make(vals, cost, rate.call(s.turn + 1) * cost if head != null else null, 200, 44, RateChart.months_until(s.turn)[0]))
		var t2 := text(v, RateChart.level_bb(vals, cost), 12)
		t2.custom_minimum_size.x = 200
