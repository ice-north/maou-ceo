extends Control
# 会話の画面（story-view.js の storyStageHTML と renderTalk の書き写し）。
#   scene = true ：全画面の場面（背景・左右に最後に話した人・見出し・スキップ・下のセリフ枠）。はじまりの物語もこれ
#   scene = false：地図の下の案内（話す人の側に胸から上、セリフ枠の後ろに少し入りこませる）
# 押すと：文字を出している途中なら全部出す。出しきっていれば次へ。最後か「とじる」「スキップ」で closed。
# 進めるときは背景と人物を作り直さず、絵と文字だけを差しかえる（画面がゆれないように）。

signal closed
signal turned(line: Dictionary)  # 行がかわった

const UI = preload("res://scripts/ui/ui.gd")
const Motion = preload("res://scripts/ui/motion.gd")
const Wipe = preload("res://scripts/ui/wipe.gd")
const RankCard = preload("res://scripts/ui/rank_card.gd")
const Breath = preload("res://scripts/ui/breath.gd")
const Story = preload("res://scripts/story/story.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Resume = preload("res://scripts/ui/resume.gd")
const TextView = preload("res://scripts/ui/story_text_view.gd")

var lines: Array = []
var scene := true
var chapter := ""
var rank_up := 0  # 称号が上がった場面：はじめに札が裏返る（rank_card.gd）
var rank_card: Control = null
var done_label := "経営を続ける"
var state: Dictionary = {}
var index := 0

const WHOLE_W := 200.0  # 全画面の場面での、背の低い人物の体のはば（ユーザー指示 2026-12-27：340 は大きすぎ）
const WHOLE_SINK := 62.0  # 足もとが枠の後ろに入る深さ
# 文字を出す音の高さ（人物ごと。ないときは 1.0。話す人のいない地の文は鳴らさない＝会話だけ。ユーザー指示 2026-12-29）
const VOICE := {"": 0.0, "lord": 0.86, "secretary": 1.2, "secretary_past": 1.1, "slime": 1.45, "soul_merchant": 0.68, "zolga": 0.74, "hero_captain": 0.78, "sister": 1.3}
var _bg_name = null
var _bg: Control
var _shade: TextureRect  # 下のほうを暗くする
var _actors := {}  # side → TextureRect
var _box: Control
var _name_tag: Label
var _text: Control
var _count: Label
var _back: Button
var _next: Button
var _bust: Control
var _photo: TextureRect  # 証明写真（人物表の社員）
var _bust_art: TextureRect
var _panel: Control
const GUIDE := Vector2(760, 232)        # 地図の下の案内の枠
const GUIDE_ASIDE := Vector2(640, 208)  # 店の詳細が開いているとき
var _frame: Array = []
var _close: Button
var _aside := false  # 店の詳細が開いているとき：地図の左がわに寄せる
var _coin_badge: Control = null
var _hold := {}  # 読みこんだ絵（パス→絵。会話のあいだ持っておく）
var _warmed := -1  # 次の行の用意をすませた行の番号

func _ready() -> void:
	add_to_group("talks")  # 出ている間は、左下のミルカをしまう（game_screen.gd）
	add_to_group("pad_first")  # ゲームパッド：場所えらびの矢印より、会話を先に
	size = Vector2(1280, 720)
	z_index = 50 if scene else 15
	mouse_filter = Control.MOUSE_FILTER_STOP if scene else Control.MOUSE_FILTER_IGNORE
	if scene:
		_build_scene()
	else:
		_build_bust()
	_show()
	if scene and rank_up > 0 and not Motion.reduced:
		_box.visible = false
		rank_card = RankCard.new(rank_up)
		rank_card.done.connect(func():
			rank_card = null
			_box.visible = true
			_show())  # 札のあとで、はじめの文を出しなおす
		add_child(rank_card)

# 文字を出しきって読んでいるあいだに、次の行の字と絵を用意しておく（押したときに待たないように）。
# 裏のスレッドでは読まない（機械によっては読みこみが止まってしまうため）
func _process(_delta: float) -> void:
	if _warmed == index or not _text.done():
		return
	_warmed = index
	if index + 1 >= lines.size():
		return
	var line: Dictionary = lines[index + 1]
	_text.warm(line.text)
	var who: String = line.get("who", "")
	if who != "" and not Story.CAST[who].get("hidden", false):
		var p := portrait_path(who, line.get("face", "normal"))
		if p != "":
			_tex_path(p)
	if scene and str(line.get("bg", "")) != "":
		var bp := Story.bgPath(line.bg)
		if ResourceLoader.exists(bp):
			_tex_path(bp)

# ===== 絵 =====
static func stageOf(s: Dictionary) -> int:
	var rank := int(s.get("lord", {}).get("rank", 0))
	return 3 if rank >= Story.LORD_FULL_RANK else 2 if rank >= 3 else 1  # 魔王候補から3・魔物の首領から2

func portrait(who: String, face: String) -> Texture2D:
	var p := portrait_path(who, face)
	return null if p == "" else _tex_path(p)

func _tex_path(p: String) -> Texture2D:
	if not _hold.has(p):
		_hold[p] = load(p) as Texture2D
	return _hold[p]

func portrait_path(who: String, face: String) -> String:
	return art_path(who, face, state)

# ほかの画面から、同じ立ち絵を使う
static func art(who: String, face: String, s: Dictionary) -> Texture2D:
	var p := art_path(who, face, s)
	return null if p == "" else load(p) as Texture2D

static func art_path(who: String, face: String, s: Dictionary) -> String:
	var names: Array = []
	if who == "lord":
		for stage in range(stageOf(s), 0, -1):
			names.append("lord%d_%s" % [stage, face])
			names.append("lord%d_normal" % stage)
		names.append_array(["lord_" + face, "lord_normal", "lord"])
	else:
		var art: String = Story.CAST.get(who, {}).get("art", who)
		names.append_array([art + "_" + face, art + "_normal", art])
	for n in names:
		var p := "res://art/%s.png" % n
		if ResourceLoader.exists(p):
			return p
	return ""

# 9スライスの枠（art/frame_talk.png：424px の絵のふちから96px を、画面では48px で。まわり6px は外にはみ出す）
# 絵の中は半分すけている。back は下にしく暗さ：地図の下の案内は 1（うしろの地図や文字がすけないように）、
# 全画面の場面は うすく（ユーザー指示：会話の枠を半透明に）
static func frame(parent: Control, r: Rect2, back_alpha := 1.0) -> Array:
	var back := Panel.new()
	back.position = r.position + Vector2(4, 4)
	back.size = r.size - Vector2(8, 8)
	back.add_theme_stylebox_override("panel", UI.box(Color(0.06, 0.035, 0.1, back_alpha), Color(0, 0, 0, 0), 0, 6))
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(back)
	var tex := UI.tex("frame_talk")
	if tex == null:
		var p := UI.panel(parent, r, UI.box(Color(0.08, 0.05, 0.14, 0.96), UI.LINE, 2, 6))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return [back, p]
	var n := NinePatchRect.new()
	n.texture = tex
	n.patch_margin_left = 96
	n.patch_margin_right = 96
	n.patch_margin_top = 96
	n.patch_margin_bottom = 96
	n.position = r.position - Vector2(6, 6)
	n.size = (r.size + Vector2(12, 12)) * 2
	n.scale = Vector2(0.5, 0.5)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent.add_child(n)
	return [back, n]

func _name_label(parent: Control, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", UI.GOLD)
	var sb := UI.box(Color("#261a38"), UI.LINE, 1, 3)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0.05, 0.03, 0.09, 0.9)
	sb.shadow_size = 3
	l.add_theme_stylebox_override("normal", sb)
	parent.add_child(l)
	return l

# ===== 全画面の場面 =====
func _build_scene() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = size
	add_child(black)
	_bg = Control.new()
	_bg.size = size
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	var shade := TextureRect.new()
	_shade = shade
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.05))
	g.set_color(1, Color(0, 0, 0, 0.6))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.35)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.size = size
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	for side in ["left", "right"]:
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		t.size = Vector2(480, 720)
		t.position = Vector2(90 if side == "left" else 1280 - 90 - 480, 30)
		t.texture_filter = UI.SMOOTH
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if side == "right":
			t.flip_h = false
		add_child(t)
		_actors[side] = t
	if chapter != "":
		var c := UI.label(self, chapter, Vector2(40, 30), 24, UI.GOLD)
		c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		c.add_theme_constant_override("shadow_offset_x", 2)
		c.add_theme_constant_override("shadow_offset_y", 2)
	UI.button(self, "スキップ", Rect2(1140, 24, 116, 40), func(): closed.emit(), 16)
	_box = Control.new()
	_box.position = Vector2(160, 488)
	_box.size = Vector2(960, 212)
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_box.gui_input.connect(_on_box_input)
	_box.set_meta("pad_plain", true)
	add_child(_box)
	frame(_box, Rect2(Vector2.ZERO, _box.size), 0.72)
	_name_tag = _name_label(_box, Vector2(44, -17))
	_coin_badge = _make_coin_badge(_box, Vector2(854, -46))
	_text = TextView.new()
	_text.position = Vector2(38, 22)
	_text.size = Vector2(884, 140)  # 3行まで（台本のせりふは3行におさめる。story_test が確かめる）
	_text.font_size = 25
	_box.add_child(_text)
	_count = UI.label(_box, "", Vector2(40, 170), 14, UI.MUTED)
	_back = UI.button(_box, "◁", Rect2(784, 160, 66, 38), _go_back, 20)
	_back.tooltip_text = "もどる"
	_next = UI.primary(UI.button(_box, "▷", Rect2(860, 160, 72, 38), _go_next, 20))
	_next.set_meta("on_top", true)
	_next.tooltip_text = "次へ"

