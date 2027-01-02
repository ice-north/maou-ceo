extends RefCounted
# 物語と案内（story-view.js の、画面をのぞいた部分の書き写し）。
# 台本は res://story/story_text.txt（ユーザーが直す正本。台本エディター tools/scenario-editor/index.html で書ける）。
# 会話の出る条件 TALKS・称号の場面のあとの一言・ミルカの簿記メモ・文節の区切り（せりふの折り返し）。

const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")

const STORY_PATH := "res://story/story_text.txt"
const SECRETARY_NAME := "ミルカ"
const LORD_NAME := "ヴェル"
const LORD_FULL_NAME := "ヴェルゼ・クロウ"
const LORD_FULL_RANK := 8
const SLIME_NAME := "ポヨン"

# 人物ごとの名前・立つ側・表情・案内の枠で胸から上を出すときの顔の位置（絵の幅・高さに対する割合）
const CAST := {
	"lord": {"name": LORD_NAME, "side": "left", "faces": ["normal", "happy", "determined", "surprised", "troubled"], "bust": [0.54, 0.03]},
	"secretary": {"name": SECRETARY_NAME, "side": "right", "faces": ["normal", "smile", "explain", "worried", "surprised", "proud"], "bust": [0.40, 0.055]},
	# 思い出の中のミルカ（最終話だけ）。台本では script の名前で書き、画面の名札は「ミルカ」
	"secretary_past": {"name": SECRETARY_NAME, "script": "会社員のミルカ", "side": "right", "faces": ["normal"], "art": "secretary_modern", "past": true},
	"slime": {"name": SLIME_NAME, "side": "right", "faces": ["normal", "happy", "surprised", "troubled"], "whole": [0.51, 0.79, 0.735]},  # 背が低いので全身を見せる：絵の中の体の まん中（横）・下のはし・はば
	"soul_merchant": {"name": "両替商", "side": "right", "faces": ["normal"], "bust": [0.49, 0.2]},
	"bank_officer": {"name": "リブラ", "side": "right", "faces": ["normal"], "bust": [0.45, 0.075]},
	"hero_captain": {"name": "討伐隊長", "side": "right", "faces": ["normal"], "bust": [0.43, 0.06]},
	"regular_adventurer": {"name": "常連の冒険者", "side": "right", "faces": ["normal"], "bust": [0.45, 0.06]},
	"rookie": {"name": "新米の冒険者", "side": "right", "faces": ["normal"], "bust": [0.42, 0.03]},
	"sister": {"name": "新米の妹", "side": "right", "faces": ["normal"], "bust": [0.42, 0.03]},
	"guest": {"name": "冒険者", "side": "left", "faces": ["normal"], "hidden": true},  # 店に来た客の声（姿はなし。右の社員が消えないように、左）
	"unknown": {"name": "？？？", "side": "right", "faces": ["normal"], "hidden": true},
	# ゾルガ・サキュバス・ハーピーは顔が右向きなので左、魔女は左向きなので右に置く
	"zolga": {"name": "ゾルガ", "side": "left", "faces": ["normal", "laugh", "angry", "surprised", "troubled"], "bust": [0.5, 0.04]},
	"succubus": {"name": "サキュバス", "side": "left", "faces": ["normal"], "bust": [0.5, 0.05]},
	"harpy": {"name": "ハーピー", "side": "left", "faces": ["normal"], "bust": [0.5, 0.05]},
	"goblin": {"name": "ゴブリン", "side": "left", "faces": ["normal", "happy", "surprised", "troubled"], "bust": [0.5, 0.13]},
	"witch": {"name": "魔女", "side": "right", "faces": ["normal", "happy", "surprised", "troubled"], "bust": [0.45, 0.05]},
	# 人物表の社員（staff_roster.gd の id。立ち絵がないので、証明写真を出す。案内の枠の会話だけで使う）
	"zerii": {"name": "ゼリィ", "side": "right", "faces": ["normal"], "photo": true},
	"kiki": {"name": "キキ", "side": "right", "faces": ["normal"], "photo": true},
	"nokojii": {"name": "ノコじい", "side": "right", "faces": ["normal"], "photo": true},
	"haneko": {"name": "ハネコ", "side": "right", "faces": ["normal"], "photo": true},
	"ruga": {"name": "ルガ", "side": "right", "faces": ["normal"], "photo": true},
	"akane": {"name": "アカネ", "side": "right", "faces": ["normal"], "photo": true},
	# 立ち絵のある社員（art＝絵のファイルの頭の名前。種族で名づけてある。small＝全画面で小さめに出す・short＝背が低い（頭の高さを下げる）・flip＝左右を返す・ghost＝霊体。体のこさ（後ろがすける））
	"pikku": {"name": "ピック", "side": "right", "faces": ["normal"], "art": "imp", "bust": [0.4, 0.02], "small": 0.78},
	"sora": {"name": "ソラ", "side": "right", "faces": ["normal"], "art": "harpy", "bust": [0.5, 0.04], "flip": true},
	"gantsu": {"name": "ガンツ", "side": "right", "faces": ["normal"], "art": "dwarf", "bust": [0.4, 0.04], "short": 0.78},
	"garo": {"name": "ガロ", "side": "right", "faces": ["normal"], "art": "werewolf", "bust": [0.33, 0.01]},
	"garan": {"name": "ガラン", "side": "right", "faces": ["normal"], "art": "oni", "bust": [0.38, 0.02]},
	"silva": {"name": "シルヴァ", "side": "right", "faces": ["normal"], "art": "darkelf", "bust": [0.46, 0.03]},
	"bull": {"name": "ブル", "side": "right", "faces": ["normal"], "art": "minotaur", "bust": [0.38, 0.0]},
	"rore": {"name": "ローレ", "side": "right", "faces": ["normal"], "art": "siren", "bust": [0.43, 0.02]},
	"nero": {"name": "ネロ", "side": "right", "faces": ["normal"], "art": "shiryo", "bust": [0.55, 0.03], "ghost": 0.75},
	"vlad": {"name": "ヴラド", "side": "right", "faces": ["normal"], "art": "vampire", "bust": [0.45, 0.03]},
	"lilim": {"name": "リリム", "side": "right", "faces": ["normal"], "art": "succubus", "bust": [0.42, 0.05], "flip": true},
	"bald": {"name": "バルド", "side": "right", "faces": ["normal"], "art": "ghostknight", "bust": [0.5, 0.01]},
	"nox": {"name": "ノクス", "side": "right", "faces": ["normal"], "art": "lich", "bust": [0.53, 0.04]},
	"valg": {"name": "ヴァルグ", "side": "right", "faces": ["normal"], "art": "dragon", "bust": [0.33, 0.02]},
	"iwao": {"name": "イワオ", "side": "right", "faces": ["normal"], "art": "golem", "bust": [0.42, 0.02]},
	"mike": {"name": "ミケ", "side": "right", "faces": ["normal"], "art": "catsith", "bust": [0.36, 0.0]},
	"dongo": {"name": "ドンゴ", "side": "right", "faces": ["normal"], "art": "orc", "bust": [0.42, 0.01]},
	"toto": {"name": "トト", "side": "right", "faces": ["normal"], "art": "mummy", "bust": [0.42, 0.01]},
	"yomi": {"name": "ヨミ", "side": "right", "faces": ["normal"], "art": "necromancer", "bust": [0.42, 0.01]},
	"koyuki": {"name": "コユキ", "side": "right", "faces": ["normal"], "art": "yukionna", "bust": [0.44, 0.08]},
}
# 「○○の絵」は名場面の1枚絵（art/cg_○.png）。出ている間は、立ち絵を出さない
const BACKGROUNDS := {"森": "forest", "洞くつ": "cave", "廃墟": "ruins", "街": "town", "事務所": "office", "夜": "night", "玉座の間": "throne", "にぎやかな店": "dungeon_open", "ひかえ室": "backyard", "出会いの絵": "cg_meet", "はじめての冒険者の絵": "cg_first_guest", "ゾルガの絵": "cg_zolga", "コインの絵": "cg_heir", "魔王誕生の絵": "cg_maou", "魔王城の絵": "cg_castle", "出口の明かりの絵": "cg_exit_light", "夜の帳簿の絵": "cg_night_ledger", "ゾルタロウの絵": "cg_zorutaro", "なでる手の絵": "cg_poyon_pat", "屋敷": "manor", "宿": "inn", "夜のオフィス": "memory"}
const PAST_BG := "memory"  # この背景の間は、思い出の人物（CAST の past）だけを出す
const FACE_WORDS := {"ふつう": ["normal"], "えがお": ["happy", "smile"], "けつい": ["determined"], "おどろき": ["surprised"], "こまり": ["troubled"], "せつめい": ["explain"], "しんぱい": ["worried"], "とくい": ["proud"], "わらい": ["laugh"], "いかり": ["angry"]}
const RANK_TALKS := ["rankRumor", "rankLord", "rankBoss", "rankPioneer", "rankElite", "rankGeneral", "rankArch", "rankHeir", "rankMaou"]

