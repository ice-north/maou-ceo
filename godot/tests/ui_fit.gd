extends RefCounted
# 出ている画面の点検（ui_shot.gd が、写真をとるたびに呼ぶ）：字が切れる・となりと重なる・板からはみ出す・金のボタンが2つ以上。
# 「点検 <画面>：…」と1行ずつ出す。何もなければ何も出さない。

static func check(root: Node, screen: String) -> int:
	var found: Array = []
	var gold: Array = []
	_walk(root, found, gold)
	if gold.size() > 1 and gold.any(func(g): return g != "▷"):  # ▷ だけなら、写真のために会話を2つ重ねているところ
		found.append("金のボタンが%dつ %s" % [gold.size(), " / ".join(gold)])
	for f in found:
		print("点検 %s：%s" % [screen, f])
	return found.size()

static func _walk(n: Node, found: Array, gold: Array) -> void:
	if n is CanvasItem and not n.visible:
		return
	if n is Button and n.text != "":
		_button(n, found)
		if n.is_in_group("gold") and n.get_meta("gold", true) and not n.disabled:
			gold.append(n.text.replace("\n", " "))
	elif n is Label and n.text.strip_edges() != "":
		_label(n, found)
	for c in n.get_children():
		_walk(c, found, gold)

static func _wide(c: Control, text: String) -> float:
	var out := 0.0
	for line in text.split("\n"):
		out = maxf(out, c.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x)
	return out

static func _button(b: Button, found: Array) -> void:
	if b.autowrap_mode != TextServer.AUTOWRAP_OFF or b.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
		return
	var box := b.get_theme_stylebox("normal")
	var edge: float = box.get_margin(SIDE_LEFT) + box.get_margin(SIDE_RIGHT) if b.clip_text else 6.0  # 切らないボタンは、余白にかかっても全部見える
	var room: float = b.size.x - edge
	if b.icon != null and b.vertical_icon_alignment != VERTICAL_ALIGNMENT_TOP:
		var iw: float = b.get_theme_constant("icon_max_width")
		room -= (iw if iw > 0 else float(b.icon.get_width())) + b.get_theme_constant("h_separation")
	var w := _wide(b, b.text)
	if w > room + 1:
		found.append("ボタンの字が切れる「%s」%d／%d" % [b.text.replace("\n", " "), w, room])

# 字のある所（ラベルの箱ではなく、字だけの四角）
static func _ink(l: Label) -> Rect2:
	var w := _wide(l, l.text)
	if l.autowrap_mode != TextServer.AUTOWRAP_OFF or l.clip_text:
		w = minf(w, l.size.x)
	var h: float = l.get_line_count() * l.get_line_height()
	if l.max_lines_visible > 0:
		h = minf(h, l.max_lines_visible * l.get_line_height())
	var x := 0.0
	if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x = l.size.x - w
	elif l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x = (l.size.x - w) / 2
	var y := 0.0 if l.vertical_alignment == VERTICAL_ALIGNMENT_TOP else (l.size.y - h) / 2
	return Rect2(l.position + Vector2(x, y), Vector2(w, h)).grow_individual(-1, -4, -1, -4)

static func _label(l: Label, found: Array) -> void:
	if l.clip_text and l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and _wide(l, l.text) > l.size.x + 1:
		found.append("字が切れる「%s」%d／%d" % [l.text, _wide(l, l.text), l.size.x])
	var p := l.get_parent()
	if not (p is Control) or p is Container:
		return
	var ink := _ink(l)
	for q in p.get_children():
		if q == l or not (q is CanvasItem) or not q.visible:
			continue
		var r := Rect2()
		if q is Label and q.text.strip_edges() != "" and q.get_index() > l.get_index():
			r = _ink(q)
		elif q is Button:
			r = Rect2(q.position, q.size)
		if r.has_area() and ink.intersects(r):
			found.append("重なる「%s」と「%s」" % [l.text.replace("\n", " ").left(40), q.text.replace("\n", " ").left(24)])
	if p is Panel and (ink.end.x > p.size.x or ink.end.y > p.size.y):
		found.append("板からはみ出す「%s」" % l.text.replace("\n", " ").left(40))

# パッドの点検：はじめに えらぶ所から、十字キーだけで どのボタンへも行けるか（pad.next_of を、全部の向きでたどる）。
# 下のメニュー・地図の店は、小窓をとじれば行けるので数えない
static func pad(p, screen: String) -> int:
	var ts: Array = p.targets()
	var open: Control = p._open_panel()
	if open != null and not ts.any(func(t): return open.is_ancestor_of(t.n)):  # 会話や ほかの板が手前にある
		open = null
	var mine: Array = ts.filter(func(t): return open == null or open.is_ancestor_of(t.n))
	if mine.size() < 2:
		return 0
	var start: Control = p._default(mine)
	var seen := {start: true}
	var queue: Array = [start]
	var rects := {}
	for t in ts:
		rects[t.n] = t.rect
	while queue.size():
		var n: Control = queue.pop_front()
		if n.has_meta("pad_grid"):  # 方眼紙からは L・R で出る
			for e in p.get_tree().get_nodes_in_group("pad_own_keys"):
				for side in [-1, 1]:
					var first = e.pad_side(side).get("first") if e.has_method("pad_side") else null
					if first != null and rects.has(first) and not seen.has(first):
						seen[first] = true
						queue.append(first)
			continue
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var to: Control = p.next_of(n, rects[n], d, ts, open)
			if to != null and not seen.has(to) and rects.has(to):
				seen[to] = true
				queue.append(to)
	var lost: Array = mine.filter(func(t): return not seen.has(t.n) and not t.n.has_meta("pad_point")).map(func(t): return p._text_of(t.n).replace("\n", " ") + " " + str(t.rect))
	if lost.size():
		print("点検 %s：パッドで行けない %s" % [screen, " / ".join(lost)])
	return lost.size()
