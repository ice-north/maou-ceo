extends Control
# 魔界資格試験「三番勝負」：筆記・実技・面接のゲージを1つずつ見せ、最後に合格発表の掲示板を出す。
# 結果は CompanyCore.examRound が決める（ここは見せるだけ）。文は台本の exam〜。どの資格も同じ画面を使う。
# 画面をクリックすると、のびている途中のゲージや発表をとばせる。

signal finished(message: String)

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Story = preload("res://scripts/story/story.gd")
const Resume = preload("res://scripts/ui/resume.gd")
const FILL_TIME := 1.3       # ゲージがのびる秒
const BOARD_TIME := 1.8      # 掲示板の番号が出そろう秒
const BAR_W := 400.0
const COLS := 6
const ROWS := 3
const WIN := Color("#7fd38a")
const LOSE := Color("#ef7a6a")

var step := -1               # いまの勝負（0〜2）。3＝合格発表
var clock := 0.0
var busy := false            # ゲージ・掲示板が動いている
var cells: Array = []        # 勝負ごとの部品
var board: Array = []        # 掲示板の番号の札
var go: Button               # つぎへ・合格発表を見る・もどる
var cheer: Button            # ヴェルが応援する
var result := {}
var id := ""
var person: Dictionary
var number := 0
var panel: Panel
var note: RichTextLabel
var _board_box: Control

func _ready() -> void:
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	id = G.state.exam.license
	person = Core.person(G.state, G.state.exam.person)
	number = 100 + Core.hashText("examNo|%s|%s|%s" % [Core.js_str(G.state.turn), person.id, id]) % 900
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = UI.panel(self, Rect2(110, 40, 1060, 640))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.label(panel, "魔界資格試験　三番勝負", Vector2(28, 18), 26, UI.GOLD)
	UI.label(panel, Core.LICENSES[id].name, Vector2(400, 24), 20)
	var face := TextureRect.new()
	face.texture = Resume.photo_tex(str(person.race), str(person.get("who", "")))
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.position = Vector2(28, 74)
	face.size = Vector2(150, 200)
	face.texture_filter = UI.SMOOTH
	panel.add_child(face)
	var who := UI.rich(panel, Rect2(28, 284, 160, 110), 16)
	who.scroll_active = false
	who.text = "[b]%s[/b] Lv%s\n[color=#b9aacd]受験番号[/color]\n[font_size=26][color=#f3dca0]%d[/color][/font_size]" % [UI.esc(person.name), Core.js_str(person.level), number]
	var asks := Story.storyLines("exam" + id[0].to_upper() + id.substr(1))
	for i in Core.EXAM_ROUNDS.size():
		_round_card(i, Story.plain(str(asks[i % asks.size()].text)))
	note = UI.rich(panel, Rect2(200, 494, 832, 60), 17)
	note.scroll_active = false
	cheer = UI.button(panel, "ヴェルが応援する（1回だけ）", Rect2(250, 572, 300, 48), _on_cheer, 17)
	cheer.visible = false
	go = UI.primary(UI.button(panel, "はじめる", Rect2(580, 572, 230, 48), _on_go, 18))

func _round_card(i: int, ask: String) -> void:
	var r: Dictionary = Core.EXAM_ROUNDS[i]
	var stat := Core.examStat(id, i)
	var card := UI.panel(panel, Rect2(200, 74 + i * 138, 832, 128), UI.box(Color("#241a34"), UI.LINE, 1, 6))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.label(card, r.name, Vector2(18, 10), 22, UI.GOLD)
	UI.label(card, "%s %s" % [Core.STATS[stat].name, Core.js_str(Core.statOf(person, stat))], Vector2(18, 44), 14, UI.MUTED)
	var t := UI.rich(card, Rect2(140, 10, 672, 56), 17)
	t.scroll_active = false
	t.text = UI.esc(ask)
	t.modulate.a = 0.0
	var back := ColorRect.new()
	back.color = Color("#120b1c")
	back.position = Vector2(140, 84)
	back.size = Vector2(BAR_W, 24)
	card.add_child(back)
	var bar := ColorRect.new()
	bar.color = UI.GOLD
	bar.position = back.position
	bar.size = Vector2(0, 24)
	card.add_child(bar)
	var line := ColorRect.new()  # 合格の線
	line.color = Color("#ffffff")
	line.position = Vector2(140 + BAR_W * Core.EXAM_LINE / 100.0, 78)
	line.size = Vector2(3, 36)
	card.add_child(line)
	var mark := UI.label(card, "", Vector2(556, 70), 36, WIN)
	var say := UI.rich(card, Rect2(606, 78, 214, 44), 13)
	say.scroll_active = false
	cells.append({"card": card, "ask": t, "bar": bar, "mark": mark, "say": say, "from": 0.0, "to": 0.0})

