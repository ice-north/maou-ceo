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
const TOOL_LV := {"sticky": 4, "plaza": 4, "wind_r": 4, "wind_l": 4, "stage": 4, "mirage": 4, "warp": 4}  # 社員の道具は Lv4の社員

# 奥引き込みに足すもの（x・y・パーツ）
const EXTRA := {
	"ワナを巣の手前に（追いうち）": [[10, 14, "trap"], [13, 7, "trap"]],
	"ワナを関係ない所に": [[2, 9, "trap"], [5, 12, "trap"]],
	"ワナと泉（追いうち・命びろい）": [[10, 14, "trap"], [13, 6, "trap"], [9, 13, "path"], [13, 11, "spring"]],
	"ねばねば床を巣の手前に": [[10, 14, "sticky"], [13, 7, "sticky"]],
	"ふれあい広場を静かな所に": [[7, 8, "plaza"]],
	"ふれあい広場を巣の近くに": [[9, 15, "plaza"]],
	"風の道で ひとまわり": [[8, 5, "wind_r"], [8, 13, "wind_l"]],
	"風の道で 帰り道をふさぐ": [[8, 5, "wind_r"], [8, 13, "wind_r"]],
	"からくり舞台を入口の部屋に": [[7, 8, "stage"]],
	"まぼろしの宝箱を奥に": [[12, 9, "mirage"]],
	"魔法陣で 道のとちゅうから奥へ": [[10, 5, "warp"], [9, 17, "warp"]],
	"魔法陣で 入口からすぐ奥へ": [[4, 9, "warp"], [9, 16, "warp"]],
}

static func at(x: int, y: int) -> int:
	return y * W + x

# おてほん回り道から、宝箱と魔物の巣だけを置き直す
static func base() -> Array:
	var g: Array = Core.defaultRooms()
	for i in g.size():
		if g[i] == "treasure" or g[i] == "lair":
			g[i] = "path"
	return g

static func layouts(seed: int) -> Dictionary:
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
	# 奥引き込みに、連携のパーツか 社員の道具を足す（場所のよい例と、わるい例）
	for n in EXTRA:
		var g := deep.duplicate()
		for e in EXTRA[n]:
			g[at(e[0], e[1])] = e[2]
		out[n] = g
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

