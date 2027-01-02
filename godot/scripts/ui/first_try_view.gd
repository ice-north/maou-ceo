extends Control
# ためしのほら穴（core/first_try.gd）：はじまりの物語のすぐあとの、最初の遊び（ユーザー指示 2027-01-02）。
# 会話 tryStart → 巣が入口のまま見る → tryFail → 光る所を1つ押して、巣を動かす → 同じ7人を見る → tryWin → 黒い画面に tryCard → closed。
# 説明は ミルカのせりふだけ。会話の外で出す文字は、スキップのボタンと、ヴィータの数だけにする。

signal closed

const UI = preload("res://scripts/ui/ui.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const Story = preload("res://scripts/story/story.gd")
const TalkView = preload("res://scripts/ui/talk_view.gd")
const TextView = preload("res://scripts/ui/story_text_view.gd")
const PatrolView = preload("res://scripts/ui/patrol_view.gd")
const Try = preload("res://scripts/core/first_try.gd")

const FADE := 0.7
const PACE := 2.0       # 見る速さ（巡回の時計の何倍か）
const PACE_FAST := 6.0  # 見ているあいだに押したとき
const HOLD_OFF := 1.5   # 会話を読む手が いきおいで早送りしないよう、はじめの この秒は押しても進めない
const NEAR := 3.0        # 人の動きを見せるときの大きさ
const BEFORE := -0.6     # まだ だれも来ていない時刻
const CARD := 3.2       # 題の文が出きってから、ひとりでに進むまで

var step := "start"  # start → front → fail → move → deep → win → card
var lair: int = Try.FRONT
var runs := {}  # 巣の場所 → 歩かせた結果
var patrol: Control
var talk: Control
var spots: Array = []
var _stage: Control   # 巡回の画面を入れる所
var _over: Control    # 光る所と、手前の黒い幕
var _black: ColorRect
var _skip: Button
var _hands: Control   # いま押す所（見ているあいだは画面ぜんたい、巣を動かすときは 光る3か所）
var _word: Control
var _t := 0.0      # いまの段に入ってからの秒
var _clock := 0.0
var _born := -9.0  # 巣が動いた時

func _ready() -> void:
	size = Vector2(1280, 720)
	z_index = 50
	mouse_filter = MOUSE_FILTER_STOP
	_stage = Control.new()
	_stage.size = size
	_stage.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_stage)
	_over = Control.new()
	_over.size = size
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_spots)
	add_child(_over)
	_hands = Control.new()
	_hands.size = size
	_hands.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_hands)
	_black = ColorRect.new()
	_black.size = size
	_black.color = Color.BLACK
	_black.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_black)
	_skip = UI.button(self, "スキップ", Rect2(1140, 24, 116, 40), func(): closed.emit(), 16)
	_put(-1)
	_shade(0.0, FADE)
	_say("tryStart")

func _shade(to: float, secs: float) -> Tween:
	var tw := create_tween()
	tw.tween_property(_black, "modulate:a", to, 0.01 if Motion.reduced else secs)
	return tw

# 見ているあいだと題の文：画面のどこを押しても next()
func _press_all() -> void:
	var c := Control.new()
	c.size = size
	for m in ["pad_click", "pad_default", "pad_plain"]:
		c.set_meta(m, true)
	c.gui_input.connect(_press)
	_hand([c])

# 押す所を入れかえる。パッドは、いつもここから始まる（「スキップ」に のこらない）
func _hand(list: Array) -> void:
	for c in _hands.get_children():
		c.queue_free()
		_hands.remove_child(c)
	for c in list:
		_hands.add_child(c)
	if list.size():
		_hands.add_to_group("pad_new")

func result() -> Dictionary:
	return Try.result(runs[lair]) if runs.has(lair) else {"vita": 0}

# 巣を cell に置いたほら穴を、はじめの時刻で止めて見せる
func _put(cell: int) -> void:
	lair = cell
	if cell >= 0 and not runs.has(cell):
		runs[cell] = Try.run(cell)
	if patrol != null:
		patrol.queue_free()
	patrol = PatrolView.new()
	patrol.size = size
	patrol.stage = true
	patrol.input = Try.patrol(cell, runs[cell if cell >= 0 else Try.FRONT] if runs.size() else Try.run(Try.FRONT))
	patrol.paused = true
	patrol.time = BEFORE
	patrol.speed = PACE
	patrol.watched.connect(_seen)
	_stage.add_child(patrol)
	patrol.mouse_filter = MOUSE_FILTER_IGNORE
	patrol.board.mouse_filter = MOUSE_FILTER_IGNORE

