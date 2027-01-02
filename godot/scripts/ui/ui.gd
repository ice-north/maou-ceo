extends RefCounted
# 画面の共通の部品：色・テーマ・枠・ボタン・文字。HTML 版の theme.css（くすんだ金のふちどり・暗い紫の板）に合わせる。

const GOLD := Color("#f3dca0")
const TIPS = preload("res://scripts/ui/icon_tips.gd")
# アイコンはドット絵ではないので、なめらかに縮める（ミップマップつき）。ドット絵は今まで通りぼかさない
const SMOOTH := CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
const LINE := Color("#d6b26a")
const DIM_LINE := Color("#7a6340")
const PANEL := Color("#21162f")
const PANEL_DARK := Color("#170f22")
const PICK := Color("#8a62c4")      # 選んでいるボタンの明るい むらさき
const PICK_LOW := Color("#57378c")
const PICK_GLOW := Color("#b48cff", 0.5)  # まわりに もれる光
const BG := Color("#120b1b")
const TEXT := Color("#efe4ff")
const MUTED := Color("#b9aacd")
const GOOD := Color("#7fd38a")
const BAD := Color("#ef7a6a")
const OUT_COLORS := {"satisfied": Color("#6fc27a"), "pinch": Color("#e0b040"), "stressed": Color("#d07040"), "bored": Color("#8a86a8"), "defeated": Color("#c8463c")}

# 中のパーツ・冒険者の絵と、できごとの吹き出し（中を作る・シミュレーション・巡回観察で同じものを使う）
const PART_ART := {"entrance": "room_entrance", "treasure": "room_chest", "boss": "room_boss", "lair": "room_lair", "torch": "room_torch", "guard": "room_guard", "trap": "room_trap", "backtrap": "room_backtrap", "ambush": "room_ambush", "spring": "room_spring",
	"bench": "room_bench", "decor": "room_decor", "sign": "room_sign", "pit": "room_pit", "secret": "room_secret", "key": "room_key", "door": "room_door", "tunnel": "room_tunnel", "stairs": "room_stairs", "landing": "room_stairs", "paidspring": "room_paidspring", "photo": "room_photo", "stall": "room_stall",
	"sticky": "room_sticky", "plaza": "room_plaza", "wind_r": "room_wind_r", "wind_l": "room_wind_l", "wind_u": "room_wind_u", "wind_d": "room_wind_d", "stage": "room_stage", "mirage": "room_mirage", "warp": "room_warp",
	"scare": "plan_scare", "bell": "plan_bell", "fadelight": "plan_fadelight", "gate_r": "plan_gate_r", "gate_l": "plan_gate_l", "gate_u": "plan_gate_u", "gate_d": "plan_gate_d"}
# 中を作る画面（図面）のしるし：小さくても分かる明るい絵。ここにないパーツは PART_ART のまま
const PLAN_IDS := ["entrance", "treasure", "boss", "lair", "guard", "ambush", "trap", "backtrap", "pit", "secret", "door", "torch", "bench", "sign", "decor", "stairs"]
static func plan_art(id: String) -> String:
	if id == "path":
		return "plan_dig"
	return "plan_" + id if PLAN_IDS.has(id) else str(PART_ART.get(id, ""))

# 巡回観察の冒険者の絵（職業ごと。unit_ をとった名前が PixelSprites の絵）
const ADV_ART := {"normal": "unit_adv_explorer", "warrior": "unit_adv_warrior", "mage": "unit_adv_mage", "priest": "unit_adv_priest", "thief": "unit_adv_thief"}
const BUBBLES := {"win": "えいっ", "fall": "うわぁ…", "loot": "宝だ！", "trap": "いたっ", "hometrap": "ここにもワナ！？", "lurk": "かくれてた！", "pit": "わあっ", "deadEnd": "行き止まり…", "hide": "？", "empty": "からっぽ…", "heal": "ふぅ", "dark": "暗くて何も見えないや……", "mimic": "ミミック！", "surprise": "後ろから！",
	"sticky": "動けない！", "plaza": "かわいい！", "buy": "回復薬ください！", "gouged": "高い！ でも買う…", "cure": "解毒薬、ください！", "pricey": "高すぎる…", "scared": "こわい…", "song": "♪", "mirage": "きえた！？", "warp": "わわっ！",
	"wary": "危ない、帰ろう", "tempt": "でも宝が…！", "dare": "まだ、いける！", "oops": "体力が ない！？", "doom": "もう、だめだ…", "seekrest": "ひと休みしよう", "lost": "あれ、こっちだっけ？",
	"wayloot": "宝がありそう！", "wayfight": "強いやつは こっちだ", "waysafe": "こっちが安全そう", "waylight": "明るい方へ", "waydim": "暗い方が落ちつく", "wayrest": "休めそうだ", "waynarrow": "ぬけ道かな？", "wayrumor": "あっちはワナだ", "waygood": "この道で正解！",
	"boo": "わっ！？", "bell": "カランカラン！", "shut": "もう もどれない！", "fade": "あかりが 消えた！",
	"knew": "知ってるよ！", "duped": "うわさと ちがう！",
	"godown": "次の階へ！", "nohurt": "けがが心配…", "notired": "もう つかれた", "nodull": "先も つまらなそう", "cover": "まもるぞ！", "healed": "ありがとう！", "alone": "みんな、どこ…？", "rejoin": "みんな！", "mourn": "そんな…！", "leadhome": "みんな、帰ろう"}

