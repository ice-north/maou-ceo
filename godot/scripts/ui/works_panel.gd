extends Panel
# 地図の左の「進行中」の帯：工事・研究・人の3つの列と、決算まで。押すと works_view が開く
signal picked

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const WorksView = preload("res://scripts/ui/works_view.gd")
const SIZE := Vector2(244, 250)
var sig := 0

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
	UI.clear(self)
	var y := 10.0
	for lane in Core.WORK_LANES:
		var j = Core.workNow(s, lane)
		var next = s.works[lane].next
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
			_line(b, "あと%dか月" % j.left, Vector2(138, py - 1), 86, 14, UI.GOLD)
		else:
			if next != null:
				_line(b, "次：%s" % next.title, Vector2(44, 31), SIZE.x - 70, 14, UI.GOLD)
			else:
				_line(b, "＋", Vector2(SIZE.x - 48, 15), 28, 22, UI.GOLD)  # あいている列：押すと始められる
		y += 66
	var close := Core.monthsToClose(int(s.turn))
	_line(self, "決算発表会まで あと%dか月" % close if close else "決算発表会は、今月のおわり", Vector2(16, y + 2), SIZE.x - 30, 14, UI.MUTED)

func _line(on: Control, t: String, at: Vector2, w: float, fs: int, color: Color) -> void:
	var l := UI.label(on, t, at, fs, color)
	l.size = Vector2(w, 22)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