func _say(id: String) -> void:
	talk = TalkView.new()
	talk.scene = false
	talk.lines = Story.storyLines(id).duplicate(true)
	for l in talk.lines:
		l.text = Story.fillTokens(str(l.text), {"ヴィータ": str(result().vita)})
	talk.closed.connect(_said)
	if id == "tryStart":  # ヴェルが「入口だ」と言ったとき、巣があらわれる
		talk.turned.connect(func(l): if is_same(l, talk.lines[-1]) and lair < 0: _nest())
	add_child(talk)
	move_child(_skip, -1)
	_hand([])
	talk.add_to_group("pad_new")

func _said() -> void:
	talk.queue_free()
	talk = null
	match step:
		"start":
			if lair < 0:
				_nest()
			patrol.look_at_cell(4.0, 9.5, NEAR)
			_watch("front")
		"fail": _choose()
		"win": _title()

func _nest() -> void:
	_put(Try.FRONT)
	_born = _clock

func _watch(next: String) -> void:
	step = next
	_t = 0.0
	patrol.paused = false
	_press_all()

func _seen() -> void:
	if step == "front":
		step = "fail"
		_say("tryFail")
	elif step == "deep":
		step = "win"
		_say("tryWin")

# 奥の部屋の3か所を光らせる。どこを押しても、巣がそこへ動く
func _choose() -> void:
	step = "move"
	_hand([])
	patrol._fit_iso(true)
	for c in Try.DEEP:
		var at := spot(c)
		var b := UI.button(_hands, "", Rect2(at - Vector2(44, 34), Vector2(88, 68)), _moved.bind(c), 14)
		for n in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(n, StyleBoxEmpty.new())
		b.set_meta("cell", c)
		spots.append(b)
	spots[-1].set_meta("pad_default", true)
	_hands.add_to_group("pad_new")

func spot(c: int) -> Vector2:
	return patrol.board.position + patrol.iso_point(c % Try.W + 0.5, c / Try.W + 0.5)

func _moved(c: int) -> void:
	spots = []
	_put(c)
	_born = _clock
	patrol.look_at_cell(7.0, 9.5, NEAR, true)
	_watch("deep")

func _process(delta: float) -> void:
	_t += delta
	_clock += delta
	_over.queue_redraw()

func _draw_spots() -> void:
	var half := Vector2(patrol.ISO_TW, patrol.ISO_TH) / 2.0 * float(patrol.cam.zoom)
	var late := _clock - _born
	if late < 0.8 and lair >= 0 and not Motion.reduced:  # 巣があらわれた所が、ふわっと光って消える
		_tile(spot(lair), half * (1.0 + late), 0.8 * (1.0 - late / 0.8))
	for b in spots:
		var on: bool = b.is_hovered() or b.has_focus()
		var beat := 0.5 if Motion.reduced else 0.5 + 0.5 * sin(_t * 3.0)
		_tile(spot(int(b.get_meta("cell"))), half, 1.3 if on else 0.6 + 0.4 * beat)

func _tile(at: Vector2, half: Vector2, power: float) -> void:
	var p := PackedVector2Array([at - Vector2(0, half.y), at + Vector2(half.x, 0), at + Vector2(0, half.y), at - Vector2(half.x, 0)])
	_over.draw_colored_polygon(p, Color(1.0, 0.82, 0.4, 0.55 * power))
	p.append(p[0])
	_over.draw_polyline(p, Color(1.0, 0.88, 0.55, power), 2.0, true)

# 黒い画面に、題の文だけ
func _title() -> void:
	step = "card"
	_t = 0.0
	_skip.visible = false
	move_child(_black, -1)
	_word = TextView.new()
	_word.size = Vector2(1080, 120)
	_word.position = Vector2(100, 325)
	_word.font_size = 40
	_word.centered = true
	add_child(_word)
	_word.text = str(Story.storyLines("tryCard")[0].text)
	_word.finish()
	_word.modulate.a = 0.0
	_press_all()
	move_child(_hands, -1)
	var tw := _shade(1.0, FADE)
	tw.tween_property(_word, "modulate:a", 1.0, 0.01 if Motion.reduced else 1.2)
	tw.tween_interval(CARD)
	tw.tween_callback(_end)

func _end() -> void:
	if step == "card":
		step = "done"
		closed.emit()

func next() -> void:
	if talk != null:
		talk._go_next()
	elif step in ["front", "deep"] and _t >= HOLD_OFF:
		patrol.speed = PACE_FAST
	elif step == "card" and _word.modulate.a >= 1.0:
		_end()

func _press(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		next()

func _unhandled_input(event: InputEvent) -> void:
	if talk == null and step != "move" and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		next()