static var STORY := {}
static var STORY_ERRORS: Array = []
static var _loaded := false
static var _talks: Array = []
static var _re := {}

# 背景の絵のファイル（「○○の絵」は cg_、ほかは bg_）
static func bgPath(bg: String) -> String:
	return "" if bg == "" else "res://art/%s.png" % (bg if bg.begins_with("cg_") else "bg_" + bg)

static func lordName(s: Dictionary) -> String:
	return LORD_FULL_NAME if int(s.get("lord", {}).get("rank", 0)) >= LORD_FULL_RANK else LORD_NAME

# 物語の3人（ポヨン・ゴブリン・魔女）は、入社していれば その社員の名前で出す
static func speakerName(who: String, s: Dictionary) -> String:
	if Core.PATHS.has(who) and s.get("people") is Array:
		var p = Core.storyPerson(s, who)
		if p != null:
			return str(p.name)
	return lordName(s) if who == "lord" else CAST[who].name

# ===== 台本を読む =====
static func _rx(src: String) -> RegEx:
	if not _re.has(src):
		_re[src] = RegEx.create_from_string(src)
	return _re[src]

# JS の trim と同じ空白（全角の空白もふくむ）
const JS_SPACES := " \t\n\r\u000b\u000c                 　﻿"
static func js_trim(t: String) -> String:
	var a := 0
	var b := t.length()
	while a < b and JS_SPACES.contains(t[a]):
		a += 1
	while b > a and JS_SPACES.contains(t[b - 1]):
		b -= 1
	return t.substr(a, b - a)

static func storyRuby(text: String) -> String:
	text = _rx("｜([^｜《》]+)《([^》]+)》").sub(text, "<ruby>$1<rt>$2</rt></ruby>", true)
	return _rx("([一-龠々〆ヵヶ]+)《([^》]+)》").sub(text, "<ruby>$1<rt>$2</rt></ruby>", true)

static func parseStory(source: String, errors: Array) -> Dictionary:
	var scenes := {}
	var speakers := {}
	for who in CAST:
		speakers[LORD_NAME if who == "lord" else CAST[who].get("script", CAST[who].name)] = who
	speakers["???"] = "unknown"
	var names := ""
	for k in speakers:
		names += ("・" if names != "" else "") + k
	var current = null
	var rows := source.replace("\r\n", "\n").split("\n")
	for i in rows.size():
		var line := js_trim(rows[i])
		var at := "台本 %d行目" % (i + 1)
		if line == "" or line.begins_with("※") or line.begins_with("//"):
			continue
		if line.begins_with("＃") or line.begins_with("#"):
			var m := _rx("^([A-Za-z]\\w*)[\\s　]*(.*)$").search(js_trim(line.substr(1)))
			if m == null:
				errors.append("%s：＃のあとに場面の名前（英字）がありません" % at)
				current = null
				continue
			var scene := {"title": js_trim(m.get_string(2).split("※")[0]), "lines": [], "bg": ""}
			if scenes.has(m.get_string(1)):
				errors.append("%s：場面「%s」が2回あります（あとの方は使いません）" % [at, m.get_string(1)])
			else:
				scenes[m.get_string(1)] = scene
			current = scene
			continue
		if current == null:
			errors.append("%s：＃の行より前に せりふがあります" % at)
			continue
		var bg := _rx("^背景[\\s　]*[：:](.+)$").search(line)
		if bg != null:
			var word := js_trim(bg.get_string(1))
			if not BACKGROUNDS.has(word):
				errors.append("%s：背景「%s」はありません（%s）" % [at, word, "・".join(BACKGROUNDS.keys())])
				continue
			current.bg = BACKGROUNDS[word]
			continue
		var m := _rx("^([^：:（(]+)(?:[（(]([^）)]*)[）)])?[：:](.+)$").search(line)
		if m == null:
			errors.append("%s：「名前：せりふ」の形になっていません" % at)
			continue
		var name := js_trim(m.get_string(1))
		var face_word := js_trim(m.get_string(2)) if m.get_string(2) != "" else "ふつう"
		var text := storyRuby(js_trim(m.get_string(3))).replace("／", "\n")
		if name == "ナレーション":
			current.lines.append({"text": text, "bg": current.bg})
			continue
		if not speakers.has(name):
			errors.append("%s：「%s」という人はいません（%s・ナレーション）" % [at, name, names])
			continue
		var who: String = speakers[name]
		var face := ""
		for f in FACE_WORDS.get(face_word, []):
			if CAST[who].faces.has(f):
				face = f
				break
		if face == "":
			errors.append("%s：%sに「%s」の表情はありません" % [at, name, face_word])
			continue
		current.lines.append({"who": who, "face": face, "text": text, "bg": current.bg})
	return scenes

static func load_story() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(STORY_PATH, FileAccess.READ)
	STORY = parseStory(f.get_as_text() if f != null else "", STORY_ERRORS)

static func storyLines(id: String) -> Array:
	load_story()
	var scene = STORY.get(id)
	if scene != null and scene.lines.size():
		return scene.lines
	if not STORY_ERRORS.any(func(e): return e.contains("「%s」" % id)):
		STORY_ERRORS.append("場面「%s」が台本にありません" % id)
	return [{"text": "……"}]

# くり返し出る文：1行が1回ぶん。n 回目（0＝はじめて）の行。使いきったら、2行目から もう一度（1行目は はじめての文）
static func yearLine(id: String, n: int) -> Dictionary:
	var lines := storyLines(id)
	return lines[n if n < lines.size() else 0 if lines.size() == 1 else 1 + (n - 1) % (lines.size() - 1)]

# 帳簿の「気になる行」の、社員のわけ（story/ledger_lines.txt。人物表の id と くせ → {わけ・ヴェル・直す…}）
const LEDGER_PATH := "res://story/ledger_lines.txt"
const LEDGER_KINDS := {"宝": "gift", "魔物": "rough", "維持費": "spend", "よそ見": "nap", "宝の工夫": "guard", "魔物の工夫": "care", "維持費の工夫": "tidy"}
static var _ledger := {}
static func ledgerLines() -> Dictionary:
	if _ledger.is_empty():
		var ids := {}
		for who in Core.ROSTER:
			ids[Core.ROSTER[who].name] = who
		var key := ""
		for raw in FileAccess.get_file_as_string(LEDGER_PATH).replace("\r\n", "\n").split("\n"):
			var l := js_trim(raw)
			if l.begins_with("＃"):
				var head := l.substr(1).replace("　", " ").split(" ", false)
				key = "%s:%s" % [ids.get(head[0], "？" + head[0]), LEDGER_KINDS.get(head[1] if head.size() > 1 else "", "？")]
				_ledger[key] = {}
			elif key != "" and l != "" and not l.begins_with("#"):
				var cut := l.find("：")
				if cut > 0:
					_ledger[key][l.substr(0, cut)] = storyRuby(l.substr(cut + 1)).replace("／", "\n")
	return _ledger
