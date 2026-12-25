extends RefCounted
# 戦いのモーション（攻撃とダメージ）：巡回観察（真上・斜め）で同じ動きにする。画面なし。
# 戦いは足取りの記録の1つの visit（arrive〜leave、ふつう PatrolCore.FIGHT 秒）。そのあいだに3回うち合う。
#   冒険者が勝つ（win）：冒険者 → 相手 → 冒険者（さいごの一撃は冒険者）
#   冒険者がたおれる（fall）：相手 → 冒険者 → 相手
# 冒険者は左、相手（魔物・ボス）は右に立ち、向かい合う。ワナ・落とし穴・ミミックは相手が見えないので、ダメージだけ。
# pose() の dx は、立つ場所からのずれ（マスの幅を1とする。＋は右）。

const BEATS := [0.12, 0.45, 0.78]  # 戦いの長さに対する、うち合う時刻
const CLASH_BEATS := [0.22, 0.6]   # すれちがいの打ち合い：魔物 → 冒険者
const STEP_IN := 0.18              # 向かい合う位置へ動く時間（秒）
const STAND := 0.3                 # 向かい合うときの、まん中からのはなれ
const LUNGE := 0.28                # ふみこむ長さ
const KNOCK := 0.12                # うたれて、のけぞる長さ
const LUNGE_IN := 0.1              # ふみこむ時間（秒）
const LUNGE_OUT := 0.18            # もどる時間（秒）
const HIT_AT := 0.09               # ふみこみはじめから当たるまで（秒）
const WIND_UP := 0.16              # ふりかぶる時間（秒）
const HIT_TIME := 0.3              # のけぞり・光る時間（秒）
const HURT := ["trap", "hometrap", "pit", "mimic"]

static func is_fight(v) -> bool:
	return v is Dictionary and (v.get("event") == "win" or v.get("event") == "fall" or v.get("event") == "clash")

# 相手が見えない戦い（ワナ・落とし穴・ミミック）か
static func hurt_only(v: Dictionary) -> bool:
	return HURT.has(str(v.get("opponent", "")))

# 向かい合う位置への よりぐあい 0〜1（戦いのはじめと終わりに、なめらかに動く）
static func near(v, t: float) -> float:
	if not is_fight(v) or hurt_only(v):
		return 0.0
	return smoothstep(0.0, 1.0, clampf(minf(t - float(v.arrive), float(v.leave) - t) / STEP_IN, 0, 1))

static func order(win: bool) -> Array:
	return ["adv", "foe", "adv"] if win else ["foe", "adv", "foe"]

static func _lunge(x: float) -> float:
	if x < 0:
		return 0.0
	if x < LUNGE_IN:
		return x / LUNGE_IN
	if x < LUNGE_IN + LUNGE_OUT:
		return 1.0 - (x - LUNGE_IN) / LUNGE_OUT
	return 0.0

static func _hit(x: float) -> float:
	return 1.0 - x / HIT_TIME if x >= 0 and x < HIT_TIME else 0.0

# role は "adv"（冒険者）か "foe"（魔物・ボス）。返すのは
#   dx：立つ場所からのずれ（マス）・lunge：ふみこみ 0〜1・hit：うたれた強さ 0〜1・flash：白く光るコマか・
#   tint：光らないコマの色・slash：ふりおろす斬撃を描くか・face："right"／"left"
static func pose(v: Dictionary, role: String, t: float) -> Dictionary:
	var arrive := float(v.arrive)
	var leave := float(v.leave)
	var dur := maxf(0.01, leave - arrive)
	var lunge := 0.0
	var hit := 0.0
	var wind := false  # うつ少し前の、ふりかぶり
	if hurt_only(v):
		if role == "adv":
			hit = _hit(t - arrive - dur * 0.15)
		return _out(0.0, 0.0, hit, "right" if role == "adv" else "left", role)
	var clash: bool = v.event == "clash"
	var who := ["foe", "adv"] if clash else order(v.event == "win")
	var beats: Array = CLASH_BEATS if clash else BEATS
	for k in who.size():
		var tb: float = arrive + dur * beats[k]
		if who[k] == role:
			lunge = maxf(lunge, _lunge(t - tb))
			wind = wind or (t - tb > -WIND_UP and t < tb)
		else:
			hit = maxf(hit, _hit(t - tb - HIT_AT))
	if clash:  # はじき合うだけ：のけぞりは小さく、赤くならない
		hit *= 0.4
	var base := (-STAND if role == "adv" else STAND) * near(v, t)
	var toward := 1.0 if role == "adv" else -1.0
	var out := _out(base + toward * (lunge * LUNGE - hit * KNOCK), lunge, hit, "right" if role == "adv" else "left", role)
	out.parry = clash
	if wind and out.frame == 0:
		out.frame = 4
	return out

