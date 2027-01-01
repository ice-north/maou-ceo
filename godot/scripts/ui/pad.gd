extends CanvasLayer
# ゲームパッド（とキーボード）だけで遊ぶための共通のしくみ。画面のファイルには手を入れず、ここだけで動く。
# 画面にあるボタンを自分でさがし、えらんでいる所を光らせ（ユーザー指示 2027-01-01「枠で囲むのではなく、光らせる」。マウスを重ねたボタンも同じ光り方）、決定のときはそこを「押した」ことにする。
# だから、新しい画面やボタンを足しても、そのままゲームパッドで押せる（とくべつな用意はいらない）。
#
#   十字キー・矢印キー　えらぶ所をうごかす（押しっぱなしでくり返す）
#   A・Enter・Space　　えらんでいる所を押す（会話は次へ）
#   B　　　　　　　　　とじる・もどる・やめる（いちばん手前の物）
#   左スティック　　　　十字キーと同じ（えらぶ所をうごかす）
#   矢印のカーソル　　　地図で建てる場所をえらぶときだけ、ひとりでに出る（ユーザー指示 2026-12-28）。
#   　　　　　　　　　　スティックか十字キーでうごかし、A で決める。L を押している間はゆっくり
#   方眼紙（中を作る）　十字キーかスティックでマスをえらび、A で置く（押したまま うごかすと続けて掘る）、X でけす
#   L・R（キーボードも同じ）　中を作るで、L＝左のパーツの欄へ、R＝右の欄へ とぶ。もう一度押すと方眼紙へもどる
#   　　　　　　　　　　ほかの画面では、となりの見出し（meta pad_tab）へ切りかえる
#   X　　　　　　　　　「１か月進める」（meta pad_month）をえらぶ。押すのは A（うっかり月を進めないように）
#   右スティック上下　　スクロール（スクロールする物がないときは、まん中でホイール＝地図の拡大・縮小）
#   Y　　　　　　　　　元にもどす（中を作る）
#   ＋（START）　　　　☰メニュー
#
# 矢印キーと Enter を自分で使う画面は、グループ pad_own_keys に入る（その間、キーボードは画面にまかせる）。
# 画面のほうで合図を出したいときは、ボタンに meta をつける：
#   pad_default＝開いたとき最初にえらぶ所　pad_cancel＝B で押す所　pad_click＝ボタンでないが押せる所
#   pad_grid＝マスの集まり（grid_view.gd の pad_step・pad_rect で中をうごく）　pad_next＝押したあとに えらぶ所
#   pad_menu＝下のメニュー（決定しても えらんだまま。左右で となりへ続けて動ける。ユーザー指示 2027-01-01）　pad_lit＝いま開いているメニュー　pad_group＝作り直しても同じ小窓とみなす名前
#   pad_tab＝見出し（L・R で切りかえる）　pad_month＝X でえらぶ所　pad_keys＝方眼紙で手を止めたとき、マスのそばに出すキーの説明を答える関数（[["A", "掘る"], …]）
#   ボタンの角には、押すキーの印を出す（_badges。パッドを使っている間だけ。キーボードは L・R だけ）
#   pad_plain＝光らせない（会話の枠。名前の札に重なるため。ユーザー指摘 2026-12-28）
#   pad_links＝文の中の［url］を1つずつえらべる RichTextLabel　pad_point＝地図の上の店や街（map_view.gd の pad_sync が置く）
# グループ：pad_new＝いま開いた画面（1回だけ、その中をえらぶ）　pad_points＝地図（pad_sync・pad_siting・pad_start）　pad_panel＝いま開いている画面や小窓（左右は その中だけをうごく。下のメニューから上で入る）　pad_first＝先に読む物（会話。出ている間は矢印を出さない）
# マウスをうごかすと、えらんでいる光とカーソルは消える（マウスの操作はこれまでと同じ）。

const Motion = preload("res://scripts/ui/motion.gd")
const FONT = preload("res://fonts/ShipporiMinchoB1-Bold.woff2")

enum Mode { MOUSE, FOCUS, POINTER }

const STAGE := Vector2(1280, 720)
const DEADZONE := 0.28
const POINTER_SPEED := 620.0
const SLOW := 0.3
const REPEAT_FIRST := 0.38
const REPEAT_NEXT := 0.11
const STICK_ON := 0.55  # 左スティックを、これより倒すと1つ動く
const STICK_OFF := 0.35
const NUDGE := 12.0  # 矢印のカーソルを、キーのひと押しで動かす幅
const SCROLL_STEP := 44
const SCROLL_EVERY := 0.06
const CANCEL_WORDS := ["とじる", "もどる", "やめる"]
# B で とじる物がないとき：左の文字のボタンが見えていたら、右の文字のボタンを押す（☰メニューをとじる）
const CANCEL_TOGGLES := [["タイトルへ", "☰"]]
const SHORTCUTS := {JOY_BUTTON_Y: "元にもどす", JOY_BUTTON_START: "☰"}
const DIRS := {JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN, JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT}
const KEY_DIRS := {"ui_up": Vector2.UP, "ui_down": Vector2.DOWN, "ui_left": Vector2.LEFT, "ui_right": Vector2.RIGHT}

