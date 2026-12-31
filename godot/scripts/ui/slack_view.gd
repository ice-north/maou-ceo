extends Control
# 帳簿の「気になる行」（ユーザー指示 2026-12-31「先月との数字の違いを見つけて、理由を教えてくれるイベント」）。
# 流れ：ミルカが落ち着かない → 先月と今月をくらべて、気になる行を押す（ちがう行は、わけを教えてくれる）→ 社員のわけ → 直す・目をつぶる・生かす。
# つぎの月に、同じ形で答え合わせ。中身の計算は company_slack.gd、社員のせりふは story/ledger_lines.txt、ほかは台本の slack〜。
# 左＝革の表紙の帳簿、右＝話している人。色は、見つけたあとの行だけに使う（さがしている間は、色で教えない）

signal changed
signal closed

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Slack = preload("res://scripts/core/company_slack.gd")
const Story = preload("res://scripts/story/story.gd")
const Ledger = preload("res://scripts/ui/ledger.gd")
const Resume = preload("res://scripts/ui/resume.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")

const BOOK := Rect2(56, 56, 604, 608)
const FACE := Rect2(684, 56, 540, 262)
const TALK := Rect2(684, 332, 540, 332)
const NAMES := ["来た人", "冒険者の強さ", "売上（ヴィータ）", "落とし物・売店など", "宝の持ち出し", "魔物消耗費", "維持費"]
const OK := ["slackOkGuests", "slackOkLevel", "slackOkSales", "slackOkOther", "slackOkTreasure", "slackOkMonster", "slackOkUpkeep", "slackOkProfit"]
const HOW := [["fix", "直す"], ["leave", "目をつぶる"], ["keep", "生かす"]]
const KEEP_TEXT := {"gift": "来たい人 ＋15%・宝代がかかる", "rough": "ヴィータ ＋15%・来たい人 −8%", "spend": "入れる人数 ＋12%・維持費がかかる", "nap": "来たい人 ＋12%・ヴィータ −8%"}

var c: Dictionary = {}
var dungeon: Dictionary = {}
var row := 0
var lines: Array = []       # いま話している [{who, face, text}]
var at := 0
var then: Callable          # 話しおわったら
var step := "talk"          # talk / find / choose
var _pic: Control
var _talk: Panel
var _book: Panel
var _say: RichTextLabel

func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.06, 0.86)
	dim.size = size
	add_child(dim)
	c = G.state.slack.case.duplicate(true)
	dungeon = Slack.shop(G.state)
	row = Slack.KINDS[c.id].row
	_book = UI.panel(self, BOOK, Ledger.new())
	_pic = UI.panel(self, FACE, UI.box(Color("#1d1529"), UI.DIM_LINE, 1, 0))
	_pic.clip_contents = true
	_talk = UI.panel(self, TALK, UI.box(Color("#241a34"), UI.DIM_LINE, 1, 0))
	_draw_book(false, c.stage != "find")
	var turn: int = int(G.state.slack.told.size())
	match c.stage:
		"find":
			var intro := scene("slackFirst") if turn <= 1 else [scene("slackIntro")[(turn - 2) % scene("slackIntro").size()]]
			speak(intro, func(): find(scene("slackLook")[0], -1))
		"again":
			speak([scene("slackAgain")[turn % scene("slackAgain").size()], staff("ほうった")], choose)
		"result":
			speak([staff({"fix": "直した", "leave": "ほうった", "keep": "生かした"}[c.how])] + _result(), func(): done("ok"))

# 状態が変わっても、話のとちゅうで作り直さない（表示は、開いたときの c で決まる）
func rebuild() -> void:
	pass

# ===== 文 =====
func _vals() -> Dictionary:
	var per := func(r: Array) -> String: return "%.1f" % (r[2] / maxf(1.0, r[0]))
	return {"社員": Core.ROSTER[c.who].name, "店": dungeon.name, "行名": NAMES[row].replace("（ヴィータ）", ""), "行前": Core.js_str(c.was[row]), "行今": Core.js_str(c.now[row]),
		"行差": Core.js_str(Core.js_round(maxf(1.0, c.was[2] / maxf(1.0, c.was[0]) * c.now[0] - c.now[2]))),
		"来た前": Core.js_str(c.was[0]), "来た今": Core.js_str(c.now[0]), "1人前": per.call(c.was), "1人今": per.call(c.now), "利益前": G.bookNumber(Slack.profit(c.was)), "利益今": G.bookNumber(Slack.profit(c.now))}

