extends Control
# うわさの試作の画面（中身は scripts/rumor_lab.gd）。セーブえらびの左上「うわさの試作」（開発中だけ）か、scenes/rumor_lab.tscn で開く。
# 中を変える → 冒険者が歩く → 宿屋で話を聞く、を12か月くり返す。セーブには何も書かない。せりふは仮（本体に入れるときは台本へ移す）
signal to_title

const UI = preload("res://scripts/ui/ui.gd")
const L = preload("res://scripts/rumor_lab.gd")
const PS = preload("res://scripts/pixel_sprites.gd")
const CELL := 38.0
const MAP_AT := Vector2(24, 84)
const RIGHT := 728.0
const INK := Color("#3a2413")
const BROWN := Color("#7a4a22")
const PAPER := Color("#efe0ba")
const RED := Color("#a8321f")
const STEP := 0.13  # 1歩の秒
const NAMES := ["ロッテ", "ハンス", "ティナ", "ジャック", "モニカ", "オットー", "ニーナ", "カール", "リーザ", "ダン", "エマ", "ルーク"]
const TYPE_NAMES := {"treasure": "宝さがし", "fighter": "腕だめし", "explorer": "探検ずき"}
const SIDES := ["上の道", "下の道"]

var s := L.fresh(1)
var was := {}
var tool := "lair"
var phase := "make"
var r := {}
var clock := 0.0
var shown := 0
var walkers: Array = []
var layer: Control
var top: Control  # 歩く人を、置いた物より手前に描く
var book := false

func _ready() -> void:
	theme = UI.theme()
	size = Vector2(1280, 720)
	layer = Control.new()
	layer.size = size
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	top = Control.new()
	top.size = size
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.draw.connect(_draw_people)
	add_child(top)
	was = s.duplicate(true)
	_show()

func again() -> void:
	s = L.fresh(s.seed + 1)
	was = s.duplicate(true)
	phase = "make"
	_show()

func _show() -> void:
	UI.clear(layer)
	match phase:
		"make": _make()
		"walk": _walk_side()
		"inn": _inn()
		"end": _end()
	queue_redraw()
	top.queue_redraw()

static func plain(l: Label, c := INK) -> Label:
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.add_theme_constant_override("outline_size", 0)
	return l

func _head(text: String, sub: String) -> void:
	UI.label(layer, text, Vector2(28, 14), 26, UI.GOLD)
	UI.label(layer, sub, Vector2(30, 52), 16, UI.TEXT, 1000)
	UI.button(layer, "やめる", Rect2(1160, 16, 96, 36), func(): to_title.emit(), 15)