var mode := Mode.MOUSE
var selected: Control = null
var pointer := STAGE / 2
var _overlay: Control
var _tip: Label
var _light: Control  # ボタンの上に足す光（下の色に足し算で重ねる）
var _caps: Control  # ボタンの角の、キーの印
var _hot: Control = null  # マウスを重ねているボタン
var _axes := {}
var _synth := false
var _held_dir := Vector2.ZERO
var _stick_dir := Vector2.ZERO
var _press_at := Vector2.ZERO
var _link := 0  # pad_links の中で、えらんでいる番号
var _repeat := 0.0
var _scroll_wait := 0.0
var _mask := 0
var _slow := false
var _last_center := Vector2(-1, -1)
var _last_text := ""
var _last_group := 0
var _trail: Array = []  # 板・小窓ごとの、さいごに えらんでいた所（とじたら、そこへもどる）
var _time := 0.0
var _badges: Array = []  # [{n: ボタン, key: "B" など, right: 右の角に出すか}]
var _badge_wait := 0.0
var _rest := 0.0  # 方眼紙の同じマスに とどまっている秒数
var _rest_at := Vector2.ZERO
var _keys: Array = []  # いま出しているキーの説明
static var by_pad := false  # いまコントローラーで遊んでいる（画面の言葉を変えるのに使う。変わると、グループ pad_words の pad_words() を呼ぶ）

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay = Control.new()
	_overlay.size = STAGE
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_light = Control.new()
	_light.size = STAGE
	_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	_light.draw.connect(_draw_light)
	_overlay.draw.connect(_light.queue_redraw)
	add_child(_light)
	_caps = Control.new()
	_caps.size = STAGE
	_caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caps.draw.connect(_draw_badges)
	_overlay.draw.connect(_caps.queue_redraw)
	add_child(_caps)
	_tip = Label.new()
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_theme_font_override("font", FONT)
	_tip.add_theme_font_size_override("font_size", 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.1, 0.94)
	sb.border_color = Color("#7a6340")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_tip.add_theme_stylebox_override("normal", sb)
	_overlay.add_child(_tip)

# ===== 入力 =====
func _input(event: InputEvent) -> void:
	if _synth:
		return
	if event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length_squared() > 0:
			_set_mode(Mode.MOUSE)
		return
	if event is InputEventMouseButton:
		_set_mode(Mode.MOUSE)
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > DEADZONE:
		_use_pad(true, event.device)
	elif event is InputEventKey and event.pressed:
		_use_pad(false, 0)
	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		_axes[jm.axis] = jm.axis_value
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		_button(jb.button_index, jb.pressed)
		get_viewport().set_input_as_handled()
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or _typing():
		return
	if (k.keycode == KEY_L or k.keycode == KEY_R) and not k.echo and not k.ctrl_pressed and _side(-1 if k.keycode == KEY_L else 1):
		get_viewport().set_input_as_handled()
		return
	if _keys_owned():
		return
	for a in KEY_DIRS:
		if k.is_action(a):
			_move(KEY_DIRS[a])
			get_viewport().set_input_as_handled()
			return
	# マウスで遊んでいる間の Enter は、これまでどおり（会話を進める など）
	if mode != Mode.MOUSE and not k.echo and k.is_action("ui_accept"):
		if mode == Mode.POINTER:
			_tap(pointer)
		else:
			_accept()
		get_viewport().set_input_as_handled()

# 矢印キーと Enter を自分で使う画面（グループ pad_own_keys。中を作るの方眼紙のカーソル）が出ている間は、
# キーボードはその画面にまかせる（ゲームパッドはこれまでどおり pad が受け持つ）
func _keys_owned() -> bool:
	if mode == Mode.FOCUS and _valid(selected) and not _on_grid():  # L・R で左右の欄へとんだ：欄の中は、ほかの画面と同じにえらぶ
		return false
	for n in get_tree().get_nodes_in_group("pad_own_keys"):
		if n is CanvasItem and (n as CanvasItem).is_visible_in_tree():
			return true
	return false

func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

func _button(b: int, pressed: bool) -> void:
	if DIRS.has(b):
		if pressed:
			_move(DIRS[b])
			_held_dir = DIRS[b]
			_repeat = REPEAT_FIRST
		elif _held_dir == DIRS[b]:
			_held_dir = Vector2.ZERO
		return
	match b:
		JOY_BUTTON_A:
			_press(MOUSE_BUTTON_LEFT, pressed)
		JOY_BUTTON_X:
			_press(MOUSE_BUTTON_RIGHT, pressed)
		JOY_BUTTON_B:
			if pressed:
				_cancel()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			_slow = pressed and b == JOY_BUTTON_LEFT_SHOULDER
			if pressed and mode != Mode.POINTER:
				_side(-1 if b == JOY_BUTTON_LEFT_SHOULDER else 1)
		_:
			if pressed and SHORTCUTS.has(b):
				_press_text(SHORTCUTS[b])

# A・X を押した・はなした。矢印のカーソルと方眼紙では、その場所をマウスで押したことにする（押したまま動かすとドラッグ）
func _press(button: int, pressed: bool) -> void:
	if not pressed:
		if _mask & (1 << (button - 1)):
			_mouse_button(_press_at, button, false)
		return
	if mode == Mode.POINTER:
		_press_at = pointer
		_mouse_button(pointer, button, true)
	elif mode == Mode.FOCUS and _on_grid():
		_press_at = selected.pad_rect().get_center()
		_mouse_button(_press_at, button, true)
	elif button == MOUSE_BUTTON_LEFT:
		_accept()
	else:
		for t in targets():
			if t.n.has_meta("pad_month"):
				_set_mode(Mode.FOCUS)
				_select(t.n)

# L・R：中を作るでは左右の欄へ、ほかの画面では となりの見出しへ
func _side(side: int) -> bool:
	return _jump(side) or _turn_tab(side)

# いちばん手前の見出しの列
func _tabs(ts: Array) -> Array:
	var list := ts.filter(func(t): return t.n.has_meta("pad_tab"))
	return list.filter(func(t): return t.n.get_parent() == list[-1].n.get_parent()).map(func(t): return t.n)