func scene(id: String) -> Array:
	var vals := _vals()
	return Story.storyLines(id).map(func(l): return {"who": l.get("who", "secretary"), "face": l.get("face", "normal"), "text": Story.fillTokens(str(l.text), vals)})
func staff(label: String) -> Dictionary:
	return {"who": "", "text": Story.ledgerLine(c.who, c.id, label)}

func _result() -> Array:
	if c.now[0] < c.was[0] * 0.8:
		return scene("slackDoneFew")
	var better: bool = c.now[row] > c.was[row] if row == 2 else c.now[row] < c.was[row]
	match c.how:
		"fix": return scene("slackDoneFix" if better else "slackDoneFixSame")
		"leave": return scene("slackDoneLeave")
	return scene("slackDoneKeep" if Slack.profit(c.now) > Slack.profit(c.was) else "slackDoneKeepLess")

# ===== 左：帳簿 =====
func _draw_book(live: bool, lit: bool, looked := -1) -> void:
	UI.clear(_book)
	var name_ := UI.label(_book, dungeon.name, Vector2(34, 22), 24, Ledger.HEAD)
	UI.fit_label(name_, 536, 24)
	var crew: Array = ["boss", "subBoss", "manager", "clerk", "host"].map(func(r): return Core.person(G.state, dungeon.get(r + "Id"))).filter(func(p): return p != null).map(func(p): return p.name)
	UI.fit_label(UI.label(_book, "はたらく人：" + "・".join(crew), Vector2(34, 58), 16, Ledger.INK), 536, 16)
	UI.label(_book, "入れるのは %s人まで" % Core.js_str(c.cap) + ("　　入れなかった人 %s人" % Core.js_str(c.out[1]) if c.out[1] > 0 else ""), Vector2(34, 82), 16, Ledger.INK)
	for i in 2:
		_right("%sか月目" % Core.js_str(int(c.month) - 1 + i), 296 + i * 136, 116, 14, Ledger.SUB)
	var y := 140.0
	for i in NAMES.size() + 1:
		var total := i == NAMES.size()
		var r := Rect2(24, y, 552, 50)
		if (lit and i == row) or i == looked:
			var bg := ColorRect.new()
			bg.color = Color("#d6c08c")
			bg.position = r.position
			bg.size = r.size
			_book.add_child(bg)
		var on: Control = _book
		var o := Vector2.ZERO  # 押せる行の字は、ボタンの中に置く
		if live:
			var b := UI.button(_book, "", r, look.bind(i))
			for st in ["normal", "hover", "pressed", "focus"]:
				var sb := UI.box(Color(0.45, 0.3, 0.1, 0.0 if st == "normal" else 0.16), Color(0, 0, 0, 0) if st != "focus" else Ledger.HEAD, 2 if st == "focus" else 0, 0)
				b.add_theme_stylebox_override(st, sb)
			b.set_meta("row", i)
			b.tooltip_text = ""
			if i == 0:
				b.set_meta("pad_default", true)
			on = b
			o = r.position
		var fs := 20 if total else 18
		_line(NAMES[i] if not total else "営業利益（魔貨）", Vector2(36, y + 11) - o, fs, Ledger.HEAD if total else Ledger.INK, on)
		for k in 2:
			var v: Array = [c.was, c.now][k]
			var n: float = Slack.profit(v) if total else v[i]
			_right(Core.js_str(n) + "人" if i == 0 else "Lv" + Core.js_str(n) if i == 1 else G.bookNumber(n), 296 + k * 136 - o.x, y + 11 - o.y, fs, Ledger.RED if total and n < 0 else Ledger.INK, on)
		var rule := ColorRect.new()
		rule.color = Ledger.HEAD if total else Ledger.RULE
		rule.position = Vector2(24, y + 50)
		rule.size = Vector2(552, 2 if total else 1)
		_book.add_child(rule)
		y += 51.0