static var _theme: Theme = null
static var font: Font = null

static func theme() -> Theme:
	if _theme != null:
		return _theme
	var th := Theme.new()
	font = load("res://fonts/ShipporiMinchoB1-Bold.woff2")
	th.default_font = font
	th.default_font_size = 16
	var normal := ornate(Color("#46315f"), Color("#251736"), Color("#8d7249"), 1.2, 5)
	normal.shine = 0.1
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate()
	hover.top = Color("#614580")
	hover.bottom = Color("#35224c")
	var pressed := normal.duplicate()
	pick_box(pressed)
	var disabled := normal.duplicate()
	disabled.top = Color("#221930")
	disabled.bottom = Color("#1a1224")
	disabled.line = Color("#3c3048")
	disabled.shine = 0.0
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("hover_pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", disabled)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color.WHITE)
	th.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", Color("#94879f"))  # 押せなくても、読める明るさ
	th.set_color("default_color", "RichTextLabel", TEXT)
	th.set_color("font_shadow_color", "RichTextLabel", Color(0, 0, 0, 0.72))
	th.set_constant("shadow_offset_x", "RichTextLabel", 1)
	th.set_constant("shadow_offset_y", "RichTextLabel", 1)
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.72))
	th.set_constant("shadow_offset_x", "Label", 1)
	th.set_constant("shadow_offset_y", "Label", 1)
	th.set_constant("line_separation", "RichTextLabel", 3)
	th.set_stylebox("panel", "PanelContainer", box(PANEL, LINE, 2, 4))
	# 細いスクロールバー（HTML 版では隠しているが、Godot ではマウスで動かせるよう細く出す）
	var grabber := box(Color("#6a5638"), Color("#6a5638"), 0, 3)
	th.set_stylebox("grabber", "VScrollBar", grabber)
	th.set_stylebox("grabber_highlight", "VScrollBar", box(LINE, LINE, 0, 3))
	th.set_stylebox("grabber_pressed", "VScrollBar", box(GOLD, GOLD, 0, 3))
	var track := box(Color(0, 0, 0, 0.25), Color(0, 0, 0, 0), 0, 3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	th.set_stylebox("scroll", "VScrollBar", track)
	_theme = th
	return th

# 選んでいる物は、枠で囲まず、ボタンそのものを むらさきに光らせる（ユーザー指示 2027-01-01）。金は「いま押してほしいボタン」だけ
static func pick_box(sb: OrnateBox) -> OrnateBox:
	sb.top = PICK
	sb.bottom = PICK_LOW
	sb.line = PICK
	sb.shine = 0.45
	sb.glow = PICK_GLOW
	return sb

static func box(bg: Color, border: Color, width := 2, radius := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb

# かざり枠（ornate_box.gd）
const OrnateBox = preload("res://scripts/ui/ornate_box.gd")
static func ornate(top: Color, bottom: Color, line: Color, width := 2.0, cut := 6.0) -> OrnateBox:
	var sb := OrnateBox.new()
	sb.top = top
	sb.bottom = bottom
	sb.line = line
	sb.width = width
	sb.cut = cut
	return sb

# 板（くすんだ金のふちどりの暗い紫）
static func panel_style(shadow := true) -> OrnateBox:
	var sb := ornate(Color("#2f1f45"), Color("#170f22"), LINE, 2, 10)
	sb.inner = Color(LINE.r, LINE.g, LINE.b, 0.28)
	sb.gems = true
	if shadow:
		sb.shadow = 9.0
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb

static func plain_panel_style() -> OrnateBox:  # 中身がふちまでつまっている板（中を作る画面）は、内がわの線とひし形なし
	var sb := panel_style()
	sb.inner = Color(0, 0, 0, 0)
	sb.gems = false
	return sb

static func semi_panel_style(alpha := 0.88) -> OrnateBox:
	var sb := panel_style(true)
	sb.top.a = alpha
	sb.bottom.a = minf(1, alpha + 0.05)
	return sb

static func panel(parent: Node, r: Rect2, style: StyleBox = null) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	p.add_theme_stylebox_override("panel", style if style != null else panel_style())
	parent.add_child(p)
	return p

# 文字の大きさは 5段階：補足14・ふつう16・小見出し20・見出し24・大きな数28（それより大きいのは、物語や結果の見せ場だけ）
const FONT_STEPS := [14, 16, 20, 24, 28]
static func fs(size: int) -> int:
	if size > 29:
		return size
	return 14 if size <= 14 else 16 if size <= 17 else 20 if size <= 21 else 24 if size <= 25 else 28

# ボタンの字：入らないときは、1段ずつ下げる
static func fit_button(b: Button, size: int, width: float) -> void:
	var at := FONT_STEPS.find(fs(size))
	while at > 0 and width > 0:
		var w := 0.0
		for line in b.text.split("\n"):
			w = maxf(w, theme().default_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_STEPS[at]).x)
		if w <= width - 20:
			break
		at -= 1
	b.add_theme_font_size_override("font_size", FONT_STEPS[at] if at >= 0 else size)

static func label(parent: Node, text: String, pos: Vector2, size := 16, color := TEXT, width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", color)
	if color.get_luminance() < 0.42:  # 明るい紙の上のこい字。黒い影をつけると二重にブレて見える
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	if width > 0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	# 幅と場所は、折り返しを決めて親に入れてから（先に場所を決めると、折り返す前の1行ぶんの幅が
	# 最小の大きさとして残り、長い文が幅をこえて はみ出す）
	if width > 0:
		l.size = Vector2(width, 0)
	l.position = pos
	return l

const AudioMgr = preload("res://scripts/audio_mgr.gd")

static func button(parent: Node, text: String, r: Rect2, on_press: Callable, size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.position = r.position
	b.size = r.size
	fit_button(b, size, r.size.x)
	b.clip_text = true
	b.pressed.connect(func(): AudioMgr.play_se(b, "button"))
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

# 主なボタン（金色）
static func primary(b: Button) -> Button:
	var n := ornate(Color("#f0cf7c"), Color("#a97a2c"), Color("#fff0bd"), 1.6, 6)
	n.shine = 0.55
	n.inner = Color(0.35, 0.2, 0.04, 0.3)
	var h := ornate(Color("#ffe6a4"), Color("#c99640"), Color("#fff0bd"), 1.6, 6)
	h.shine = 0.7
	var d := ornate(Color("#4f412e"), Color("#382d1f"), Color("#6a5638"), 1.5, 6)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("disabled", d)
	b.add_theme_color_override("font_color", Color("#2a1a08"))
	b.add_theme_color_override("font_hover_color", Color("#2a1a08"))
	b.add_theme_color_override("font_pressed_color", Color("#2a1a08"))
	b.add_theme_color_override("font_focus_color", Color("#2a1a08"))
	b.add_theme_color_override("font_disabled_color", Color("#b7a688"))
	b.add_to_group("gold")
	b.set_meta("gold", true)
	return b

# 金のボタンを、ふつうの色に下げる（ほかに もっと押してほしいボタンがあるとき）。paper：明るい紙の上
static func calm(b: Button, on: bool, paper := false) -> void:
	if b.get_meta("gold", true) != on:
		return
	if not (b.get_theme_stylebox("normal") is OrnateBox):  # 帳簿など、別の見た目のボタン
		return
	b.set_meta("gold", not on)
	var keep := {}
	for st in ["normal", "hover", "pressed"]:
		var old: OrnateBox = b.get_theme_stylebox(st)
		if on:
			keep[st] = old
			var n: OrnateBox = old.duplicate()
			var hot: bool = st != "normal"
			n.top = (Color("#fff6de") if hot else Color("#f4e9cd")) if paper else (Color("#614580") if hot else Color("#46315f"))
			n.bottom = (Color("#ead9b2") if hot else Color("#e2d0a8")) if paper else (Color("#35224c") if hot else Color("#251736"))
			n.line = Color("#8a6a35") if paper else Color("#8d7249")
			n.shine = 0.1
			b.add_theme_stylebox_override(st, n)
		else:
			b.add_theme_stylebox_override(st, b.get_meta("gold_boxes")[st])
	if on:
		b.set_meta("gold_boxes", keep)
	var ink := Color("#2a1a08") if paper or not on else TEXT
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, ink)

# せまい所の大きな数：10万からは「12万」
static func short_num(n: float) -> String:
	return "%d万" % int(n / 10000.0) if absf(n) >= 100000 else str(int(n))

# 1行の見出し：幅に入る段階まで下げる。それでも入らない長い名前は「…」
static func fit_label(l: Label, width: float, size := 20) -> void:
	var at := FONT_STEPS.find(fs(size))
	while at > 0 and theme().default_font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_STEPS[at]).x > width:
		at -= 1
	l.add_theme_font_size_override("font_size", FONT_STEPS[at])
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size.x = width

# 見出しの横のお知らせ（右づめ・2行まで。長い文が となりのボタンにかからないように）
static func note(parent: Node, text: String, r: Rect2) -> Label:
	var l := label(parent, text, r.position, 16, GOOD)
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.max_lines_visible = 2
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if theme().default_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > r.size.x:
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_constant_override("line_spacing", -2)
	l.size = r.size
	l.position = r.position
	return l

# もどせない操作のボタン（けす・はじめから）
static func danger(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", ornate(Color("#5a2230"), Color("#34121c"), Color("#b0535a"), 1.6, 6))
	b.add_theme_stylebox_override("hover", ornate(Color("#7a2c3c"), Color("#4a1a26"), Color("#b0535a"), 1.6, 6))
	b.add_theme_color_override("font_color", Color("#ffd9d2"))
	return b

static func rich(parent: Node, r: Rect2, size := 15) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.position = r.position
	t.size = r.size
	t.fit_content = false
	t.scroll_active = true
	t.add_theme_font_size_override("normal_font_size", fs(size))
	t.add_theme_font_size_override("bold_font_size", fs(size))
	t.texture_filter = SMOOTH
	hook_tips(t)
	parent.add_child(t)
	_no_bar(t)
	return t

# 長い文：棒は出さず、ホイールかドラッグで動かす（画面の決まり）。下に続きがあるときだけ「▼ 続き」を出す（drag_scroll.gd と同じ形）
static func _no_bar(t: RichTextLabel) -> void:
	var bar := t.get_v_scroll_bar()
	bar.modulate.a = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mark := Label.new()
	mark.text = "▼ 続き"
	mark.add_theme_font_size_override("font_size", 13)
	mark.add_theme_color_override("font_color", GOLD)
	var sb := box(Color(0.1, 0.06, 0.16, 0.95), LINE, 1, 8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	mark.add_theme_stylebox_override("normal", sb)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.visible = false
	t.add_child(mark)
	var show_mark := func():
		mark.visible = t.scroll_active and bar.max_value - bar.page - bar.value > 6
		mark.reset_size()
		mark.position = Vector2((t.size.x - mark.size.x) / 2, t.size.y - mark.size.y)
	bar.value_changed.connect(func(_v): show_mark.call())
	bar.changed.connect(show_mark)
	t.gui_input.connect(func(e: InputEvent):
		var m := e as InputEventMouseMotion
		if m != null and m.button_mask & MOUSE_BUTTON_MASK_LEFT:
			bar.value -= m.relative.y)

static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

static func tex(name: String) -> Texture2D:
	var path := "res://art/%s.png" % name
	if ResourceLoader.exists(path):
		return load(path)
	return null

# ===== アイコン（art/icons/*.png、64×64・背景は透明。ユーザーが用意した絵） =====
# ゲームのid → アイコンの名前。表にない物は アイコンなし（文字だけ）
const ICON_JOBS := {"warrior": "class_warrior", "mage": "class_mage", "priest": "class_priest", "thief": "class_thief"}
const ICON_TYPES := {"treasure": "type_treasure", "fighter": "type_battle", "explorer": "type_explorer"}
const ICON_TRAPS := {"arrow": "trap_arrow", "poison": "trap_poison_arrow", "weight": "trap_weight", "seal": "trap_magic_seal", "curse": "trap_curse", "double": "trap_double", "numb": "trap_numb", "ancient": "trap_ancient"}
const ICON_OUTCOMES := {"satisfied": "return_satisfied", "pinch": "return_escaped", "stressed": "return_stressed", "bored": "return_bored", "defeated": "return_defeated"}
const ICON_CHEST := {"coins": "treasure_silver_coin", "potion": "treasure_potion", "sword": "treasure_iron_sword", "blade": "treasure_magic_sword", "relic": "treasure_secret_orb", "mimic": "treasure_mimic"}
const ICON_STATS := {"str": "stat_strength", "wis": "stat_intelligence", "cha": "stat_charm", "dex": "stat_dexterity", "agi": "stat_speed"}
const ICON_DEPTS := {"craft": "dept_production", "pr": "dept_publicity", "finance": "dept_accounting", "intel": "dept_research", "monster": "dept_monster_mgmt", "general": "dept_general", "castle": "btn_stores"}
const ICON_LICENSES := {"trapper": "qual_trap", "architect": "qual_architect", "architect1": "qual_architect", "beastkeeper": "qual_monster_keeper", "poisonB": "qual_poison", "poisonA": "qual_poison", "seal": "trap_magic_seal", "herbalist": "qual_pharmacy", "onsen": "qual_onsen", "boki3": "qual_bookkeeping", "boki2": "qual_bookkeeping", "boki1": "qual_bookkeeping"}
const ICON_CITIES := {"castle": "town_castle", "port": "town_port", "magic": "town_magic", "temple": "town_temple", "mine": "town_mine", "village": "town_village"}
const ICON_KINDS := {"cave": "dungeon_cave", "tower": "dungeon_tower", "ruin": "dungeon_ruins", "castle": "town_castle"}
const ICON_COMMANDS := {"build": "btn_build", "stock": "btn_stock", "market": "btn_soul_exchange", "sns": "btn_board", "resources": "btn_material_shop", "people": "btn_employees", "facilities": "btn_stores", "goals": "btn_goals", "log": "btn_records", "depts": "btn_depts", "research": "btn_research", "score": "btn_score"}
# ヴィータ（人間の生命力）のアイコン（1つだけ。区分ごとのアイコンは使わない）
const ICON_VITA := "soul_normal"
const ICON_MONSTERS := {"slime": "mon_slime", "rat": "mon_rat", "bat": "mon_bat", "snake": "mon_snake", "spider": "mon_spider", "zombie": "mon_zombie", "skeleton": "mon_skeleton", "ghost": "mon_ghost", "gargoyle": "mon_gargoyle"}
const ICON_RESEARCH := {"type": "research_kinds", "level": "research_level", "demon": "research_build"}
const ICON_ROLES := {"easy": "role_easy", "usual": "role_usual", "hunt": "role_hunt"}
const ICON_TRENDS := {"sign": "trend_sign", "rumor": "trend_rumor", "boom": "trend_boom", "end": "trend_end"}
const ICON_GRADES := {"S": "grade_s", "A": "grade_a", "B": "grade_b", "C": "grade_c", "D": "grade_d"}
const ICON_PDCA := ["step_make", "step_try", "step_find", "step_fix"]  # つくる・ためす・みつける・なおす

# 称号（0〜9段目）のアイコン。絵は6枚なので、2つの称号で1枚を使う（称号の名前は いつも字でも出す）
static func rank_icon(rank: int) -> String:
	return "rank_%d" % ((clampi(rank, 0, 9) + 1) / 2 + 1)

static func icon(name: String) -> Texture2D:
	return tex("icons/" + name) if name != "" else null

# 文（RichTextLabel の bbcode）の中に入れるアイコン。name が空なら空の文字
# tip=false はリンク（[url]）の中に入れるとき（押したときにリンクのほうが動くように）
static func icon_bb(name: String, size := 20, tip := true) -> String:
	if name == "" or icon(name) == null:
		return ""
	var img := "[img=%dx%d]res://art/icons/%s.png[/img]" % [size, size, name]
	# マウスを乗せると説明（[hint] は点線の下線が出るので、下線なしのリンク tip:名前 にして hook_tips で出す）
	return "[url=tip:%s]%s[/url]" % [name, img] if tip and icon_tip(name) != "" else img

# 文の中のアイコンにマウスを乗せたら説明を出す（リンクの下線は出さない）
static func hook_tips(t: RichTextLabel) -> void:
	t.meta_underlined = false
	t.meta_hover_started.connect(func(meta):
		var m := str(meta)
		if m.begins_with("tip:"):
			t.tooltip_text = icon_tip(m.trim_prefix("tip:")))
	t.meta_hover_ended.connect(func(_meta): t.tooltip_text = "")

# マウスを乗せたときの説明（正式な名前と、短い説明）
static func icon_tip(name: String) -> String:
	return str(TIPS.TIPS.get(name, ""))

# 星の数（★5つのうち n個。のこりはうすい星）。文の中に入れる
static func stars_bb(n: int, size := 18, small := false) -> String:
	var path := "res://art/icons/%s.png" % ("ui_star_small" if small else "ui_star")
	var out := ""
	for i in 5:
		out += ("[img=%dx%d]%s[/img]" % [size, size, path]) if i < n else ("[img=%dx%d color=#ffffff40]%s[/img]" % [size, size, path])
	return out

# 評価の★（数字の前につける星1つ）
static func star_bb(size := 16) -> String:
	return icon_bb("ui_star_small", size)

# アイコンの絵（大きさ固定の TextureRect）
static func icon_rect(parent: Node, name: String, size := 24.0, pos := Vector2.ZERO) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.size = Vector2(size, size)
	r.position = pos
	r.texture_filter = SMOOTH
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ボタンの上でなければ、マウスを乗せると説明が出る
	if icon_tip(name) != "" and not (parent is BaseButton):
		r.tooltip_text = icon_tip(name)
		r.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(r)
	return r

# ボタンにアイコンをつける（top=true なら字の上）
static func set_icon(b: Button, name: String, size := 24, top := false) -> Button:
	var t := icon(name)
	if t == null:
		return b
	b.icon = t
	b.texture_filter = SMOOTH
	if b.tooltip_text == "" and b.text == "":  # 字のあるボタンには、絵の名前は出さない（字と食いちがい、パッドでは下の文字にかぶる）
		b.tooltip_text = icon_tip(name)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", size)
	if top:
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	return b

# ボタンの左右の余白をつめる（小さなアイコンのボタン用）
static func tight(b: Button, m := 3, v := -1) -> Button:
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		var sb: StyleBox = b.get_theme_stylebox(st)
		if sb == null:
			continue
		var c: StyleBox = sb.duplicate()
		if m >= 0:
			c.content_margin_left = m
			c.content_margin_right = m
		if v >= 0:
			c.content_margin_top = v
			c.content_margin_bottom = v
		b.add_theme_stylebox_override(st, c)
	return b

# 帰り方の帯（満足・ピンチ・ストレス・ものたりない・倒れた）
static func outcome_bar(parent: Node, r: Rect2, counts: Dictionary) -> void:
	var total := 0.0
	for k in OUT_COLORS:
		total += float(counts.get(k, 0))
	var x := r.position.x
	for k in OUT_COLORS:
		var n := float(counts.get(k, 0))
		if n <= 0 or total <= 0:
			continue
		var c := ColorRect.new()
		c.color = OUT_COLORS[k]
		c.position = Vector2(x, r.position.y)
		c.size = Vector2(r.size.x * n / total, r.size.y)
		parent.add_child(c)
		x += c.size.x

static func esc(text) -> String:
	return str(text).replace("[", "[lb]")

# たしかめの小窓（はい／いいえ）。画面いっぱいの暗い幕の上に出し、どちらかを押すと消える
static func confirm(parent: Node, text: String, yes_label: String, on_yes: Callable) -> Control:
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.6)
	veil.size = Vector2(1280, 720)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.z_index = 60  # 会話（全画面は50）より手前
	parent.add_child(veil)
	var p := panel(veil, Rect2(390, 250, 500, 220))
	label(p, text, Vector2(28, 26), 18, TEXT, 444)
	# 消える操作の確かめ：金（すすめる色）は「やめる」。消えるほうは赤
	var no := primary(button(p, "やめる", Rect2(60, 146, 170, 50), func(): veil.queue_free(), 17))
	danger(button(p, yes_label, Rect2(270, 146, 170, 50), func():
		veil.queue_free()
		on_yes.call(), 17))
	no.grab_focus()
	return veil
