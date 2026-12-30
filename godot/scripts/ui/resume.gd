extends RefCounted
# 履歴書（社員と会社の小窓の「採用・任命」の候補と、「社員リスト」の各社員）。
# 紙のような札に、写真・氏名・種族・学歴と職歴・資格・能力値・志望の動機を書く。表示だけで、状態は変えない。
# 出身や前の仕事は、種族と名前から決まる飾りの文（保存しない）。

const UI = preload("res://scripts/ui/ui.gd")
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Story = preload("res://scripts/story/story.gd")

# 種族 → 絵の名前（art/id_<名前>.png・face_<名前>.png）
const RACE_FACES := {"大スライム": "slime", "ゴブリン": "goblin", "鬼族": "oni", "死霊族": "shiryo", "竜族": "dragon",
	"インプ": "imp", "ハーピー": "harpy", "ドワーフ": "dwarf", "ウェアウルフ": "werewolf", "ダークエルフ": "darkelf", "ミノタウロス": "minotaur",
	"魔女": "witch", "セイレーン": "siren", "ヴァンパイア": "vampire", "サキュバス": "succubus", "亡霊騎士": "ghostknight", "リッチ": "lich",
	"ゴーレム": "golem", "オーク": "orc", "ミイラ": "mummy", "ネクロマンサー": "necromancer", "アルラウネ": "alraune", "ケットシー": "catsith", "雪女": "yukionna"}

const PAPER := Color("#e9dcbc")  # 少し黄ばんだ古い紙の色
const INK := Color("#2a1d14")
const SUB := Color("#6b5440")
const RULE := Color("#8a7254")
const PHOTO_W := 118.0  # 写真の欄の幅（高さは左の表に合わせる。およそ縦横3:4）

