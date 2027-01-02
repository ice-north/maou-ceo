extends RefCounted
# ためしのほら穴：はじまりの物語のすぐあと、会社を始める前の、最初の遊び（ユーザー指示 2027-01-02）。
# ヴェルが巣を入口に置く → 7人とも すぐ逃げる → 巣だけを奥へ動かす → 同じ7人が、奥まで来る。
# 歩き方は本物の DungeonSim のまま（種を決めてあるので、いつも同じ）。お金・会社の状態・セーブは動かさない。
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const W := Core.GRID_W
const VISITORS := 7  # 物語の「今夜だけで 7人」と同じ
const LEVEL := 2
const POWER := 30.0
# 来る人：タイプ・職業・レベルを決めて渡す（渡さないと、前の人の歩き方で 後ろの人が変わり、「同じ7人」にならない）。特性は種で決まる
const GUESTS := [["treasure", "normal"], ["explorer", "normal"], ["fighter", "warrior"], ["treasure", "thief"], ["explorer", "priest"], ["treasure", "normal"], ["explorer", "mage"]]
const SEED := "try491"
const FRONT := 9 * W + 4  # ヴェルが置いた所（入口の部屋）
const DEEP := [7 * W + 12, 11 * W + 10, 11 * W + 12]  # 動かせる所（奥の部屋）

static func rooms(lair: int) -> Array:
	var g := Core.emptyRooms()
	g[9 * W] = "entrance"
	for r in [[1, 9, 3, 9], [4, 8, 6, 10], [7, 9, 9, 9], [10, 7, 13, 11]]:
		for y in range(r[1], r[3] + 1):
			for x in range(r[0], r[2] + 1):
				g[y * W + x] = "path"
	g[8 * W + 5] = "torch"
	g[7 * W + 10] = "torch"
	g[9 * W + 13] = "treasure"
	if lair >= 0:  # −1：まだ巣を置いていない
		g[lair] = "lair"
	return g

static func store(lair: int) -> Dictionary:
	return {"kind": "cave", "size": 1, "rooms": rooms(lair), "entranceWide": false}

static func run(lair: int, seed := SEED) -> Dictionary:
	var d := store(lair)
	var a := Core.roomArea(d)
	return Sim.run({"rooms": d.rooms, "cols": a.cols, "rows": a.rows, "comfort": Core.roomComfort(d), "visitors": VISITORS, "level": LEVEL, "monsterPower": POWER, "monsterCount": 5, "bossPower": 0.0,
		"chest": {"coins": 10}, "items": Core.chestItemsFor({"coins": 1}), "forge": {}, "seed": seed, "dark": false, "mix": null, "solo": true, "guests": GUESTS.map(func(t): return {"type": t[0], "job": t[1], "level": LEVEL, "trait": ""})})

# 画面と会話に出す数：来た人・奥の部屋まで来た人・倒れた人・ヴィータ
static func result(r: Dictionary) -> Dictionary:
	var v = Core.vitaFromSim(r)
	return {"n": int(r.visitors), "deep": r.adventurers.filter(func(a): return a.steps.any(func(s): return int(s.cell) % W >= 10)).size(), "fled": int(r.counts.pinch), "down": int(r.counts.defeated),
		"vita": int(Core.js_round(v.hurt + v.kill)), "kill": int(Core.js_round(v.kill))}

# 巡回の画面（patrol_view.gd）に渡す形
static func patrol(lair: int, r: Dictionary) -> Dictionary:
	var d := store(lair)
	var a := Core.roomArea(d)
	var n := result(r)
	var rep := {"vita": n.vita, "vitaKill": n.kill, "visitors": n.n}
	return {"rooms": d.rooms, "roomCols": a.cols, "roomRows": a.rows, "roomWidth": W, "lit": Core.roomComfort(d).lit, "walk": Sim.sample(r, VISITORS),
		"garrison": {"slime:lv1": 5} if lair >= 0 else {}, "monsterTotal": 5 if lair >= 0 else 0, "monsterLoss": 0, "rocks": [], "trapKinds": {}, "bossName": null, "bossLevel": null, "bossRace": null, "clerkRace": "", "kind": "cave",
		"monstersLeft": 5 if lair >= 0 else 0, "goodsLeft": 10 - int(r.treasureTaken), "report": rep,
		"actual": {"visitors": n.n, "souls": n.down, "escaped": n.n - n.down, "treasureTaken": int(r.treasureTaken), "monsterLoss": 0, "satisfied": int(r.counts.satisfied), "pinch": n.fled, "stressed": int(r.counts.stressed), "bored": int(r.counts.bored)}}
