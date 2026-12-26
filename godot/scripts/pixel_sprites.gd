extends RefCounted
# ファミコン風のちびキャラ（32×32ドット）。pixel-sprites.js の書き写し（同じドットになることを tests/sprite_compare.gd で確かめる）。
#   冒険者と人の形の魔物・ボスは 下・上・横（左は横の反転）×歩く2コマ。ほかは向きのない2コマ。
#   1枚は PackedStringArray（1024マス、色の文字列。空は ""）。画面には texture() で 4倍の ImageTexture にして描く。

const JsMath = preload("res://scripts/core/js_math.gd")

const S := 32
const OUT := "#1a1220"
const EYE := "#1a1220"
const WHITE := "#f8f8f0"

const IDS := ["adv_warrior", "adv_treasure", "adv_explorer", "adv_mage", "adv_priest", "zombie", "skeleton", "boss_goblin", "boss_oni",
	"slime", "bat", "snake", "rat", "spider", "ghost", "gargoyle", "boss_slime", "boss_undead", "boss_dragon"]
const DIRECTIONAL := ["adv_warrior", "adv_treasure", "adv_explorer", "adv_mage", "adv_priest", "zombie", "skeleton", "boss_goblin", "boss_oni"]
# 冒険者の絵は職業で決める（ノーマル＝旅人・戦士・魔法使い・僧侶・シーフ＝バンダナと袋）
const ADVENTURER := {"normal": "adv_explorer", "warrior": "adv_warrior", "mage": "adv_mage", "priest": "adv_priest", "thief": "adv_thief"}
const BOSS := {"大スライム": "boss_slime", "ゴブリン": "boss_goblin", "鬼族": "boss_oni", "死霊族": "boss_undead", "竜族": "boss_dragon",
	# あとから足した種族は、ユーザーが描いた絵（ART）
	"インプ": "boss_imp", "ハーピー": "boss_harpy", "ダークエルフ": "boss_darkelf", "ドワーフ": "boss_dwarf", "ウェアウルフ": "boss_werewolf", "ミノタウロス": "boss_minotaur",
	"魔女": "boss_witch", "セイレーン": "boss_siren", "ヴァンパイア": "boss_vampire", "サキュバス": "boss_succubus", "亡霊騎士": "boss_ghostknight", "リッチ": "boss_lich",
	"ゴーレム": "boss_golem", "オーク": "boss_orc", "ミイラ": "boss_mummy", "ネクロマンサー": "boss_necromancer", "アルラウネ": "boss_alraune", "ケットシー": "boss_catsith", "雪女": "boss_yukionna", "魔王の一族": "boss_vel"}
# ユーザーが描いたドット絵（art/unit_<id>.png、128×128）。コードで描く絵の代わりに使う。歩くコマはなく、left は横の反転
const ART := {"boss_imp": "unit_boss_imp", "boss_harpy": "unit_boss_harpy", "boss_darkelf": "unit_boss_darkelf", "boss_dwarf": "unit_boss_dwarf",
	"boss_werewolf": "unit_boss_werewolf", "boss_minotaur": "unit_boss_minotaur", "boss_witch": "unit_boss_witch", "boss_siren": "unit_boss_siren",
	"boss_vampire": "unit_boss_vampire", "boss_succubus": "unit_boss_succubus", "boss_ghostknight": "unit_boss_ghostknight", "boss_lich": "unit_boss_lich",
	"boss_golem": "unit_boss_golem", "boss_orc": "unit_boss_orc", "boss_mummy": "unit_boss_mummy", "boss_necromancer": "unit_boss_necromancer", "boss_alraune": "unit_boss_alraune", "boss_catsith": "unit_boss_catsith", "boss_yukionna": "unit_boss_yukionna", "boss_vel": "unit_boss_vel",
	"adv_thief": "unit_adv_thief"}
const GEMS := {"none": "#7d7686", "normal": "#8fb0c8", "silver": "#dfe3ee", "gold": "#e2b64a", "rainbow": "#c27ad6"}

static var memo := {}
static var textures := {}

static func _round(x: float) -> int:
	return int(floor(x + 0.5))

static func blank() -> PackedStringArray:
	var b := PackedStringArray()
	b.resize(S * S)
	return b

static func sset(b: PackedStringArray, x: float, y: float, c: String) -> void:
	var xi := _round(x)
	var yi := _round(y)
	if xi >= 0 and yi >= 0 and xi < S and yi < S:
		b[yi * S + xi] = c

static func rect(b: PackedStringArray, x: float, y: float, w: int, h: int, c: String) -> void:
	for j in h:
		for i in w:
			sset(b, x + i, y + j, c)

static func oval(b: PackedStringArray, cx: float, cy: float, rx: float, ry: float, c: String, clip := S) -> void:
	var y := 0
	while y < S and y <= clip:
		for x in S:
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1:
				sset(b, x, y, c)
		y += 1

static func _side(px: float, py: float, qx: float, qy: float, rx: float, ry: float) -> float:
	return (px - rx) * (qy - ry) - (qx - rx) * (py - ry)

