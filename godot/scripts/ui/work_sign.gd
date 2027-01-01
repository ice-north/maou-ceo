extends Panel
# 数か月かかる仕事を始めた・予約したときの知らせ（ユーザー指示 2027-01-01「何が始まったかも わからない」）。
# どの画面から始めても、上のまん中に同じ形で出る：何を・何か月で・終わると どうなる。押すのをじゃませず、ひとりで消える
const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const WorksView = preload("res://scripts/ui/works_view.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const AT := Rect2(360, 76, 560, 104)
const STAY := 3.2
const FADE := 0.25
const START_WORDS := {"build": "工事を始めた", "study": "研究を始めた", "people": "送り出した"}

var _seen := {}  # {列: [いまの仕事の名前, 予約の名前]}
var _turn := -1
var _t := 0.0

func _ready() -> void:
	position = AT.position
	size = AT.size
	z_index = 70
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UI.pick_box(UI.ornate(Color("#2a1a44"), Color("#3a2560"), UI.GOLD, 1.5, 8)))

# 前に見たときとくらべて、同じ月に始まった・予約した仕事があれば知らせる。知らせたら true
func look() -> bool:
	var s: Dictionary = G.state
	var same_month := _turn == int(s.turn)
	_turn = int(s.turn)
	var shown := false
	for lane in Core.WORK_LANES:
		var now = Core.workNow(s, lane)
		var next = s.works[lane].next
		var was: Array = _seen.get(lane, ["", ""])
		var cur := [now.title if now != null else "", next.title if next != null else ""]
		_seen[lane] = cur
		if same_month and not shown:
			if cur[0] != "" and cur[0] != was[0] and was[0] == "":
				_show(lane, now, false)
				shown = true
			elif cur[1] != "" and cur[1] != was[1]:
				_show(lane, next, true)
				shown = true
	return shown

func _show(lane: String, job: Dictionary, reserved: bool) -> void:
	UI.clear(self)
	_t = 0.0
	visible = true
	modulate.a = 1.0 if Motion.reduced else 0.0
	UI.icon_rect(self, WorksView.LANE_ICONS[lane], 64, Vector2(18, 20))
	UI.label(self, "次の仕事に 予約した" if reserved else START_WORDS[lane], Vector2(98, 10), 16, UI.GOLD)
	UI.fit_label(UI.label(self, job.title, Vector2(98, 32), 24, UI.TEXT), 300, 24)
	var gain: String = G.workGain(job.op, job.args)
	if gain != "":
		UI.fit_label(UI.label(self, gain, Vector2(98, 70), 16, UI.MUTED), 440, 16)
	if reserved:
		UI.label(self, "%dか月かかる" % int(job.months), Vector2(420, 14), 16, UI.TEXT)
		return
	var bar: Control = WorksView.pips(job.merged({"left": job.months}), 120, 10)
	bar.position = Vector2(418, 14)
	add_child(bar)
	UI.label(self, "%dか月目に できる" % (int(G.state.turn) + int(job.left)), Vector2(414, 40), 16, UI.GOLD)

func _process(dt: float) -> void:
	if not visible:
		return
	_t += minf(dt, 0.05)
	if not Motion.reduced:
		modulate.a = minf(clampf(_t / FADE, 0, 1), clampf((STAY - _t) / FADE, 0, 1))
	if _t >= STAY:
		visible = false