func _turn_tab(side: int) -> bool:
	var tabs := _tabs(targets())
	if tabs.size() < 2:
		return false
	var at := 0
	for i in tabs.size():
		if (tabs[i] as BaseButton).button_pressed:
			at = i
	var to: Control = tabs[posmod(at + side, tabs.size())]
	_set_mode(Mode.FOCUS)
	_select(to)
	_click(to)
	return true

# L・R で左右の欄へとぶ（画面の pad_side が、欄と、はじめにえらぶ物を教える）。その欄にいるときは、方眼紙へもどる
func _jump(side: int) -> bool:
	for n in get_tree().get_nodes_in_group("pad_own_keys"):
		if not n.has_method("pad_side") or not (n as CanvasItem).is_visible_in_tree():
			continue
		var to: Dictionary = n.pad_side(side)
		if to.is_empty():
			return false
		var ts := targets().map(func(t): return t.n)
		var pick: Control = null
		if mode == Mode.FOCUS and _valid(selected) and to.panel.is_ancestor_of(selected):
			pick = to.back
		elif ts.has(to.first):
			pick = to.first
		else:
			for t in ts:
				if to.panel.is_ancestor_of(t):
					pick = t
					break
		if pick == null:
			return false
		_set_mode(Mode.FOCUS)
		_select(pick)
		return true
	return false

func _on_grid() -> bool:
	return _valid(selected) and selected.has_meta("pad_grid")

# 建てる場所をえらんでいる地図（なければ null）。会話が出ている間は、先に会話を読む
func _site() -> Control:
	for n in get_tree().get_nodes_in_group("pad_first"):
		if (n as CanvasItem).is_visible_in_tree():
			return null
	for n in get_tree().get_nodes_in_group("pad_points"):
		if (n as CanvasItem).is_visible_in_tree() and n.pad_siting():
			return n
	return null

func _move_pointer(by: Vector2) -> void:
	pointer = (pointer + by).clamp(Vector2.ZERO, STAGE - Vector2.ONE)
	_press_at = pointer
	_mouse_motion(pointer)

# 左スティック：倒した向きを、十字キーと同じ1つの向きになおす
func _read_stick(stick: Vector2) -> void:
	var dir := _stick_dir
	if stick.length() < STICK_OFF:
		dir = Vector2.ZERO
	elif stick.length() > STICK_ON:
		dir = Vector2(signf(stick.x), 0) if absf(stick.x) >= absf(stick.y) else Vector2(0, signf(stick.y))
	if dir == _stick_dir:
		return
	if _held_dir == _stick_dir:
		_held_dir = dir
	_stick_dir = dir
	if dir != Vector2.ZERO:
		_held_dir = dir
		_repeat = REPEAT_FIRST
		_move(dir)

func _process(delta: float) -> void:
	_time += delta
	var stick := Vector2(_axes.get(JOY_AXIS_LEFT_X, 0.0), _axes.get(JOY_AXIS_LEFT_Y, 0.0))
	var site := _site() if mode != Mode.MOUSE else null
	if site != null and mode == Mode.FOCUS:
		pointer = site.pad_start()
		_set_mode(Mode.POINTER)
		_mouse_motion(pointer)
	elif site == null and mode == Mode.POINTER:
		_set_mode(Mode.FOCUS)
		_keep_selection()
	if mode == Mode.POINTER:
		var go := _held_dir * 0.6
		if stick.length() > DEADZONE:
			go = stick.normalized() * pow((stick.length() - DEADZONE) / (1.0 - DEADZONE), 1.5)
		if go != Vector2.ZERO:
			_move_pointer(go * POINTER_SPEED * (SLOW if _slow else 1.0) * delta)
	else:
		_read_stick(stick)
	var sy: float = _axes.get(JOY_AXIS_RIGHT_Y, 0.0)
	_scroll_wait -= delta
	if absf(sy) > DEADZONE and _scroll_wait <= 0:
		_scroll_wait = SCROLL_EVERY
		_scroll(1 if sy > 0 else -1)
	if _held_dir != Vector2.ZERO and mode != Mode.POINTER:
		_repeat -= delta
		if _repeat <= 0:
			_repeat = REPEAT_NEXT
			_move(_held_dir, true)
	if mode == Mode.FOCUS:
		_keep_selection()
	_badge_wait -= delta
	if mode != Mode.MOUSE and _badge_wait <= 0:
		_badge_wait = BADGE_EVERY
		_find_badges()
	var here: Vector2 = selected.pad_rect().position if mode == Mode.FOCUS and _on_grid() else Vector2(-1, -1)
	_rest = _rest + delta if here == _rest_at and _mask == 0 and here.x >= 0 else 0.0
	if _rest == 0.0:
		_keys = []
	elif _rest >= REST and _rest - delta < REST and by_pad and selected.has_meta("pad_keys"):
		_keys = (selected.get_meta("pad_keys") as Callable).call()
	_rest_at = here
	var was := _hot
	var h := get_viewport().gui_get_hovered_control() as Button if mode == Mode.MOUSE else null
	_hot = h if h != null and not h.disabled else null
	if mode != Mode.MOUSE or _hot != null or is_instance_valid(was):
		_overlay.queue_redraw()

func _set_mode(m: int) -> void:
	if mode == m:
		return
	if _mask != 0:
		# 押したままカーソルをやめたら、はなしたことにする
		for b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if _mask & (1 << (b - 1)):
				_mouse_button(_press_at, b, false)
	mode = m as Mode
	_overlay.queue_redraw()
	if m != Mode.FOCUS:
		_tip.visible = false