# ---- 中を変える ----
func _make() -> void:
	var sub := "うわさは まだない。生きて帰った人が 話しはじめる。" if s.month == 1 else "うわさを そのまま使うか、うそにするか。"
	if not s.article.is_empty():
		var left: int = int(ceil(s.article.cells.size() / 2.0)) - L._stale(s)
		sub = "攻略記事が 出ている。「記事」の しかけは 効きにくい。" + ("あと %dか所 変えれば、記事は 古くなる。" % left if left > 0 else "来月には、この記事は もう古い。")
	_head("%dか月目　中を変える" % s.month, sub)
	for i in L.PARTS.size():
		var p: String = L.PARTS[i]
		var b := UI.button(layer, "けす" if p == "path" else L.PART_NAMES[p], Rect2(24 + i * 114, 590, 108, 44), _pick.bind(p), 17)
		if tool == p:
			b.add_theme_stylebox_override("normal", UI.box(Color("#6b4a1e"), UI.GOLD, 2, 5))
	UI.label(layer, NOTES[tool], Vector2(RIGHT, 600), 16, UI.TEXT, 528)
	_tales(s.tales, true)
	var n := L.chest_count(s)
	UI.label(layer, "宝箱の中身", Vector2(RIGHT, 396), 17, UI.GOLD)
	UI.label(layer, "%d個 入り。どの1つも %s％ で当たる" % [n, _pct(100.0 / n)] if n else "からっぽ", Vector2(RIGHT + 110, 398), 15, UI.TEXT, 418)
	UI.label(layer, "魔物", Vector2(RIGHT, 494), 17, UI.GOLD)
	for i in 3:
		_chest(i, Rect2(RIGHT + i * 178, 424, 170, 58))
		_choice(L.FOE_NAMES[L.FOES[i]], "mon_" + L.FOES[i], "1か所 月%d" % L.FOE_COST[L.FOES[i]], Rect2(RIGHT + i * 178, 522, 170, 58), s.foe == L.FOES[i], func(): s.foe = L.FOES[i]; _show())
	UI.label(layer, "手持ち %d魔貨" % s.money, Vector2(28, 660), 21)
	UI.label(layer, "今月かかる %d" % L.upkeep(s), Vector2(250, 662), 18)
	var fix := L.change_cost(was, s)
	if fix:
		UI.label(layer, "作り変え %d" % fix, Vector2(410, 662), 18)
	if ["slots", "chest", "foe"].any(func(k): return s[k] != was[k]):
		UI.button(layer, "もとにもどす", Rect2(560, 652, 140, 44), func(): s.slots = was.slots.duplicate(); s.chest = was.chest.duplicate(); s.foe = was.foe; _show(), 16)
	UI.primary(UI.button(layer, "ダンジョンを開ける", Rect2(1016, 646, 240, 54), open_shop, 20))

const NOTES := {"path": "置いた物を どける。", "treasure": "帰る人が 1人1つ 持っていく。中身は くじ引き。", "lair": "戦って 追いつめる。追いつめるほど ヴィータが出る。",
	"trap": "知らない人だけが かかる。", "ambush": "帰り道の人を おそう。", "spring": "元気にする。もっと奥まで 進めるように なる。"}
const ITEM_ICONS := {"coins": "treasure_silver_coin", "sword": "treasure_magic_sword", "relic": "treasure_secret_orb"}

static func _pct(x: float) -> String:
	return ("%.1f" % x).trim_suffix(".0")

# 宝1種類の札：入れた数と、それが当たる割合
func _chest(i: int, rect: Rect2) -> void:
	var id: String = L.ITEMS[i]
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", UI.box(Color("#2a1f38"), Color("#8d7249"), 1, 5))
	layer.add_child(p)
	UI.icon_rect(p, ITEM_ICONS[id], 30, Vector2(4, 14))
	UI.label(p, "%s %d魔貨" % [L.ITEM_NAMES[id], L.ITEM_COST[id]], Vector2(36, 4), 13)
	UI.label(p, "%d個" % s.chest[id], Vector2(36, 30), 15)
	UI.label(p, "%s％" % _pct(100.0 * s.chest[id] / maxi(1, L.chest_count(s))), Vector2(69, 31), 13, UI.GOLD if s.chest[id] else UI.MUTED)
	var less := UI.tight(UI.button(p, "−", Rect2(rect.size.x - 64, 24, 29, 30), add_chest.bind(id, -1), 18))
	less.disabled = s.chest[id] <= 0
	var more := UI.tight(UI.button(p, "＋", Rect2(rect.size.x - 33, 24, 29, 30), add_chest.bind(id, 1), 18))
	more.disabled = L.chest_count(s) >= L.CHEST_MAX

func add_chest(id: String, n: int) -> void:
	if s.chest[id] + n >= 0 and L.chest_count(s) + n <= L.CHEST_MAX:
		s.chest[id] += n
		_show()

func _choice(name_: String, icon: String, note: String, rect: Rect2, on: bool, f: Callable) -> void:
	var b := UI.button(layer, "", rect, f, 16)
	if on:
		b.add_theme_stylebox_override("normal", UI.box(Color("#6b4a1e"), UI.GOLD, 2, 5))
	UI.icon_rect(b, icon, 38, Vector2(8, 10)).mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.label(b, name_, Vector2(52, 6), 17).mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.label(b, note, Vector2(52, 32), 13, UI.TEXT).mouse_filter = Control.MOUSE_FILTER_IGNORE