static func ledgerLine(who: String, id: String, label: String) -> String:
	return ledgerLines().get("%s:%s" % [who, id], {}).get(label, "……")

static func sceneTitle(id: String) -> String:
	load_story()
	return STORY[id].title if STORY.has(id) else ""

# ===== せりふの文節（折り返してよい所）=====
# 1文字ずつ（ふりがなは <ruby>…</ruby> で1つ）に分ける
static func tokens(text: String) -> Array:
	var out: Array = []
	var i := 0
	while i < text.length():
		if text.substr(i, 6) == "<ruby>":
			var end := text.find("</ruby>", i)
			if end >= 0:
				out.append(text.substr(i, end + 7 - i))
				i = end + 7
				continue
		if text[i] == "<":
			var end := text.find(">", i)
			if end >= 0:
				out.append(text.substr(i, end + 1 - i))
				i = end + 1
				continue
		out.append(text[i])
		i += 1
	return out

static func charKind(p: String) -> String:
	if p.begins_with("<ruby"):
		return "kanji"
	if _rx("^[ぁ-ゖゝゞ]$").search(p):
		return "hira"
	if _rx("^[ァ-ヺー]$").search(p):
		return "kata"
	if _rx("^[一-龠々〆ヵヶ]$").search(p):
		return "kanji"
	if "「『（(［【〈".contains(p) and p.length() == 1:
		return "open"
	if "」』）)］】〉".contains(p) and p.length() == 1:
		return "bracket"
	if "、。，．！？!?…‥・：:".contains(p) and p.length() == 1:
		return "close"
	if p.length() == 1 and JS_SPACES.contains(p):
		return "space"
	return "other"

static func phraseBreak(prev: String, cur: String) -> bool:
	if cur == "close" or cur == "bracket" or cur == "space":
		return false
	if prev == "bracket":
		return cur != "hira"
	if prev == "close" or prev == "space":
		return true
	if cur == "open":
		return true
	return prev == "hira" and cur != "hira"

# 文節ごとの文字の列。改行は "\n" の1つだけの項目
static func phrases(text: String) -> Array:
	var out: Array = []
	var group: Array = []
	var prev := ""
	for p in tokens(text):
		if p.begins_with("<") and not p.begins_with("<ruby"):
			if group.size():
				out.append(group)
			group = []
			prev = ""
			continue
		if p == "\n":
			if group.size():
				out.append(group)
			group = []
			out.append("\n")
			prev = ""
			continue
		var kind := charKind(p)
		if prev != "" and phraseBreak(prev, kind) and group.size():
			out.append(group)
			group = []
		group.append(p)
		prev = kind
	if group.size():
		out.append(group)
	return out

# 地図の「次にやること」など、短い案内を、ことばの切れ目で折る（「うわ／さの魔族」のように切らない）。
# wide：文字の並び → はば。「」の中と、取り込む・立て直す などの ひとつながりは切らない。返すのは行の配列
const PARTICLES := "をにはがのもとでへや"
static func fold(text: String, width: float, wide: Callable) -> Array:
	var out: Array = []
	for part in text.split("\n"):
		var words: Array = []
		var inside := 0
		for g in phrases(part):
			var w: String = "".join(PackedStringArray(g))
			var last: String = words[-1] if words.size() else ""
			var tied: bool = last.length() == 2 and charKind(last[0]) == "kanji" and charKind(last[1]) == "hira" and not PARTICLES.contains(last[1])
			if words.size() and (inside > 0 or tied):
				words[-1] = last + w
			else:
				words.append(w)
			inside = maxi(0, inside + w.count("「") - w.count("」"))
		var line := ""
		for i in words.size():
			var w: String = words[i]
			if line != "" and wide.call((line + w).strip_edges()) > width:
				out.append(line.strip_edges())
				line = ""
			line += w
			# 文の終わりで、のこりが1行に入るなら、そこで折る（1行に全部入るときは折らない）
			var rest := "".join(PackedStringArray(words.slice(i + 1))).strip_edges()
			if (w.strip_edges().ends_with("。") or w.strip_edges().ends_with("！")) and rest != "" and wide.call(rest) <= width and wide.call((line + rest).strip_edges()) > width:
				out.append(line.strip_edges())
				line = ""
		if line.strip_edges() != "":
			out.append(line.strip_edges())
	return out

# ふりがなを外したふつうの文字（小さな札などに）
static func plain(text: String) -> String:
	return _rx("<rt>.*?</rt>").sub(text, "", true).replace("<ruby>", "").replace("</ruby>", "")

# ルビの1文字：{"base": 漢字, "ruby": よみ}（ふつうの文字は ruby が ""）
static func rubyParts(p: String) -> Dictionary:
	if p.begins_with("<ruby>"):
		var m := _rx("^<ruby>(.*?)<rt>(.*?)</rt></ruby>$").search(p)
		if m != null:
			return {"base": m.get_string(1), "ruby": m.get_string(2)}
	return {"base": p, "ruby": ""}

# ===== 会話の出る条件 =====
static func readyToOpen(d: Dictionary) -> bool:
	return not d.opened and G.openChecklist(d).all(func(c): return c.ok)

static func soulStockCount(s: Dictionary) -> int:
	return int(s.get("vita", 0))

# 売っていないヴィータのねうち（ふつうの月のねだん）
static func soulStockValue(s: Dictionary) -> float:
	return float(s.get("vita", 0)) * Core.VITA.base

static func _garrison(d: Dictionary) -> int:
	var n := 0
	for k in d.get("garrison", {}):
		n += int(d.garrison[k])
	return n

static func _monster_index(id: String) -> int:
	for i in G.MONSTERS.size():
		if G.MONSTERS[i].id == id:
			return i
	return -1

static func rankNoteLines(s: Dictionary, n: int) -> Array:
	var rank: Dictionary = Core.ranks[n]
	if n + 1 >= Core.ranks.size():
		return [{"text": "来た冒険者%s人のうち、%s人が生きて帰り、%s人が倒れて、ヴィータが あなたの力になった。" % [Core.js_str(s.stats.visitors), Core.js_str(s.stats.escaped), Core.js_str(s.stats.souls)]},
			{"text": "魔力%s・配下%s。経営はこのまま 続けられます。" % [Core.js_str(s.lord.power), Core.js_str(Core.followers(s))]}]
	var next: Dictionary = Core.ranks[n + 1]
	return [{"text": "称号「%s」になった。%s。" % [rank.name, rank.bonus]},
		{"text": "次の称号「%s」：%s" % [next.name, "・".join(Core.rankNeeds(s, n + 1).map(func(x): return "%s%s（今%s）" % [x.label, x.need, x.now]))]}]

static func _t(id: String, when: Callable, extra := {}) -> Dictionary:
	var t := {"id": id, "when": when, "scene": false, "kind": "guide"}
	t.merge(extra, true)
	return t

# 軌道に乗った店：3か月以上営業して、先月が黒字
const ON_TRACK_MONTHS := 3
static func onTrack(d: Dictionary) -> bool:
	return bool(d.opened) and int(Core.or0(d.get("operatingMonths"))) >= ON_TRACK_MONTHS and float(Core.or0(d.last.get("profit"))) > 0

# 中を直して、ボスの部屋まで来る人がふえた店（先月。なければ null）
static func mended(s: Dictionary):
	for d in s.dungeons:
		if int(d.last.get("reachNow", 0)) > int(d.last.get("reachWas", 0)):
			return d
	return null

