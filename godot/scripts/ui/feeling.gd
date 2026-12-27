extends RefCounted
# 立ち絵の気持ちの動き：おどろくと はねる・こわいと ふるえる・がっかりすると しずむ。せりふが出たとき、1回だけ。
# 台本に「バルド（ふるえる）」「ミルカ（しんぱい・ふるえる）」と書けば その動き。書かなければ、表情から決める。
# 絵を上下左右に数ドット動かすだけ（すべりこませない・拡大しない）。終わると、もとの場所にもどる。

const Motion = preload("res://scripts/ui/motion.gd")
# [横, 縦, 秒]：もとの場所からの ずれを、順にたどる
const STEPS := {
	"hop": [[0, -14, 0.09], [0, 0, 0.11], [0, -5, 0.07], [0, 0, 0.08]],
	"shake": [[-4, 0, 0.04], [4, 0, 0.06], [-4, 0, 0.06], [3, 0, 0.06], [-3, 0, 0.06], [2, 0, 0.06], [-1, 0, 0.05], [0, 0, 0.04]],
	"sink": [[0, 12, 0.3], [0, 12, 0.3], [0, 0, 0.4]],
}
const EVERY := {"surprised": "hop"}                  # この表情なら、いつも
const TURNED := {"troubled": "sink", "angry": "shake"}  # 前のせりふから、この表情に変わったときだけ

static func of(lines: Array, index: int) -> String:
	var line: Dictionary = lines[index]
	if line.has("move"):
		return line.move
	var face: String = line.get("face", "")
	if TURNED.has(face):
		for i in range(index - 1, -1, -1):
			if lines[i].get("who", "") == line.who:
				return "" if lines[i].get("face", "") == face else TURNED[face]
		return TURNED[face]
	return EVERY.get(face, "")

# 場所と大きさを決めたあとに呼ぶ。scale＝動く大きさ（小さな枠では ひかえめ）
static func play(t: Control, kind: String, scale := 1.0) -> void:
	stop(t)
	if kind == "" or Motion.reduced or not t.is_inside_tree():
		return
	var home := t.position
	var tw := t.create_tween()
	for s in STEPS[kind]:
		tw.tween_property(t, "position", home + Vector2(s[0], s[1]) * scale, s[2]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.set_meta("feeling", tw)

static func stop(t: Control) -> void:
	if t.has_meta("feeling"):
		var old = t.get_meta("feeling")
		if old is Tween and old.is_valid():
			old.kill()
		t.remove_meta("feeling")