func _make_coin_badge(parent: Control, pos: Vector2) -> Control:
	var wrap := Panel.new()
	wrap.position = pos
	wrap.size = Vector2(96, 60)
	wrap.add_theme_stylebox_override("panel", UI.box(Color(0.12, 0.08, 0.18, 0.88), UI.GOLD, 1, 6))
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.visible = false
	var ic := TextureRect.new()
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # 大きさより先に決める（あとだと絵の元の大きさのまま広がる）
	ic.texture = UI.tex("vel_coin")
	ic.position = Vector2(6, 8)
	ic.size = Vector2(40, 40)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = UI.SMOOTH
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(ic)
	var lbl := UI.label(wrap, "古びた\nコイン", Vector2(48, 10), 14, UI.GOLD)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(wrap)
	return wrap

func _set_bg(name) -> void:
	if _bg_name != null and _bg_name == name:
		return
	var cg := str(name).begins_with("cg_")
	var wiping := cg and _bg_name != null and not Motion.reduced  # 名場面の絵は、いまの場面の上に ワイプで入る
	_bg_name = name
	_end_curtain()
	_hold_frame(cg, Wipe.TIME if wiping else 0.0)
	if wiping:
		_raise_curtain(_tex_path(Story.bgPath(name)))
		return
	UI.clear(_bg)
	var bp := Story.bgPath("night" if str(name) == "" else str(name))  # 背景を書かない場面は夜
	var tex: Texture2D = _tex_path(bp) if ResourceLoader.exists(bp) else null
	if tex != null:
		_bg.add_child(_full(tex))
	else:
		var night := NightSky.new()
		night.size = size
		_bg.add_child(night)