# 会話は1か月に2場面まで（多すぎて読むだけになっていたため。2026-12-24）。残りは次の月へ回る。
#   kind："guide"＝案内／"story"＝物語（2つ目は、先に見たのとちがうほうを先に出す）
#         "event"＝できごとの会話（討伐隊・称号など。上限にかかわらず出し、数には入れる）／"op"＝操作の案内（数えない）
const TALKS_A_MONTH := 2
#         "chat"＝ひまな月の小ばなし（ユーザー指示 2026-12-24「イベントがないときは、これを消費していく」）。
#                 今月まだ1つも会話が出ず、ほかに出せる会話もないときだけ、1つ出る。順番はゲームごとに変わる
const CHATS := [
	"chatReceipt", "chatStamp", "chatMeeting", "chatNight", "chatHalfDay", "chatCommute", "chatHealth", "chatFamily", "chatNaming", "chatStock", "chatSunkCost",
	"chatContract", "chatPassword", "chatMotto", "chatMirror", "chatGoal", "chatCursed", "chatOldest", "chatDragon", "chatProphet", "chatResume",
	"chatCape", "chatOnline", "chatSurvey", "chatTidy", "chatLunch", "chatVampire", "chatCard", "chatTimeStop", "chatOneCoin", "chatStairs"
]
# その人が社員にいるときだけ出る小ばなし
const CHAT_NEEDS := {"chatHalfDay": "slime", "chatPassword": "slime", "chatGoal": "slime", "chatOneCoin": "slime", "chatOldest": "witch", "chatTidy": "goblin"}
# 入社したときの会話がある人（人物表の id と、先に見ておく会話）
const JOIN_TALKS := [["zerii", ""], ["pikku", ""], ["kiki", ""], ["nokojii", ""], ["haneko", ""], ["ruga", ""], ["akane", "rivalAppear"],
	["sora", ""], ["gantsu", ""], ["garo", ""], ["garan", ""], ["silva", ""], ["bull", ""],
	["rore", ""], ["nero", ""], ["vlad", ""], ["lilim", ""], ["bald", ""], ["nox", ""], ["valg", ""],
	["iwao", ""], ["mike", ""], ["dongo", ""], ["toto", ""], ["yomi", ""], ["koyuki", ""]]
# はたらきはじめてからの会話がある人。入社の会話を見た次の月から、わざや仕事が役に立った月に出る（全画面）
const WORK_TALKS := ["pikku", "sora", "gantsu", "garo", "garan", "silva", "bull",
	"rore", "nero", "vlad", "lilim", "bald", "nox", "valg",
	"iwao", "mike", "dongo", "toto", "yomi", "koyuki"]
static func joinTalk(who: String) -> String:
	return "join" + who.capitalize()

static func workTalk(who: String) -> String:
	return "work" + who.capitalize()

# その人が、会話になるような仕事をしたか
static func workDone(s: Dictionary, who: String) -> bool:
	var found: Array = s.people.filter(func(p): return p.who == who)
	if found.is_empty() or int(found[0].injury) > 0 or _on_trip(s, found[0]):
		return false
	var id = found[0].id
	var shops: Array = s.dungeons.filter(func(d): return d.opened and Core.ROLES.any(func(r): return d.get(r + "Id") == id))  # 役についている店
	match who:
		"iwao": return shops.any(func(d): return int(d.golem.turn) > 0 and int(d.golem.n) > 0)  # ただで掘った
		"lilim": return int(s.lord.rank) < RANK_TALKS.size() and Core.assignment(s, id) != null and s.dungeons.any(func(d): return Core.or0(d.last.get("visitors")) >= 5)  # 最終話の前だけ
		"nero": return s.depts.get("finance") == id and Core.truthy(s.books.get("monthly"))  # 経理部で、月の帳簿ができた
		"nox": return Core.assignment(s, id) != null and (Core.or0(s.research.get("dept")) > 0 or int(s.research.monsterTypes) > 1 or int(s.research.monsterLevel) > 1)  # 研究を終えた
		"vlad": return s.dungeons.any(func(d): return d.opened and id in [d.bossId, d.get("subBossId")] and Core.or0(d.last.get("visitors")) >= 5)
		"pikku", "silva", "mike", "rore": return Core.assignment(s, id) != null and s.dungeons.any(func(d): return Core.or0(d.last.get("visitors")) >= 5)
		"sora": return Core.assignment(s, id) != null and s.dungeons.any(func(d): return Core.or0(d.last.get("escaped")) >= 3)
		"gantsu": return s.depts.get("craft") == id and s.crafted.size() > 0  # 製作部で宝を作った
		"garo", "garan", "bull", "dongo", "toto", "bald", "valg": return shops.any(func(d): return Core.or0(d.last.get("visitors")) >= 5)
		"yomi": return shops.any(func(d): return Core.or0(d.last.get("monsterLoss")) > 0)
		"koyuki": return s.dungeons.any(func(d): return Core.hasInn(d) and d.inn.spa and Core.or0(d.last.get("innGuests")) >= 1)
	return false

static func _on_trip(s: Dictionary, p: Dictionary) -> bool:
	return s.get("trip") != null and s.trip.who.has(p.id)

