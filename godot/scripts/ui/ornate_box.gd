extends StyleBox
# かざり枠（ユーザー指示 2026-12-24「メイン画面を市販のレベルに」）：角を落とした板に、上から下へのぼかし・二重の線・角のひし形をつける。
# 絵のファイルは使わず線で描くので、1920×1080 に拡大してもぼけない。描くのは作ったときと大きさが変わったときだけ（毎コマではない）。
# duplicate() で写せるよう、値はすべて @export にする

@export var top := Color("#33224a")
@export var bottom := Color("#180f24")
@export var line := Color("#d6b26a")
@export var inner := Color(0, 0, 0, 0)  # 内がわの細い線（透明なら引かない）
@export var width := 2.0
@export var cut := 6.0  # 落とす角の大きさ
@export var shine := 0.0  # 上のふちの明るい線のこさ
@export var gems := false  # 四すみのひし形
@export var shadow := 0.0  # 影のひろがり
@export var glow := Color(0, 0, 0, 0)  # まわりに もれる光（選んでいるボタン。透明なら出さない）
@export var edges := 15  # 線を引く辺（1 上・2 右・4 下・8 左）。15 でなければ角も落とさない

func _shape(r: Rect2, c: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	if c <= 0:
		return PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	return PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c), Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c)])

func _fill(ci: RID, pts: PackedVector2Array, r: Rect2) -> void:
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bottom, clampf((p.y - r.position.y) / maxf(1, r.size.y), 0, 1)))
	RenderingServer.canvas_item_add_polygon(ci, pts, cols)

func _loop(ci: RID, pts: PackedVector2Array, color: Color, w: float) -> void:
	var list := pts.duplicate()
	list.append(pts[0])
	list.append(pts[1])
	RenderingServer.canvas_item_add_polyline(ci, list, PackedColorArray([color]), w, true)

func _draw(ci: RID, rect: Rect2) -> void:
	if rect.size.x < 2 or rect.size.y < 2:
		return
	var c := minf(cut, minf(rect.size.x, rect.size.y) / 3) if edges == 15 else 0.0
	if shadow > 0:
		for i in 4:
			var g := shadow * (4 - i) / 4.0
			RenderingServer.canvas_item_add_polygon(ci, _shape(rect.grow(g), c + g), PackedColorArray([Color(0, 0, 0, 0.13)]))
	if glow.a > 0:
		for i in 4:
			var g := 7.0 * (4 - i) / 4.0
			RenderingServer.canvas_item_add_polygon(ci, _shape(rect.grow(g), c + g), PackedColorArray([Color(glow, glow.a / 4)]))
	_fill(ci, _shape(rect, c), rect)
	if edges != 15:
		var a := rect.position
		var b := rect.end
		for e in [[1, a, Vector2(b.x, a.y), Vector2(0, 1)], [2, Vector2(b.x, a.y), b, Vector2(-1, 0)], [4, Vector2(a.x, b.y), b, Vector2(0, -1)], [8, a, Vector2(a.x, b.y), Vector2(1, 0)]]:
			if edges & int(e[0]):
				var at: Vector2 = e[3] * width / 2.0
				RenderingServer.canvas_item_add_line(ci, e[1] + at, e[2] + at, line, width)
				if inner.a > 0:
					RenderingServer.canvas_item_add_line(ci, e[1] + e[3] * 5.0, e[2] + e[3] * 5.0, inner, 1.0)
		return
	if shine > 0:
		RenderingServer.canvas_item_add_line(ci, rect.position + Vector2(c + 2, width + 0.5), Vector2(rect.end.x - c - 2, rect.position.y + width + 0.5), Color(1, 1, 1, shine), 1.0)
	if width > 0 and line.a > 0:
		_loop(ci, _shape(rect.grow(-width / 2), c), line, width)
	if inner.a > 0:
		_loop(ci, _shape(rect.grow(-5), maxf(0, c - 1)), inner, 1.0)
	if gems:
		for k in [rect.position + Vector2(c, c), Vector2(rect.end.x - c, rect.position.y + c), rect.end - Vector2(c, c), Vector2(rect.position.x + c, rect.end.y - c)]:
			var s := 4.5
			RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([k + Vector2(0, -s), k + Vector2(s, 0), k + Vector2(0, s), k + Vector2(-s, 0)]), PackedColorArray([line.lightened(0.25)]))
