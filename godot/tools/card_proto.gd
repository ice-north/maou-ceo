extends SceneTree
# 勘定科目の札の試作（改善指示6「単独で試作してから本実装を決める」）。ゲーム本体・セーブには入れていない。
# 中の形の方眼に札（従業員・消耗品・在庫・負債・客）を置くと、札から3歩までのマスに効く（DungeonSim の input.cards）。
#   従業員：近くの魔物が強い（×1.3）／消耗品：近くの魔物が少し強い（×1.1、補充が速いつもり）
#   在庫：宝が見えて楽しい（楽しさ+1）／客：立ち止まってひと休み（ストレス−1.5）
#   負債：歩き方には効かない。維持費が DEBT_UPKEEP 下がるかわりに、警戒が毎月 DEBT_THREAT 上がる
# 置き場所だけを変えて冒険者を歩かせ、1か月ぶんの数字をくらべる。種で決まるので、何度回しても同じ結果。
#   godot --headless --path godot --script res://tools/card_proto.gd -- --out ../tools/card-proto.md --board /tmp/cards.json
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const W := 50
const VISITORS := 60
const LEVEL := 4
const MONSTER_POWER := 30.0
const BOSS_POWER := 5.0
const SEEDS := 12
const DEBT_UPKEEP := 4.0
const DEBT_THREAT := 3.0
const CARD_NAMES := {"staff": "従業員", "supply": "消耗品", "stock": "在庫", "debt": "負債", "guest": "客"}

func at(x: int, y: int) -> int:
	return y * W + x

# 配置くらべの「奥引き込み」と同じ形（宝箱と巣は奥）
func board() -> Array:
	var g: Array = Core.defaultRooms()
	for i in g.size():
		if g[i] == "treasure" or g[i] == "lair":
			g[i] = "path"
	g[at(4, 11)] = "decor"; g[at(9, 5)] = "bench"; g[at(9, 13)] = "bench"
	g[at(11, 17)] = "treasure"; g[at(13, 12)] = "treasure"; g[at(10, 16)] = "lair"; g[at(12, 10)] = "lair"; g[at(14, 10)] = "converter"
	return g

# (x, y) にいちばん近い床のマス（札は床の上に置く）
func near_floor(g: Array, x: int, y: int) -> int:
	var best := -1
	var bd := 1 << 30
	for i in g.size():
		if g[i] != "path":
			continue
		var d: int = absi(i % W - x) + absi(i / W - y)
		if d < bd:
			bd = d
			best = i
	return best