# 上から順に、条件がそろって まだ見ていないものを1つ出す（見たら talksSeen に残す）
static func talks() -> Array:
	if _talks.size():
		return _talks
	var out: Array = []
	out.append(_t("afterMaou", func(s): return s.scenarioId == "endless", {"scene": true, "kind": "event", "free": true}))  # 続きは、かならずこの説明から（ほかの出来事より先）
	for i in RANK_TALKS.size():
		var n := i + 1
		var last := n == RANK_TALKS.size()  # 最終話は、月末の支払いがすんでから（見おわると、クリアのセーブになる）
		out.append(_t(RANK_TALKS[i], func(s): return s.lord.rank >= n and s.lord.celebrated < n and not (last and Core.truthy(s.outcome) and not str(s.outcome).contains("目標達成")), {"scene": true, "rank": n, "settlement": not last, "kind": "event"}))
	var seen := func(s, id): return s.talksSeen.has(id)
	var opened := func(s): return s.dungeons.any(func(d): return d.opened)
	out.append(_t("build", func(s): return not s.dungeons.size() and not G.firstPicking(), {"kind": "op"}))
	out.append(_t("firstSite", func(_s): return G.firstPicking(), {"armed": true, "kind": "op"}))
	out.append(_t("siting", func(s): return s.dungeons.size() == 1 and Core.truthy(s.build.get("armed")) and s.build.get("type") == "dungeon" and s.build.get("relocateId") == null, {"armed": true, "kind": "op"}))
	out.append(_t("built", func(s): return s.dungeons.size() > 0, {"kind": "op"}))
	out.append(_t("open", func(s): return s.dungeons.any(func(d): return readyToOpen(d)), {"kind": "op"}))
	# 1か月目：客が来た → 宝を奥へ。2か月目：ヴィータと両替商 → 明かり。4か月目から：口コミ・見張り・会社の目標 → 社員 → 2店目 → ゾルガ
	out.append(_t("firstGuests", func(s): return s.turn > 1 and s.dungeons.any(func(d): return d.opened and Core.or0(d.last.get("visitors")) > 0), {"scene": true, "kind": "story"}))
	out.append(_t("chestDeep", func(s): return seen.call(s, "firstGuests") and s.turn <= 4 and s.dungeons.any(func(d): return d.opened and G.chestShallow(d) and Core.mendSpots(d).size() > 0)))
	# 直した次の月：奥まで来る人がふえたのを、数で見せる
	out.append(_t("mendResult", func(s): return seen.call(s, "chestDeep") and s.turn <= 6 and mended(s) != null, {"kind": "event", "free": true}))
	out.append(_t("merchant", func(s): return seen.call(s, "firstGuests") and s.turn >= 3 and monthVita(s).total > 0, {"scene": true, "settlement": true, "kind": "story"}))
	# 落とし物：冒険者が落とした物が、ゴールドになった月のあと。両替所が開いてから（ゴールドを替える所が、もうある）
	out.append(_t("drops", func(s): return seen.call(s, "merchant") and s.dungeons.any(func(d): return Core.or0(d.last.get("drops")) > 0), {"kind": "event", "free": true}))
	# 宝がもう奥にある店では、宝の話のかわりに、2か月目に出る（1つめの成功のすぐあとに、かならず 中を直す話がある）
	out.append(_t("candle", func(s): return seen.call(s, "firstGuests") and (s.turn >= 3 or not (seen.call(s, "chestDeep") or s.dungeons.any(func(d): return d.opened and G.chestShallow(d)))), {"unlock": "light"}))
	# 1か月に2場面だけなので、できることがふえる案内を先に、読むだけの案内をあとにする（遅れると後半のもうけが下がる）
	out.append(_t("review", func(s): return seen.call(s, "candle") and s.turn >= 4 and s.dungeons.any(func(d): return d.opened and d.get("scores", []).size() > 0)))
	# 目標（1年でお店を2つ）は、社員と2店目の話より先
	out.append(_t("goal", func(s): return seen.call(s, "review") and s.turn <= 8, {"kind": "story"}))
	out.append(_t("nest", func(s): return Core.stepReady(s, "light"), {"unlock": "monsters"}))
	# 社員をやとう（6か月目から）→ 2店目（7か月目から）：はじめの1年の目標（2店）に間に合うよう、ほかの案内より先
	out.append(_t("hiring", func(s): return seen.call(s, "review") and s.turn >= 6 and s.people.size() <= 2, {"scene": true, "kind": "story"}))
	out.append(_t("secondStore", func(s): return seen.call(s, "review") and ((seen.call(s, "hiring") and s.turn >= 7) or s.dungeons.size() >= 2)))
	out.append(_t("comfort", func(s): return Core.stepReady(s, "monsters"), {"unlock": "comfort"}))
	# ゾルガ：会社が2店になったころ（早くて8か月目。2店目がなくても12か月目から）。前は4か月目で早すぎた（ユーザー指示 2026-12-29）
	out.append(_t("rivalAppear", func(s): return seen.call(s, "secondStore") and opened.call(s) and ((s.turn >= 8 and s.dungeons.size() >= 2) or s.turn >= 12), {"scene": true, "kind": "story"}))
	out.append(_t("tricks", func(s): return Core.stepReady(s, "comfort"), {"unlock": "tricks"}))
	# 宣伝部：担当にする社員が要るので、「社員をやとう」のあと
	out.append(_t("prDept", func(s): return seen.call(s, "merchant") and seen.call(s, "hiring") and s.remodeled and opened.call(s)))
	# 調査部：討伐隊に来られたあと、早めに手が打てるように
	out.append(_t("intelDept", func(s): return seen.call(s, "raid") or (seen.call(s, "financeDept") and s.turn >= 15)))
	# 副業の宿：2店目が軌道に乗り（3か月以上営業して黒字の店が2つ）、けがをして（ピンチで）逃げた客が3人以上いた月
	out.append(_t("inn", func(s): return s.turn >= 13 and seen.call(s, "secondStore") and seen.call(s, "merchant") and s.dungeons.filter(func(d): return onTrack(d)).size() >= 2 and s.dungeons.any(func(d): return d.opened and Core.or0(d.last.get("pinch")) >= 3)))
	# 本社の建てかえ：「魔物の首領」になったら相談、建てたら はじめての部屋の話
	out.append(_t("manorPlan", func(s): return seen.call(s, "merchant") and s.lord.rank >= int(Core.CASTLES[1].rank)))
	out.append(_t("manor", func(s): return Core.castleLevel(s) >= 1, {"scene": true, "kind": "event"}))
	# 城：「魔将」になったら相談、建てたら玉座の話、ヴェルがボスを務めた月と、けがをした月
	out.append(_t("castlePlan", func(s): return seen.call(s, "manor") and s.lord.rank >= int(Core.CASTLES[2].rank)))
	out.append(_t("castle", func(s): return s.get("throne") != null, {"scene": true, "kind": "event"}))
	out.append(_t("velBoss", func(s): return s.get("throne") != null and s.throne.months >= 1 and not s.throne.injury, {"kind": "event"}))
	out.append(_t("velDown", func(s): return s.get("throne") != null and s.throne.injury > 0, {"kind": "event"}))
	# 魔王城：「魔王候補」になったら相談、地図に建てたら開店前の話、はじめて守りきった月
	out.append(_t("maouPlan", func(s): return seen.call(s, "castle") and s.lord.rank >= int(Core.CASTLES[3].rank)))
	out.append(_t("maouCastle", func(s): return s.dungeons.any(Core.is_maou), {"scene": true, "kind": "event"}))
	out.append(_t("castleGuard", func(s): return s.get("throne") != null and s.throne.guard >= 1, {"kind": "event"}))
	# 3つのお金：12か月目から（ゴールドが入る商売をはじめたら、その前でも）
	out.append(_t("fx", func(s): return seen.call(s, "merchant") and (s.turn >= Core.FX.from or s.townShop.built or s.dungeons.any(func(d): return Core.hasInn(d)))))
	out.append(_t("workshop", func(s): return seen.call(s, "prDept") and seen.call(s, "comfort") and opened.call(s)))
	out.append(_t("financeDept", func(s): return seen.call(s, "tricks") and seen.call(s, "merchant")))
	out.append(_t("monsterDept", func(s):
		var total := 0
		for d in s.dungeons:
			total += _garrison(d)
		return seen.call(s, "prDept") and (s.dungeons.size() >= 2 or total >= 20)))
	out.append(_t("spa", func(s): return seen.call(s, "tricks") and seen.call(s, "inn") and s.dungeons.any(func(d): return Core.hasInn(d) and Core.or0(d.last.get("innGuests")) >= 1)))
	out.append(_t("pharmacy", func(s): return seen.call(s, "tricks") and s.dungeons.any(func(d): return Core.or0(d.last.get("stallSold")) >= 1)))
	out.append(_t("medicine", func(s): return seen.call(s, "pharmacy") and Core.hasPharmacy(s) and s.dungeons.any(func(d): return Core.trapKindsOf(d).values().has("poison"))))
	out.append(_t("farm", func(s): return seen.call(s, "monsterDept") and seen.call(s, "tricks") and s.dungeons.size() >= 2 and s.turn >= 10))
	# 入社したときの会話：やとった次の月から（探索に出ているあいだは待つ）
	for m in JOIN_TALKS:
		out.append(_t(joinTalk(m[0]), func(s): return seen.call(s, "firstGuests") and (m[1] == "" or seen.call(s, m[1])) and s.people.any(func(p): return p.who == m[0] and s.turn > int(p.storyTurn) and not _on_trip(s, p)), {"kind": "story"}))
	out.append(_t("explore", func(s): return seen.call(s, "secondStore") and s.people.size() >= 3))
	# 建てたあとの物語（赤いマフラーの新米と妹。宿 → 温泉・薬局 → 飼育場）
	var before := func(s, id): return seen.call(s, id) and not (int(s.talkLog.turn) == int(s.turn) and s.talkLog.ids.has(id))  # 先月までに見た（案内と続きが同じ月にならない）
	out.append(_t("innAfter", func(s): return before.call(s, "inn") and s.dungeons.any(func(d): return Core.hasInn(d) and Core.or0(d.last.get("innGuests")) >= 5), {"scene": true, "kind": "story"}))
	out.append(_t("spaAfter", func(s): return before.call(s, "innAfter") and before.call(s, "spa") and s.dungeons.any(func(d): return d.inn.spa and Core.or0(d.last.get("innGuests")) >= 5), {"scene": true, "kind": "story"}))
	out.append(_t("pharmacyAfter", func(s): return before.call(s, "innAfter") and before.call(s, "pharmacy") and Core.hasPharmacy(s) and s.dungeons.any(func(d): return Core.or0(d.last.get("stallSold")) >= 1), {"kind": "story"}))
	out.append(_t("farmAfter", func(s): return before.call(s, "pharmacyAfter") and before.call(s, "farm") and s.farms.any(func(f): return f.last.count > 0), {"kind": "story"}))
	for who in WORK_TALKS:
		out.append(_t(workTalk(who), func(s): return before.call(s, joinTalk(who)) and workDone(s, who), {"scene": true, "kind": "story"}))
	out.append(_t("townGrew", func(s): return s.dungeons.size() > 0 and s.towns.keys().any(func(id): return Core.townLevel(s, id) >= 1), {"kind": "event"}))
	# 攻略本にのった：有名になった2年目から（宣伝部の話を先月までに見た）
	out.append(_t("whyGuide", func(s): return before.call(s, "prDept") and s.turn >= 13 and s.dungeons.any(func(d): return d.opened and float(d.awareness) >= 60), {"kind": "story"}))
	out.append(_t("sns", func(s): return seen.call(s, "firstGuests") and s.turn >= Core.TREND_FROM and opened.call(s), {"scene": true, "kind": "event"}))
	out.append(_t("market", func(s): return seen.call(s, "firstGuests") and s.turn >= Core.MONSTER_MARKET_FROM and opened.call(s), {"scene": true, "kind": "event"}))
	out.append(_t("sitingResult", func(s): return newStore(s) != null, {"kind": "event", "free": true}))
	# 宝で来る客に、いまの魔物では足りないとき（初心者の時期が終わる前に知らせる）
	out.append(_t("strongGuests", func(s): return seen.call(s, "firstGuests") and s.turn >= 3 and s.dungeons.any(func(d): return d.opened and G.totalGarrison(d) > 0 and Core.chestGoods(d) > 0 and not G.defenceOutlook(d).ok), {"kind": "event"}))
	out.append(_t("tooStrong", func(s): return seen.call(s, "firstGuests") and s.dungeons.any(func(d): return d.opened and Core.or0(d.last.get("visitors")) > 0 and G.overMonsters(d).size() > 0), {"kind": "event"}))
	out.append(_t("raid", func(s): return s.dungeons.any(func(d): return Core.or0(d.last.get("raidLoss")) > 0), {"kind": "event"}))
	out.append(_t("bank", func(s): return s.debt > 0, {"kind": "event"}))
	out.append(_t("workStart", func(s): return seen.call(s, "firstGuests") and s.turn >= Core.WORKS_FROM, {"kind": "event", "free": true}))
	out.append(_t("bookCheck", func(s): return seen.call(s, "closingSoon") and int(s.turn) % 12 in [10, 11, 0] and s.books.monthly != null, {"kind": "event", "free": true}))
	out.append(_t("closingSoon", func(s): return seen.call(s, "firstGuests") and s.turn >= 9 and s.books.reports.size() == 0, {"kind": "event", "free": true}))
	out.append(_t("books", func(s): return s.books.reports.size() > 0, {"kind": "event"}))
	out.append(_t("rivalPass", func(s): return seen.call(s, "rivalAppear") and not talksThisMonth(s).has("rivalAppear") and s.lord.rank > Core.rival(s).rank, {"scene": true, "kind": "event"}))
	# ゾルガがあせる話：追いこしたあと、1か月に1つずつ（前の場面の次の月から。抜き返されても話は続く）
	for pair in [["rivalPass", "rivalSpy"], ["rivalSpy", "rivalOffer"], ["rivalOffer", "rivalAlone"]]:
		out.append(_t(pair[1], func(s): return seen.call(s, pair[0]) and not talksThisMonth(s).has(pair[0]), {"scene": true, "kind": "story"}))
	out.append(_t("copycat", func(s): return s.get("copycats", []).size() > 0, {"scene": true, "kind": "story"}))
	out.append(_t("frontier", func(s): return seen.call(s, "firstGuests") and Core.frontierReady(s), {"scene": true, "settlement": true, "kind": "event"}))
	# 社員3人の物語（試作）：紹介 → 望み → 悩み → 道えらび → 道具が はじめて役に立った月
	#   同じ人の場面は月をあける（storyTurn）。道えらびの場面をとじると、2つの道から1つをえらぶ（choose）
	for m in [["goblin", 4, ""], ["witch", 7, "goblinMeet"]]:
		out.append(_t(m[0] + "Meet", func(s): return seen.call(s, "candle") and seen.call(s, "hiring") and opened.call(s) and s.turn >= m[1] and (m[2] == "" or seen.call(s, m[2]) or Core.storyPerson(s, "goblin") != null) and Core.storyPerson(s, m[0]) == null, {"kind": "story"}))
	for who in Core.PATH_IDS:
		out.append(_t(who + "Wish", func(s): return seen.call(s, "candle") and s.turn >= 3 and _story_gap(s, who), {"who": who, "kind": "story"}))
		out.append(_t(who + "Worry", func(s): return seen.call(s, who + "Wish") and _story_gap(s, who) and Core.assignment(s, Core.storyPerson(s, who).id) != null, {"who": who, "scene": true, "kind": "story"}))
		out.append(_t(who + "Path", func(s): return _story_gap(s, who) and Core.pathReady(s, Core.storyPerson(s, who)), {"who": who, "scene": true, "choose": true, "kind": "story"}))
		for path in Core.PATHS[who].paths:
			out.append(_t(who + String(path).capitalize(), func(s):
				var p = Core.storyPerson(s, who)
				return p != null and p.path == path and _story_gap(s, who) and toolGuests(s, p) > 0, {"who": who, "scene": true, "kind": "story"}))
	var bank := [
		["bankLoan", func(s): return seen.call(s, "bank") and soulStockCount(s) > 0],
		["bankImpair", func(s): return seen.call(s, "bankLoan") and s.turn >= 6 and s.dungeons.any(func(d): return d.opened and Core.or0(d.last.get("visitors")) <= 3)],
		["bankMonster", func(s): return seen.call(s, "bankLoan") and s.research.monsterTypes >= _monster_index("zombie") + 1],
		["bankRepay", func(s): return seen.call(s, "bankLoan") and s.debt > 0 and soulStockCount(s) > 0],
	]
	for b in bank:
		var when: Callable = b[1]
		out.append(_t(b[0], func(s): return seen.call(s, "firstGuests") and when.call(s)))
	for id in CHATS:
		out.append(_t(id, func(s): return seen.call(s, "firstGuests") and (not CHAT_NEEDS.has(id) or Core.storyPerson(s, CHAT_NEEDS[id]) != null), {"kind": "chat"}))
	_talks = out
	return out