static func _out(dx: float, lunge: float, hit: float, face: String, role: String) -> Dictionary:
	var flash := hit > 0 and int(hit * 10) % 2 == 0
	return {"dx": dx, "lunge": lunge, "hit": hit, "flash": flash, "slash": lunge > 0.45, "face": face, "role": role,
		"frame": 6 if hit > 0.25 else 5 if lunge > 0.3 else 0}  # 動くシートのコマ（pixel_sprites.gd）

# 光るコマは白っぽく、そうでないコマは赤っぽく（1より大きい色で明るくする）
static func modulate(p: Dictionary, alpha := 1.0) -> Color:
	if p.hit <= 0:
		return Color(1, 1, 1, alpha)
	if p.get("parry", false):
		return Color(1.5, 1.5, 1.6, alpha)
	return Color(3.2, 3.2, 3.2, alpha) if p.flash else Color(1.6, 0.55, 0.5, alpha)

# うたれたとき、ぶるっとふるえる（画面のピクセル）
static func shake(p: Dictionary, t: float, px: float) -> float:
	return sin(t * 70.0) * px * 1.5 * p.hit

# 斬撃：ふみこんだ人の前に、白い三日月の弧（dir は向き：右なら 1、左なら -1）
static func draw_slash(ci: CanvasItem, pos: Vector2, size: float, dir: float, p: Dictionary) -> void:
	if not p.slash:
		return
	var a: float = clampf((float(p.lunge) - 0.45) / 0.55, 0, 1)
	var c := pos + Vector2(dir * size * 0.42, -size * 0.45)
	var r := size * 0.42
	var from := -PI * 0.55 if dir > 0 else PI * 1.55
	var to := PI * 0.35 if dir > 0 else PI * 0.65
	var pts := PackedVector2Array()
	var n := 10
	for i in n + 1:
		var an := lerpf(from, to, float(i) / n)
		pts.append(c + Vector2(cos(an), sin(an)) * r)
	ci.draw_polyline(pts, Color(1, 1, 1, 0.85 * a), maxf(2, size * 0.09), true)
	ci.draw_polyline(pts, Color(1, 0.9, 0.55, 0.6 * a), maxf(1, size * 0.04), true)

# 職業・魔物ごとの攻撃：mage＝火の玉、priest＝光の輪、thief＝すばやい2回の切りつけ、claw＝3本のつめ、bump＝体当たりの波、ほか＝剣の弧
const FOE_STYLE := {"slime": "bump", "boss_slime": "bump", "rat": "claw", "bat": "claw", "snake": "claw", "spider": "claw", "zombie": "claw", "gargoyle": "claw", "ghost": "cold"}