func _full(tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.size = size
	t.texture_filter = UI.SMOOTH
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

# 名場面の絵が、背景と人物の上に 左から右へ入る。入りきったら、背景をその絵にかえて、人物を消す
var _curtain: Control = null
var _curtain_tween: Tween
func _raise_curtain(tex: Texture2D) -> void:
	_curtain = Control.new()
	_curtain.size = size
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := _full(tex)
	var dark := _shade.duplicate() as TextureRect
	_curtain.add_child(art)
	_curtain.add_child(dark)
	add_child(_curtain)
	move_child(_curtain, _actors.right.get_index() + 1)
	_curtain_tween = Wipe.run(self, [art, dark], func():
		_end_curtain()
		UI.clear(_bg)
		_bg.add_child(_full(tex))
		_clear_actors())

func _end_curtain() -> void:
	if _curtain == null:
		return
	_curtain_tween.kill()
	_curtain.queue_free()
	_curtain = null

func _clear_actors() -> void:
	for t in _actors.values():
		t.texture = null
		Breath.apply(t, "", false)

# 名場面の絵が出たときは、はじめに絵だけを見せてから、会話の枠をうかび上がらせる（その間も、押せば進む）
const CG_LOOK := 1.3
var _look: Tween
func _hold_frame(on: bool, wait: float) -> void:
	if _look != null:
		_look.kill()
	_box.modulate.a = 0.0 if on else 1.0
	if on:
		_look = create_tween()
		_look.tween_interval(wait + CG_LOOK)
		_look.tween_property(_box, "modulate:a", 1.0, 0.35)

# 夜の風景（背景の絵が見つからないときの代わり）
class NightSky extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var steps := 24
		for i in steps:
			var c := Color("#0b0f24").lerp(Color("#2a1d40"), float(i) / steps)
			draw_rect(Rect2(0, size.y * i / steps, size.x, size.y / steps + 1), c)
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for i in 90:
			var p := Vector2(rng.randf() * size.x, rng.randf() * size.y * 0.6)
			draw_circle(p, rng.randf_range(0.6, 1.6), Color(1, 1, 0.9, rng.randf_range(0.3, 0.8)))
		draw_circle(Vector2(size.x * 0.78, 120), 46, Color("#efe6c6"))
		draw_circle(Vector2(size.x * 0.78 + 16, 110), 42, Color("#0b0f24").lerp(Color("#2a1d40"), 110.0 / size.y))
		var hills := PackedVector2Array([Vector2(0, size.y)])
		for x in range(0, int(size.x) + 40, 40):
			hills.append(Vector2(x, size.y * 0.72 + sin(x * 0.006) * 40 + sin(x * 0.021) * 12))
		hills.append(Vector2(size.x, size.y))
		draw_colored_polygon(hills, Color("#0a0814"))

# ===== 地図の下の案内（3: ウインドウ位置固定・半透明・◁/▷アイコン） =====
func _build_bust() -> void:
	var panel := Control.new()
	_panel = panel
	panel.position = Vector2(104, 516)
	panel.size = Vector2(1072, 204)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	# 胸から上が見えるように、枠の横に置く（文字に重ねない）
	_bust = Control.new()
	_bust.size = Vector2(260, 320)
	_bust.position.y = 204 + 12 - 320
	_bust.clip_contents = true
	_bust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_bust)
	_bust_art = TextureRect.new()
	_bust_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bust_art.stretch_mode = TextureRect.STRETCH_SCALE
	_bust_art.texture_filter = UI.SMOOTH
	_bust_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bust.add_child(_bust_art)
	_photo = TextureRect.new()
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_photo.texture_filter = UI.SMOOTH
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := Panel.new()
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	edge.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0), UI.GOLD, 3, 4))
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.add_child(edge)
	_bust.add_child(_photo)
	# 会話ウインドウの位置と大きさは固定（話し手が左右どちらでも動かさない）
	_box = Control.new()
	_box.size = GUIDE
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_box.gui_input.connect(_on_box_input)
	_box.set_meta("pad_plain", true)
	panel.add_child(_box)
	_frame = frame(_box, Rect2(Vector2.ZERO, _box.size), 0.97)  # うしろの文字がすけて重ならないように
	_name_tag = _name_label(_box, Vector2(40, -17))
	_coin_badge = _make_coin_badge(_box, Vector2(GUIDE.x - 106, -44))
	_text = TextView.new()
	_box.add_child(_text)
	var close_b := UI.button(_box, "とじる", Rect2(0, 0, 100, 36), func(): closed.emit(), 15)
	_close = close_b
	close_b.tooltip_text = "会話をとじる"
	_back = UI.button(_box, "◁", Rect2(0, 0, 66, 36), _go_back, 18)
	_back.tooltip_text = "もどる"
	_next = UI.primary(UI.button(_box, "▷", Rect2(0, 0, 72, 36), _go_next, 18))
	_next.set_meta("on_top", true)
	_next.tooltip_text = "次へ"