# 2つ目からの店のうち、はじめて客が来た いちばん新しい店（なければ null）
static func newStore(s: Dictionary):
	var ds: Array = s.get("dungeons", [])
	for i in range(ds.size() - 1, 0, -1):
		if ds[i].opened and Core.or0(ds[i].last.get("visitors")) > 0:
			return ds[i]
	return null

# ===== 簿記の豆知識：自動では出さない。決算書の「豆知識」で、読みたい人が開く（2026-12-24）=====
# 一度ひらいた条件は もどらない形にする（けがが治ると読めなくなる、などを防ぐ）
static func notes() -> Array:
	var seen := func(s, id): return s.talksSeen.has(id)
	return [
		{"id": "bokiMonster", "hint": "魔物を置くと読める", "when": func(s): return s.tutorial.deployed or s.dungeons.any(func(d): return _garrison(d) > 0)},
		{"id": "bokiBuilding", "hint": "ダンジョンを公開すると読める", "when": func(s): return s.dungeons.any(func(d): return d.opened)},
		{"id": "bokiChest", "hint": "冒険者が来ると読める", "when": func(s): return s.tutorial.operated},
		{"id": "bokiPeople", "hint": "社員が2人になると読める", "when": func(s): return s.people.size() >= 2},
		{"id": "bokiSoul", "hint": "ヴィータを売ると読める", "when": func(s): return s.tutorial.traded},
		{"id": "bokiAbsorb", "hint": "ヴィータを取り込むと読める", "when": func(s): return s.lord.power > 0},
		{"id": "bokiLicense", "hint": "資格を持つ社員がいると読める", "when": func(s): return s.people.any(func(p): return p.licenses.size() > 0)},
		{"id": "bokiRuin", "hint": "廃墟をダンジョンにすると読める", "when": func(s): return s.dungeons.any(func(d): return d.kind == "ruin")},
		{"id": "bokiRaid", "hint": "討伐隊が来ると読める", "when": func(s): return seen.call(s, "raid")},
		{"id": "bokiInjury", "hint": "ボスがけがをすると読める", "when": func(s): return int(s.stats.injuries) > 0},
		{"id": "bokiControl", "hint": "経理部ができると読める", "when": func(s): return seen.call(s, "financeDept")},
		{"id": "bokiCraft", "hint": "製作部で宝を3つ作ると読める", "when": func(s): return s.crafted.size() >= 3},
		{"id": "bokiCash", "hint": "5か月目になると読める", "when": func(s): return s.turn >= 5},
		{"id": "bokiClosing", "hint": "初めての決算のあとに読める", "when": func(s): return seen.call(s, "books")},
		{"id": "bokiGargoyle", "hint": "ガーゴイルを研究すると読める", "when": func(s): return s.research.monsterTypes >= _monster_index("gargoyle") + 1},
	]