static func tri(b: PackedStringArray, ax: float, ay: float, bx: float, by: float, cx: float, cy: float, c: String) -> void:
	for y in S:
		for x in S:
			var px := x + 0.5
			var py := y + 0.5
			var d1 := _side(px, py, ax, ay, bx, by)
			var d2 := _side(px, py, bx, by, cx, cy)
			var d3 := _side(px, py, cx, cy, ax, ay)
			if not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0)):
				sset(b, x, y, c)

static func _hex(v: int) -> String:
	return "%02x" % v

static func shade(hex: String, k: float) -> String:
	var n := hex.substr(1).hex_to_int()
	var out := "#"
	for sh in [16, 8, 0]:
		out += _hex(clampi(_round(((n >> sh) & 255) * k), 0, 255))
	return out

static func mix(hex: String, to: String, k: float) -> String:
	var a := hex.substr(1).hex_to_int()
	var b := to.substr(1).hex_to_int()
	var out := "#"
	for sh in [16, 8, 0]:
		out += _hex(_round(((a >> sh) & 255) * (1 - k) + ((b >> sh) & 255) * k))
	return out

# 仕上げ（左上から光）：色のまとまりごとに左上のふちを明るく、右下を暗く、内がわにもう1段うすいかげ。ふちどりは右下が濃い
static func finish(p: PackedStringArray) -> PackedStringArray:
	var count := {}
	for c in p:
		if c != "":
			count[c] = count.get(c, 0) + 1
	var at := func(x: int, y: int) -> String:
		return p[y * S + x] if x >= 0 and y >= 0 and x < S and y < S else ""
	var tiny := func(c: String) -> bool:
		return c == EYE or c == WHITE or count.get(c, 0) < 8
	var next := p.duplicate()
	for y in S:
		for x in S:
			var c: String = p[y * S + x]
			if c == "" or tiny.call(c):
				continue
			var same := func(dx: int, dy: int) -> bool:
				var n: String = at.call(x + dx, y + dy)
				return n == c or (n != "" and tiny.call(n))
			if not same.call(1, 0) or not same.call(0, 1):
				next[y * S + x] = mix(shade(c, 0.7), "#2a1838", 0.18)
			elif not same.call(-1, 0) or not same.call(0, -1):
				next[y * S + x] = mix(c, "#fff6dc", 0.24)
			elif at.call(x + 2, y) == "" or at.call(x, y + 2) == "":
				next[y * S + x] = shade(c, 0.87)
	var out := next.duplicate()
	for y in S:
		for x in S:
			if next[y * S + x] != "":
				continue
			var right: String = at.call(x + 1, y)
			var down: String = at.call(x, y + 1)
			var left: String = at.call(x - 1, y)
			var up: String = at.call(x, y - 1)
			if right == "" and down == "" and left == "" and up == "":
				continue
			out[y * S + x] = OUT if left != "" or up != "" else mix(shade(right if right != "" else down, 0.42), OUT, 0.35)
	return out

# ===== 人の形（冒険者・ゾンビ・ガイコツ・ゴブリン・鬼） =====
const ADV := {
	"warrior": {"skin": "#f0b888", "hair": "#a8b0c0", "tunic": "#c03838", "belt": "#704020", "pants": "#604030", "boots": "#40281c", "collar": "#e0b030", "blush": "#e88878"},
	"treasure": {"skin": "#f0b888", "hair": "#6a4020", "tunic": "#8a5a30", "collar": "#e8d8b0", "sleeve": "#e8d8b0", "pants": "#505878", "boots": "#40281c", "blush": "#e88878"},
	"explorer": {"skin": "#f0b888", "hair": "#c08038", "tunic": "#3890a0", "belt": "#704020", "pants": "#b09860", "boots": "#503020", "blush": "#e88878"},
	"mage": {"skin": "#f0b888", "hair": "#d8c8e8", "tunic": "#5a3a90", "collar": "#e0b030", "sleeve": "#5a3a90", "pants": "#4a2e78", "boots": "#2a1a40", "blush": "#e88878"},
	"priest": {"skin": "#f0b888", "hair": "#d8a060", "tunic": "#e8e4dc", "collar": "#3868b8", "belt": "#3868b8", "sleeve": "#e8e4dc", "pants": "#d0ccc4", "boots": "#5a4838", "blush": "#e88878"},
	"zombie": {"skin": "#88b070", "hair": "#3a3a30", "tunic": "#4a5a80", "pants": "#3a3850", "boots": "#2a2420", "eye": "#f04848"},
	"skeleton": {"skin": "#e8e0c8", "hair": "#e8e0c8", "tunic": "#e8e0c8", "pants": "#e8e0c8", "boots": "#c8c0a8", "sleeve": "#e8e0c8", "noEyes": true},
	"goblin": {"skin": "#70a040", "hair": "#70a040", "tunic": "#7a5030", "belt": "#503018", "pants": "#5a4028", "boots": "#3a2818", "eye": "#f8d848"},
	"oni": {"skin": "#c84838", "hair": "#2a1a20", "tunic": "#e0b030", "belt": "#2a1a20", "pants": "#e0b030", "boots": "#2a1a20", "sleeve": "#c84838", "eye": "#f8f0a0"},
}