# ===== 画面にある、押せる物をさがす =====
# 手前に来る順（あとの物ほど手前）にならべる。area＝見えていてマウスが当たる所、clip＝親のスクロールなどで切りとられる所
func _scan() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("pad_points"):
		n.pad_sync()
	_walk(get_tree().root, Rect2(Vector2.ZERO, STAGE), null, out)
	return out

func _walk(node: Node, clip: Rect2, sc: Control, out: Array) -> void:
	for child in node.get_children():
		if child == self or child is Window:
			continue
		var c := child as Control
		if c == null:
			if not (child is CanvasItem and not (child as CanvasItem).visible):
				_walk(child, clip, sc, out)
			continue
		if not c.visible:
			continue
		var r := c.get_global_rect()
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE or c.has_meta("pad_point"):
			out.append({"n": c, "rect": r, "area": r.intersection(clip), "clip": clip, "sc": sc})
		if c.clip_contents:
			_walk(c, clip.intersection(r), c, out)
		else:
			_walk(c, clip, sc, out)

static func _clickable(n: Control) -> bool:
	if n is BaseButton:
		return not (n as BaseButton).disabled
	if n.has_meta("pad_click") or n.has_meta("pad_grid"):
		return true
	if n.has_meta("pad_links"):
		return not _links(n).is_empty()
	# ボタンでないが、押すと動く物（会話の枠など）
	if n is ScrollBar or n is ScrollContainer or n is RichTextLabel or n is Label:
		return false
	for c in n.gui_input.get_connections():
		var who: Object = c.callable.get_object()
		if who != null and who.get_script() != null:
			return true
	return false

# 文の中の押せる所（[url]）：[{meta, text, para}]。tip: はアイコンの説明なので とばす
static func _links(n: Control) -> Array:
	var out: Array = []
	var src: String = n.get("text")
	var tags := RegEx.create_from_string("\\[img[^\\]]*\\][^\\[]*\\[/img\\]|\\[[^\\]]*\\]")
	for m in RegEx.create_from_string("(?s)\\[url=([^\\]]*)\\](.*?)\\[/url\\]").search_all(src):
		if m.get_string(1).begins_with("tip:"):
			continue
		out.append({"meta": m.get_string(1), "text": tags.sub(m.get_string(2), "", true).strip_edges(), "para": src.left(m.get_start()).count("\n")})
	return out

# いま えらんでいる所（マス・文の中の1行なら、その部分だけ）
func _focus_rect() -> Rect2:
	if selected.has_meta("pad_grid"):
		return selected.pad_rect()
	var r := selected.get_global_rect()
	if selected.has_meta("pad_links"):
		var l := _links(selected)
		if not l.is_empty():
			var rt := selected as RichTextLabel
			var para: int = l[clampi(_link, 0, l.size() - 1)].para
			var y := rt.get_paragraph_offset(para)
			var next := rt.get_paragraph_offset(para + 1) if para + 1 < rt.get_paragraph_count() else y + 24.0
			return Rect2(r.position + Vector2(0, y - rt.get_v_scroll_bar().value), Vector2(r.size.x, maxf(20.0, next - y)))
	return r

# 中でうごける物（方眼紙・文の中）なら、その中でうごく。外へ出るなら false
func _move_inside(dir: Vector2, again: bool) -> bool:
	if selected.has_meta("pad_grid"):
		if selected.pad_step(Vector2i(dir)):
			_press_at = selected.pad_rect().get_center()
			_mouse_motion(_press_at)
			return true
		return again or _mask != 0  # 押しっぱなしのまま、方眼紙の外へは出ない
	if selected.has_meta("pad_links"):
		var l := _links(selected)
		if l.is_empty():
			return false
		_link = clampi(_link, 0, l.size() - 1)
		var step := 1 if dir.x + dir.y > 0 else -1
		var i := _link + step
		while i >= 0 and i < l.size() and dir.y != 0 and l[i].para == l[_link].para:
			i += step
		if i < 0 or i >= l.size() or (dir.x != 0 and l[i].para != l[_link].para):
			return false
		_link = i
		var rt := selected as RichTextLabel
		var bar := rt.get_v_scroll_bar()
		var y := rt.get_paragraph_offset(l[i].para)
		if y < bar.value or y + 24 > bar.value + rt.size.y:
			bar.value = y - rt.size.y / 2
		return true
	return false

# i 番目の物の「押す場所」。ほかの物にかくれて押せないなら null
func _spot(list: Array, i: int):
	var e: Dictionary = list[i]
	if not e.area.has_area():
		# スクロールの外にある（見えていない）物：スクロールする箱そのものが手前にあれば、えらべる
		if e.sc == null or not e.clip.has_area():
			return null
		var q: Vector2 = e.clip.get_center()
		for j in range(i + 1, list.size()):
			if list[j].area.has_point(q) and not e.sc.is_ancestor_of(list[j].n):
				return null
		return e.rect.get_center()
	var p: Vector2 = e.area.get_center()
	for j in range(i + 1, list.size()):
		if list[j].area.has_point(p) and not list[j].n.has_meta("pad_point"):
			return null
	return p

# いま押せる物：[{n, rect, spot}]（手前に来る順）
func targets() -> Array:
	var list := _scan()
	var out: Array = []
	for i in list.size():
		if _clickable(list[i].n):
			var p = _spot(list, i)
			if p != null:
				out.append({"n": list[i].n, "rect": list[i].rect, "spot": p, "sc": list[i].sc})
	return out

static func _text_of(n: Control) -> String:
	if n.has_meta("pad_text"):  # 字のないアイコンだけのボタン（メニューなど）
		return str(n.get_meta("pad_text"))
	return str(n.get("text")) if "text" in n else ""

