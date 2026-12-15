extends Control
# Godot の試作：「中を作る」と「ためしに営業」だけ。経営・物語・地図はない。
# 冒険者のシミュレーションは dungeon_sim.gd（JS とまったく同じ答えになるもの）を使う

const Sim = preload("res://scripts/dungeon_sim.gd")
const Core = preload("res://scripts/core/company_core.gd")
const GridView = preload("res://scripts/grid_view.gd")

const GW := 50
const COLS := 20
const ROWS := 20
const GOLD := Color("#f3dca0")
const LINE := Color("#d6b26a")
const PANEL := Color("#21162f")
const TRIAL_WALKERS := 10
const FORECAST_VISITORS := 40
# 試作の条件：Lv1の冒険者、スライム6匹、大スライムのボス、宝箱に銀貨2つと回復薬1つ
const ITEMS := {"coins": {"name": "古びた銀貨", "joy": 2}, "potion": {"name": "回復薬", "joy": 4, "heal": 0.5}}
const TOOLS := [
	["path", "掘る", "床を掘る。1マス幅は細い通路、2×2に広げると部屋"],
	["entrance", "入口", "ふちに1つだけ"],
	["treasure", "宝箱", "冒険者は宝箱を目ざす"],
	["boss", "ボス", "1つだけ"],
	["lair", "魔物の巣", "まわり6歩を魔物がうろつく"],
	["torch", "たいまつ", "まわり3マスが明るくなる"],
	["guard", "見張り", "まわり3マスを見回る"],
	["trap", "ワナ", "体力をけずる。ストレスも"],
	["spring", "回復の泉", "体力が半分もどる"],
	["erase", "けす", "岩にもどす（右クリックでも）"],
]
const OUT_COLORS := {"satisfied": Color("#6fc27a"), "pinch": Color("#e0b040"), "stressed": Color("#d07040"), "bored": Color("#8a86a8"), "defeated": Color("#c8463c")}

var rooms: Array = []
var grid: Control
var tool_buttons := {}
var info: RichTextLabel
var hint: Label
var trial_btn: Button
var undo_stack: Array = []
var forecast := {}

func _ready() -> void:
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = Color("#120b1b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	rooms = _empty()
	# 左：パーツ
	var left := _panel(Rect2(16, 16, 220, 688), "パーツ")
	var y := 56
	for t in TOOLS:
		var b := Button.new()
		b.text = t[1]
		b.tooltip_text = t[2]
		b.toggle_mode = true
		b.position = Vector2(16, y)
		b.size = Vector2(188, 38)
		b.pressed.connect(_pick_tool.bind(t[0]))
		left.add_child(b)
		tool_buttons[t[0]] = b
		y += 42
	y += 8
	for t in [["simple", "おてほん：一本道"], ["loop", "おてほん：バイパス"], ["clear", "全部うめる"], ["undo", "元にもどす"]]:
		var b := Button.new()
		b.text = t[1]
		b.position = Vector2(16, y)
		b.size = Vector2(188, 34)
		b.pressed.connect(_command.bind(t[0]))
		left.add_child(b)
		y += 38
	# まん中：方眼紙
	grid = GridView.new()
	grid.position = Vector2(252, 40)
	grid.size = Vector2(COLS * 32, ROWS * 32)
	add_child(grid)
	grid.rooms = rooms
	grid.painted.connect(_refresh)
	grid.hovered.connect(_hover)
	hint = Label.new()
	hint.position = Vector2(252, 690)
	hint.size = Vector2(640, 24)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("#c9bcd9"))
	add_child(hint)
	var title := Label.new()
	title.text = "中を作る（Godot試作）"
	title.position = Vector2(252, 8)
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", GOLD)
	add_child(title)
	# 右：結果
	var right := _panel(Rect2(908, 16, 356, 688), "ためしに営業")
	trial_btn = Button.new()
	trial_btn.text = "ためしに営業（10人）"
	trial_btn.position = Vector2(16, 52)
	trial_btn.size = Vector2(324, 48)
	trial_btn.pressed.connect(_trial)
	right.add_child(trial_btn)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.position = Vector2(16, 112)
	info.size = Vector2(324, 560)
	info.scroll_active = false
	info.add_theme_font_size_override("normal_font_size", 15)
	info.add_theme_font_size_override("bold_font_size", 15)
	right.add_child(info)
	_pick_tool("path")
	_command("simple")