func _pick(p: String) -> void:
	tool = p
	_show()

func put(i: int, p: String) -> void:
	s.slots[i] = "path" if s.slots[i] == p else p
	_show()

func _gui_input(e: InputEvent) -> void:
	if phase == "make" and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var cells := L.slot_cells()
		for i in 9:
			if Rect2(at(cells[i]), Vector2(CELL, CELL)).grow(7).has_point(e.position):
				put(i, tool)
				accept_event()
				return

# いま流れているうわさが、店とちがっているか
func is_lie(id: String) -> bool:
	if id == "loot":
		var cells := L.slot_cells()
		return s.slots[cells.find(s.tales.loot.cell)] != "treasure" or L.best_in(s) < L.value(s.tales.loot.item)
	return id == "road" and L.road_lie(s)

func tale_text(id: String, t: Dictionary) -> Array:
	match id:
		"lie": return ["「あのダンジョンの話は うそだ！」", "人がへる。宝の話も 信じてもらえない"]
		"spring": return ["「泉で 生き返ったよ」", "安心して、近くの人が ふえる"]
		"dull": return ["「行っても 何もない」", "近くの人が へる"]
		"loot": return ["「%sが 出たぞ！」" % L.ITEM_NAMES[t.item], "宝さがしが 集まる。強い人も まじる"]
		"fear": return ["「あそこは 命が あぶない」", "腕だめしが来て、ほかの人は よけて通る"]
	return ["「%sなら よく知ってる」" % SIDES[t.side], "多くの人が 通る。前からの しかけは 効きにくい"]

func _tales(tales: Dictionary, live: bool) -> void:
	UI.label(layer, "街に 流れている うわさ" if live else "来月の うわさ", Vector2(RIGHT, 84), 18, UI.GOLD)
	UI.label(layer, "知名度 %d" % (r.fame if phase == "walk" else s.fame), Vector2(RIGHT + 420, 84), 18)
	var y := 112.0
	for i in L.TOP:
		var p := ColorRect.new()
		p.position = Vector2(RIGHT, y)
		p.size = Vector2(528, 51)
		p.color = PAPER if i < tales.size() else Color(1, 1, 1, 0.05)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(p)
		y += 55
		if i >= tales.size():
			continue
		var id: String = tales.keys()[i]
		var t: Dictionary = tales[id]
		var words := tale_text(id, t)
		plain(UI.label(p, "良い話" if L.GOOD[id] else "悪い話", Vector2(12, 3), 15), Color("#2f6b3a") if L.GOOD[id] else RED)
		plain(UI.label(p, "●".repeat(t.heat) + "○".repeat(3 - t.heat), Vector2(12, 25), 15), BROWN)
		plain(UI.label(p, words[0], Vector2(78, 2), 18))
		plain(UI.label(p, words[1], Vector2(86, 28), 14), BROWN)
		if live and is_lie(id):
			var tag := ColorRect.new()
			tag.color = RED
			tag.position = Vector2(430, 11)
			tag.size = Vector2(88, 28)
			p.add_child(tag)
			plain(UI.label(tag, "今はうそ", Vector2(10, 1), 17), Color("#fff3d8"))
	if tales.is_empty():
		UI.label(layer, "まだ だれも 話していない", Vector2(RIGHT + 14, 126), 15, UI.MUTED)

# ---- 冒険者が歩く ----
func open_shop() -> void:
	r = L.play(s, was)
	was = {"slots": s.slots.duplicate(), "chest": s.chest.duplicate(), "foe": s.foe}
	walkers = []
	for i in r.list.size():
		var e: Dictionary = r.list[i]
		var path: Array = []
		for st in e.steps:
			path.append([int(st.cell), str(st.event)])
		if e.outcome != "defeated":
			for c in e.back:
				path.append([int(c), ""])
		walkers.append({"e": e, "path": path, "start": i * minf(0.42, 9.0 / r.list.size())})
	clock = 0.0
	phase = "walk"
	_show()