# 枠の大きさに合わせて、文とボタンを置く。ボタンは、すみの金の飾りに重ねない（ユーザー指示 2026-12-30）
func _fit_box(to: Vector2, fs: int) -> void:
	_box.size = to
	_frame[0].size = to - Vector2(8, 8)
	_frame[1].size = (to + Vector2(12, 12)) * (2 if _frame[1] is NinePatchRect else 1)
	_coin_badge.position.x = to.x - 106
	_text.position = Vector2(38, 20)
	_text.font_size = fs  # 大きさより先に決める（大きさが変わると、この字の大きさで並べ直す）
	_text.size = Vector2(to.x - 72, to.y - 88)
	var y := to.y - 62
	_close.position = Vector2(38, y)
	_next.position = Vector2(to.x - 38 - _next.size.x, y)
	_back.position = Vector2(_next.position.x - 8 - _back.size.x, y)

# ===== いまの行を出す =====
func _show() -> void:
	index = clampi(index, 0, lines.size() - 1)
	var line: Dictionary = lines[index]
	var who: String = line.get("who", "")
	var speaker = Story.CAST.get(who) if who != "" else null
	var end := index == lines.size() - 1
	_text.voice = float(VOICE.get(who, 1.0))
	_text.text = line.text
	_text.color = Color("#e4dcff") if speaker == null else UI.TEXT
	_name_tag.visible = speaker != null
	if speaker != null:
		_name_tag.text = Story.speakerName(who, state)
		_name_tag.reset_size()
		_name_tag.position.x = 40 if speaker.side == "left" or not scene else _box.size.x - 44 - _name_tag.size.x
	if _coin_badge != null:
		var t_raw := str(line.text)
		_coin_badge.visible = t_raw.contains("コイン") or t_raw.contains("硬貨")
		if scene:  # 名札が右にあるときは、そのとなりへよける
			_coin_badge.position.x = _name_tag.position.x - 104 if speaker != null and speaker.side == "right" else 854.0
	_back.visible = index > 0
	turned.emit(line)
	if scene:
		_set_bg(line.get("bg", ""))
		_count.text = "%d / %d" % [index + 1, lines.size()]
		_next.text = "▷"
		_next.tooltip_text = done_label if end else "次へ"
		# 左と右に、それぞれ いちばん最後に話した人（正体をかくした声は姿を出さず、その側の人も消える）
		for side in ([] if _curtain != null else ["left", "right"]):  # 絵が入ってくる間は、前の人物のまま
			var t: TextureRect = _actors[side]
			var last = null
			for i in range(index, -1, -1):
				var w: String = lines[i].get("who", "")
				if w != "" and Story.CAST[w].side == side and Story.CAST[w].get("past", false) == (line.get("bg", "") == Story.PAST_BG):
					last = lines[i]
					break
			if last == null or str(line.get("bg", "")).begins_with("cg_") or Story.CAST[last.who].get("hidden", false):
				t.texture = null
				Breath.apply(t, "", false)
				continue
			t.texture = portrait(last.who, last.get("face", "normal"))
			# 背の低い人物（ポヨン）は、となりの人物より小さく。床に立って見えるよう、足もとは枠の後ろに入れる（顔はかくさない）
			if not t.has_meta("home"):
				t.set_meta("home", Rect2(t.position, t.size))
			var home: Rect2 = t.get_meta("home")
			t.size = home.size
			t.position = Vector2(home.position.x, 30.0)
			var body = Story.CAST[last.who].get("whole")
			if body != null and t.texture != null:
				var w: float = WHOLE_W / body[2]
				var h: float = w * t.texture.get_height() / t.texture.get_width()
				t.size = Vector2(w, h)
				t.position = Vector2(home.get_center().x - w * body[0], _box.position.y + WHOLE_SINK - h * body[1])
			var small: float = Story.CAST[last.who].get("small", 1.0)
			if small < 1.0:  # 小さい魔族：下にそろえて縮める
				t.size = home.size * small
				t.position = Vector2(home.get_center().x - t.size.x / 2, _box.position.y + 130 - t.size.y * 0.95)
			var short: float = Story.CAST[last.who].get("short", 1.0)
			if short < 1.0:  # 背の低い人物：絵の下のはしは そのまま、頭の高さを下げる
				t.size = home.size * short
				t.position = Vector2(home.get_center().x - t.size.x / 2, 30.0 + home.size.y - t.size.y)
			t.flip_h = Story.CAST[last.who].get("flip", false)
			t.modulate = Color.WHITE if last.who == who else Color(0.55, 0.55, 0.62)
			t.modulate.a = Story.CAST[last.who].get("ghost", 1.0)  # 霊体は、後ろがすける
			Breath.apply(t, Story.CAST[last.who].get("art", last.who), true)  # 2人とも息をする（話していない人は暗くするだけ。ユーザー指示 2026-12-28）
	else:
		_next.text = "▷"
		_next.tooltip_text = "分かった" if end else "次へ"
		var art: Texture2D = null
		if speaker != null and not speaker.get("hidden", false):
			var face: String = line.get("face", "normal")
			if who == "secretary" and face == "explain":  # 指をさす手が、せまい枠で切れてしまう（ユーザー指示 2026-12-30）
				face = "normal"
			art = portrait(who, face)
		_bust_art.texture = art
		_bust_art.modulate.a = 1.0 if speaker == null else speaker.get("ghost", 1.0)
		Breath.apply(_bust_art, "" if art == null else speaker.get("art", who), true)
		_photo.visible = speaker != null and speaker.get("photo", false)
		if _photo.visible:  # 人物表の社員：証明写真を、額に入れて枠の横に
			_photo.texture = Resume.photo_tex(Core.ROSTER[who].race, who)
		if art != null:
			var bust: Array = speaker.get("bust", [0.5, 0.05])
			var short: float = speaker.get("short", 1.0)  # 背の低い人物は、小さく低く
			var w := 420.0 * short
			var h := w * art.get_height() / art.get_width()
			_bust_art.size = Vector2(w, h)
			_bust_art.flip_h = speaker.get("flip", false)
			_bust_art.position = Vector2(130 - w * bust[0], 10 + (1.0 - short) * 200 - h * bust[1])
			var body = speaker.get("whole")
			if body != null:  # 全身が入る大きさにして、足もとを枠の下のふちにそろえる
				w = 244.0 / body[2]
				h = w * art.get_height() / art.get_width()
				_bust_art.size = Vector2(w, h)
				_bust_art.position = Vector2(130 - w * body[0], _bust.size.y - 18 - h * body[1])
		_place(speaker)