# 勝負のゲージを動かしはじめる。from＝のびはじめの所（応援のあとは、前の点から）
func _run(i: int, from := 0.0) -> void:
	var c: Dictionary = cells[i]
	c.ask.modulate.a = 1.0
	c.from = from
	c.to = float(Core.examRound(G.state, i).score)
	c.mark.text = ""
	c.say.text = ""
	c.bar.color = UI.GOLD
	clock = 0.0
	busy = true
	go.visible = false
	cheer.visible = false

func _process(dt: float) -> void:
	if not busy:
		return
	clock += dt
	if step < 3:
		var k := clampf(clock / FILL_TIME, 0, 1)
		var c: Dictionary = cells[step]
		c.bar.size.x = BAR_W * lerpf(c.from, c.to, 1 - pow(1 - k, 3)) / 100.0  # 終わりに近づくほど、ゆっくり
		if k >= 1:
			_round_done()
	else:
		var shown := int(clock / BOARD_TIME * board.size())
		for i in board.size():
			board[i].visible = i < shown
		if shown >= board.size():
			_board_done()

func _gui_input(event: InputEvent) -> void:
	if busy and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		skip()

func skip() -> void:
	if busy:
		clock = 99.0
		_process(0.0)

func _wins() -> int:
	return [0, 1, 2].filter(func(i): return i <= step and Core.examRound(G.state, i).win).size()

func _round_done() -> void:
	busy = false
	var r := Core.examRound(G.state, step)
	var c: Dictionary = cells[step]
	c.bar.color = WIN if r.win else LOSE
	c.mark.text = "○" if r.win else "×"
	c.mark.add_theme_color_override("font_color", WIN if r.win else LOSE)
	var pool := Story.storyLines("examGood" if r.win else "examBad")
	c.say.text = UI.esc(Story.plain(str(pool[(number + step) % pool.size()].text)))
	var can: bool = not r.win and G.state.exam.cheer < 0
	cheer.visible = can
	go.visible = true
	go.text = "合格発表を見る" if step == 2 else "つぎの勝負へ"
	if can:
		note.text = "[color=#ffcf8a]×が出ました。応援すると、この勝負だけ やり直せます。あとの勝負に とっておくこともできます。[/color]"
	elif not r.cheered:
		note.text = ""

func _on_cheer() -> void:
	var before := float(Core.examRound(G.state, step).score)
	if busy or not G.coreOp("cheerExam", [step]).ok:
		return
	var says := Story.storyLines("examCheer")
	note.text = "[color=#f3dca0][b]ヴェル[/b][/color]　%s" % UI.esc(Story.plain(str(says[step % says.size()].text)))
	_run(step, before)

func _on_go() -> void:
	if busy:
		return
	if step >= 3:
		finished.emit(str(result.message))
		return
	step += 1
	note.text = ""
	if step < 3:
		_run(step)
	else:
		_show_board()

# 合格発表：番号のならぶ掲示板。合格なら自分の番号があり、落ちたら ない（ほかの番号は受験番号から決まる）
func _show_board() -> void:
	result = G.coreOp("finishExam", [])
	go.visible = false
	cheer.visible = false
	for c in cells:
		c.card.visible = false
	_board_box = UI.panel(panel, Rect2(200, 74, 832, 404), UI.box(Color("#f1e3c2"), Color("#8a6a35"), 3, 4))
	_board_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.label(_board_box, "合格者の番号", Vector2(30, 16), 24, Color("#4a2f12"))
	var nums := {}
	var i := 0
	while nums.size() < COLS * ROWS - (1 if result.passed else 0):
		var n: int = 100 + Core.hashText("examBoard|%d|%d" % [number, i]) % 900
		if n != number:
			nums[n] = true
		i += 1
	if result.passed:
		nums[number] = true
	var list: Array = nums.keys()
	list.sort()
	for k in list.size():
		var l := UI.label(_board_box, str(list[k]), Vector2(48 + (k % COLS) * 126, 78 + int(k / COLS) * 70.0), 28, Color("#4a2f12"))
		l.set_meta("mine", list[k] == number)
		l.visible = false
		board.append(l)
	clock = 0.0
	busy = true

func _board_done() -> void:
	busy = false
	for l in board:
		if l.get_meta("mine"):
			l.add_theme_color_override("font_color", Color("#c0281a"))
			var ring := Panel.new()
			ring.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0), Color("#c0281a"), 3, 20))
			ring.position = l.position + Vector2(-14, -4)
			ring.size = Vector2(80, 48)
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_board_box.add_child(ring)
	var big := UI.label(_board_box, "合格！　%d番、あった！" % number if result.passed else "%d番は、ない……" % number, Vector2(0, 310), 38, Color("#c0281a") if result.passed else Color("#4a4a5a"))
	big.size.x = 832
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.text = UI.esc(result.message)
	go.text = "おわる"
	go.visible = true
