extends SceneTree
# 冒険者の動きの点検（ゲームの数字は変えない）。性格・好みごとに、引き返す・宝・ボス・満足の割合を出し、宝や魔物をなくしたときとくらべる
#   godot --headless --path godot --script res://tools/walker_report.gd -- snake（または fork）
const HC = preload("res://tools/home_compare.gd")
const Sim = preload("res://scripts/dungeon_sim.gd")
const Core = preload("res://scripts/core/company_core.gd")
func sims(g: Array, n := 16, extra := {}) -> Array:
	var out: Array = []
	for k in 8:
		var chest := {"coins": 12, "potion": 8, "sword": 6}
		var inp := {"rooms": g, "cols": 20, "rows": 20, "comfort": Core.roomComfort({"kind": "cave", "size": 3, "rooms": g, "entranceWide": false}), "visitors": 40, "level": 4, "monsterPower": 1.875 * n, "monsterCount": n, "bossPower": 5.0, "chest": chest, "items": Core.chestItemsFor(chest), "forge": {}, "seed": "diag|%d" % k, "dark": false, "mix": null}
		inp.merge(extra, true)
		out.append(Sim.run(inp))
	return out
func row(label: String, list: Array) -> void:
	var n := maxf(1, list.size()); var o := {"wary": 0, "tempt": 0, "rest": 0, "loot": 0, "boss": 0, "def": 0, "cells": 0, "steps": 0, "pinch": 0, "sat": 0, "bored": 0, "str": 0, "deadEnd": 0}
	for a in list:
		o.wary += int(a.wary); o.tempt += int(a.tempted); o.cells += a.cells; o.steps += a.stepCount
		o.def += int(a.outcome == "defeated"); o.pinch += int(a.outcome == "pinch"); o.sat += int(a.outcome == "satisfied"); o.bored += int(a.outcome == "bored"); o.str += int(a.outcome == "stressed")
		o.rest += int(a.steps.any(func(s): return s.event == "seekrest")); o.loot += int(a.steps.any(func(s): return s.event == "loot")); o.boss += int(a.steps.any(func(s): return s.get("opponent", "") == "boss"))
		o.deadEnd += int(a.steps.any(func(s): return s.event == "deadEnd"))
	print("D %-14s 人%3d 引返%3d%% つられ%2d%% 休へ%2d%% 宝%3d%% ボス%2d%% 倒%2d%% ピンチ%2d%% 満足%2d%% 物足%2d%% 疲%2d%% マス%2d 歩%2d" % [label, n, o.wary*100/n, o.tempt*100/n, o.rest*100/n, o.loot*100/n, o.boss*100/n, o.def*100/n, o.pinch*100/n, o.sat*100/n, o.bored*100/n, o.str*100/n, o.cells/n, o.steps/n])
func all(ss: Array) -> Array:
	var l: Array = []
	for s in ss: l.append_array(s.adventurers)
	return l
func at(g: Array, room: int, off: Array, part: String) -> Array:
	var h := g.duplicate(); h[(HC.ROOMS[room][1] + off[1]) * 50 + HC.ROOMS[room][0] + off[0]] = part; return h
func _init() -> void:
	for shape in OS.get_cmdline_user_args():
		var g := HC.build(shape, HC.PLANS["奥に巣2つ"])
		var l := all(sims(g))
		print("D == ", shape); row("ぜんたい", l)
		for t in Sim.TRAITS: row("性格 " + Sim.TRAITS[t].name, l.filter(func(a): return a.trait == t))
		for t in Sim.TYPES: row("好み " + Sim.TYPES[t].name, l.filter(func(a): return a.type == t))
		row("泉なし", all(sims(g.map(func(p): return "path" if p in ["spring", "bench"] else p))))
		row("手前に道しるべ", all(sims(at(g, 4, [1, 1], "sign"))))
		for v in [["宝を手前に", at(at(g.map(func(p): return "path" if p == "treasure" else p), 1, [-1, 1], "treasure"), 1, [0, 1], "treasure"), 16], ["宝なし", g.map(func(p): return "path" if p == "treasure" else p), 16], ["魔物なし", g, 0]]:
			var q := all(sims(v[1], v[2]))
			row(v[0], q)
			for t in Sim.TYPES: row("  " + v[0] + Sim.TYPES[t].name, q.filter(func(a): return a.type == t))
	quit()