# 案内の枠と人物の置き場所。話し手が代わっても枠は動かさない。
# 店の詳細が右に開いているときは、詳細のボタンをかくさないよう、地図の左がわへ（人物は枠の上）
func set_aside(on: bool) -> void:
	if scene or on == _aside:
		return
	_aside = on
	var who: String = lines[index].get("who", "")
	_place(Story.CAST.get(who) if who != "" else null)

func _place(speaker) -> void:
	_panel.position = Vector2(8, 396) if _aside else Vector2(104, 516)
	_fit_box(GUIDE_ASIDE if _aside else GUIDE, 19 if _aside else 22)
	_box.position = Vector2(0, 198 - _box.size.y) if _aside else Vector2(156, 198 - _box.size.y)
	_bust.size.y = 204 if _aside else 320  # 寄せたときは肩まで（上のお知らせに重ねない）
	_photo.size = Vector2(138, 184) if _aside else Vector2(177, 236)
	_photo.position = Vector2((_bust.size.x - _photo.size.x) / 2, _bust.size.y - 18 - _photo.size.y)
	var left: bool = speaker == null or speaker.side == "left"
	if _aside:
		_bust.position = Vector2(20 if left else 370, _box.position.y - _bust.size.y)
	else:
		_bust.position = Vector2(-84 if left else 896, 204 + 12 - _bust.size.y)

