extends SceneTree
# 「奥までさそう・帰りにもう一押し」の置き方くらべ（ゲームの数字は変えない）。地図の形と部品の場所だけを変えて、月収などを出す。
#   godot --headless --path godot --script res://tools/home_compare.gd -- [地図 snake|fork] [魔物の数 8,16,32]
const Sim = preload("res://scripts/dungeon_sim.gd")
const Core = preload("res://scripts/core/company_core.gd")
const W := 50
const SEEDS := 8
const VISITORS := 40
const LEVEL := 4
const ONE := 1.875  # 魔物1匹の力（中くらいの魔物）
# 3×3の部屋9つ。snake＝一本道、fork＝まん中の部屋どうしも つながった、ぐるっと回れる形
const ROOMS := [[3, 3], [8, 3], [13, 3], [13, 8], [8, 8], [3, 8], [3, 13], [8, 13], [13, 13]]
const LINKS := {"snake": [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 6], [6, 7], [7, 8]],
	"fork": [[0, 1], [1, 2], [2, 3], [0, 5], [1, 4], [3, 4], [4, 5], [5, 6], [6, 7], [4, 7], [3, 8], [7, 8]]}
# 部屋ごとに置く物（どれも かざり3・休1・泉1・宝2。ちがうのは魔物とワナ）
const BASE := [[], ["decor"], [], ["bench"], ["decor"], [], ["decor", "spring"], ["treasure", "treasure"]]
const PLANS := {
	"入口に大勢": {0: ["lair", "lair"], 1: ["lair", "lair"]},
	"入口で出迎え": {0: ["trap", "lair"], 1: ["trap", "lair"], 2: ["trap"]},
	"奥に巣1つ": {1: ["trap"], 3: ["trap"], 5: ["trap"], 7: ["lair"]},
	"奥に巣2つ": {1: ["trap"], 3: ["trap"], 5: ["trap", "lair"], 7: ["lair"]},
	"奥に巣3つ": {1: ["trap"], 3: ["trap"], 5: ["trap", "lair"], 6: ["lair"], 7: ["lair"]},
	"奥に巣4つ": {1: ["trap"], 3: ["trap"], 4: ["lair"], 5: ["trap", "lair"], 6: ["lair"], 7: ["lair"]},
	"巣2・ワナは帰り用": {1: ["backtrap"], 3: ["backtrap"], 5: ["backtrap", "lair"], 7: ["lair"]},
	"巣1伏兵1・ワナ行き": {1: ["trap"], 3: ["trap"], 5: ["trap", "ambush"], 7: ["lair"]},
	"巣1伏兵1・ワナ帰り": {1: ["backtrap"], 3: ["backtrap"], 5: ["backtrap", "ambush"], 7: ["lair"]},
	"巣1伏兵1・行き1帰り2": {1: ["backtrap"], 3: ["trap"], 5: ["backtrap", "ambush"], 7: ["lair"]},
	"巣2伏兵1・ワナ行き2帰り1": {1: ["trap"], 3: ["backtrap", "ambush"], 5: ["trap", "lair"], 7: ["lair"]},
	"巣3・ワナ行き1帰り2": {1: ["backtrap"], 3: ["backtrap"], 5: ["trap", "lair"], 6: ["lair"], 7: ["lair"]},
	"帰りワナ6": {0: ["backtrap", "backtrap"], 1: ["backtrap", "backtrap"], 3: ["backtrap"], 5: ["backtrap", "lair"], 7: ["lair"]},
	"やりすぎ": {0: ["backtrap"], 1: ["backtrap", "ambush"], 2: ["backtrap"], 3: ["backtrap", "ambush"], 4: ["backtrap"], 5: ["backtrap", "ambush"], 6: ["lair"], 7: ["lair"]},
}

static func build(shape: String, put: Dictionary) -> Array:
	var g: Array = Core.emptyRooms()
	for r in ROOMS:
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				g[(r[1] + dy) * W + r[0] + dx] = "path"
	for l in LINKS[shape]:
		var a: Array = ROOMS[l[0]]
		var b: Array = ROOMS[l[1]]
		var x: int = a[0]
		var y: int = a[1]
		while x != b[0] or y != b[1]:
			if x != b[0]:
				x += signi(b[0] - x)
			else:
				y += signi(b[1] - y)
			if g[y * W + x] == "":
				g[y * W + x] = "path"
	g[3 * W] = "entrance"
	g[3 * W + 1] = "path"
	for i in [1, 3, 5, 7]:
		g[(ROOMS[i][1] - 1) * W + ROOMS[i][0] - 1] = "torch"
	g[13 * W + 13] = "boss"
	g[14 * W + 12] = "converter"
	for i in BASE.size():
		var parts: Array = put.get(i, []) + BASE[i]
		for j in parts.size():
			var off: Array = [[0, 0], [0, 1], [1, -1], [1, 1]][j]
			g[(ROOMS[i][1] + off[1]) * W + ROOMS[i][0] + off[0]] = parts[j]
	return g

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var shape: String = args[0] if args.size() else "snake"
	for n in (args[1] if args.size() > 1 else "8,16,32").split(","):
		for p in PLANS:
			var g := build(shape, PLANS[p])
			var d := {"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}
			var o := {"in": 0.0, "pinch": 0.0, "down": 0.0, "star": 0.0, "early": 0.0, "home": 0.0, "wary": 0.0, "tempt": 0.0}
			for k in SEEDS:
				var chest := {"coins": 6, "potion": 3, "sword": 2}
				var sim := Sim.run({"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort(d), "visitors": VISITORS, "level": LEVEL, "monsterPower": ONE * int(n), "monsterCount": int(n), "bossPower": 5.0,
					"chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "home|%d" % k, "dark": false, "mix": null})
				var vm := Core.vitaFromSim(sim)
				var rev: Array = Core.monthReviews(sim.counts, int(sim.treasureTaken), 0.0, p, k, int(sim.earlyFled) + int(sim.sour), int(sim.carry.seen), int(sim.photos))
				var sum := 0.0
				for v in rev:
					sum += float(v)
				var star := sum / maxi(1, rev.size())
				o["in"] += ((float(vm.hurt) + float(vm.kill)) * Core.VITA.base + Core.escapeDrops(sim.counts, LEVEL, int(sim.calm)) - Core.chestCost(sim.taken)) * star / 3.0 / SEEDS
				o.star += star / SEEDS
				o.pinch += sim.counts.pinch * 100.0 / VISITORS / SEEDS
				o.down += sim.counts.defeated * 100.0 / VISITORS / SEEDS
				o.early += sim.earlyFled * 100.0 / VISITORS / SEEDS
				o.wary += sim.wary * 100.0 / VISITORS / SEEDS
				o.tempt += sim.tempted * 100.0 / VISITORS / SEEDS
				o.home += sim.homeFalls * 100.0 / VISITORS / SEEDS
			print("R %s 魔物%s %s：月収%d ピンチ%d%% 倒れ%d%%（帰り%d%%） 入口で逃げ%d%% 自分で引き返す%d%% 宝につられる%d%% ★%.1f" % [shape, n, p, o["in"], o.pinch, o.down, o.home, o.early, o.wary, o.tempt, o.star])
	quit()