func length() -> float:
	var n := 0.0
	for w in walkers:
		n = maxf(n, w.start + w.path.size() * STEP)
	return n + 0.6

func _process(dt: float) -> void:
	if phase != "walk":
		return
	clock += dt
	top.queue_redraw()
	if clock >= length():
		to_inn()

func to_inn() -> void:
	phase = "inn"
	book = false
	_show()

func _walk_side() -> void:
	_head("%dか月目　営業中" % r.month, "%d人が やってきた。" % r.come)
	_tales(r.before, false)
	(layer.get_child(3) as Label).text = "この人たちが 聞いてきた うわさ"
	UI.button(layer, "とばす", Rect2(1096, 646, 160, 54), to_inn, 18)

# ---- 宿屋 ----
func voices() -> Array:
	var out: Array = []
	var home: Array = r.list.filter(func(e): return e.outcome != "defeated")
	var spot := func(c: int) -> String: return {"lair": L.FOE_NAMES[s.foe], "trap": "ワナ", "ambush": "待ちぶせ"}.get(r.rooms[c], "あそこ")
	var t: Dictionary = r.after
	var prize: String = L.ITEM_NAMES[r.before.loot.item] if r.before.has("loot") else ""
	var fear_c: int = t.fear.cell if t.has("fear") and t.fear.n > 0 else -1
	var way: int = t.road.side if t.has("road") and t.road.n > 0 else -1
	var won := ""  # 今月 出た いちばん良い当たり
	for k in L.ITEMS:
		won = k if r.got[k] > 0 else won
	var won_name: String = L.ITEM_NAMES.get(won, "宝")
	var rules := [
		["%sなんて\nどこにも なかった！\nあの話は うそだ！" % prize, func(e): return e.fooled],
		["記事と ちがったぞ！\nあんな所に\nしかけは なかった！", func(e): return e.has("duped") and e.read],
		["話と ちがったぞ！\nあんな所に\n しかけは なかった！".replace("\n ", "\n"), func(e): return e.has("duped") and not e.read],
		["見ろよ、%s！\n%s" % [won_name, "あの話は\n本当だったんだ！" if prize == won_name else "あのダンジョンで\n引き当てたんだ！"], func(e): return won != "" and e.loot == won],
		["また 銀貨か……。\n次こそ %sを\n引き当てるぞ！" % L.ITEM_NAMES[L.ITEMS[maxi(0, L.best_in(s))]], func(e): return e.loot == "coins" and L.best_in(s) > 0 and not e.fooled],
		["あの %sは\nやばい……。\n死ぬかと 思った。" % (spot.call(fear_c) if fear_c >= 0 else ""), func(e): return fear_c >= 0 and e.cell == fear_c and e.hurt >= 0.5],
		["%sを聞いて\n来てみたけど、\n早すぎたみたい……。" % (prize + "の話"), func(e): return e.why == "rash" and e.hurt >= 0.4 and e.loot == ""],
		["攻略記事のとおりに\n進んだら、\n楽勝だったよ。", func(e): return e.read and not e.has("duped") and e.hurt < 0.4],
		["%sなら\nもう 覚えたよ。\nしかけの 場所もね。" % (SIDES[way] if way >= 0 else ""), func(e): return way >= 0 and e.side == way and e.hurt < 0.5 and e.outcome in ["satisfied", "pinch"]],
		["あの泉のおかげで\n助かった。\n友だちにも 教えよう。", func(e): return e.has("healed") and t.has("spring")],
		["手ごたえが ないな。\nもっと 強いのは\nいないのか？", func(e): return e.type == "fighter" and e.hurt < 0.25],
		["ぐるっと回って、\nもう 終わり？\n少し 物足りないな。", func(e): return e.type == "explorer" and e.hurt < 0.5]]
	var used := {}
	for q in rules:
		var hit: Array = home.filter(q[1])
		if hit.is_empty() or out.size() >= 3:
			continue
		var who = null
		for e in hit:
			if not used.has(e.id) and (who == null or out.any(func(v): return v.who.job == who.job)):
				who = e
		if who == null:
			continue
		used[who.id] = true
		out.append({"who": who, "n": hit.size(), "text": q[0]})
	return out