static func _behind(id: String, b: PackedStringArray, dir: String, _f: int) -> void:
	match id:
		"warrior":
			if dir == "up":
				rect(b, 9, 18, 14, 8, "#3858b8"); sset(b, 16, 21, "#e0b030"); sset(b, 16, 22, "#e0b030")
		"treasure":
			if dir == "down": oval(b, 24, 16, 5, 5, "#d8c090")
			if dir == "side": oval(b, 9, 18, 5, 6, "#d8c090")
		"explorer":
			if dir == "down":
				rect(b, 7, 18, 3, 6, "#8a5a30"); rect(b, 22, 18, 3, 6, "#8a5a30")
			if dir == "side": rect(b, 7, 17, 6, 8, "#8a5a30")
		"mage":
			if dir == "up": rect(b, 10, 18, 12, 9, "#4a2e78")
		"priest":
			if dir == "up":
				rect(b, 10, 18, 12, 9, "#e8e4dc"); rect(b, 15, 19, 2, 6, "#3868b8"); rect(b, 13, 21, 6, 2, "#3868b8")

static func _head(id: String, b: PackedStringArray, dir: String, _f: int) -> void:
	match id:
		"warrior":
			rect(b, 8, 8, 17, 1, "#7880a0")
			if dir != "side": rect(b, 15, 1, 2, 3, "#d84040")
			else: rect(b, 11, 1, 3, 3, "#d84040")
		"treasure":
			rect(b, 8, 4, 17, 4, "#38a048")
			if dir == "down": rect(b, 9, 4, 15, 1, "#58c068")
			if dir == "side":
				rect(b, 5, 7, 4, 2, "#38a048"); rect(b, 4, 9, 3, 2, "#38a048")
			if dir == "up":
				rect(b, 13, 8, 6, 2, "#38a048"); rect(b, 14, 10, 2, 3, "#38a048")
		"explorer":
			oval(b, 16, 6, 12.5, 2.6, "#8a6030"); oval(b, 16, 4, 7, 3.5, "#8a6030"); rect(b, 9, 5, 15, 1, "#c04030")
			if dir == "side": rect(b, 4, 6, 4, 1, "#8a6030")
		"mage":
			# とんがり帽子
			oval(b, 16, 6, 12, 2.4, "#4a2e78")
			if dir == "side": tri(b, 9, 5, 22, 5, 7, -3, "#5a3a90")
			else: tri(b, 9, 5, 23, 5, 18, -4, "#5a3a90")
			rect(b, 10, 4, 12, 1, "#e0b030")
		"priest":
			# 青いふちの白い帽子
			rect(b, 9, 2, 14, 5, "#e8e4dc"); rect(b, 9, 6, 14, 1, "#3868b8")
			if dir != "up": rect(b, 15, 2, 2, 4, "#e0b030"); rect(b, 14, 3, 4, 1, "#e0b030")
		"goblin":
			if dir != "side":
				tri(b, 8, 10, 1, 6, 8, 14, "#70a040"); tri(b, 24, 10, 31, 6, 24, 14, "#70a040")
			else: tri(b, 10, 10, 3, 5, 9, 14, "#70a040")
		"oni":
			if dir != "side":
				tri(b, 9, 6, 8, -1, 12, 4, "#f0e8d0"); tri(b, 23, 6, 24, -1, 20, 4, "#f0e8d0")
			else: tri(b, 14, 4, 15, -2, 18, 3, "#f0e8d0")

static func _face(id: String, b: PackedStringArray, dir: String, _f: int) -> void:
	match id:
		"zombie":
			if dir == "down": rect(b, 14, 16, 4, 1, "#405030")
		"skeleton":
			if dir == "side":
				rect(b, 19, 11, 3, 3, EYE); rect(b, 21, 16, 3, 1, EYE)
			else:
				rect(b, 11, 11, 4, 3, EYE); rect(b, 17, 11, 4, 3, EYE); rect(b, 13, 16, 6, 1, EYE); sset(b, 15, 15, EYE)
		"goblin":
			if dir == "down":
				rect(b, 13, 16, 6, 1, "#304818"); sset(b, 13, 17, WHITE); sset(b, 18, 17, WHITE)
		"oni":
			if dir == "down":
				rect(b, 13, 16, 6, 1, "#5a1810"); sset(b, 13, 15, WHITE); sset(b, 18, 15, WHITE)