static func _is_cancel(n: Control) -> bool:
	if n.has_meta("pad_cancel"):
		return true
	if not (n is BaseButton):
		return false
	var t := _text_of(n)
	for w in CANCEL_WORDS:
		if t.ends_with(w):
			return true
	return false

func _valid(n) -> bool:
	return n != null and is_instance_valid(n) and (n as Control).is_inside_tree() and (n as Control).is_visible_in_tree()

# ===== えらぶ =====
func _select(n: Control) -> void:
	var was_point: bool = _valid(selected) and selected.has_meta("pad_point")
	if n != selected:
		_link = 0
	selected = n
	if n == null:
		return
	if n.has_meta("pad_grid"):
		n.pad_used.emit()
	if was_point or n.has_meta("pad_point"):  # 店のわけなどの ふきだしを、えらんでいる所に合わせる
		_mouse_motion(n.get_global_rect().get_center())
	_last_center = n.get_global_rect().get_center()
	_last_text = _text_of(n)
	_last_group = _group(n)
	if not n.has_meta("pad_point"):
		_trail = _trail.filter(func(k): return k.group != _last_group)
		_trail.append({"group": _last_group, "text": _last_text, "at": _last_center})
		if _trail.size() > 6:
			_trail.pop_front()
	# スクロールの中なら、見える所まで動かす
	var p := n.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(n)
		p = p.get_parent()

# その物が入っている「まとまり」（画面のすぐ下の板・小窓）。小窓をとじたあと、たまたま同じ場所にある
# うしろのボタン（「１か月進める」など）を えらんでしまわないように、えらび直すのは同じまとまりの中だけ
static func _group(n: Node) -> int:
	var chain: Array = []
	var p := n
	while p != null:
		if p.has_meta("pad_group"):
			return hash(p.get_meta("pad_group"))
		chain.append(p)
		p = p.get_parent()
	return (chain[chain.size() - 4] if chain.size() >= 4 else n).get_instance_id()

# 開いたとき最初にえらぶ所
func _default(list: Array) -> Control:
	var pick: Control = null
	for t in list:
		if t.n.has_meta("pad_default"):
			pick = t.n
	if pick != null:
		return pick
	for t in list:
		if not (t.n is BaseButton or t.n.has_meta("pad_point") or t.n.has_meta("pad_links")):
			pick = t.n
	if pick != null:
		return pick
	for t in list:
		if not (_is_cancel(t.n) or t.n.has_meta("pad_point")):
			return t.n
	return list[0].n if list.size() else null

# えらんでいた物が消えた・かくれたら、えらび直す（画面は操作のたびに作り直されるので、同じ場所・同じ文字の物をさがす）
func _keep_selection() -> void:
	for n in get_tree().get_nodes_in_group("pad_new"):  # いま開いた画面（下のメニューの画面）の中へうつる
		n.remove_from_group("pad_new")
		if _valid(selected) and selected.has_meta("pad_menu"):  # 下のメニューから開いた：メニューに のこる
			continue
		var inside := targets().filter(func(t): return n.is_ancestor_of(t.n))
		if inside.size():
			_select(_default(inside))
			return
	if _valid(selected) and _clickable(selected):
		var list := _scan()
		for i in list.size():
			if list[i].n == selected:
				if _spot(list, i) != null:
					return
				break
	var ts := targets()
	var best: Control = null
	var best_d := INF
	for t in ts:
		var d: float = t.rect.get_center().distance_to(_last_center)
		var same: bool = _last_text != "" and _text_of(t.n) == _last_text
		if _last_center.x >= 0 and _group(t.n) == _last_group and ((same and d < 200) or d < 60):
			d -= 1000.0 if same else 0.0
			if d < best_d:
				best_d = d
				best = t.n
	if best == null and _last_center.x >= 0:  # 画面をとじた：その画面を開く前に いた所へもどる（新しいものから）
		for i in range(_trail.size() - 1, -1, -1):
			var k: Dictionary = _trail[i]
			for t in ts:
				if k.group != _last_group and _group(t.n) == k.group and _text_of(t.n) == k.text and t.rect.get_center().distance_to(k.at) < 200:
					best = t.n
			if best != null:
				break
	if best == null:  # 開いている小窓があれば、その中から（うしろの地図へ とばない）
		var open := _open_panel()
		var inside := ts.filter(func(t): return open != null and open.is_ancestor_of(t.n))
		best = _default(inside if inside.size() else ts)
	_select(best)

# いま開いている画面・小窓（いちばん手前）
func _open_panel() -> Control:
	var out: Control = null
	for n in get_tree().get_nodes_in_group("pad_panel"):
		if _valid(n) and not n.is_queued_for_deletion():
			out = n
	return out

static func _lit_menu(list: Array) -> Control:
	for t in list:
		if t.n.has_meta("pad_menu") and t.n.get_meta("pad_lit", false):
			return t.n
	return null

# again＝押しっぱなしのくり返し
func _move(dir: Vector2, again := false) -> void:
	if mode == Mode.POINTER:
		_move_pointer(dir * NUDGE)
		return
	if mode != Mode.FOCUS:
		_wake()
		return
	_keep_selection()
	if not _valid(selected) or _move_inside(dir, again):
		return
	var from := _focus_rect()
	var best: Control = null
	var list := targets()
	var open := _open_panel()
	if open != null and selected.has_meta("pad_menu") and dir.y < 0:  # 下のメニューから上：開いている画面の中へ
		var inside := list.filter(func(t): return open.is_ancestor_of(t.n))
		if inside.size():
			_select(_default(inside))
			return
	# 来た道をもどる：いま来た向きの 反対を押したら、かならず前の所へ
	if dir == -_came_dir and _valid(_came_from) and _came_to == selected and list.any(func(t): return t.n == _came_from):
		best = _came_from
	else:
		best = next_of(selected, from, dir, list, open)
	if best != null:
		var was := selected
		_select(best)
		_came_from = was
		_came_to = best
		_came_dir = dir
	elif dir.y != 0 and open != null and open.is_ancestor_of(selected):  # 先に押す物がない：長い中身なら、そのまま送る
		_scroll(int(dir.y), false)