func _empty() -> Array:
	var g: Array = []
	g.resize(GW * GW)
	g.fill("")
	return g

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = load("res://fonts/ShipporiMinchoB1-Bold.woff2")
	th.default_font_size = 16
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#2d1f42")
	normal.border_color = Color("#7a6340")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	var hover := normal.duplicate()
	hover.bg_color = Color("#3b2a55")
	hover.border_color = LINE
	var pressed := normal.duplicate()
	pressed.bg_color = Color("#5a4220")
	pressed.border_color = GOLD
	pressed.set_border_width_all(2)
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("hover_pressed", "Button", pressed)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", Color("#efe4ff"))
	th.set_color("font_pressed_color", "Button", GOLD)
	th.set_color("font_hover_pressed_color", "Button", GOLD)
	th.set_color("default_color", "RichTextLabel", Color("#efe4ff"))
	return th

func _panel(r: Rect2, title_text: String) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = LINE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 6
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = title_text
	t.position = Vector2(16, 12)
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", GOLD)
	p.add_child(t)
	return p

func _pick_tool(id: String) -> void:
	grid.tool = id
	for k in tool_buttons:
		tool_buttons[k].button_pressed = k == id
	for t in TOOLS:
		if t[0] == id:
			hint.text = "%s：%s" % [t[1], t[2]]

func _hover(c: int) -> void:
	if c < 0 or not forecast.has("comfort"):
		return
	var v: String = rooms[c]
	var s = forecast.comfort.stress[c]
	hint.text = "（%d, %d）%s%s" % [c % GW, c / GW, Core.roomParts[v].name if v != "" else "岩", "　1歩のストレス %.2f" % s if s != null else ""]

# ひと操作の前の形を覚えておく（元にもどす）
func remember() -> void:
	undo_stack.append(rooms.duplicate())
	if undo_stack.size() > 40:
		undo_stack.pop_front()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and event is InputEventKey and (event as InputEventKey).keycode == KEY_Z and (event as InputEventKey).ctrl_pressed:
		_command("undo")

func _command(id: String) -> void:
	if id == "undo":
		if undo_stack.is_empty():
			return
		_set_rooms(undo_stack.pop_back())
		return
	remember()
	match id:
		"simple": _set_rooms(_simple_rooms())
		"loop": _set_rooms(_default_rooms())
		"clear": _set_rooms(_empty())

func _set_rooms(g: Array) -> void:
	rooms = g
	grid.rooms = rooms
	_refresh()

func _fill(g: Array, x0: int, y0: int, x1: int, y1: int, v: String) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			g[y * GW + x] = v

# おてほん（company-core.js の simpleRooms・defaultRooms と同じ形）
func _simple_rooms() -> Array:
	var g := _empty()
	g[9 * GW] = "entrance"
	_fill(g, 1, 9, 4, 9, "path"); _fill(g, 5, 8, 7, 10, "path")
	g[8 * GW + 6] = "torch"; g[10 * GW + 5] = "lair"; g[10 * GW + 7] = "treasure"
	_fill(g, 8, 9, 11, 9, "path"); _fill(g, 12, 8, 14, 10, "path")
	g[8 * GW + 12] = "torch"; g[9 * GW + 14] = "boss"
	return g

