extends SceneTree
# 冒険者のシミュレーションのたしかめ：
#   ・ボスの横をすり抜けて、ボスのうしろの宝箱だけ取って帰れない（ボスに勝った人のあとは取れる）
#   ・ボスの手前の宝箱はふつうに取れる
#   ・ボスのうしろの宝箱は、ためしに営業の課題「ボスが守っている宝箱」になる
#   ・階段は1つだけで、いまは床と同じに歩ける
# godot --headless --path godot --script res://tests/sim_test.gd
const Core = preload("res://scripts/core/company_core.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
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
		check(int(strong.treasureTaken) == 0, "ボスのうしろの宝箱は、ボスに勝たないと取れない（部屋の高さ %d・持ち帰り %s）" % [rows, str(strong.treasureTaken)])
		var chest_cell: int = d.rooms.find("treasure")
		var sneaked := 0
		for a in strong.adventurers:
			for st in a.steps:
				if st.cell == chest_cell:
					sneaked += 1
					break
		check(sneaked == 0, "ボスのうしろの宝箱のマスに、だれも行かない（部屋の高さ %d・%d人）" % [rows, sneaked])
		var issues := Sim.issues(strong, d.rooms)
		check(issues.any(func(it): return it.kind == "guarded" and it.cell == chest_cell), "課題に「ボスが守っている宝箱」が出る（部屋の高さ %d）" % rows)
		var weak := run(d, 0.01, "boss-weak-%d" % rows)
		check(weak.bossDown and int(weak.treasureTaken) > 0, "ボスがたおされたあとは、うしろの宝箱も取れる（部屋の高さ %d・たおされた %s・持ち帰り %s）" % [rows, str(weak.bossDown), str(weak.treasureTaken)])
	var front := run(layout(2, false), 9999, "boss-front")
	check(int(front.treasureTaken) > 0, "ボスの手前の宝箱は取れる（持ち帰り %s）" % str(front.treasureTaken))
	# 階段：通り道に置いても歩ける。2つめを置くと前の階段は床になる
	var sd := layout(2, false)
	sd.rooms[5 * W + 5] = "stairs"
	var st_stats: Dictionary = Core.roomStats(sd)
	check(bool(st_stats.ok), "階段を通り道に置いても営業できる（%s）" % st_stats.problem)
	check(Core.walkable("stairs"), "階段は歩ける")
	var with_stairs := run(sd, 9999, "boss-front")
	check(int(with_stairs.treasureTaken) > 0, "階段をこえて宝箱まで行ける")
	var dd := layout(2, false)
	dd["id"] = "d1"
	dd["rocks"] = []
	dd["name"] = "テスト"
	var co := {"dungeons": [dd], "material": 99, "talksSeen": [], "remodeled": false, "unlocks": {"start": 1, "light": 1, "monsters": 1, "comfort": 1, "tricks": 1}}
	var first := Core.placeRoom(co, "d1", 5 * W + 4, "stairs")
	var second := Core.placeRoom(co, "d1", 5 * W + 6, "stairs")
	check(bool(first.ok) and bool(second.ok) and dd.rooms.count("stairs") == 1 and dd.rooms[5 * W + 4] == "path" and co.material == 93, "階段は1つだけ。置き直すと前の階段は床になる（素材3ずつ）")
	var locked_co := {"dungeons": [dd], "material": 99, "talksSeen": [], "remodeled": false, "unlocks": {"start": 1}}
	check(not bool(Core.placeRoom(locked_co, "d1", 5 * W + 3, "stairs").ok), "しかけの段階より前は階段を置けない")
	print("シミュレーションのたしかめ：%d 通った、%d だめ" % [ok, bad])
	quit(1 if bad > 0 else 0)