var _came_from: Control
var _came_to: Control
var _came_dir := Vector2.ZERO
const OVERLAP := 6.0  # これだけ重なっていれば、同じ行（列）とみなす

# 押した向きの「すぐとなり」。①同じ行（列）にある物の中で、いちばん近い物 ②なければ、ななめ先の いちばん近い物。
# 中心どうしでなく、はしと はしの すきまで くらべる（大きいボタンのとなりの 小さいボタンを とばさない）
func next_of(sel: Control, from: Rect2, dir: Vector2, list: Array, open: Control) -> Control:
	var within: bool = open != null and open.is_ancestor_of(sel)
	var my_sc = null
	for t in list:
		if t.n == sel:
			my_sc = t.sc
	var best: Control = null
	var best_score := INF
	for t in list:
		if t.n == sel or (within and dir.x != 0 and not open.is_ancestor_of(t.n)):
			continue
		var r: Rect2 = t.rect
		var src := from
		if t.n.has_meta("pad_grid"):  # 大きな方眼紙は、いちばん近いはしで くらべる
			r = Rect2(from.get_center().clamp(r.position, r.end) - Vector2(4, 4), Vector2(8, 8))
		elif t.sc != null and t.sc != my_sc:  # ほかの箱の、スクロールして見えていない物へは とばない
			r = r.intersection(t.sc.get_global_rect())
			if r.size.x < 4 or r.size.y < 4:
				continue
		if t.n.has_meta("pad_grid"):
			pass
		elif from.encloses(r):  # 枠の中のボタン（会話の ◁ ▷ など）：枠のまん中から見る
			src = Rect2(from.get_center(), Vector2.ZERO)
		elif r.encloses(from):
			r = Rect2(r.get_center(), Vector2.ZERO)
		var gap: float
		var cross: float  # 横にずれている すきま（マイナスは重なり）
		var off: float
		if dir.x != 0:
			gap = r.position.x - src.end.x if dir.x > 0 else src.position.x - r.end.x
			cross = maxf(r.position.y - src.end.y, src.position.y - r.end.y)
			off = absf(r.get_center().y - src.get_center().y)
		else:
			gap = r.position.y - src.end.y if dir.y > 0 else src.position.y - r.end.y
			cross = maxf(r.position.x - src.end.x, src.position.x - r.end.x)
			off = absf(r.get_center().x - src.get_center().x)
		if gap < -OVERLAP:
			continue
		var score := maxf(gap, 0.0)
		if cross < -OVERLAP or (cross < 0 and minf(r.size.y, src.size.y) * minf(r.size.x, src.size.x) < 1):
			score += off * 0.3
		else:
			score += 1000.0 + maxf(cross, 0.0) * 2.0 + off * 0.3
		if score < best_score:
			best_score = score
			best = t.n
	if best != null and within and best.has_meta("pad_menu") and _lit_menu(list) != null:  # 中から下へ出るときは、いま開いているメニューへ
		best = _lit_menu(list)
	return best

# ゲームパッドを使いはじめた：いまフォーカスのある物か、最初の所をえらぶ
func _wake() -> void:
	var f := get_viewport().gui_get_focus_owner()
	_set_mode(Mode.FOCUS)
	if f != null:
		get_viewport().gui_release_focus()
		for t in targets():
			if t.n == f:
				_select(f)
				return
	_keep_selection()

# ===== 押す =====
func _accept() -> void:
	if mode != Mode.FOCUS:
		_wake()
		# 最初のひと押しは えらぶだけ（会話だけは そのまま進める）
		if not _valid(selected) or selected is BaseButton:
			return
	_keep_selection()
	if _valid(selected):
		_click(selected)

func _click(n: Control) -> void:
	if n.has_meta("pad_links"):
		var l := _links(n)
		if not l.is_empty():
			(n as RichTextLabel).meta_clicked.emit(l[clampi(_link, 0, l.size() - 1)].meta)
		return
	if n.has_meta("pad_point"):  # 店をえらんだら、開いた詳細の中へうつる
		_tap(n.get_global_rect().get_center())
		_mouse_motion(Vector2(2, 2))  # ふきだしを残さない
		selected = null
		_last_center = Vector2(-1, -1)
		return
	if n.has_meta("pad_next"):
		var next: Control = n.get_meta("pad_next")
		_click_button(n)
		if _valid(next):
			_select(next)
		return
	_click_button(n)

func _click_button(n: Control) -> void:
	for t in targets():
		if t.n == n:
			var area: Rect2 = t.rect
			if t.sc != null and not t.sc.get_global_rect().has_point(t.spot):
				# まだスクロールの外：見える所まで動かして、次のコマで押す
				_select(n)
				await get_tree().process_frame
				if not _valid(n):
					return
				area = n.get_global_rect().intersection((t.sc as Control).get_global_rect())
				if not area.has_area():
					return
				_tap(area.get_center())
			else:
				_tap(t.spot)
			get_viewport().gui_release_focus()
			return

func _press_text(text: String) -> bool:
	var hit: Control = null
	for t in targets():
		if t.n is BaseButton and _text_of(t.n).begins_with(text):
			hit = t.n
	if hit != null:
		_click(hit)
	return hit != null

