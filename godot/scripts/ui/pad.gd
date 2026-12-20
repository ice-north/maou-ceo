extends CanvasLayer
# ゲームパッド（とキーボード）だけで遊ぶための共通のしくみ。画面のファイルには手を入れず、ここだけで動く。
# 画面にあるボタンを自分でさがし、えらんでいる所に金色のわくを出し、決定のときはそこを「押した」ことにする。
# だから、新しい画面やボタンを足しても、そのままゲームパッドで押せる（とくべつな用意はいらない）。
#
#   十字キー・矢印キー　えらぶ所をうごかす（押しっぱなしでくり返す）
#   A・Enter・Space　　えらんでいる所を押す（会話は次へ）
#   B　　　　　　　　　とじる・もどる・やめる（いちばん手前の物）
#   左スティック　　　　指のカーソルをうごかす（地図・方眼紙など、ボタンでない所をさわる。L を押している間はゆっくり）
#   　カーソルのとき　　A＝押す（押したままうごかすとドラッグ）、X＝右クリック（方眼紙の「けす」）
#   右スティック上下　　スクロール（カーソルのときは その場所でホイール＝地図の拡大・縮小）
#   Y　　　　　　　　　元にもどす（中を作る）
#   ＋（START）　　　　☰メニュー
#
# 矢印キーと Enter を自分で使う画面は、グループ pad_own_keys に入る（その間、キーボードは画面にまかせる）。
# 画面のほうで合図を出したいときは、ボタンに meta をつける：
#   pad_default＝開いたとき最初にえらぶ所　pad_cancel＝B で押す所　pad_click＝ボタンでないが押せる所
# マウスをうごかすと、わくとカーソルは消える（マウスの操作はこれまでと同じ）。

enum Mode { MOUSE, FOCUS, POINTER }

const STAGE := Vector2(1280, 720)
const DEADZONE := 0.28
const POINTER_SPEED := 620.0
const SLOW := 0.3
const REPEAT_FIRST := 0.38
const REPEAT_NEXT := 0.11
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
var _axes := {}
var _synth := false
var _held_dir := Vector2.ZERO
var _repeat := 0.0
var _scroll_wait := 0.0
var _mask := 0
var _slow := false
var _last_center := Vector2(-1, -1)
var _last_text := ""
var _last_group := 0
var _time := 0.0

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay = Control.new()
	_overlay.size = STAGE
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_tip = Label.new()
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	if k == null or not k.pressed or _typing() or _keys_owned():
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
			if mode == Mode.POINTER:
				_mouse_button(pointer, MOUSE_BUTTON_LEFT, pressed)
			elif pressed:
				_accept()
		JOY_BUTTON_X:
			if mode == Mode.POINTER:
				_mouse_button(pointer, MOUSE_BUTTON_RIGHT, pressed)
		JOY_BUTTON_B:
			if pressed:
				_cancel()
		JOY_BUTTON_LEFT_SHOULDER:
			_slow = pressed
		_:
			if pressed and SHORTCUTS.has(b):
				_press_text(SHORTCUTS[b])

func _process(delta: float) -> void:
	_time += delta
	var stick := Vector2(_axes.get(JOY_AXIS_LEFT_X, 0.0), _axes.get(JOY_AXIS_LEFT_Y, 0.0))
	if stick.length() > DEADZONE:
		if mode != Mode.POINTER:
			if mode == Mode.FOCUS and _valid(selected):
				pointer = selected.get_global_rect().get_center()
			_set_mode(Mode.POINTER)
		var power := pow((stick.length() - DEADZONE) / (1.0 - DEADZONE), 1.5)
		pointer += stick.normalized() * power * POINTER_SPEED * (SLOW if _slow else 1.0) * delta
		pointer = pointer.clamp(Vector2.ZERO, STAGE - Vector2.ONE)
		_mouse_motion(pointer)
	var sy: float = _axes.get(JOY_AXIS_RIGHT_Y, 0.0)
	_scroll_wait -= delta
	if absf(sy) > DEADZONE and _scroll_wait <= 0:
		_scroll_wait = SCROLL_EVERY
		_scroll(1 if sy > 0 else -1)
	if _held_dir != Vector2.ZERO:
		_repeat -= delta
		if _repeat <= 0:
			_repeat = REPEAT_NEXT
			_move(_held_dir)
	if mode == Mode.FOCUS:
		_keep_selection()
	if mode != Mode.MOUSE:
		_overlay.queue_redraw()