func _inn() -> void:
	_head("%dか月目の夜　宿屋" % r.month, "帰ってきた 冒険者たちが 話している。" if r.home else "今夜は、だれも 帰ってこない。話す人が いなければ、うわさは 冷めていく。")
	var vs := voices()
	for i in vs.size():
		var v: Dictionary = vs[i]
		var x := 28.0 + i * 228
		plain(UI.label(layer, "%s・%s Lv%d" % [NAMES[(v.who.id + s.month * 5) % NAMES.size()], TYPE_NAMES[v.who.type], v.who.level], Vector2(x + 14, 122), 14), BROWN)
		var l := plain(UI.label(layer, v.text, Vector2(x + 14, 150), 18))
		l.add_theme_constant_override("line_spacing", 6)
		if v.n > 1:
			var more := UI.label(layer, "ほか%d人も 同じ話" % (v.n - 1), Vector2(x, 282), 15, Color("#ffe9b8"), 218)
			more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tales(r.after, false)
	if book:
		var text := "ヴィータ　＋%d\n取られた宝（%s）　−%d\nダンジョンと魔物　−%d\n作り変え　−%d\n利益率　%d％" % [r.vita, "・".join(L.ITEMS.filter(func(k): return r.got[k] > 0).map(func(k): return "%s%d" % [L.ITEM_NAMES[k], r.got[k]])) if r.taken else "なし", r.lost, r.pay, r.fix, r.rate]
		if r.warn < 1:
			text += "\n倒しすぎで 警戒された（ヴィータ %d％）" % int(r.warn * 100)
		UI.label(layer, text, Vector2(RIGHT + 8, 408), 18, UI.TEXT, 500)
	UI.label(layer, "来た %d人" % r.come, Vector2(32, 660), 20)
	UI.label(layer, "帰らなかった %d人" % r.down, Vector2(160, 660), 20)
	UI.label(layer, "もうけ %s%d魔貨" % ["＋" if r.profit >= 0 else "−", absi(r.profit)], Vector2(364, 660), 20, UI.TEXT if r.profit >= 0 else Color("#ff9a86"))
	UI.button(layer, "帳簿を とじる" if book else "帳簿を見る", Rect2(820, 646, 180, 54), func(): book = not book; _show(), 18)
	UI.primary(UI.button(layer, "次の月へ" if s.month <= L.MONTHS else "1年を ふり返る", Rect2(1016, 646, 240, 54), next_month, 20))

func next_month() -> void:
	phase = "make" if s.month <= L.MONTHS else "end"
	_show()

# ---- 1年のふり返り ----
func _end() -> void:
	_head("1年が 終わった", "はじめの %d魔貨が、%d魔貨に なった。" % [L.START, s.money])
	var y := 108.0
	for e in s.log:
		UI.label(layer, "%dか月目" % e.month, Vector2(40, y), 17, UI.MUTED)
		UI.label(layer, "来た %d人" % e.come, Vector2(150, y), 17)
		UI.label(layer, "もうけ %s%d" % ["＋" if e.profit >= 0 else "−", absi(e.profit)], Vector2(270, y), 17, UI.TEXT if e.profit >= 0 else Color("#ff9a86"))
		var words: Array = []
		for id in e.tales.keys().slice(0, 3):
			words.append("%s%s" % [tale_text(id, e.tales[id])[0], "●".repeat(e.tales[id].heat)])
		UI.label(layer, "　".join(words) if words.size() else "うわさは 消えた", Vector2(530, y), 15, Color("#ffe9b8"), 740)
		if e.article:
			UI.label(layer, "攻略記事", Vector2(410, y), 16, UI.GOLD)
		y += 41
	UI.primary(UI.button(layer, "もう一度 はじめから", Rect2(1016, 646, 240, 54), again, 19))