static func _front(id: String, b: PackedStringArray, dir: String, f: int) -> void:
	match id:
		"warrior":
			if dir == "down":
				rect(b, 4, 19, 6, 7, "#3858b8"); rect(b, 6, 21, 2, 2, "#e0b030"); rect(b, 24, 11, 2, 11, "#e0e8f0"); rect(b, 22, 21, 6, 1, "#e0b030"); rect(b, 24, 22, 2, 2, "#704020")
			elif dir == "side":
				var y := 8 if f == 0 else 9
				rect(b, 21, y, 2, 12, "#e0e8f0"); rect(b, 19, y + 11, 6, 1, "#e0b030"); rect(b, 21, y + 12, 2, 2, "#704020")
			else:
				rect(b, 23, 12, 2, 10, "#e0e8f0"); rect(b, 21, 21, 6, 1, "#e0b030")
		"treasure":
			if dir == "up":
				oval(b, 16, 21, 8, 7, "#d8c090"); rect(b, 14, 14, 4, 2, "#a08850"); sset(b, 16, 22, "#e0b030"); sset(b, 17, 22, "#e0b030")
			if dir == "down":
				sset(b, 24, 13, "#a08850"); sset(b, 25, 13, "#a08850")
		"explorer":
			if dir == "up":
				rect(b, 10, 17, 12, 9, "#8a5a30"); rect(b, 11, 18, 10, 1, "#a87040"); rect(b, 15, 20, 2, 2, "#e0b030")
			if dir == "side":
				var y := 24 if f == 0 else 25
				rect(b, 20, y, 1, 2, "#40281c"); rect(b, 19, y + 2, 3, 3, "#f8d848"); sset(b, 20, y + 3, WHITE)
			if dir == "down":
				rect(b, 22, 25, 1, 1, "#40281c"); rect(b, 21, 26, 3, 3, "#f8d848"); sset(b, 22, 27, WHITE)
		"mage":
			# 先に玉のついた杖
			if dir == "down":
				rect(b, 24, 10, 2, 16, "#8a5a30"); oval(b, 25, 8, 2.5, 2.5, "#68d8f8"); sset(b, 24, 7, WHITE)
			elif dir == "side":
				var y := 7 if f == 0 else 8
				rect(b, 21, y + 2, 2, 16, "#8a5a30"); oval(b, 22, y, 2.5, 2.5, "#68d8f8"); sset(b, 21, y - 1, WHITE)
			else:
				rect(b, 23, 11, 2, 14, "#8a5a30"); oval(b, 24, 9, 2.5, 2.5, "#68d8f8")
		"priest":
			# 金の十字の杖
			if dir == "down":
				rect(b, 24, 9, 2, 17, "#e0b030"); rect(b, 22, 11, 6, 2, "#e0b030")
				rect(b, 15, 20, 2, 5, "#3868b8")
			elif dir == "side":
				var y := 7 if f == 0 else 8
				rect(b, 21, y, 2, 17, "#e0b030"); rect(b, 19, y + 2, 6, 2, "#e0b030")
			else:
				rect(b, 23, 10, 2, 15, "#e0b030"); rect(b, 21, 12, 6, 2, "#e0b030")
		"zombie":
			if dir == "down":
				sset(b, 12, 22, "#88b070"); sset(b, 19, 24, "#88b070")
		"skeleton":
			var x0 := 12 if dir == "side" else 11
			var w := 8 if dir == "side" else 10
			var y := 20
			while y < 25:
				rect(b, x0 + 1, y, w - 2, 1, "#5a5048")
				y += 2
		"goblin":
			if dir == "down":
				rect(b, 23, 13, 3, 11, "#8a6030"); rect(b, 22, 11, 5, 4, "#8a6030")
			if dir == "side": rect(b, 20, 9, 3, 13, "#8a6030")
		"oni":
			var y := 20
			while y < 26:
				rect(b, 12 if dir == "side" else 11, y, 8 if dir == "side" else 10, 1, "#2a1a20")
				y += 2
			if dir == "down":
				rect(b, 23, 8, 4, 15, "#7880a0")
				var yy := 9
				while yy < 21:
					sset(b, 22, yy, "#c8d0e0"); sset(b, 27, yy, "#c8d0e0")
					yy += 3
			if dir == "side": rect(b, 20, 6, 4, 15, "#7880a0")