func _cancel() -> void:
	var ts := targets()
	var hit: Control = null
	for t in ts:
		if _is_cancel(t.n):
			hit = t.n
	if hit != null:
		_click(hit)
		return
	for pair in CANCEL_TOGGLES:
		for t in ts:
			if _text_of(t.n) == pair[0] and _press_text(pair[1]):
				return
	# とじるボタンのない画面は、Esc と同じ
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	_push(ev)

func _scroll(sign: int, wheel := true) -> void:
	if mode == Mode.POINTER:
		_wheel(pointer, sign)
		return
	# えらんでいる物の入っているスクロール、なければ いちばん手前のスクロールできる物
	var box: Control = null
	var p: Node = selected.get_parent() if _valid(selected) else null
	while p != null and box == null:
		if p is ScrollContainer and _can_scroll(p):
			box = p
		p = p.get_parent()
	if box == null:
		var list := _scan()
		for i in list.size():
			var n: Control = list[i].n
			if (n is ScrollContainer or n is RichTextLabel) and _can_scroll(n) and list[i].area.has_area():
				var c: Vector2 = list[i].area.get_center()
				var hidden := false
				for j in range(i + 1, list.size()):
					if list[j].area.has_point(c) and not n.is_ancestor_of(list[j].n):
						hidden = true
						break
				if not hidden:
					box = n
	if box == null:
		if wheel:
			_wheel(Vector2(640, 356), sign)
		return
	var bar: VScrollBar = box.call("get_v_scroll_bar")
	bar.value += sign * SCROLL_STEP

static func _can_scroll(n: Control) -> bool:
	var bar: VScrollBar = n.call("get_v_scroll_bar")
	return bar != null and bar.max_value > bar.page + 1

# ===== マウスのふりをする（舞台の座標で送る） =====
func _push(ev: InputEvent) -> void:
	_synth = true
	get_viewport().push_input(ev, true)
	_synth = false

func _mouse_motion(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = _mask
	_push(ev)

func _mouse_button(pos: Vector2, button: int, pressed: bool) -> void:
	var bit := 1 << (button - 1)
	if pressed:
		_mouse_motion(pos)
		_mask |= bit
	else:
		if button <= MOUSE_BUTTON_MIDDLE and not (_mask & bit):
			return
		_mask &= ~bit
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = button as MouseButton
	ev.pressed = pressed
	ev.button_mask = _mask
	_push(ev)

func _tap(pos: Vector2) -> void:
	_mouse_button(pos, MOUSE_BUTTON_LEFT, true)
	_mouse_button(pos, MOUSE_BUTTON_LEFT, false)

func _wheel(pos: Vector2, sign: int) -> void:
	var b := MOUSE_BUTTON_WHEEL_DOWN if sign > 0 else MOUSE_BUTTON_WHEEL_UP
	_mouse_motion(pos)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = pos
		ev.global_position = pos
		ev.button_index = b
		ev.pressed = pressed
		ev.factor = 1.0
		_push(ev)

# ===== えらんでいる所の光・カーソル =====
const HALO := 9.0  # まわりに もれる光のはば
const CUT := 5.0  # ボタンの角の大きさ（UI.ornate と同じ）

static func _shape(r: Rect2, cut: float) -> PackedVector2Array:
	var c := minf(cut, minf(r.size.x, r.size.y) / 3)
	var a := r.position
	var b := r.end
	return PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c), Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c)])

# 見えている四角（切りぬきの外は のぞく）
func _seen(n: Control, r: Rect2) -> Rect2:
	var p := n.get_parent()
	while p != null:
		if p is Control and (p as Control).clip_contents:
			r = r.intersection((p as Control).get_global_rect())
		p = p.get_parent()
	return r

# 光らせる四角（なければ空）。マスの上だけは、どのマスか分かるように _draw_overlay が線で出す
func _lit_rect() -> Rect2:
	if mode == Mode.MOUSE and is_instance_valid(_hot) and _hot.is_visible_in_tree():
		return _seen(_hot, _hot.get_global_rect())
	if mode == Mode.FOCUS and _valid(selected) and not selected.has_meta("pad_plain") and not selected.has_meta("pad_grid"):
		return _seen(selected, _focus_rect())
	return Rect2()

func _pulse() -> float:
	return 1.0 if mode == Mode.MOUSE or Motion.reduced else 0.8 + 0.2 * sin(_time * 4.0)

func _draw_light() -> void:
	var r := _lit_rect()
	if not r.has_area():
		return
	var k := _pulse() * clampf(90.0 / r.size.y, 0.45, 1.0)  # 大きな札は、字が読めるように ひかえめ
	# ボタンの中：上から下へ うすくなる光
	var a := Color(0.32, 0.25, 0.15) * k
	var b := Color(0.17, 0.12, 0.07) * k
	var pts := _shape(r, CUT)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(a.lerp(b, (p.y - r.position.y) / r.size.y))
	_light.draw_polygon(pts, cols)

func _draw_halo() -> void:
	var r := _lit_rect()
	if not r.has_area():
		return
	# ボタンの外：ふちの線はなく、外へ とけて消える光
	var c := Color(1.0, 0.8, 0.36, 0.6 * _pulse())
	var z := Color(c, 0.0)
	var q := _shape(r, CUT)
	var w := _shape(r.grow(HALO), CUT + HALO * 0.8)
	for i in q.size():
		var j := (i + 1) % q.size()
		_overlay.draw_polygon(PackedVector2Array([q[i], q[j], w[j], w[i]]), PackedColorArray([c, c, z, z]))