# ---- 絵 ----
# _draw で使う絵は、持っておかないと 描く前に消えて白くなる
static var pics := {}
static func pic(name_: String) -> Texture2D:
	if not pics.has(name_):
		pics[name_] = load("res://art/%s.png" % name_)
	return pics[name_]

func at(c: int) -> Vector2:
	return MAP_AT + Vector2(c % L.W, c / L.W) * CELL

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#17101f"))
	if phase == "inn":
		draw_texture_rect(pic("bg_inn"), Rect2(Vector2.ZERO, size), false, Color(0.7, 0.66, 0.68))
		draw_rect(Rect2(0, 0, 1280, 80), Color(0.05, 0.02, 0.03, 0.55))
		draw_rect(Rect2(0, 632, 1280, 88), Color(0.05, 0.02, 0.03, 0.85))
		draw_rect(Rect2(RIGHT - 12, 80, 564, 552), Color(0.05, 0.02, 0.03, 0.62))
		var vs := voices()
		for i in vs.size():
			var x := 28.0 + i * 228
			var b := Rect2(x, 112, 218, 150)
			draw_rect(Rect2(b.position + Vector2(4, 6), b.size), Color(0, 0, 0, 0.35))
			draw_rect(b, PAPER)
			draw_colored_polygon(PackedVector2Array([Vector2(x + 96, b.end.y - 1), Vector2(x + 122, b.end.y - 1), Vector2(x + 109, b.end.y + 18)]), PAPER)
			draw_set_transform(Vector2(x + 109, 594), 0, Vector2(1, 0.25))
			draw_circle(Vector2.ZERO, 70, Color(0, 0, 0, 0.45))
			draw_set_transform(Vector2.ZERO)
			draw_texture_rect(face(vs[i].who.job), Rect2(x - 1, 380, 220, 220), false)
		return
	if phase == "end":
		return
	var g := L.rooms(s)
	var tales: Dictionary = s.tales if phase == "make" else r.before
	var known: int = tales.road.side if tales.has("road") else -1
	draw_rect(Rect2(MAP_AT, Vector2(L.COLS, L.ROWS) * CELL), Color("#241a2e"))
	for y in L.ROWS:
		for x in L.COLS:
			var c := y * L.W + x
			if g[c] == "":
				continue
			var p := at(c)
			var tone := Color("#6a5a4c") if (x + y) % 2 == 0 else Color("#645447")
			if known >= 0 and L.side(c) == known:
				tone = tone.lerp(Color("#c79a4a"), 0.32)
			draw_rect(Rect2(p, Vector2(CELL, CELL)), tone)
			if y > 0 and g[c - L.W] == "":
				draw_rect(Rect2(p - Vector2(0, 10), Vector2(CELL, 10)), Color("#43364f"))
	var cells := L.slot_cells()
	for i in 9:
		var p := at(cells[i])
		var part: String = s.slots[i]
		if phase == "make":
			draw_rect(Rect2(p, Vector2(CELL, CELL)).grow(-2), Color(UI.GOLD, 0.75 if was.slots[i] == part else 1.0), false, 1.5 if was.slots[i] == part else 3.0)
		var icon := ""
		match part:
			"treasure": icon = ITEM_ICONS[L.ITEMS[maxi(0, L.best_in(s))]]
			"lair", "ambush": icon = "mon_" + s.foe
			"trap": icon = "trap_arrow"
		if icon != "":
			draw_texture_rect(pic("icons/" + icon), Rect2(p, Vector2(CELL, CELL)).grow(4), false, Color(0.55, 0.45, 0.75, 0.8) if part == "ambush" else Color.WHITE)
		elif part == "spring":
			draw_circle(p + Vector2(CELL, CELL) / 2, 14, Color("#2f7f9c"))
			draw_circle(p + Vector2(CELL, CELL) / 2 - Vector2(3, 3), 8, Color("#8fdcec"))
	draw_string(UI.font, at(6 * L.W) + Vector2(2, -14), "入口", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.TEXT)
	for k in 2:
		draw_string(UI.font, at((0 if k == 0 else 12) * L.W + 5) + Vector2(0, 28), SIDES[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.MUTED)
	var art: Dictionary = s.article if phase == "make" else r.article
	if not art.is_empty():
		for k in art.cells:
			if s.slots[k] == art.slots[k]:
				var p := at(cells[k]) + Vector2(-6, CELL - 6)
				draw_rect(Rect2(p, Vector2(CELL + 12, 19)), UI.GOLD)
				draw_string(UI.font, p + Vector2(9, 15), "記事", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	# うわさの札：その話が指している所
	for id in ["loot", "fear"]:
		if tales.has(id):
			var p := at(tales[id].cell) + Vector2(CELL / 2, -8)
			var w := 62.0
			draw_rect(Rect2(p - Vector2(w / 2, 22), Vector2(w, 22)), PAPER)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-6, -1), p + Vector2(6, -1), p + Vector2(0, 8)]), PAPER)
			draw_string(UI.font, p - Vector2(w / 2 - 7, 5), "宝の話" if id == "loot" else "怖い話", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK if id == "loot" else RED)