static func person(id: String, dir: String, f: int) -> PackedStringArray:
	var o: Dictionary = ADV[id]
	var b := blank()
	var side := dir == "side"
	var up := dir == "up"
	_behind(id, b, dir, f)
	var pants: String = o.pants
	var boots: String = o.boots
	var leg := func(x: int, top: int, length: int) -> void:
		rect(b, x, top, 3, length, pants)
		rect(b, x, top + length, 3, 2, boots)
	if side:
		if f == 0:
			leg.call(12, 25, 3); leg.call(18, 25, 3)
		else:
			leg.call(14, 25, 3); leg.call(16, 25, 2)
	else:
		leg.call(12, 25, 2 if f == 0 else 3); leg.call(17, 25, 3 if f == 0 else 2)
	var tunic: String = o.tunic
	var sleeve: String = o.get("sleeve", tunic)
	var hand: String = o.get("hand", o.skin)
	if side:
		rect(b, 12, 19, 8, 7, tunic)
		if o.has("belt"): rect(b, 12, 23, 8, 1, o.belt)
	else:
		rect(b, 11, 19, 10, 7, tunic)
		if o.has("belt"): rect(b, 11, 23, 10, 1, o.belt)
		if o.has("collar") and not up: rect(b, 14, 19, 4, 1, o.collar)
	if side:
		var ax := 17 if f == 0 else 15
		rect(b, ax, 20, 3, 4, sleeve)
		rect(b, ax + (1 if f == 0 else 0), 24, 2, 2, hand)
	else:
		var l := 4 if f == 0 else 5
		var r := 5 if f == 0 else 4
		rect(b, 9, 20, 2, l, sleeve); rect(b, 9, 20 + l, 2, 1, hand); rect(b, 21, 20, 2, r, sleeve); rect(b, 21, 20 + r, 2, 1, hand)
	var hx := 16
	var hy := 11
	oval(b, hx, hy, 8.5, 8, o.get("hair", o.skin))
	if not up:
		if side:
			oval(b, hx + 2.5, hy + 2, 6, 5.5, o.skin); rect(b, hx + 7, hy + 1, 2, 2, o.skin)
		else:
			oval(b, hx, hy + 2, 7, 5.5, o.skin)
	_head(id, b, dir, f)
	if not up and not o.get("noEyes", false):
		var ec: String = o.get("eye", EYE)
		if side:
			rect(b, hx + 4, hy + 1, 2, 3, ec)
			if not o.has("eye"): sset(b, hx + 4, hy + 1, WHITE)
		else:
			rect(b, hx - 4, hy + 1, 2, 3, ec); rect(b, hx + 2, hy + 1, 2, 3, ec)
			if not o.has("eye"):
				sset(b, hx - 4, hy + 1, WHITE); sset(b, hx + 2, hy + 1, WHITE)
			if o.has("blush"):
				sset(b, hx - 6, hy + 4, o.blush); sset(b, hx + 5, hy + 4, o.blush)
	if not up: _face(id, b, dir, f)
	_front(id, b, dir, f)
	return finish(b)

# ===== 魔物（向きのない2コマ） =====
static func slime(f: int, color: String, light: String, crown := false) -> PackedStringArray:
	var b := blank()
	var cy := 24.0 if f == 0 else 25.5
	var rx := 11.0 if f == 0 else 12.5
	var ry := 10.0 if f == 0 else 8.5
	oval(b, 16, cy, rx, ry, color, 29); oval(b, 11.5, cy - ry * 0.45, 2.6, 2, light, 29); sset(b, 10, _round(cy - ry * 0.55), WHITE)
	var ey := _round(cy - 2)
	rect(b, 12, ey, 2, 3, EYE); rect(b, 18, ey, 2, 3, EYE); sset(b, 12, ey, WHITE); sset(b, 18, ey, WHITE)
	rect(b, 14, ey + 4, 4, 1, shade(color, 0.5))
	if crown:
		var top := _round(cy - ry) - 5
		rect(b, 11, top + 3, 10, 3, "#e0b030"); tri(b, 11, top + 3, 13, top - 1, 14, top + 3, "#e0b030"); tri(b, 14.5, top + 3, 16, top - 2, 17.5, top + 3, "#e0b030"); tri(b, 18, top + 3, 19, top - 1, 21, top + 3, "#e0b030"); sset(b, 16, top + 4, "#d84040")
	return finish(b)

static func bat(f: int) -> PackedStringArray:
	var b := blank()
	var c := "#7048a0"
	var wing := "#583888"
	if f == 0:
		tri(b, 13, 14, 1, 4, 5, 19, wing); tri(b, 19, 14, 31, 4, 27, 19, wing)
	else:
		tri(b, 13, 16, 1, 24, 7, 13, wing); tri(b, 19, 16, 31, 24, 25, 13, wing)
	oval(b, 16, 16, 5, 5, c); tri(b, 11, 13, 12, 7, 15, 12, c); tri(b, 21, 13, 20, 7, 17, 12, c)
	rect(b, 13, 15, 2, 2, "#f04848"); rect(b, 17, 15, 2, 2, "#f04848"); sset(b, 14, 19, WHITE); sset(b, 17, 19, WHITE)
	return finish(b)

static func snake(f: int) -> PackedStringArray:
	var b := blank()
	var c := "#60a038"
	var belly := "#d8d070"
	var hy := 11 if f == 0 else 12
	oval(b, 16, 27, 10, 3.5, c); oval(b, 15, 23.5, 7.5, 3, c); rect(b, 17, hy + 2, 4, 10, c); rect(b, 18, hy + 4, 2, 8, belly)
	oval(b, 19.5, hy, 5.5, 4, c); rect(b, 20, hy - 1, 2, 2, "#f8d848"); sset(b, 21, hy - 1, EYE)
	if f == 1:
		rect(b, 25, hy + 1, 3, 1, "#e03838"); sset(b, 28, hy, "#e03838"); sset(b, 28, hy + 2, "#e03838")
	var x := 9
	while x < 24:
		sset(b, x, 27, shade(c, 0.6))
		x += 4
	return finish(b)