# ===== 押すキーの印 =====
const BADGE_EVERY := 0.12
const BADGE := 21.0
const REST := 0.7  # 方眼紙で、これだけ手を止めたら、キーの説明を出す
# コントローラーごとの、ボタンの字（下・右・左・上の順。並びは Godot の A・B・X・Y）
const PAD_KEYS := {"": ["A", "B", "X", "Y"], "nintendo": ["B", "A", "Y", "X"], "sony": ["×", "○", "□", "△"]}
static var maker := ""

static func key_name(k: String) -> String:
	var i := ["A", "B", "X", "Y"].find(k)
	return k if i < 0 else PAD_KEYS[maker][i]

static func maker_of(joy: String) -> String:
	var j := joy.to_lower()
	for w in ["nintendo", "switch", "joy-con", "joycon"]:
		if w in j:
			return "nintendo"
	for w in ["sony", "playstation", "dualsense", "dualshock", "ps4", "ps5"]:
		if w in j:
			return "sony"
	return ""

func _use_pad(on: bool, device: int) -> void:
	if on:
		maker = maker_of(Input.get_joy_name(device))
	if on == by_pad:
		return
	by_pad = on
	_badge_wait = 0.0
	get_tree().call_group("pad_words", "pad_words")

func _find_badges() -> void:
	_badges = []
	var ts := targets()
	var tabs := _tabs(ts) if get_tree().get_nodes_in_group("pad_own_keys").is_empty() else []
	if tabs.size() > 1:
		_badges.append({"n": tabs[0], "key": "L", "right": false})
		_badges.append({"n": tabs[-1], "key": "R", "right": true})
	if not by_pad:
		return
	var cancel: Control = null
	for t in ts:
		if _is_cancel(t.n):
			cancel = t.n
		elif t.n is BaseButton and _text_of(t.n).begins_with(SHORTCUTS[JOY_BUTTON_Y]):
			_badges.append({"n": t.n, "key": "Y", "right": false})
		elif t.n.has_meta("pad_month") and not _on_grid() and mode == Mode.FOCUS:
			_badges.append({"n": t.n, "key": "X", "right": false})
	if cancel != null and not cancel.has_meta("pad_plain"):
		_badges.append({"n": cancel, "key": "B", "right": false})

func _draw_cap(c: Vector2, key: String) -> void:
	var r := Rect2(c - Vector2.ONE * BADGE / 2, Vector2.ONE * BADGE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#efe6d2")
	sb.border_color = Color("#7a6340")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	_caps.draw_style_box(sb, r)
	_caps.draw_string(FONT, Vector2(r.position.x, c.y + 5), key, HORIZONTAL_ALIGNMENT_CENTER, BADGE, 14, Color("#2a1c10"))

func _draw_badges() -> void:
	if mode == Mode.MOUSE:
		return
	for b in _badges:
		if not _valid(b.n):
			continue
		var r: Rect2 = b.n.get_global_rect()
		_draw_cap(Vector2(r.end.x - 3 if b.right else r.position.x + 3, r.position.y + 3), key_name(b.key))
	if _keys.size() and _on_grid():
		_draw_keys(selected.pad_rect(), _keys)

# マスのそばの、キーの説明：[["A", "掘る"], ["X", "けす"]]
func _draw_keys(cell: Rect2, keys: Array) -> void:
	var w := 8.0
	for k in keys:
		w += BADGE + 5 + FONT.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10
	var at := Vector2(clampf(cell.get_center().x - w / 2, 4, STAGE.x - w - 4), cell.position.y - 38)
	if at.y < 50:
		at.y = cell.end.y + 8
	_caps.draw_style_box(_tip.get_theme_stylebox("normal"), Rect2(at, Vector2(w, 30)))
	var x := at.x + 8
	for k in keys:
		_draw_cap(Vector2(x + BADGE / 2, at.y + 15), key_name(k[0]))
		x += BADGE + 5
		_caps.draw_string(FONT, Vector2(x, at.y + 20), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f6ead2"))
		x += FONT.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10

func _draw_overlay() -> void:
	_tip.visible = false
	_draw_halo()
	if mode == Mode.FOCUS and _valid(selected):
		var r := _seen(selected, _focus_rect())
		if r.has_area() and not selected.has_meta("pad_plain"):
			if selected.has_meta("pad_grid"):
				_overlay.draw_rect(r.grow(5), Color(0, 0, 0, 0.55), false, 2.0)
				_overlay.draw_rect(r.grow(3), Color(1.0, 0.86, 0.45, 0.75 + 0.25 * sin(_time * 5.0)), false, 3.0)
			var tip := selected.tooltip_text
			if selected.has_meta("pad_links"):
				var l := _links(selected)
				tip = "" if l.is_empty() else str(l[clampi(_link, 0, l.size() - 1)].text)
			if tip != "":
				_tip.text = tip
				_tip.reset_size()
				var ts := _tip.get_minimum_size()
				var pos := Vector2(r.position.x, r.end.y + 8)
				if pos.y + ts.y > STAGE.y - 4:
					pos.y = r.position.y - ts.y - 8
				pos.x = clampf(pos.x, 4, STAGE.x - ts.x - 4)
				_tip.position = pos
				_tip.visible = true
	elif mode == Mode.POINTER:
		var a := pointer
		var shape := PackedVector2Array([a, a + Vector2(0, 22), a + Vector2(6, 17), a + Vector2(11, 27), a + Vector2(15, 25), a + Vector2(10, 15), a + Vector2(17, 15)])
		_overlay.draw_colored_polygon(shape, Color("#f3dca0") if _mask == 0 else Color("#ffffff"))
		shape.append(a)
		_overlay.draw_polyline(shape, Color(0.08, 0.05, 0.02), 2.0, true)