func plans(g: Array) -> Array:
	var ent: int = g.find("entrance")
	var ex: int = ent % W
	var ey: int = ent / W
	return [
		{"name": "札なし", "cards": {}},
		{"name": "従業員を奥の巣のそば", "cards": {str(near_floor(g, 11, 15)): "staff"}},
		{"name": "従業員を入口のそば", "cards": {str(near_floor(g, ex + 2, ey)): "staff"}},
		{"name": "消耗品を奥の巣のそば", "cards": {str(near_floor(g, 11, 15)): "supply"}},
		{"name": "在庫を入口のそば", "cards": {str(near_floor(g, ex + 2, ey)): "stock"}},
		{"name": "在庫を奥の宝箱のそば", "cards": {str(near_floor(g, 12, 13)): "stock"}},
		{"name": "客を長い道のまん中", "cards": {str(near_floor(g, 9, 9)): "guest"}},
		{"name": "負債（どこでも同じ）", "cards": {str(near_floor(g, 9, 9)): "debt"}},
		{"name": "考えて3枚（従業員は奥・客は道・在庫は奥の宝）", "cards": {str(near_floor(g, 11, 15)): "staff", str(near_floor(g, 9, 9)): "guest", str(near_floor(g, 12, 13)): "stock"}},
	]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := "user://card-proto.md"
	var board_path := ""
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_path = args[i + 1]
		if args[i] == "--board" and i + 1 < args.size():
			board_path = args[i + 1]
	var g := board()
	var ps := plans(g)
	var soul_avg := 0.0
	var ch := Core.soulChances(LEVEL)
	for t in Core.soulTypes:
		soul_avg += float(ch[t.id]) * float(t.base)
	var rows: Array = []
	for p in ps:
		var s := {"defeated": 0, "satisfied": 0, "stressed": 0, "bored": 0, "pinch": 0, "money": 0.0, "reviews": 0.0, "nrev": 0}
		for k in SEEDS:
			var d := {"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}
			var chest := {"coins": 6, "potion": 3, "sword": 2}
			var sim := Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": VISITORS, "level": LEVEL, "monsterPower": MONSTER_POWER, "bossPower": BOSS_POWER,
				"chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "card|%d" % k, "dark": false, "mix": null, "cards": p.cards})
			var c: Dictionary = sim.counts
			for o in ["defeated", "satisfied", "stressed", "bored", "pinch"]:
				s[o] += int(c[o])
			var cr: Dictionary = sim.carry
			s.money += int(cr.carried) * soul_avg + Core.escapeDrops(c, LEVEL, int(sim.calm)) - Core.chestCost(sim.taken)
			var rev: Array = Core.monthReviews(c, int(sim.treasureTaken), 0.0, p.name, k, int(sim.earlyFled) + int(sim.sour), int(cr.seen), int(sim.photos))
			for v in rev:
				s.reviews += float(v)
			s.nrev += rev.size()
		var debt: bool = p.cards.values().has("debt")
		var money: float = s.money / SEEDS + (DEBT_UPKEEP if debt else 0.0)
		var star: float = s.reviews / maxf(1, s.nrev)
		rows.append([p.name, roundi(money), roundi(money * star / 3.0), roundi(100.0 * s.defeated / (VISITORS * SEEDS)), roundi(100.0 * s.satisfied / (VISITORS * SEEDS)), roundi(100.0 * s.stressed / (VISITORS * SEEDS)), roundi(100.0 * s.bored / (VISITORS * SEEDS)), star, "+%d/月" % int(DEBT_THREAT) if debt else "—"])
	var md := PackedStringArray()
	md.append("# 勘定科目の札の試作（置き場所くらべ）")
	md.append("")
	md.append("`godot/tools/card_proto.gd` で作った報告。**ゲーム本体には入っていない試作。** 配置くらべの「奥引き込み」と同じ形に札を置き、冒険者Lv%d を%d人ずつ %d回歩かせた平均（1回＝1か月ぶん）。札は置いたマスから3歩までに効く。" % [LEVEL, VISITORS, SEEDS])
	md.append("")
	md.append("- 従業員：近くの魔物が強い（×%s）／消耗品：近くの魔物が少し強い（×%s）／在庫：宝が見えて楽しい／客：立ち止まってひと休み（ストレスが下がる）／負債：維持費が%d下がるが、警戒が毎月%d上がる" % [Sim.CARD_STAFF, Sim.CARD_SUPPLY, int(DEBT_UPKEEP), int(DEBT_THREAT)])
	md.append("")
	md.append("| 置き方 | 月収（魂＋落とし物−持ち出された宝） | 評判ぶんを入れた月収 | 死亡率 | 満足 | ストレスで帰った | ものたりない | 口コミ★ | 警戒 |")
	md.append("|---|---|---|---|---|---|---|---|---|")
	for r in rows:
		md.append("| %s | %d | %d | %d%% | %d%% | %d%% | %d%% | %.2f | %s |" % r)
	md.append("")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	print("\n".join(md))
	# 絵を作るための方眼と札（--board）
	if board_path != "":
		var bf := FileAccess.open(board_path, FileAccess.WRITE)
		bf.store_string(JSON.stringify({"w": W, "rows": g, "plan": ps[ps.size() - 1], "names": CARD_NAMES}))
	quit(0)