static func rat(f: int) -> PackedStringArray:
	var b := blank()
	var c := "#8a8078"
	var ear := "#e0a0a0"
	var cy := 22 if f == 0 else 23
	for i in 8:
		sset(b, 25 + _round(i * 0.6), cy + 3 - _round(JsMath.js_sin(i * 0.8 + f) * 2), "#d09090")
	oval(b, 15, cy, 9, 6.5, c); oval(b, 8, cy - 2, 5.5, 4.5, c); oval(b, 7, cy - 7, 2.8, 2.8, c); oval(b, 7, cy - 7, 1.6, 1.6, ear); oval(b, 12, cy - 7, 2.8, 2.8, c); oval(b, 12, cy - 7, 1.6, 1.6, ear)
	rect(b, 7, cy - 3, 2, 2, EYE); sset(b, 7, cy - 3, WHITE); sset(b, 3, cy - 1, "#e07080")
	rect(b, 9, cy + 5, 2, 2, "#c09080"); rect(b, 18, cy + 5, 2, 2, "#c09080")
	if f == 1: rect(b, 12, cy + 5, 2, 2, "#c09080")
	return finish(b)

static func spider(f: int) -> PackedStringArray:
	var b := blank()
	var c := "#403048"
	var leg := "#584868"
	var upf := 0 if f == 0 else 1
	for s in [-1, 1]:
		for i in 4:
			var kx: float = 16 + s * (6 + i * 1.5)
			var ky := 13.0 + i * 3
			var tx: float = 16 + s * (12 + i * 1.2)
			var ty := 20.0 + i * 2 + (0 if i % 2 == upf else -2)
			for k in 7:
				sset(b, 16 + s * 3 + (kx - 16 - s * 3) * k / 6.0, 16 + (ky - 16) * k / 6.0, leg)
				sset(b, kx + (tx - kx) * k / 6.0, ky + (ty - ky) * k / 6.0, leg)
	oval(b, 16, 20, 7, 6, c); oval(b, 16, 12, 5, 4.5, c); rect(b, 15, 20, 2, 3, "#c04040")
	rect(b, 13, 11, 2, 2, "#f04848"); rect(b, 17, 11, 2, 2, "#f04848"); sset(b, 14, 13, "#f04848"); sset(b, 17, 13, "#f04848")
	return finish(b)

static func ghost(f: int) -> PackedStringArray:
	var b := blank()
	var c := "#d8e0f0"
	var dy := 0 if f == 0 else -1
	oval(b, 16, 13 + dy, 9, 9, c); rect(b, 7, 13 + dy, 18, 11, c)
	var x := 7
	while x < 25:
		var d := ((x - 7) / 3 + f) % 2
		rect(b, x, 24 + dy, 3, 3 if d else 1, c)
		x += 3
	rect(b, 4, 15 + dy, 4, 3, c); rect(b, 24, 13 + dy, 4, 3, c)
	oval(b, 12.5, 12 + dy, 2, 2.6, "#304060"); oval(b, 19.5, 12 + dy, 2, 2.6, "#304060"); oval(b, 16, 18 + dy, 2, 1.6, "#304060")
	return finish(b)

static func gargoyle(f: int) -> PackedStringArray:
	var b := blank()
	var c := "#788088"
	var wing := "#585e68"
	var dark := "#4a5058"
	if f == 0:
		tri(b, 11, 14, 0, 5, 5, 21, wing); tri(b, 21, 14, 32, 5, 27, 21, wing)
	else:
		tri(b, 11, 15, 0, 11, 6, 23, wing); tri(b, 21, 15, 32, 11, 26, 23, wing)
	oval(b, 16, 21, 7, 7, c); oval(b, 16, 11, 6.5, 6, c)
	tri(b, 11, 8, 9, 1, 13, 6, dark); tri(b, 21, 8, 23, 1, 19, 6, dark)
	rect(b, 12, 10, 3, 2, "#f8d848"); rect(b, 17, 10, 3, 2, "#f8d848"); rect(b, 13, 15, 6, 1, dark); sset(b, 14, 16, WHITE); sset(b, 17, 16, WHITE)
	rect(b, 10, 27, 4, 3, c); rect(b, 18, 27, 4, 3, c)
	var y := 19
	while y < 26:
		rect(b, 13, y, 6, 1, dark)
		y += 3
	return finish(b)

static func undead(f: int) -> PackedStringArray:
	var b := blank()
	var robe := "#4a3070"
	var dark := "#2a1840"
	oval(b, 16, 12, 9, 9, robe); rect(b, 8, 14, 16, 12, robe)
	var x := 8
	while x < 24:
		var d := (x / 4 + f) % 2
		rect(b, x, 26, 4, 2 if d else 4, robe)
		x += 4
	oval(b, 16, 13, 6, 5.5, dark); rect(b, 12, 12, 3, 2, "#58f0f0"); rect(b, 17, 12, 3, 2, "#58f0f0")
	rect(b, 24, 4, 2, 24, "#8a6030"); oval(b, 25, 4, 3, 3, "#58f0f0"); rect(b, 22, 17, 3, 3, "#c0b8d0")
	return finish(b)