func _line(t: String, p: Vector2, fs: int, col: Color, on: Control = _book) -> Label:
	var l := UI.label(on, t, p, fs, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
func _right(t: String, x: float, y: float, fs: int, col: Color, on: Control = _book) -> void:
	var l := _line(t, Vector2(x, y), fs, col, on)
	l.size.x = 130
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

# ===== 右：話している人 =====
func _face(who: String, face: String) -> void:
	UI.clear(_pic)
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = UI.SMOOTH
	if who == "":  # 社員は、証明写真
		pic.texture = Resume.photo_tex(Core.ROSTER[c.who].race, c.who)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.position = Vector2(150, 8)
		pic.size = Vector2(240, 246)
	else:
		pic.texture = TalkView.art(who, face, G.state)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var bust: Array = Story.CAST[who].bust
		var h := 760.0
		var w: float = h * pic.texture.get_width() / pic.texture.get_height() if pic.texture != null else h
		pic.size = Vector2(w, h)
		pic.position = Vector2(FACE.size.x / 2 - w * bust[0], 14 - h * bust[1])
	_pic.add_child(pic)

func _speaker(who: String) -> String:
	return Core.ROSTER[c.who].name if who == "" else Story.speakerName(who, G.state)

func _bubble(l: Dictionary) -> void:
	_face(l.who, l.get("face", "normal"))
	UI.clear(_talk)
	UI.label(_talk, _speaker(l.who), Vector2(24, 18), 20, UI.GOLD)
	_say = UI.rich(_talk, Rect2(24, 54, 500, 130), 20)
	_say.add_theme_constant_override("line_separation", 6)
	_say.text = UI.esc(Story.plain(l.text))

func speak(list: Array, after: Callable) -> void:
	step = "talk"
	lines = list
	at = 0
	then = after
	_show_line()
func _show_line() -> void:
	_bubble(lines[at])
	var b := UI.primary(UI.button(_talk, "つぎへ", Rect2(364, 262, 152, 50), next, 18))
	b.set_meta("pad_default", true)
	b.grab_focus()
func next() -> void:
	at += 1
	if at < lines.size():
		_show_line()
	else:
		then.call()

# ===== さがす =====
func find(l: Dictionary, looked: int) -> void:
	step = "find"
	_draw_book(true, false, looked)
	_bubble(l)
	UI.label(_talk, "左の帳簿の、気になる行を 押してください。", Vector2(24, 276), 16, UI.MUTED)

func look(i: int) -> void:
	if step != "find":
		return
	if i != row:
		find(scene(OK[i])[0], i)
		return
	_draw_book(false, true)
	var good: bool = Slack.KINDS[c.id].good
	var call_ := scene("slackCall")
	var list: Array = scene("slackFound" + str(c.id).capitalize()) + [call_[int(G.state.slack.told.size()) % call_.size()], staff("わけ"), _lord("ヴェル")]
	if good:
		speak(list + scene("slackGood"), func(): done("ok"))
	else:
		speak(list, choose)
func _lord(label: String) -> Dictionary:
	return {"who": "lord", "face": "troubled", "text": Story.ledgerLine(c.who, c.id, label)}

# ===== えらぶ =====
func choose() -> void:
	step = "choose"
	_face("lord", "normal")
	UI.clear(_talk)
	UI.label(_talk, "どうする？", Vector2(24, 14), 20, UI.GOLD)
	var cost := Slack.fixCost(G.state)
	for i in HOW.size():
		var h: Array = HOW[i]
		var b := UI.button(_talk, "", Rect2(16, 52 + i * 90, 508, 82), pick.bind(h[0]))
		b.set_meta("how", h[0])
		var poor: bool = h[0] == "fix" and G.state.maka < cost
		b.disabled = poor
		var side: String = {"fix": "%d魔貨%s" % [cost, "（足りません）" if poor else ""], "leave": "0魔貨", "keep": KEEP_TEXT[c.id]}[h[0]]
		var desc: String = "今月は、見なかったことにする" if h[0] == "leave" else Story.ledgerLine(c.who, c.id, h[1])
		for t in [UI.label(b, h[1], Vector2(18, 12), 20, UI.TEXT), UI.label(b, side, Vector2(150, 16), 16, UI.BAD if poor else UI.TEXT), UI.label(b, Story.plain(desc), Vector2(18, 48), 16, UI.MUTED)]:
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.fit_label(b.get_child(1), 340, 16)
		b.get_child(1).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.fit_label(b.get_child(2), 474, 16)
		if i == 0:
			b.set_meta("pad_default", true)

func pick(how: String) -> void:
	if step != "choose" or not G.chooseSlack(how).ok:
		return
	changed.emit()
	speak(scene({"fix": "slackFix", "leave": "slackLeave", "keep": "slackKeep"}[how]), func(): closed.emit())

func done(how: String) -> void:
	G.chooseSlack(how)
	changed.emit()
	closed.emit()
