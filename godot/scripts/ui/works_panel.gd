extends Panel
# 地図の左の「進行中」の帯：工事・研究・人の3つの列と、決算まで。押すと works_view が開く
# 月が進むと、進んだ分だけ目もりがのび、のびきってから「あと○か月」が変わる。できあがった仕事は、最後の目もりが
# うまって「できた！」と出てから、お祝いの画面へ（waiting の間のクリックは、待ち時間をとばす）
signal picked
signal done  # 目もりの動きが終わった

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const WorksView = preload("res://scripts/ui/works_view.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const SIZE := Vector2(244, 250)
const GROW := 0.4    # 目もりがのびる秒
const FLASH := 0.3   # のびきって光る秒
const GAP := 0.12    # 次の列が動きはじめるまで
const END_WORDS := {"startTrip": "もどった！", "beginExam": "終わった！"}
var sig := 0
var paused := false  # 地図が見えていない間は待つ
var veil: Control    # お祝いを待つ間、クリックを受けてとばす
var _jobs := {}      # いま見せている仕事 {列: workNow の形}
var _moves := {}     # 動いている途中 {列: {"job"・"to"・"end"（できあがり）・"t"・"label"・"pips"}}

func _ready() -> void:
	size = SIZE
	add_theme_stylebox_override("panel", UI.semi_panel_style(0.88))
	mouse_filter = Control.MOUSE_FILTER_STOP

func show_state() -> void:
	var s: Dictionary = G.state
	var now := hash([s.works, s.trip, s.turn])
	if now == sig:
		return
	sig = now
	_find_moves(s)
	_build(s)

# 前に見せた仕事とくらべて、進んだ・できあがった列をさがす
func _find_moves(s: Dictionary) -> void:
	var late := 0.0
	var before := _moves
	_moves = {}
	for lane in Core.WORK_LANES:
		var old = _jobs.get(lane)
		var j = Core.workNow(s, lane)
		_jobs[lane] = j
		if old == null or Motion.reduced:
			continue
		var from: float = int(old.months) - int(old.left)
		var old_left := int(old.left)
		if before.has(lane):  # 動ききる前に、また進んだ
			old = before[lane].job
			from = old.fill
			old_left = before[lane].old_left
		var ended: bool = s.works.news.any(func(n): return n.lane == lane and n.ok and (n.title == old.title or old.op == "startTrip" and n.title == "探索から帰ってきた"))
		var same: bool = j != null and j.title == old.title and j.op == old.op
		if not ended and not (same and int(j.months) - int(j.left) > from):
			continue
		var show: Dictionary = old.duplicate() if ended else j.duplicate()
		show.merge({"fill": from, "from": from, "flash": 0.0}, true)
		_moves[lane] = {"job": show, "to": float(show.months) if ended else float(int(j.months) - int(j.left)), "end": ended, "t": -late, "old_left": old_left}
		late += GAP

# できあがりを見せている途中か
func finishing() -> bool:
	return visible and _moves.values().any(func(m): return m.end)

# お祝いの画面を待つ間、ほかの所を押せないようにする（押したら、とばす）
func hold() -> void:
	if veil != null:
		return
	veil = Control.new()
	veil.size = Vector2(1280, 720)
	veil.z_index = 60
	veil.set_meta("pad_click", true)
	veil.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			skip())
	get_parent().add_child(veil)

func skip() -> void:
	if veil != null:
		veil.queue_free()
		veil = null
	_moves = {}
	_build(G.state)
	done.emit()

func _process(dt: float) -> void:
	if _moves.is_empty() or paused or not is_visible_in_tree():
		return
	var left := false
	for lane in _moves:
		var m: Dictionary = _moves[lane]
		m.t += minf(dt, 0.05)
		var k := clampf(m.t / GROW, 0, 1)
		m.job.fill = lerpf(m.job.from, m.to, 1.0 - pow(1.0 - k, 3))
		m.job.flash = clampf(1.0 - (m.t - GROW) / FLASH, 0, 1) if k >= 1 else 0.0
		m.pips.queue_redraw()
		if k >= 1:
			m.label.text = END_WORDS.get(m.job.op, "できた！") if m.end else "あと%dか月" % m.job.left
		left = left or m.t < GROW + FLASH
	if not left:
		skip()

func _build(s: Dictionary) -> void:
	UI.clear(self)
	var y := 10.0
	for lane in Core.WORK_LANES:
		var move = _moves.get(lane)
		var j = move.job if move != null else Core.workNow(s, lane)
		var next = s.works[lane].next if move == null or not move.end else null  # できあがりの間は、次の仕事をまだ出さない
		var b := UI.button(self, "", Rect2(8, y, SIZE.x - 16, 62), func(): picked.emit())
		b.tooltip_text = "%s：%s" % [Core.WORK_LANES[lane].name, "%s（あと%dか月）" % [j.title, j.left] if j != null else Core.WORK_LANES[lane].idle] + ("\n次の予約：%s" % next.title if next != null else "")
		UI.icon_rect(b, WorksView.LANE_ICONS[lane], 30, Vector2(8, 16))
		_line(b, j.title if j != null else "%s：なし" % Core.WORK_LANES[lane].name, Vector2(44, 3 if j != null and next != null else 20 if j == null and next == null else 9), SIZE.x - 70, 14, UI.TEXT if j != null else UI.MUTED)
		if j != null:
			var p: Control = WorksView.pips(j, 88, 9)
			var py := 21.0 if next != null else 31.0
			p.position = Vector2(44, py)
			if next != null:
				_line(b, "次：" + next.title, Vector2(44, 39), SIZE.x - 70, 14, UI.MUTED)
			b.add_child(p)
			var rest := _line(b, "あと%dか月" % (j.left if move == null else move.old_left), Vector2(138, py - 1), 86, 14, UI.GOLD)
			if move != null:
				move.label = rest
				move.pips = p
		else:
			if next != null:
				_line(b, "次：%s" % next.title, Vector2(44, 31), SIZE.x - 70, 14, UI.GOLD)
			else:
				_line(b, "＋", Vector2(SIZE.x - 48, 15), 28, 22, UI.GOLD)  # あいている列：押すと始められる
		y += 66
	var close := Core.monthsToClose(int(s.turn))
	_line(self, "決算発表会まで あと%dか月" % close if close else "決算発表会は、今月の終わり", Vector2(16, y + 2), SIZE.x - 30, 14, UI.MUTED)

func _line(on: Control, t: String, at: Vector2, w: float, fs: int, color: Color) -> Label:
	var l := UI.label(on, t, at, fs, color)
	l.size = Vector2(w, 22)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