static func draw_attack(ci: CanvasItem, pos: Vector2, size: float, dir: float, p: Dictionary, style: String) -> void:
	var l: float = p.lunge
	if l <= 0.15:
		return
	var a := clampf((l - 0.15) / 0.5, 0, 1)
	var tip := pos + Vector2(dir * size * 0.62, -size * 0.36)
	match style:
		"mage":
			var c := tip + Vector2(dir * size * 0.25 * l, 0)
			for k in 4:  # 尾をひく火
				ci.draw_circle(c - Vector2(dir * size * 0.13 * k, sin(k * 2.0 + l * 9) * size * 0.04), size * (0.17 - 0.035 * k), Color(1, 0.38 + k * 0.08, 0.12, a * (0.8 - k * 0.17)))
			ci.draw_circle(c, size * 0.1, Color(1, 0.86, 0.4, a))
			ci.draw_circle(c, size * 0.05, Color(1, 1, 0.9, a))
		"priest", "cold":
			var col := Color(1, 0.93, 0.5) if style == "priest" else Color(0.5, 0.8, 1.0)
			for k in 2:
				ci.draw_arc(tip, size * (0.14 + 0.2 * l + 0.1 * k), 0, TAU, 20, Color(col, a * (0.9 - 0.4 * k)), maxf(1.5, size * 0.045))
			for k in 6:
				var an := k * TAU / 6 + l * 1.5
				ci.draw_line(tip + Vector2(cos(an), sin(an)) * size * 0.1, tip + Vector2(cos(an), sin(an)) * size * (0.18 + 0.12 * l), Color(1, 1, 1, a), maxf(1, size * 0.035))
		"thief":
			for k in 2:
				var s := -1.0 if k else 1.0
				ci.draw_line(tip + Vector2(-dir * size * 0.2, -s * size * 0.2), tip + Vector2(dir * size * 0.2, s * size * 0.2), Color(1, 1, 1, a * (0.95 - 0.35 * k)), maxf(1.5, size * 0.055))
		"claw":
			for k in 3:
				var o := Vector2(dir * size * 0.02, (k - 1) * size * 0.13)
				ci.draw_line(tip + o + Vector2(-dir * size * 0.14, -size * 0.1), tip + o + Vector2(dir * size * 0.16, size * 0.08), Color(1, 0.72, 0.62, a), maxf(1.5, size * 0.05))
		"bump":
			ci.draw_arc(tip, size * (0.12 + 0.22 * l), -PI * 0.45 if dir > 0 else PI * 0.55, PI * 0.45 if dir > 0 else PI * 1.45, 12, Color(0.7, 1, 0.8, a), maxf(2, size * 0.07))
		_:
			draw_slash(ci, pos, size, dir, p)

# 休む・いのる・ふれあう・歌をきく：足もとから のぼる光（heal＝緑の十字、joy＝桃色の丸、song＝音符）
static func draw_rise(ci: CanvasItem, pos: Vector2, size: float, t: float, kind: String) -> void:
	var px := maxf(1.5, size * 0.045)
	for k in 5:
		var ph := fmod(t * 0.8 + k * 0.2, 1.0)
		var p := pos + Vector2(sin(k * 2.4) * size * 0.42, -ph * size * 0.95)
		var a := sin(ph * PI) * 0.9
		match kind:
			"heal":
				ci.draw_rect(Rect2(p - Vector2(px * 1.5, px * 0.5), Vector2(px * 3, px)), Color(0.5, 1, 0.62, a))
				ci.draw_rect(Rect2(p - Vector2(px * 0.5, px * 1.5), Vector2(px, px * 3)), Color(0.5, 1, 0.62, a))
			"joy":
				ci.draw_circle(p, px * 1.1, Color(1, 0.6, 0.76, a))
			"song":
				ci.draw_circle(p, px * 1.1, Color(1, 0.9, 0.5, a))
				ci.draw_line(p + Vector2(px, 0), p + Vector2(px, -px * 4), Color(1, 0.9, 0.5, a), maxf(1, px * 0.7))

const RISE := {"heal": "heal", "rest": "heal", "pray": "heal", "plaza": "joy", "buy": "heal", "gouged": "heal", "cure": "heal", "song": "song"}

# 当たった所の光（8本のとげの星）。hit が大きいほど大きい
static func draw_impact(ci: CanvasItem, pos: Vector2, size: float, p: Dictionary) -> void:
	if p.hit < 0.35:
		return
	var k: float = (float(p.hit) - 0.35) / 0.65
	var r: float = size * (0.18 + 0.22 * (1 - k))
	for j in 8:
		var an := j * PI / 4 + 0.39
		var len: float = r * (1.0 if j % 2 == 0 else 0.55)
		ci.draw_line(pos, pos + Vector2(cos(an), sin(an)) * len, Color(1, 0.95, 0.6, k), maxf(1.5, size * 0.06))
	ci.draw_circle(pos, r * 0.32, Color(1, 1, 1, k))

# 冒険者の、いまのポーズ（戦い・ワナ・落とし穴の visit のときだけ。ほかは空）
static func adv_pose(v, t: float) -> Dictionary:
	if not (v is Dictionary) or t < float(v.get("arrive", 0)) or t > float(v.get("leave", 0)):
		return {}
	if is_fight(v):
		return pose(v, "adv", t)
	if v.get("event") == "trap" or v.get("event") == "hometrap" or v.get("event") == "pit":
		return pose({"arrive": v.arrive, "leave": v.leave, "event": "win", "opponent": "trap"}, "adv", t)
	return {}