static func face(job: String) -> Texture2D:
	return PS.texture("adv_" + (job if job != "normal" else "explorer"), "down", 0)

func _draw_people() -> void:
	if phase != "walk":
		return
	var says: Array = []
	for w in walkers:
		var k: float = (clock - w.start) / STEP
		if k < 0 or w.path.is_empty():
			continue
		var n: int = int(k)
		var last: int = w.path.size() - 1
		var gone: bool = n > last
		if gone and (w.e.outcome != "defeated" or k > last + 9):
			continue
		n = mini(n, last)
		var a := at(w.path[n][0])
		var b := at(w.path[mini(n + 1, last)][0])
		var p := a.lerp(b, k - n) if a.distance_to(b) < CELL * 1.5 and not gone else a
		p += Vector2((w.e.id * 7) % 11 - 5, (w.e.id * 5) % 9 - 4)
		var fade := clampf(1 - (k - last) / 9.0, 0, 1) if gone else 1.0
		var dir := PS.facing(b.x - a.x, b.y - a.y, "down")
		var job: String = "adv_" + (w.e.job if w.e.job != "normal" else "explorer")
		top.draw_texture_rect(PS.texture(job, dir, n % 2), Rect2(p + Vector2(-6, -18), Vector2(50, 50)), false, Color(1, 1, 1, fade))
		if gone:
			top.draw_circle(p + Vector2(19, 8 - (1 - fade) * 34), 9, Color(0.55, 0.85, 1, fade))
		for back in 8:
			var i := n - back
			if i < 0 or gone:
				break
			var word: String = {"loot": "宝だ！", "duped": "話と ちがう！", "trap": "いてっ！", "knew:trap": "知ってるよ", "lurk": "うわっ！", "flee": "逃げろ！"}.get(w.path[i][1], "")
			if back + i < 9 and i < 4 and word == "" and w.e.told == "road":
				word = "%sだな" % SIDES[r.before.road.side]
			if word != "":
				says.append([p, word])
				break
	# 同時に出す ふきだしは 5つまで（読める数）
	for q in says.slice(0, 5):
		var w := UI.font.get_string_size(q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 14
		var c: Vector2 = q[0] + Vector2(19 - w / 2, -44)
		top.draw_rect(Rect2(c, Vector2(w, 23)), Color("#fff8e6"))
		top.draw_string(UI.font, c + Vector2(7, 17), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