func _set_mode(m: int) -> void:
	if mode == m:
		return
	if mode == Mode.POINTER and _mask != 0:
		# 押したままカーソルをやめたら、はなしたことにする
		for b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if _mask & (1 << (b - 1)):
				_mouse_button(pointer, b, false)
	mode = m as Mode
	_overlay.queue_redraw()
	if m != Mode.FOCUS:
		_tip.visible = false

# ===== 画面にある、押せる物をさがす =====
# 手前に来る順（あとの物ほど手前）にならべる。area＝見えていてマウスが当たる所、clip＝親のスクロールなどで切りとられる所
func _scan() -> Array:
	var out: Array = []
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
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			out.append({"n": c, "rect": r, "area": r.intersection(clip), "clip": clip, "sc": sc})
		if c.clip_contents:
			_walk(c, clip.intersection(r), c, out)
		else:
			_walk(c, clip, sc, out)

static func _clickable(n: Control) -> bool:
	if n is BaseButton:
		return not (n as BaseButton).disabled
	if n.has_meta("pad_click"):
		return true
	# ボタンでないが、押すと動く物（会話の枠など）
	if n is ScrollBar or n is ScrollContainer or n is RichTextLabel or n is Label:
		return false
	for c in n.gui_input.get_connections():
		var who: Object = c.callable.get_object()
		if who != null and who.get_script() != null:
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
		if list[j].area.has_point(p):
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
	selected = n
	if n == null:
		return
	_last_center = n.get_global_rect().get_center()
	_last_text = _text_of(n)
	_last_group = _group(n)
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
		if not (t.n is BaseButton):
			pick = t.n
	if pick != null:
		return pick
	for t in list:
		if not _is_cancel(t.n):
			return t.n
	return list[0].n if list.size() else null

# えらんでいた物が消えた・かくれたら、えらび直す（画面は操作のたびに作り直されるので、同じ場所・同じ文字の物をさがす）
func _keep_selection() -> void:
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
	_select(best if best != null else _default(ts))

func _move(dir: Vector2) -> void:
	if mode != Mode.FOCUS:
		_wake()
		return
	_keep_selection()
	if not _valid(selected):
		return
	var from := selected.get_global_rect()
	var best: Control = null
	var best_score := INF
	for t in targets():
		if t.n == selected:
			continue
		var r: Rect2 = t.rect
		var d := r.get_center() - from.get_center()
		var along := d.dot(dir)
		if along < 6:
			continue
		# 進む向きと直角の向きに、重なっていれば まっすぐ先にあるとみなす
		var across := 0.0
		if dir.x != 0:
			across = maxf(0.0, maxf(r.position.y - from.end.y, from.position.y - r.end.y))
			across = absf(d.y) * 0.3 if across == 0 else across + absf(d.y)
		else:
			across = maxf(0.0, maxf(r.position.x - from.end.x, from.position.x - r.end.x))
			across = absf(d.x) * 0.3 if across == 0 else across + absf(d.x)
		var score := along + across * 2.2
		if score < best_score:
			best_score = score
			best = t.n
	if best != null:
		_select(best)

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

func _scroll(sign: int) -> void:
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

# ===== えらんでいる所のわく・カーソル =====
func _draw_overlay() -> void:
	_tip.visible = false
	if mode == Mode.FOCUS and _valid(selected):
		var r := selected.get_global_rect()
		var p := selected.get_parent()
		while p != null:
			if p is Control and (p as Control).clip_contents:
				r = r.intersection((p as Control).get_global_rect())
			p = p.get_parent()
		if r.has_area():
			var glow := 0.75 + 0.25 * sin(_time * 5.0)
			_overlay.draw_rect(r.grow(5), Color(0, 0, 0, 0.55), false, 2.0)
			_overlay.draw_rect(r.grow(3), Color(1.0, 0.86, 0.45, glow), false, 3.0)
			var tip := selected.tooltip_text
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
