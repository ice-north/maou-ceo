extends SceneTree
# 配置くらべ（改善指示2）：同じ広さ・同じ魔物の強さ・同じ宝で、置き方だけを変えて冒険者を歩かせ、
#   適当配置・入口固め・奥引き込み の 1か月ぶんの数字（月収・死亡率・帰還率・口コミ・落とし物）をくらべる。
# ゲームの数字は変えない。種で決まるので、何度回しても同じ結果。
#   godot --headless --path godot --script res://tools/layout_compare.gd -- --out ../tools/layout-compare.md
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const W := 50
const VISITORS := 60
const LEVEL := 4
const MONSTER_POWER := 30.0
const BOSS_POWER := 5.0
const SEEDS := 12

func at(x: int, y: int) -> int:
	return y * W + x

# おてほん回り道から、宝箱と魔物の巣だけを置き直す
func base() -> Array:
	var g: Array = Core.defaultRooms()
	for i in g.size():
		if g[i] == "treasure" or g[i] == "lair":
			g[i] = "path"
	return g

func layouts(seed: int) -> Dictionary:
	var out := {}
	# 入口固め：入口すぐの部屋に魔物の巣を2つ、宝箱も入口の近くに2つ
	var front := base()
	front[at(5, 9)] = "lair"; front[at(6, 10)] = "lair"; front[at(4, 11)] = "treasure"; front[at(7, 8)] = "treasure"; front[at(5, 10)] = "converter"
	out["入口固め"] = front
	# 奥引き込み：入口の部屋は かざりで楽しく、宝箱は奥だけ、魔物の巣はボスと奥の部屋のそば。長い道に休けい所
	var deep := base()
	deep[at(4, 11)] = "decor"; deep[at(9, 5)] = "bench"; deep[at(9, 13)] = "bench"
	deep[at(11, 17)] = "treasure"; deep[at(13, 12)] = "treasure"; deep[at(10, 16)] = "lair"; deep[at(12, 10)] = "lair"; deep[at(14, 10)] = "converter"
	out["奥引き込み"] = deep
	# 適当配置：歩ける床のどこかに 宝箱2つ・巣2つ（種で決まる）
	var rnd := base()
	var floor_cells: Array = []
	for i in rnd.size():
		if rnd[i] == "path":
			floor_cells.append(i)
	var h := seed
	for part in ["treasure", "treasure", "lair", "lair", "converter"]:
		h = (h * 1103515245 + 12345) & 0x7fffffff
		var c: int = floor_cells[h % floor_cells.size()]
		floor_cells.erase(c)
		rnd[c] = part
	out["適当配置"] = rnd
	return out

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := "user://layout-compare.md"
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_path = args[i + 1]
	var names := ["適当配置", "入口固め", "奥引き込み"]
	var sum := {}
	for n in names:
		sum[n] = {"visitors": 0, "defeated": 0, "back": 0, "souls": 0.0, "drops": 0.0, "treasure": 0.0, "reviews": 0.0, "nrev": 0, "pinch": 0, "satisfied": 0, "stressed": 0, "bored": 0, "early": 0, "rescued": 0, "thrill": 0.0}
	var soul_avg := 0.0
	var ch := Core.soulChances(LEVEL)
	var soul_down := 0.0  # 運ぶのに時間がかかって1段下がった魂のねうち
	var soul_up := 0.0  # 奥で倒れて1段よくなった魂のねうち
	for t in Core.soulTypes:
		soul_avg += float(ch[t.id]) * float(t.base)
		soul_down += float(ch[t.id]) * float(Core.soulType(Core.soulDown(t.id)).base)
		soul_up += float(ch[t.id]) * float(Core.soulType(Core.soulUp(t.id)).base)
	for k in SEEDS:
		var ls := layouts(1000 + k * 7919)
		for n in names:
			var d := {"kind": "cave", "size": 3, "rooms": ls[n], "entranceWide": false}
			var chest := {"coins": 6, "potion": 3, "sword": 2}
			var sim := Sim.run({"rooms": ls[n], "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": VISITORS, "level": LEVEL, "monsterPower": MONSTER_POWER, "bossPower": BOSS_POWER,
				"chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "layout|%d" % k, "dark": false, "mix": null})
			var c: Dictionary = sim.counts
			var s: Dictionary = sum[n]
			s.visitors += VISITORS
			s.defeated += int(c.defeated)
			s.back += VISITORS - int(c.defeated)
			for o in ["pinch", "satisfied", "stressed", "bored"]:
				s[o] += int(c[o])
			var cr: Dictionary = sim.carry
			s.souls += (int(cr.carried) - int(cr.decayed) - int(cr.get("upgraded", 0))) * soul_avg + int(cr.decayed) * soul_down + int(cr.get("upgraded", 0)) * soul_up
			s.rescued += int(cr.rescued)
			s.drops += Core.escapeDrops(c, LEVEL)
			s.early += int(sim.earlyFled)
			s.treasure += Core.chestCost(sim.taken)
			var rev: Array = Core.monthReviews(c, int(sim.treasureTaken), 0.0, n, k, int(sim.earlyFled), int(cr.seen), int(sim.photos))
			s.thrill += Core.THRILL[Core.thrillKind(float(c.defeated) / VISITORS)]
			for v in rev:
				s.reviews += float(v)
			s.nrev += rev.size()
	var md := PackedStringArray()
	md.append("# 配置くらべ（同じ広さ・同じ魔物・同じ宝で、置き方だけ変える）")
	md.append("")
	md.append("`godot/tools/layout_compare.gd` で作った報告。おてほん回り道（中くらい）に、宝箱2つ・魔物の巣2つを置き方だけ変えて、冒険者Lv%d を%d人ずつ %d回歩かせた平均（1回＝1か月ぶん）。魔物の強さ%d・ボス%d。宝は銀貨6・回復薬3・鉄の剣2。" % [LEVEL, VISITORS, SEEDS, int(MONSTER_POWER), int(BOSS_POWER)])
	md.append("")
	md.append("- 適当配置：歩ける床のどこかに置く（魂変換器も。種で決まる）")
	md.append("- 入口固め：入口すぐの部屋に 巣2つと宝箱2つ（魂変換器も入口のそば）")
	md.append("- 奥引き込み：入口の部屋は かざり、長い道に休けい所、宝箱と巣は奥（ボスと奥の部屋のそば）。魂変換器はボスのそば")
	md.append("")
	md.append("| 置き方 | 月収（魂＋落とし物−持ち出された宝） | 魂のねうち | 落とし物 | 持ち出された宝 | 死亡率 | 帰還率 | ピンチで逃げた | 入口でいきなり逃げた | 仲間が連れ帰った | 口コミ★ | 口コミの広がり | 評判で来る人の倍率（★÷3） | 評判ぶんを入れた月収 |")
	md.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for n in names:
		var s: Dictionary = sum[n]
		var m := float(SEEDS)
		var star: float = s.reviews / maxf(1, s.nrev)
		md.append("| %s | %d | %d | %d | %d | %d%% | %d%% | %d%% | %d%% | %d%% | %.2f | ×%.2f | ×%.2f | %d |" % [n, roundi((s.souls + s.drops - s.treasure) / m), roundi(s.souls / m), roundi(s.drops / m), roundi(s.treasure / m),
			roundi(100.0 * s.defeated / s.visitors), roundi(100.0 * s.back / s.visitors), roundi(100.0 * s.pinch / s.visitors), roundi(100.0 * s.early / s.visitors), roundi(100.0 * s.rescued / s.visitors), star, s.thrill / m, star / 3.0, roundi((s.souls + s.drops - s.treasure) / m * star / 3.0)])
	md.append("")
	md.append("- ゲームでは、店の評価（口コミの★の平均）÷3 の割合で来る人がふえる・へる（`dungeonDemand`）。評判ぶんを入れた月収は、その倍率をかけたもの。")
	md.append("- 入口でいきなり逃げた：入口のすぐ近く（歩いたマスが5以下）で倒されそうになり、出口へ逃げた人。魂はとれず、あわてて落とし物をし、口コミは★2。")
	md.append("")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	print("\n".join(md))
	quit(0)