# 1つの置き方・魔物の強さで SEEDS 回歩かせた合計
func measure(n: String, monster_power: float) -> Dictionary:
	var s := {"visitors": 0, "defeated": 0, "back": 0, "souls": 0.0, "vitaHurt": 0.0, "vitaKill": 0.0, "quick": 0, "drops": 0.0, "treasure": 0.0, "reviews": 0.0, "nrev": 0, "chain": 0, "against": 0, "pinch": 0, "satisfied": 0, "stressed": 0, "bored": 0, "early": 0, "rescued": 0, "thrill": 0.0}
	for k in SEEDS:
		var ls := layouts(1000 + k * 7919)
		var d := {"kind": "cave", "size": 3, "rooms": ls[n], "entranceWide": false}
		var chest := {"coins": 6, "potion": 3, "sword": 2}
		var sim := Sim.run({"rooms": ls[n], "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": VISITORS, "level": LEVEL, "monsterPower": monster_power, "bossPower": BOSS_POWER,
			"chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "layout|%d" % k, "dark": false, "mix": null, "toolLv": TOOL_LV})
		var c: Dictionary = sim.counts
		s.visitors += VISITORS
		s.defeated += int(c.defeated)
		s.back += VISITORS - int(c.defeated)
		for o in ["pinch", "satisfied", "stressed", "bored"]:
			s[o] += int(c[o])
		var cr: Dictionary = sim.carry
		var vm := Core.vitaFromSim(sim)
		s.vitaHurt += float(vm.hurt)
		s.vitaKill += float(vm.kill)
		s.quick += int(vm.quick)
		s.souls += (float(vm.hurt) + float(vm.kill)) * Core.VITA.base
		s.rescued += int(cr.rescued)
		s.drops += Core.escapeDrops(c, LEVEL, int(sim.calm)) + float(sim.springFees)  # 落とし物と、おみやげ
		s.early += int(sim.earlyFled)
		s.treasure += Core.chestCost(sim.taken)
		var rev: Array = Core.monthReviews(c, int(sim.treasureTaken), 0.0, n, k, int(sim.earlyFled) + int(sim.sour), int(cr.seen), int(sim.photos))
		s.thrill += Core.THRILL[Core.thrillKind(float(c.defeated) / VISITORS)]
		for v in rev:
			s.reviews += float(v)
		s.nrev += rev.size()
		s.against += int(sim.againstWind)
		for a in sim.adventurers:
			s.chain += 1 if a.chains.size() else 0
	return s

# 月収（ヴィータ＋落とし物−持ち出された宝）と、評判ぶん（★÷3）を入れた月収
func incomes(s: Dictionary) -> Array:
	var m := float(SEEDS)
	var star: float = s.reviews / maxf(1, s.nrev)
	var raw: float = (s.souls + s.drops - s.treasure) / m
	return [raw, star, raw * star / 3.0]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := "user://layout-compare.md"
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_path = args[i + 1]
	var names := ["適当配置", "入口固め", "奥引き込み"]
	var sum := {}
	for n in names:
		sum[n] = measure(n, MONSTER_POWER)
	var md := PackedStringArray()
	md.append("# 配置くらべ（同じ広さ・同じ魔物・同じ宝で、置き方だけ変える）")
	md.append("")
	md.append("`godot/tools/layout_compare.gd` で作った報告。おてほん回り道（中くらい）に、宝箱2つ・魔物の巣2つを置き方だけ変えて、冒険者Lv%d を%d人ずつ %d回歩かせた平均（1回＝1か月ぶん）。魔物の強さ%d・ボス%d。宝は銀貨6・回復薬3・鉄の剣2。ヴィータは ふつうの月のねだん（1ヴィータ＝%s魔貨）で数えた。" % [LEVEL, VISITORS, SEEDS, int(MONSTER_POWER), int(BOSS_POWER), Core.js_str(Core.VITA.base)])
	md.append("")
	md.append("- 適当配置：歩ける床のどこかに置く（ヴィータ変換器も。種で決まる）")
	md.append("- 入口固め：入口すぐの部屋に 巣2つと宝箱2つ（ヴィータ変換器も入口のそば）")
	md.append("- 奥引き込み：入口の部屋は かざり、長い道に休けい所、宝箱と巣は奥（ボスと奥の部屋のそば）。ヴィータ変換器はボスのそば")
	md.append("")
	md.append("| 置き方 | 月収（ヴィータ＋落とし物−持ち出された宝） | ヴィータ（ダメージで） | ヴィータ（倒して上乗せ） | すぐ帰ってヴィータ0 | 落とし物 | 持ち出された宝 | 死亡率 | 帰還率 | ピンチで逃げた | 入口でいきなり逃げた | 仲間が連れ帰った | 口コミ★ | 口コミの広がり | 評判で来る人の倍率（★÷3） | 評判ぶんを入れた月収 |")
	md.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	var m := float(SEEDS)
	for n in names:
		var s: Dictionary = sum[n]
		var inc := incomes(s)
		md.append("| %s | %d | %d | %d | %d%% | %d | %d | %d%% | %d%% | %d%% | %d%% | %d%% | %.2f | ×%.2f | ×%.2f | %d |" % [n, roundi(inc[0]), roundi(s.vitaHurt / m), roundi(s.vitaKill / m), roundi(100.0 * s.quick / s.visitors), roundi(s.drops / m), roundi(s.treasure / m),
			roundi(100.0 * s.defeated / s.visitors), roundi(100.0 * s.back / s.visitors), roundi(100.0 * s.pinch / s.visitors), roundi(100.0 * s.early / s.visitors), roundi(100.0 * s.rescued / s.visitors), inc[1], s.thrill / m, inc[1] / 3.0, roundi(inc[2])])
	var r_inc: float = incomes(sum["適当配置"])[2]
	var d_inc: float = incomes(sum["奥引き込み"])[2]
	md.append("")
	md.append("- 奥引き込みは適当配置より、評判ぶんを入れた月収が %+d%%。" % roundi((d_inc / maxf(1, r_inc) - 1) * 100))
	md.append("- ゲームでは、店の評価（口コミの★の平均）÷3 の割合で来る人がふえる・へる（`dungeonDemand`）。評判ぶんを入れた月収は、その倍率をかけたもの。")
	md.append("- 入口でいきなり逃げた：入口のすぐ近く（歩いたマスが5以下）で倒されそうになり、出口へ逃げた人。ヴィータはとれず、あわてて落とし物をし、口コミは★2。")
	md.append("- すぐ帰ってヴィータ0：入口のそば（%dマス以内）で帰った人。入口で帰すダンジョンは稼げない。" % int(Core.VITA_RULE.early))
	md.append("")
	md.append("## 魔物の強さを変えると（奥引き込み）")
	md.append("")
	md.append("同じ奥引き込みの置き方で、魔物の強さだけを変えた。どの死亡率がいちばん得かを見る。")
	md.append("")
	md.append("| 魔物の強さ | 死亡率 | ヴィータ（ダメージで） | ヴィータ（倒して上乗せ） | 月収 | 口コミ★ | 評判ぶんを入れた月収 |")
	md.append("|---|---|---|---|---|---|---|")
	for p in [10, 20, 30, 40, 55, 70, 90]:
		var s := measure("奥引き込み", float(p))
		var inc := incomes(s)
		md.append("| %d | %d%% | %d | %d | %d | %.2f | %d |" % [p, roundi(100.0 * s.defeated / s.visitors), roundi(s.vitaHurt / m), roundi(s.vitaKill / m), roundi(inc[0]), inc[1], roundi(inc[2])])
	md.append("")
	md.append("## 奥引き込みに、連携のパーツや社員の道具を足すと")
	md.append("")
	md.append("| 足すもの | 連携が決まった人 | 死亡率 | つかれて帰った | 口コミ★ | 評判ぶんを入れた月収 | 足す前との差 |")
	md.append("|---|---|---|---|---|---|---|")
	var base_inc: float = incomes(sum["奥引き込み"])[2]
	for n in ["奥引き込み"] + EXTRA.keys():
		var s: Dictionary = sum[n] if sum.has(n) else measure(n, MONSTER_POWER)
		var inc := incomes(s)
		md.append("| %s | %d%% | %d%% | %d%% | %.2f | %d | %+d%% |" % ["（足さない）" if n == "奥引き込み" else n, roundi(100.0 * s.chain / s.visitors), roundi(100.0 * s.defeated / s.visitors), roundi(100.0 * s.stressed / s.visitors), inc[1], roundi(inc[2]), roundi((inc[2] / base_inc - 1) * 100)])
	md.append("")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	print("\n".join(md))
	quit(0)
