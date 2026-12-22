extends RefCounted
# 冒険者の気持ちの吹き出し（ユーザーの案 2026-12-22）：いま何がうれしくて、何がいやだったかを、頭の上の絵で見せる。
# どの気持ちが いつ出るかは PatrolCore.plan の a.moods（[{t, id}]）。ここは絵を描くだけで、「シミュレーション」と巡回観察（真上・斜め）が同じ物を使う。

const Core = preload("res://scripts/core/company_core.gd")
const SHOW := 1.5  # 出ている時間（秒）
const FADE := 0.25  # 消えぎわに うすくなる時間

static var _tex := {}

static func tex(id: String) -> Texture2D:
	if not _tex.has(id):
		_tex[id] = load("res://art/mood_%s.png" % id)
	return _tex[id]

# 時刻 time に出ている気持ち（なければ空）。[id, 濃さ]
static func at(a: Dictionary, time: float) -> Array:
	var out := []
	for m in a.get("moods", []):
		if m.t > time:
			break
		var age: float = time - m.t
		out = [m.id, clampf((SHOW - age) / FADE, 0, 1)] if age < SHOW else []
	return out

# tip：吹き出しの先（頭の上）、size：吹き出しの大きさ
static func draw(on: CanvasItem, tip: Vector2, size: float, mood: Array) -> void:
	if mood.is_empty():
		return
	on.draw_texture_rect(tex(mood[0]), Rect2((tip - Vector2(size / 2, size * 0.94)).round(), Vector2(size, size)), false, Color(1, 1, 1, mood[1]))