# 全画面の場面では、枠の外（背景や人物）を押しても 全文を出す・次へ進む
func _gui_input(event: InputEvent) -> void:
	if scene:
		_on_box_input(event)

func _on_box_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_go_next()

func _go_next() -> void:
	if _text.finish():
		return
	if index >= lines.size() - 1:
		closed.emit()
		return
	index += 1
	_show()

func _go_back() -> void:
	if index > 0:
		index -= 1
		_show()

func _unhandled_input(event: InputEvent) -> void:
	if rank_card != null:  # 札を見せている間は、どのボタンでも とばす
		if event.is_pressed() and not event.is_echo():
			get_viewport().set_input_as_handled()
			rank_card.finish()
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		_go_next()
	elif event.is_action_pressed("ui_left"):
		get_viewport().set_input_as_handled()
		_go_back()
	elif event.is_action_pressed("ui_cancel") and not scene:
		get_viewport().set_input_as_handled()
		closed.emit()
	else:
		var k := event as InputEventKey
		if k != null and k.pressed and not k.echo:
			if k.keycode == KEY_ENTER or k.keycode == KEY_SPACE or k.keycode == KEY_KP_ENTER or k.keycode == KEY_RIGHT:
				get_viewport().set_input_as_handled()
				_go_next()
			elif k.keycode == KEY_LEFT:
				get_viewport().set_input_as_handled()
				_go_back()