# その人の前の場面から、月があいているか（入社した月も あける）
static func _story_gap(s: Dictionary, who: String) -> bool:
	var p = Core.storyPerson(s, who)
	return p != null and s.turn > int(p.storyTurn)

# その人の道の道具を、先月 通ったお客の数
static func toolGuests(s: Dictionary, p) -> int:
	var parts: Array = Core.pathInfo(p).get("parts", [])
	if parts.is_empty():
		return 0
	var key: String = "tool_" + String(parts[0]).split("_")[0]
	var n := 0
	for d in s.dungeons:
		n += int(Core.or0(d.last.get(key)))
	return n

# ===== 月末のひとこと：数字の前に、社員1人が今月のことを話す（台本の voice〜。1行＝1つの言い方で、月ごとに順番）=====
#   3人のうち、けがをした人 → 道の道具が役に立った人 → 店や部ではたらいている人。同じ組の中では月ごとに交代
static func monthVoice(s: Dictionary):
	if not s.talksSeen.has("firstGuests") or not s.get("monthReport") is Array or s.monthReport.is_empty():
		return null
	load_story()
	var groups := [[], [], []]
	for who in Core.PATH_IDS:
		var p = Core.storyPerson(s, who)
		if p == null:
			continue
		var job = Core.assignment(s, p.id)
		if Core.truthy(p.injury):
			groups[0].append([who, p, "Hurt"])
		elif toolGuests(s, p) > 0:
			groups[1].append([who, p, String(p.path).capitalize()])
		elif job != null:
			var profit := 0.0
			for i in s.monthReport.size():
				if job.dungeon == null or (i < s.dungeons.size() and s.dungeons[i].id == job.dungeon.id):
					profit += float(Core.or0(s.monthReport[i].get("profit")))
			groups[2].append([who, p, "Good" if profit > 0 else "Bad"])
	var turn := int(Core.or0(s.get("turn")))
	for g in groups:
		if g.size():
			var e: Array = g[turn % g.size()]
			var scene = STORY.get("voice" + String(e[0]).capitalize() + e[2])
			if scene == null or not scene.lines.size():
				return null
			var line: Dictionary = scene.lines[int(turn / g.size()) % scene.lines.size()]
			return {"who": e[0], "face": line.get("face", "normal"), "name": e[1].name, "text": fillTokens(plain(line.text), {"人数": str(toolGuests(s, e[1]))}).replace("\n", "")}
	return null

# 画面が自分で出す場面（条件の表 talks() にはない）：場所えらびの説明（街の種類ごと）と、1つめのダンジョンを掘る案内（rooms_editor.gd）
const SCREEN_TALKS := ["tryStart", "tryFail", "tryWin", "tryCard", "siteCastle", "sitePort", "siteMagic", "siteTemple", "siteMine", "siteVillage", "digIntro", "digPath", "digChest", "whyChest", "digLair", "whySpring", "whySign", "mendMove", "mendDone", "improve", "firstBoss", "digBoss", "digDone", "stockMonster", "stockChest"]
# 帳簿の「気になる行」の画面（scripts/ui/slack_view.gd）で話す場面。社員のわけは ledger_lines.txt
const SLACK_TALKS := ["slackFirst", "slackIntro", "slackAgain", "slackLook", "slackOkGuests", "slackOkLevel", "slackOkSales", "slackOkOther", "slackOkTreasure", "slackOkMonster", "slackOkUpkeep", "slackOkProfit", "slackFoundGift", "slackFoundRough", "slackFoundSpend", "slackFoundNap", "slackFoundGuard", "slackFoundCare", "slackFoundTidy", "slackCall", "slackGood", "slackFix", "slackLeave", "slackKeep", "slackDoneFix", "slackDoneFixSame", "slackDoneLeave", "slackDoneKeep", "slackDoneKeepLess", "slackDoneFew"]
const FULL_TALKS := ["firstBoss"]  # そのうち、全画面の場面

# 1つめのダンジョンができた：町の性質の話のあとに、えらんだ場所の町の説明（site○○）を1つだけはさむ
static func builtLines(s: Dictionary) -> Array:
	var out: Array = storyLines("built").duplicate(true)
	var near = G.cityAccess(s.dungeons[0].x, s.dungeons[0].y) if s.dungeons.size() else null
	if near == null:
		return out
	var kind := G.cityKind(near.city)
	var more: Array = storyLines("site" + kind.capitalize()).duplicate(true)
	for l in more:
		l.text = fillTokens(str(l.text), {"町": near.city.name})
	return out.slice(0, 3) + more + out.slice(3)

static func talkLines(talk: Dictionary, s: Dictionary) -> Array:
	if talk.id == "built":
		return builtLines(s)
	var lines: Array = storyLines(talk.id).duplicate(true)
	var vals := talkValues(s, newStore(s) if talk.id == "sitingResult" else null)
	for l in lines:
		l.text = fillTokens(str(l.text), vals)
	if talk.has("rank"):
		lines.append_array(rankNoteLines(s, talk.rank))
	return lines

# 今月（月末の確認中なら その月）の店のヴィータ：total・hurt（ダメージで）・kill（倒して上乗せ）・quick（ダメージなし・すぐ帰って0の人）
static func monthVita(s: Dictionary) -> Dictionary:
	var out := {"total": 0, "hurt": 0, "kill": 0, "quick": 0}
	for r in s.get("monthReport", []):
		out.total += int(Core.or0(r.get("vita")))
		out.hurt += int(Core.or0(r.get("vitaHurt")))
		out.kill += int(Core.or0(r.get("vitaKill")))
		out.quick += int(Core.or0(r.get("quickLeft")))
	return out

# 台本の ｛名前｝ を、いまの数字や店の名前にかえる（せりふはコードに書かない。数字だけ入れる）
# 街の種類と、多い職業（種類は地図から決まる。G の地図でないとき（テスト）は 街の kind）
static func cityGuests(m: Dictionary, city: Dictionary) -> Array:
	var kind := G.cityKind(city) if is_same(m, G.state.get("map")) else str(city.get("kind", "village"))
	return [G.CITY_KINDS[kind].name, "ノーマルの冒険者" if kind == "village" else str(G.CITY_KINDS[kind].more)]