static func dragon(f: int) -> PackedStringArray:
	var b := blank()
	var c := "#b83830"
	var belly := "#f0d8a0"
	var wing := "#802820"
	if f == 0:
		tri(b, 10, 15, 0, 4, 6, 20, wing); tri(b, 22, 15, 32, 4, 26, 20, wing)
	else:
		tri(b, 10, 16, 0, 12, 7, 22, wing); tri(b, 22, 16, 32, 12, 25, 22, wing)
	tri(b, 22, 26, 31, 30, 24, 22, c)
	oval(b, 16, 22, 8, 7, c); oval(b, 16, 23, 5, 5, belly)
	oval(b, 16, 10, 8, 7, c); oval(b, 16, 14, 5, 3, belly)
	tri(b, 10, 6, 7, -1, 13, 4, "#f0e8d0"); tri(b, 22, 6, 25, -1, 19, 4, "#f0e8d0")
	rect(b, 11, 9, 3, 3, "#f8d848"); rect(b, 18, 9, 3, 3, "#f8d848"); sset(b, 12, 10, EYE); sset(b, 19, 10, EYE)
	rect(b, 14, 15, 1, 1, EYE); rect(b, 17, 15, 1, 1, EYE)
	rect(b, 10, 28, 4, 2, c); rect(b, 18, 28, 4, 2, c)
	return finish(b)

static func _make(id: String, view: String, f: int) -> PackedStringArray:
	match id:
		"adv_warrior": return person("warrior", view, f)
		"adv_treasure": return person("treasure", view, f)
		"adv_explorer": return person("explorer", view, f)
		"adv_mage": return person("mage", view, f)
		"adv_priest": return person("priest", view, f)
		"zombie": return person("zombie", view, f)
		"skeleton": return person("skeleton", view, f)
		"boss_goblin": return person("goblin", view, f)
		"boss_oni": return person("oni", view, f)
		"slime": return slime(f, "#48b868", "#b8f0c0")
		"bat": return bat(f)
		"snake": return snake(f)
		"rat": return rat(f)
		"spider": return spider(f)
		"ghost": return ghost(f)
		"gargoyle": return gargoyle(f)
		"boss_slime": return slime(f, "#3890d0", "#b8e0f8", true)
		"boss_undead": return undead(f)
		"boss_dragon": return dragon(f)
	return blank()

static func view_of(id: String, dir: String) -> String:
	if not DIRECTIONAL.has(id):
		return "down"
	return "up" if dir == "up" else "down" if dir == "down" else "side"

# dir：down / up / left / right（left は right の反転で描く）
static func frame(id: String, dir: String, f: int) -> PackedStringArray:
	var key := "%s|%s|%d" % [id, view_of(id, dir), f & 1]
	if not memo.has(key):
		memo[key] = _make(id, view_of(id, dir), f & 1)
	return memo[key]

# 動いた向き（dx, dy）から dir
static func facing(dx: float, dy: float, prev := "down") -> String:
	if absf(dx) < 1e-3 and absf(dy) < 1e-3:
		return prev
	return ("right" if dx > 0 else "left") if absf(dx) > absf(dy) else ("down" if dy > 0 else "up")

static func to_image(px: PackedStringArray, flip := false) -> Image:
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for i in S * S:
		if px[i] != "":
			img.set_pixel(i % S, i / S, Color(px[i]))
	if flip:
		img.flip_x()
	# 4倍にしてから貼る（ふつうの拡大でもドットがぼけにくいように）
	img.resize(S * 4, S * 4, Image.INTERPOLATE_NEAREST)
	return img

# f：0〜3＝歩く、4＝ふりかぶる、5＝うつ、6＝いたい（動くシートのある絵だけ。ほかは2コマか1枚絵）
const SHEET := 64
const BOSS_SHEET := 96  # ボスは大きいので1コマ96（tools/units/make_bosses.py がユーザーのポーズ表から作る）
static func texture(id: String, dir := "down", f := 0) -> Texture2D:
	var sheet := _sheet_texture(id, dir, f)
	if sheet != null:
		return sheet
	if ART.has(id):
		return _art_texture(id, dir, f & 1)
	if not IDS.has(id):
		return null
	var flip := dir == "left"
	var key := "%s|%s|%d|%s" % [id, view_of(id, dir), f & 1, flip]
	if not textures.has(key):
		textures[key] = ImageTexture.create_from_image(to_image(frame(id, dir, f), flip))
	return textures[key]

# 動くシート art/sheet_<id>.png（1コマ64×64・横7コマ×縦3段：下・上・右、左は右の反転。tools/units/make_units.py が作る）
static func has_sheet(id: String) -> bool:
	var key := "has|" + id
	if not memo.has(key):
		var path := "res://art/sheet_%s.png" % id
		memo[key] = ResourceLoader.exists(path) and (load(path) as Texture2D).get_width() in [SHEET * 7, BOSS_SHEET * 7]
	return memo[key]

static func _sheet_texture(id: String, dir: String, f: int) -> Texture2D:
	if not has_sheet(id):
		return null
	var row := 0 if dir == "down" else 1 if dir == "up" else 2
	var key := "sheet7|%s|%d|%d|%s" % [id, row, f, dir == "left"]
	if not textures.has(key):
		var src := (load("res://art/sheet_%s.png" % id) as Texture2D).get_image()
		if src.is_compressed():
			src.decompress()
		src.convert(Image.FORMAT_RGBA8)
		var n := src.get_width() / 7
		var cell := src.get_region(Rect2i(clampi(f, 0, 6) * n, row * n, n, n))
		if dir == "left":
			cell.flip_x()
		textures[key] = ImageTexture.create_from_image(cell)
	return textures[key]