# 種族ごとの 学歴（出身の学校）と 前の仕事
const SCHOOLS := {
	"大スライム": ["しずくの沼 スライム学園", "ぷるぷる谷 こども広場", "雨の森 水たまり塾"],
	"ゴブリン": ["ゴブリン村 わんぱく小屋", "森の見張り小屋 見習い組", "街道ぞい 荷はこび学校"],
	"鬼族": ["鬼の島 力の道場", "火の山 ふもとの鍛冶塾", "岩山 すもう部屋"],
	"死霊族": ["古い墓地 夜間学校", "霧の谷 呪文の塾", "しずかな教会 地下の図書室"],
	"竜族": ["竜の山 長老塾", "雲の上の巣 空の学校", "宝の山 番人の修行場"],
	"インプ": ["いたずら谷 小悪魔学校", "火山のすみっこ 見習い組"],
	"ハーピー": ["風の岩山 ひな鳥学校", "雲の峠 飛び方教室"],
	"ドワーフ": ["地底の町 鍛冶屋学校", "鉱山の村 石工の塾"],
	"ウェアウルフ": ["満月の森 狩りの学校", "北の山 群れのくらし"],
	"ダークエルフ": ["夜の森 弓の学校", "地下の都 魔法の塾"],
	"ミノタウロス": ["迷宮の町 力の道場", "牧場の村 育ち"],
	"魔女": ["黒い森 魔女の学校", "ほうき通り 薬草の塾"],
	"セイレーン": ["さんご礁 歌の学校", "うず潮の入り江 育ち"],
	"ヴァンパイア": ["古城 夜の学院", "霧の町 貴族の塾"],
	"サキュバス": ["夢の国 ゆめみ学校", "夜の町 ダンス教室"],
	"亡霊騎士": ["さびれた城 騎士の学校", "古戦場 剣の修行場"],
	"リッチ": ["死者の塔 秘術の学院", "地下墓所 古い呪文の塾"],
	"ゴーレム": ["石切り場 命令の聞き方教室", "古い城壁 門番学校"],
	"オーク": ["荒れ野 戦士の道場", "もみほぐしの里 整体塾"],
	"ミイラ": ["砂の王国 王家の学問所", "ピラミッド 寝かた教室"],
	"ネクロマンサー": ["月夜の墓地 目ざましの塾", "骨の塔 術師学校"],
	"アルラウネ": ["花の谷 日なた学校", "深い森 根っこ塾"],
	"ケットシー": ["猫の王国 商いの学校", "屋根の上 夜の集会"],
	"雪女": ["氷の城 行儀見習い", "雪の峠 吹雪の塾"],
}
const JOBS := {
	"大スライム": ["沼のそうじ係", "洞くつのしずく番", "井戸の見はり"],
	"ゴブリン": ["街道の荷物はこび", "洞くつの見張り番", "市場のかぎ屋の手つだい"],
	"鬼族": ["山の関所の門番", "鍛冶屋のふいご係", "力比べ大会の用心棒"],
	"死霊族": ["お城の夜回り", "呪文書の図書係", "古い屋敷のるす番"],
	"竜族": ["宝の山の番人", "空の見回り", "火山の温度係"],
	"インプ": ["魔王城のおつかい係", "かまどの火の番"],
	"ハーピー": ["空の手紙はこび", "山の見はり"],
	"ドワーフ": ["鉱山の親方の手つだい", "武器屋の職人"],
	"ウェアウルフ": ["森の番人", "夜の見回り"],
	"ダークエルフ": ["森の見はり番", "魔法の地図づくり"],
	"ミノタウロス": ["迷宮の門番", "荷車ひき"],
	"魔女": ["薬屋の店番", "まじないの相談係"],
	"セイレーン": ["港の歌い手", "海の道案内"],
	"ヴァンパイア": ["古城の執事", "夜会の世話係"],
	"サキュバス": ["夢見の相談係", "夜の酒場の看板娘"],
	"亡霊騎士": ["お城の近衛兵", "古い砦の守り"],
	"リッチ": ["死者の塔の図書係", "古い呪文の研究"],
	"ゴーレム": ["城門の門番", "橋のささえ役"],
	"オーク": ["旅の戦士", "戦士のけがの手当て係"],
	"ミイラ": ["王家の宝の番人", "ピラミッドの案内係"],
	"ネクロマンサー": ["墓地の見回り", "骨の犬の世話係"],
	"アルラウネ": ["花畑の番人", "森の薬草係"],
	"ケットシー": ["商店のまねき猫", "旅の荷物の護衛"],
	"雪女": ["氷室の番人", "雪山の宿の仲居"],
}
const MOTIVES := {
	"boss": "ダンジョンの いちばん奥で、強い冒険者を むかえうちたいです。",
	"craft": "手先をいかして、冒険者が喜ぶ宝を 作りたいです。",
	"pr": "街の人に、このダンジョンの よさを 広めたいです。",
	"finance": "お金の流れを見はって、会社をささえたいです。",
	"intel": "人間の動きを いち早くつかんで、会社を守りたいです。",
	"monster": "魔物たちの世話をして、強く育てたいです。",
}

# カタカナ → ひらがな（ふりがなの欄）
static func kana(s: String) -> String:
	var out := ""
	for ch in s:
		var c := ch.unicode_at(0)
		out += char(c - 0x60) if c >= 0x30A1 and c <= 0x30F6 else ch
	return out

static func _pick(list: Array, key: String) -> String:
	return list[Core.hashText(key) % list.size()]

# 写真の絵（証明写真 → なし）
static func photo_tex(race: String, who := "") -> Texture2D:
	var own: Texture2D = UI.tex("id_" + Core.ROSTER[who].photo) if Core.ROSTER.has(who) else null
	if own != null:
		return own
	var key: String = RACE_FACES.get(race, "")
	if key == "":
		return null
	return UI.tex("id_" + key)

# 自己紹介（story/staff_lines.txt の「名前：せりふ」）
const LINES_PATH := "res://story/staff_lines.txt"
static var _lines := {}
static func lineOf(who: String) -> String:
	if _lines.is_empty():
		for l in FileAccess.get_file_as_string(LINES_PATH).split("\n"):
			var at := l.find("：")
			if at > 0 and not l.begins_with("#"):
				_lines[l.substr(0, at).strip_edges()] = l.substr(at + 1).strip_edges()
	return _lines.get(Core.ROSTER[who].name, "") if Core.ROSTER.has(who) else ""