static func talkValues(s: Dictionary, store = null) -> Dictionary:
	var mv := monthVita(s)
	var came := 0
	for r in s.get("monthReport", []):
		came += int(Core.or0(r.get("visitors")))
	var vals := {"何人分": str(Core.CHEST_SERVE), "来た人": Core.js_str(came), "ヴィータ": Core.js_str(mv.total), "ダメージ": Core.js_str(mv.hurt), "上乗せ": Core.js_str(mv.kill), "すぐ帰った": Core.js_str(mv.quick), "落とし物": Core.js_str(s.dungeons.map(func(d): return Core.or0(d.last.get("drops"))).reduce(func(a, b): return a + b, 0) if s.get("dungeons") is Array else 0), "在庫": Core.js_str(s.get("vita", 0)),
		"店": "ダンジョン", "★": "3.0", "町": "近くの村", "来る人": "いろいろな職業の冒険者"}
	var better = mended(s) if s.get("dungeons") is Array else null
	var to_close := Core.monthsToClose(int(s.get("turn", 1)))
	vals["発表会まで"] = "今月の終わり" if to_close == 0 else "あと%dか月" % to_close
	vals["直す前"] = str(int(round(better.last.reachWas / 10.0))) if better != null else "2"
	vals["直した後"] = str(int(round(better.last.reachNow / 10.0))) if better != null else "5"
	for who in Core.PATH_IDS:
		var p = Core.storyPerson(s, who) if s.get("people") is Array else null
		vals[CAST[who].name + "名"] = str(p.name) if p != null else CAST[who].name
	var ds: Array = s.get("dungeons", [])
	if ds.size():
		var d0: Dictionary = store if store != null else ds[0]
		vals["店"] = str(d0.get("name", "ダンジョン"))
		vals["★"] = "%.1f" % float(d0.get("rating", Core.REVIEW_START))
		var m = s.get("map")
		if m is Dictionary and m.get("cities") is Array and d0.has("x"):
			var best = null
			var bd := INF
			for c in m.cities:
				var dd := Vector2(float(c.x) - float(d0.x), float(c.y) - float(d0.y)).length()
				if dd < bd:
					bd = dd
					best = c
			if best != null:
				var who_comes := cityGuests(m, best)
				vals["町"] = "%s（%s）" % [str(best.get("name", "街")), who_comes[0]]
				vals["来る人"] = who_comes[1]
	return vals

static func fillTokens(text: String, vals: Dictionary) -> String:
	if not text.contains("｛"):
		return text
	for k in vals:
		text = text.replace("｛%s｝" % k, str(vals[k]))
	return text

# 条件がそろって まだ見ていない会話（チャレンジが終わったあとは称号の場面だけ）
static func readyTalks(s: Dictionary) -> Array:
	return talks().filter(func(t): return not s.talksSeen.has(t.id) and (not Core.truthy(s.outcome) or t.has("rank")) and t.when.call(s))

static func talksThisMonth(s: Dictionary) -> Array:
	return s.talkLog.ids if int(s.talkLog.turn) == int(s.turn) else []

static func _kind(id: String) -> String:
	for t in talks():
		if t.id == id:
			return t.kind
	return ""

static func pendingTalk(s: Dictionary):
	if not s.introSeen:
		return null
	var all := readyTalks(s)
	var ready := all.filter(func(t): return t.kind != "chat")
	for t in ready:
		if t.kind == "op" or t.kind == "event":
			return t
	var ids := talksThisMonth(s)
	if ready.is_empty():
		return null if ids.size() or all.is_empty() else _pick_chat(s, all)
	if ids.size() >= TALKS_A_MONTH:
		return null
	if ids.size():
		var last := _kind(ids[-1])
		for t in ready:
			if t.kind != last:
				return t
	return ready[0]

# 小ばなしの順番：種と月で決まる（同じ月に何度よんでも同じ）
static func _pick_chat(s: Dictionary, chats: Array) -> Dictionary:
	return chats[int(Core.hash01(int(s.seed), int(s.turn), 7300) * chats.size()) % chats.size()]

# 月末の結果を見ているあいだにも出してよい会話（両替商・称号の場面）
static func settlementTalk(s: Dictionary):
	if s.settlement == null or not s.introSeen:
		return null
	for t in talks():
		if t.get("settlement", false) and not s.talksSeen.has(t.id) and (not Core.truthy(s.outcome) or t.has("rank")) and t.when.call(s):
			return t
	return null

# 建設の場所をえらんでいるあいだにも出してよい会話（建てる場所のえらび方）
static func armedTalk(s: Dictionary):
	if not s.introSeen:
		return null
	for t in talks():
		if t.get("armed", false) and not s.talksSeen.has(t.id) and not Core.truthy(s.outcome) and t.when.call(s):
			return t
	return null

# 会話を見終えた（とじた）：見たことを残し、パーツの段階を開け、あとの処理をする
static func finishTalk(s: Dictionary, talk: Dictionary) -> bool:
	if s.talksSeen.has(talk.id):
		return false
	s.talksSeen.append(talk.id)
	if talk.get("kind", "guide") != "op" and not talk.get("free", false):  # free：短いお知らせ。月2つの数に入れない
		if int(s.talkLog.turn) != int(s.turn):
			s.talkLog = {"turn": s.turn, "ids": []}
		s.talkLog.ids.append(talk.id)
	if talk.has("who"):
		var p = Core.storyPerson(s, talk.who)
		if p != null:
			p.storyTurn = s.turn
	var opened := false
	if talk.has("unlock"):
		opened = Core.unlockStep(s, talk.unlock)
	if talk.has("rank"):
		s.lord.celebrated = maxi(int(s.lord.celebrated), int(talk.rank))
	if talk.id == RANK_TALKS[-1]:
		Core.startEndless(s)
	if talk.id == "firstBoss":
		G.firstBoss()
	if talk.id == "frontier":
		Core.openFrontier(s)
	if talk.id == "merchant" and s.settlement != null:
		s.marketOpen = true
		s.reportOpen = false
	return opened

# ===== ミルカの簿記メモ（月末の結果のいちばん上）=====
static func monthMemoId(s: Dictionary, report) -> String:
	var list: Array = report if report is Array else []
	var sum := func(k: String) -> float:
		var n := 0.0
		for d in list:
			n += float(Core.or0(d.get(k)))
		return n
	var visitors: float = sum.call("visitors")
	var profit: float = sum.call("profit")
	var hits: Array = []
	var checks := [
		["memoDefeat", visitors >= 5 and sum.call("souls") / visitors > 0.35],
		["memoInjury", s.people.any(func(p): return p.injury > 0 and s.dungeons.any(func(d): return d.bossId == p.id))],
		["memoLoss", list.size() > 0 and profit < 0],
		["memoCash", profit > 0 and soulStockValue(s) > s.maka],
		["memoDebt", s.debt > 0],
		["memoTreasure", sum.call("treasureLoss") > 0],
		["memoDrops", sum.call("drops") > 0],
		["memoMonsterUse", sum.call("monsterLoss") > 0],
	]
	for c in checks:
		if c[1]:
			hits.append(c[0])
	for id in hits:
		if ["memoDefeat", "memoInjury", "memoLoss"].has(id):
			return id
	return hits[int(Core.or0(s.get("turn"))) % hits.size()] if hits.size() else "memoQuiet"

static func monthMemoText(s: Dictionary) -> String:
	if not s.talksSeen.has("firstGuests"):
		return ""
	load_story()
	var scene = STORY.get(monthMemoId(s, s.monthReport))
	if scene == null or not scene.lines.size():
		return ""
	return String(scene.lines[0].text).replace("\n", "")