# ユーザーの絵（ART）。歩くシート sheet_<id>.png（1コマ32x32・横2コマ×縦3段：下・上・右、左は右の反転）があればそちらを使い、なければ1枚絵にフォールバック
static func _art_texture(id: String, dir: String, f: int) -> Texture2D:
	var sheet_name: String = ART[id].replace("unit_", "sheet_")
	var sheet_path := "res://art/%s.png" % sheet_name
	var flip := dir == "left"
	if ResourceLoader.exists(sheet_path):
		var row := 0 if dir == "down" else 1 if dir == "up" else 2
		var skey := "sheet|%s|%d|%d|%s" % [id, row, f, flip]
		if not textures.has(skey):
			var st: Texture2D = load(sheet_path)
			var src := st.get_image()
			var fw := mini(S, src.get_width() / 2)
			var fh := mini(S, src.get_height() / 3)
			var cell := Image.create(fw, fh, false, Image.FORMAT_RGBA8)
			cell.blit_rect(src, Rect2i(f * fw, row * fh, fw, fh), Vector2i.ZERO)
			if flip:
				cell.flip_x()
			cell.resize(S * 4, S * 4, Image.INTERPOLATE_NEAREST)
			textures[skey] = ImageTexture.create_from_image(cell)
		return textures[skey]
	var key := "art|%s|%s" % [id, flip]
	if not textures.has(key):
		var path := "res://art/%s.png" % ART[id]
		if not ResourceLoader.exists(path):
			return null
		var t: Texture2D = load(path)
		if flip:
			var img := t.get_image()
			img.flip_x()
			t = ImageTexture.create_from_image(img)
		textures[key] = t
	return textures[key]

# 自作の宝（製作部）：形（ring・sword・staff・crown）、本体の色、こめたヴィータの宝石の色
static func treasure(shape: String, metal: String, soul: String) -> PackedStringArray:
	var key := "treasure|%s|%s|%s" % [shape, metal, soul]
	if memo.has(key):
		return memo[key]
	var b := blank()
	var gem: String = GEMS.get(soul, GEMS.none)
	var dark := shade(metal, 0.72)
	var steel := "#b9bcc8"
	var wood := "#6e4d33"
	var jewel := func(cx: float, cy: float, r: float) -> void:
		oval(b, cx, cy, r, r, gem)
		if r >= 2.5: sset(b, cx - 1, cy - 1, WHITE)
		if soul == "rainbow":
			sset(b, cx + 1, cy, "#6fc0d8"); sset(b, cx, cy + 1, "#e0c060"); sset(b, cx - 1, cy + 1, "#d86a6a")
	if shape == "ring":
		oval(b, 16, 20, 10, 8, metal); oval(b, 16, 20, 6.5, 4.6, "")
		rect(b, 12, 9, 8, 4, dark); tri(b, 11, 9, 21, 9, 16, 4, metal); jewel.call(16, 9, 3.6)
	elif shape == "sword":
		for i in 17:
			rect(b, 9 + i, 21 - i, 3, 3, steel)
		sset(b, 26, 4, steel); sset(b, 27, 3, steel)
		for i in 15:
			sset(b, 11 + i, 21 - i, "#e6e8ef")
		for i in range(-4, 5):
			rect(b, 9 + i, 19 + i, 2, 2, metal)
		rect(b, 5, 24, 4, 4, wood); rect(b, 3, 26, 3, 3, wood); jewel.call(4, 28, 2.6)
	elif shape == "staff":
		for i in 20:
			rect(b, 8 + _round(i * 0.55), 29 - i, 3, 2, wood)
		oval(b, 20, 9, 6.5, 6.5, metal); oval(b, 20, 9, 4.2, 4.2, ""); rect(b, 17, 13, 6, 3, dark); jewel.call(20, 9, 4)
	else:
		rect(b, 5, 18, 22, 7, metal); rect(b, 5, 24, 22, 2, dark)
		tri(b, 5, 19, 11, 19, 6, 8, metal); tri(b, 12, 19, 20, 19, 16, 5, metal); tri(b, 21, 19, 27, 19, 26, 8, metal)
		oval(b, 6, 8, 1.8, 1.8, gem); oval(b, 26, 8, 1.8, 1.8, gem); oval(b, 16, 5, 2, 2, gem)
		jewel.call(16, 21, 3); oval(b, 9, 21, 1.6, 1.6, gem); oval(b, 23, 21, 1.6, 1.6, gem)
	var out := finish(b)
	memo[key] = out
	return out

static func treasure_texture(shape: String, metal: String, soul: String) -> Texture2D:
	var key := "treasure|%s|%s|%s" % [shape, metal, soul]
	if not textures.has(key):
		textures[key] = ImageTexture.create_from_image(to_image(treasure(shape, metal, soul)))
	return textures[key]