static func _label(parent: Control, s: String, size := 15, color := INK) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	l.add_theme_constant_override("outline_size", 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(l)
	return l

# ことばの切れ目で折る（「つ／い」のように切らない）
static func _fold(l: Label, w: float) -> void:
	var font := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	l.text = "\n".join(PackedStringArray(Story.fold(l.text, w, func(s: String): return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)))
	l.custom_minimum_size = Vector2(w, 0)

# 罫線でかこんだ欄。中の VBox を返す
static func _cell(parent: Control, w := 0.0, h := 0.0, top_line := true) -> VBoxContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = RULE
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_width_top = 1 if top_line else 0
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(w, h)
	if w <= 0:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	return v

static func _hbox(parent: Control, sep := 0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h

static func _vbox(parent: Control, sep := 0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v

# いちばん高い能力値
static func _top_stat(p: Dictionary) -> String:
	var top: String = Core.STAT_IDS[0]
	for k in Core.STAT_IDS:
		if Core.statOf(p, k) > Core.statOf(p, top):
			top = k
	return top

# 古い紙の演出（ユーザー指示）：ふちの焼け・うすいしみ・小さな点。開いたときに1回だけ描く（毎コマは描き直さない）。
# しみの場所は人ごとに決まる（mulberry32、種は名前と種族）。紙の枠（PanelContainer）の余白の外まで描くので、余白の大きさ pad を持つ
class OldPaper extends Control:
	var seed_key := 0
	var pad := Vector4(22, 16, 22, 18)  # 左・上・右・下
	func _draw() -> void:
		var r := Rect2(-pad.x, -pad.y, size.x + pad.x + pad.z, size.y + pad.y + pad.w)
		var rnd: Callable = G.mulberry32(seed_key)
		var burn := Color(0.42, 0.27, 0.1)
		# ふちの焼け：外ほど濃い線を重ねる
		for i in 34:
			var a := 0.11 * pow(1.0 - i / 34.0, 1.6)
			draw_rect(r.grow(-i - 2.0), Color(burn, a), false, 1.0)
		# 大きなうすいしみ（輪じみ＝こぼした跡のような輪も1つ）
		for i in 4:
			var c := r.position + Vector2(rnd.call() * r.size.x, rnd.call() * r.size.y)
			var rad: float = 30.0 + rnd.call() * 70.0
			draw_circle(c, rad, Color(burn, 0.045))
			draw_circle(c, rad * 0.6, Color(burn, 0.035))
		var rc := r.position + Vector2((0.2 + rnd.call() * 0.6) * r.size.x, (0.55 + rnd.call() * 0.35) * r.size.y)
		draw_arc(rc, 26.0 + rnd.call() * 14.0, 0, TAU, 48, Color(burn, 0.13), 2.5)
		# 小さな茶色い点（紙の古いしみ）
		for i in 26:
			var c := r.position + Vector2(rnd.call() * r.size.x, rnd.call() * r.size.y)
			draw_circle(c, 0.8 + rnd.call() * 2.2, Color(burn, 0.06 + rnd.call() * 0.08))
		# 四すみの少し濃い焼け
		for cpos in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
			draw_circle(cpos, 46.0, Color(burn, 0.07))
			draw_circle(cpos, 24.0, Color(burn, 0.08))

# p：社員（state.people の1人）か採用候補（candidatePool の1つ）。candidate=true なら候補として書く。
# spread=true なら 本物の履歴書のような見開き（左のページ：氏名・写真・学歴と職歴、右のページ：資格・能力値・志望の動機）。
# 見開きは 小窓の中にスクロールなしで収まる高さ height にする（左に名前の一覧、右に履歴書 の形で使う）
static func build(parent: Control, p: Dictionary, candidate: bool, width := 620.0, spread := false, height := 0.0) -> PanelContainer:
	var s: Dictionary = G.state
	var paper := PanelContainer.new()
	var sb := UI.box(PAPER, Color("#5a4630"), 2, 4)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	paper.add_theme_stylebox_override("panel", sb)
	paper.custom_minimum_size = Vector2(width, height if spread and height > 0 else roundf(width * 1.414))  # 1枚なら本物の履歴書のように縦長（A判の縦横比）
	paper.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(paper)
	paper.clip_contents = true  # 焼けやしみを紙の外にはみ出させない
	var aged := OldPaper.new()  # 字や罫線の下に描く（先に入れる）
	aged.seed_key = Core.hashText("%s|%s|paper" % [p.name, p.race])
	aged.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(aged)
	var body := _vbox(paper, 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pa := body  # 左のページ（1枚なら全部ここ）
	var pb := body  # 右のページ
	var line_w := width - 70  # 折り返す文の幅
	var photo_w := PHOTO_W
	if spread:
		body.remove_theme_constant_override("separation")
		var row := _hbox(body, 12)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pa = _vbox(row, 10)
		pa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fold := ColorRect.new()  # 見開きの折り目
		fold.color = Color(RULE, 0.5)
		fold.custom_minimum_size = Vector2(1, 0)
		row.add_child(fold)
		pb = _vbox(row, 6)  # 右は文が長い人がいるので、すきまをつめる
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line_w = (width - 44 - 25) / 2.0 - 24
		photo_w = 96.0
	var key: String = "%s|%s" % [p.name, p.race]
	# ----- 上：題と日付（1行）、その下に 氏名・種族の表（左）と写真（右）を1つの表としてならべる。
	# 写真の欄は表と同じ高さ・同じ罫線なので、上下のふちがそろう
	var head := _hbox(pa, 0)
	var t := _label(head, "履　歴　書", 28)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, "魔界暦 %sか月目 現在" % Core.js_str(s.turn), 13, SUB)
	var top := _hbox(pa, 0)
	var left := _vbox(top, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var furi := _cell(left)
	_label(furi, "ふりがな　%s" % kana(str(p.name)), 13, SUB)
	var nm := _cell(left, 0, 0, false)
	nm.get_parent().custom_minimum_size.y = 70 if not spread else 100  # 表の高さを 写真の欄がおよそ縦横3:4 になるくらいに
	nm.alignment = BoxContainer.ALIGNMENT_CENTER
	var nr := _hbox(nm, 14)
	_label(nr, "氏名", 13, SUB)
	_label(nr, str(p.name), 28)
	var info := _hbox(left if not spread else pa, 0)  # 見開きでは ページの幅いっぱいに（写真の下へ）
	var c1 := _cell(info, 0, 0, false)
	_label(c1, "種族", 13, SUB)
	_label(c1, str(p.race), 16)
	var c2 := _cell(info, 0, 0, false)
	_label(c2, "レベル", 13, SUB)
	_label(c2, "Lv%s" % Core.js_str(p.level), 16)
	var c3 := _cell(info, 0, 0, false)
	_label(c3, "月給" if not candidate else "採用費／月給", 13, SUB)
	_label(c3, ("%s魔貨" % Core.js_str(p.wage)) if not candidate else ("%s／%s魔貨" % [Core.js_str(p.cost), Core.js_str(p.wage)]), 16)
	# 写真の欄（左の表と同じ高さ。左の罫線は表の右の罫線と重ねる）
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(photo_w, 0)
	frame.size_flags_vertical = Control.SIZE_FILL
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color("#d8ccb0")
	fsb.border_color = RULE
	fsb.border_width_top = 1
	fsb.border_width_bottom = 1
	fsb.border_width_right = 1
	frame.add_theme_stylebox_override("panel", fsb)
	top.add_child(frame)
	var tex := photo_tex(str(p.race), str(p.get("who", "")))
	if tex != null:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.offset_left = 5
		r.offset_top = 5
		r.offset_right = -5
		r.offset_bottom = -5
		frame.add_child(r)
	else:
		var l := _label(frame, "写真", 18, SUB)
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# ----- 学歴・職歴
	var hist := _vbox(pa, 0)
	var hh := _cell(hist)
	_label(hh, "学歴・職歴", 14, SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var lines: Array = [
		"%s　卒業" % _pick(SCHOOLS.get(p.race, ["魔界の学校"]), key + "|school"),
		"%s　として 働く" % _pick(JOBS.get(p.race, ["いろいろな仕事"]), key + "|job"),
	]
	if candidate:
		lines.append("今：仕事を探しています")
	else:
		lines.append("魔王CEOのダンジョンカンパニー　入社")
		lines.append("今：%s" % _job_text(s, p))
	for ln in lines:
		var hl := _label(_cell(hist, 0, 0, false), ln, 15)
		hl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		hl.custom_minimum_size = Vector2(line_w, 0)
	if spread:  # 左のページのあまりは 空いた罫線の欄でうめる
		hist.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_cell(hist, 0, 0, false).get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	# ----- 免許・資格（左） と 特技＝能力値（右）
	var lic := _vbox(pb, 0)
	_label(_cell(lic), "免許・資格", 14, SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var lic_ids: Array = []
	if candidate:
		if p.get("license") != null:
			lic_ids.append(p.license)
	else:
		lic_ids += Core.topLicenses(p)
	var lrow := _hbox(_cell(lic, 0, 0, false), 6)
	for id in lic_ids:
		UI.icon_rect(lrow, UI.ICON_LICENSES.get(id, ""), 22)
	_label(lrow, "、".join(lic_ids.map(func(id): return Core.LICENSES[id].name)) if lic_ids.size() else "とくになし", 16, INK if lic_ids.size() else SUB)
	var st := _vbox(pb, 0)
	_label(_cell(st), "特技（能力値）", 14, SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sc := _cell(st, 0, 0, false)
	var srow := GridContainer.new()
	srow.columns = 2 if not spread else 1
	srow.add_theme_constant_override("h_separation", 28)
	srow.add_theme_constant_override("v_separation", 4 if not spread else 0)
	sc.add_child(srow)
	for k in Core.STAT_IDS:
		var v: int = int(Core.statOf(p, k))
		var cell := _hbox(srow, 6)
		cell.tooltip_text = Core.STATS[k].hint
		UI.icon_rect(cell, UI.ICON_STATS.get(k, ""), 20)
		_label(cell, Core.STATS[k].name, 14, SUB).custom_minimum_size = Vector2(64, 0)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(150, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bg := ColorRect.new()
		bg.color = Color("#cbbd9c")
		bg.size = Vector2(150, 10)
		bar.add_child(bg)
		var fg := ColorRect.new()
		fg.color = Color("#7a4a26")
		fg.size = Vector2(150 * clampf(v / 10.0, 0, 1), 10)
		bar.add_child(fg)
		cell.add_child(bar)
		_label(cell, str(v), 16)
	# ----- 志望の動機・本人希望
	var mot := _vbox(pb, 0)
	mot.size_flags_vertical = Control.SIZE_EXPAND_FILL  # 紙のあまりはこの欄がうめる
	_label(_cell(mot), "志望の動機・本人希望記入欄", 14, SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var mc := _cell(mot, 0, 0, false)
	mc.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	var who: String = str(p.get("who", ""))
	var said := lineOf(who)
	var ml := _label(mc, said if said != "" else "%sとくに%sには 自信があります。" % [MOTIVES.get(p.likes, ""), Core.STATS[_top_stat(p)].name], 16)
	_fold(ml, line_w)
	var hope := _label(mc, "希望の仕事：%s（つくと、働きLv+1）" % Core.likeName(p.likes), 14, SUB)
	_fold(hope, line_w)
	if Core.ROSTER.has(who) and Core.ROSTER[who].good != "":
		for q in [["長所", Core.ROSTER[who].good, Color("#2f6b3a")], ["短所", Core.ROSTER[who].bad, Color("#9a3020")]]:
			var tl := _label(mc, "%s：%s（%s）" % [q[0], Core.TRAITS[q[1]].name, Core.TRAITS[q[1]].hint], 14, q[2])
			_fold(tl, line_w)
	if Core.RACE_HELP.has(p.race):
		var hl := _label(mc, "わざ：%s" % Core.RACE_HELP[p.race], 14, Color("#2b4a7a"))
		_fold(hl, line_w)
	if not candidate and p.get("injury"):
		_label(mc, "今、けがをしています（あと%sか月）。" % Core.js_str(p.injury), 14, Color("#9a3020"))
	return paper

static func _job_text(s: Dictionary, p: Dictionary) -> String:
	var roles := Core.ROLE_NAMES
	var job = Core.assignment(s, p.id)
	if job == null:
		return "待機中"
	if job.role == "general":
		return "総務部"
	if job.role == "trip":
		return "探索中"
	if job.get("dungeon") == null:
		return "%sの担当" % Core.DEPTS[job.role].name
	return "%sの%s" % [job.dungeon.name, roles.get(job.role, job.role)]