func _default_rooms() -> Array:
	var g := _empty()
	g[9 * GW] = "entrance"
	_fill(g, 1, 9, 3, 9, "path"); _fill(g, 4, 8, 7, 11, "path")
	g[8 * GW + 5] = "torch"; g[10 * GW + 6] = "lair"; g[11 * GW + 4] = "treasure"
	_fill(g, 6, 5, 6, 7, "path"); _fill(g, 6, 5, 13, 5, "path"); _fill(g, 13, 5, 13, 7, "path")
	_fill(g, 5, 12, 5, 13, "path"); _fill(g, 5, 13, 13, 13, "path"); _fill(g, 13, 11, 13, 13, "path")
	_fill(g, 12, 8, 14, 10, "path"); g[8 * GW + 12] = "torch"; g[9 * GW + 14] = "boss"
	_fill(g, 10, 14, 10, 14, "path"); _fill(g, 9, 15, 11, 17, "path"); g[15 * GW + 10] = "torch"; g[17 * GW + 11] = "treasure"
	return g

func _dungeon() -> Dictionary:
	return {"id": "trial", "name": "ためしの洞くつ", "kind": "cave", "size": 1, "rooms": rooms, "rocks": [], "entranceWide": false, "garrison": {"slime:lv1": 6}}

func _sim_input(visitors: int, seed: String) -> Dictionary:
	return {"rooms": rooms, "cols": COLS, "rows": ROWS, "comfort": Core.roomComfort(_dungeon()), "visitors": visitors, "level": 1,
		"monsterPower": 6.0, "bossPower": 1.0, "chest": {"coins": 2, "potion": 1}, "items": ITEMS, "forge": {}, "seed": Sim.hash_text(seed), "dark": false}

# 形が変わるたびに、40人ぶんの予想を作り直す
func _refresh() -> void:
	grid.stop_trial()
	var problem: String = Core.roomStats(_dungeon()).problem
	var started := Time.get_ticks_usec()
	var input := _sim_input(FORECAST_VISITORS, "forecast")
	forecast = {"comfort": input.comfort}
	grid.comfort = input.comfort
	grid.queue_redraw()
	trial_btn.disabled = problem != ""
	if problem != "":
		info.text = "[color=#f3dca0][b]まだ営業できません[/b][/color]\n%s" % problem
		return
	var r := Sim.run(input)
	var ms := (Time.get_ticks_usec() - started) / 1000.0
	forecast.result = r
	var m := Sim.mood(r.counts)
	var text := "[color=#f3dca0][b]予想（%d人）[/b][/color]\n満足度 [b]%d[/b]（%s）\n\n" % [FORECAST_VISITORS, m.score, m.label]
	for k in Sim.OUTCOMES:
		var n: int = r.counts[k]
		text += "[color=#%s]■[/color] %s　%d人\n" % [OUT_COLORS[k].to_html(false), Sim.LABELS[k], n]
	text += "\n宝の持ち帰り %d個 ／ ストレスの平均 %d%%\n" % [r.treasureTaken, r.avgStress]
	var rating := Core.roomRating(_dungeon())
	var danger := Core.roomDanger(_dungeon())
	text += "\n[color=#f3dca0][b]形の評価[/b][/color]　%s（%d点）\n" % ["★".repeat(rating.stars) + "☆".repeat(5 - rating.stars), rating.score]
	for tip in rating.tips.slice(0, 2):
		text += "・%s\n" % tip
	text += "[color=#f3dca0][b]むずかしさ[/b][/color]　%d点（%s）\n" % [danger.score, danger.label]
	text += "\n[color=#9c90b0]計算 %.1fミリ秒（Godot・GDScript）[/color]" % ms
	info.text = text

func _trial() -> void:
	if not forecast.has("result"):
		return
	# 予想の40人から、帰り方の割合を保って10人（JS の DungeonSim.sample と同じ考え方を簡単に）
	var list: Array = forecast.result.adventurers
	var picked: Array = []
	for k in Sim.OUTCOMES:
		var group := list.filter(func(a): return a.outcome == k)
		var take := int(round(group.size() * float(TRIAL_WALKERS) / list.size()))
		if group.size() and take == 0:
			take = 1
		for i in mini(take, group.size()):
			picked.append(group[i * group.size() / take])
	picked.sort_custom(func(a, b): return int(a.id.substr(1)) < int(b.id.substr(1)))
	grid.start_trial(picked.slice(0, TRIAL_WALKERS))
	hint.text = "方眼紙を押すと終わります"
