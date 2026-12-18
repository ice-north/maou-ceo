extends RefCounted
# JS（V8）の Math.sin・Math.cos・Math.exp・Math.hypot と（log・pow は fdlibm の式で、どの機械でも同じ答えに）、最後の1桁まで同じ答えを出す計算。
# V8 は fdlibm の計算を使い、Godot はその機械の C の計算を使うので、まれに最後の1桁がずれる。
# 地図や冒険者の数の計算を JS と同じにし、どの機械（Switch など）でも同じ答えにするために使う。

static var _buf := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])

static func high(x: float) -> int:
	_buf.encode_double(0, x)
	return _buf.decode_s32(4)

static func low(x: float) -> int:
	_buf.encode_double(0, x)
	return _buf.decode_u32(0)

static func from_words(hi: int, lo: int) -> float:
	_buf.encode_u32(0, lo & 0xFFFFFFFF)
	_buf.encode_u32(4, hi & 0xFFFFFFFF)
	return _buf.decode_double(0)

static func with_low_zero(x: float) -> float:
	return from_words(high(x), 0)

# ===== sin・cos =====
static var S1 := from_words(0xbfc55555, 0x55555549) # -1.66666666666666324348e-01
static var S2 := from_words(0x3f811111, 0x1110f8a6) # 8.33333333332248946124e-03
static var S3 := from_words(0xbf2a01a0, 0x19c161d5) # -1.98412698298579493134e-04
static var S4 := from_words(0x3ec71de3, 0x57b1fe7d) # 2.75573137070700676789e-06
static var S5 := from_words(0xbe5ae5e6, 0x8a2b9ceb) # -2.50507602534068634195e-08
static var S6 := from_words(0x3de5d93a, 0x5acfd57c) # 1.58969099521155010221e-10
static var C1 := from_words(0x3fa55555, 0x5555554c) # 4.16666666666666019037e-02
static var C2 := from_words(0xbf56c16c, 0x16c15177) # -1.38888888888741095749e-03
static var C3 := from_words(0x3efa01a0, 0x19cb1590) # 2.48015872894767294178e-05
static var C4 := from_words(0xbe927e4f, 0x809c52ad) # -2.75573143513906633035e-07
static var C5 := from_words(0x3e21ee9e, 0xbdb4b1c4) # 2.08757232129817482790e-09
static var C6 := from_words(0xbda8fae9, 0xbe8838d4) # -1.13596475577881948265e-11

static func _ksin(x: float, y: float, iy: int) -> float:
	var ix := high(x) & 0x7fffffff
	if ix < 0x3e400000 and int(x) == 0:
		return x
	var z := x * x
	var v := z * x
	var r := S2 + z * (S3 + z * (S4 + z * (S5 + z * S6)))
	if iy == 0:
		return x + v * (S1 + z * r)
	return x - ((z * (0.5 * y - v * r) - y) - v * S1)

static func _kcos(x: float, y: float) -> float:
	var ix := high(x) & 0x7fffffff
	if ix < 0x3e400000 and int(x) == 0:
		return 1.0
	var z := x * x
	var r := z * (C1 + z * (C2 + z * (C3 + z * (C4 + z * (C5 + z * C6)))))
	if ix < 0x3FD33333:
		return 1.0 - (0.5 * z - (z * r - x * y))
	var qx := 0.28125 if ix > 0x3fe90000 else from_words(ix - 0x00200000, 0)
	var hz := 0.5 * z - qx
	var a := 1.0 - qx
	return a - (hz - (z * r - x * y))

static var INVPIO2 := from_words(0x3fe45f30, 0x6dc9c883) # 6.36619772367581382433e-01
static var PIO2_1 := from_words(0x3ff921fb, 0x54400000) # 1.57079632673412561417e+00
static var PIO2_1T := from_words(0x3dd0b461, 0x1a626331) # 6.07710050650619224932e-11
static var PIO2_2 := from_words(0x3dd0b461, 0x1a600000) # 6.07710050630396597660e-11
static var PIO2_2T := from_words(0x3ba3198a, 0x2e037073) # 2.02226624879595063154e-21
static var PIO2_3 := from_words(0x3ba3198a, 0x2e000000) # 2.02226624871116645580e-21
static var PIO2_3T := from_words(0x397b839a, 0x252049c1) # 8.47842766036889956997e-32

# x を π/2 の何倍か（n）と、のこり（y[0]+y[1]）に分ける。|x| が 2^19・π/2 までだけ（それより大きい数はこのゲームで使わない）
static func _rem_pio2(x: float, y: Array) -> int:
	var hx := high(x)
	var ix := hx & 0x7fffffff
	if ix < 0x4002d97c:
		var z: float
		if hx > 0:
			z = x - PIO2_1
			if ix != 0x3ff921fb:
				y[0] = z - PIO2_1T
				y[1] = (z - y[0]) - PIO2_1T
			else:
				z -= PIO2_2
				y[0] = z - PIO2_2T
				y[1] = (z - y[0]) - PIO2_2T
			return 1
		z = x + PIO2_1
		if ix != 0x3ff921fb:
			y[0] = z + PIO2_1T
			y[1] = (z - y[0]) + PIO2_1T
		else:
			z += PIO2_2
			y[0] = z + PIO2_2T
			y[1] = (z - y[0]) + PIO2_2T
		return -1
	var t := absf(x)
	var n := int(t * INVPIO2 + 0.5)
	var fn := float(n)
	var r := t - fn * PIO2_1
	var w := fn * PIO2_1T
	var j := ix >> 20
	y[0] = r - w
	var i := j - ((high(y[0]) >> 20) & 0x7ff)
	if i > 16:
		t = r
		w = fn * PIO2_2
		r = t - w
		w = fn * PIO2_2T - ((t - r) - w)
		y[0] = r - w
		i = j - ((high(y[0]) >> 20) & 0x7ff)
		if i > 49:
			t = r
			w = fn * PIO2_3
			r = t - w
			w = fn * PIO2_3T - ((t - r) - w)
			y[0] = r - w
	y[1] = (r - y[0]) - w
	if hx < 0:
		y[0] = -y[0]
		y[1] = -y[1]
		return -n
	return n

static func js_sin(x: float) -> float:
	var ix := high(x) & 0x7fffffff
	if ix <= 0x3fe921fb:
		return _ksin(x, 0.0, 0)
	if ix >= 0x7ff00000 or ix > 0x413921fb:
		return sin(x)
	var y := [0.0, 0.0]
	var n := _rem_pio2(x, y) & 3
	match n:
		0: return _ksin(y[0], y[1], 1)
		1: return _kcos(y[0], y[1])
		2: return -_ksin(y[0], y[1], 1)
	return -_kcos(y[0], y[1])

static func js_cos(x: float) -> float:
	var ix := high(x) & 0x7fffffff
	if ix <= 0x3fe921fb:
		return _kcos(x, 0.0)
	if ix >= 0x7ff00000 or ix > 0x413921fb:
		return cos(x)
	var y := [0.0, 0.0]
	var n := _rem_pio2(x, y) & 3
	match n:
		0: return _kcos(y[0], y[1])
		1: return -_ksin(y[0], y[1], 1)
		2: return -_kcos(y[0], y[1])
	return _ksin(y[0], y[1], 1)

# ===== exp =====
static var O_THRESHOLD := from_words(0x40862e42, 0xfefa39ef) # 7.09782712893383973096e+02
static var U_THRESHOLD := from_words(0xc0874910, 0xd52d3051) # -7.45133219101941108420e+02
static var LN2HI := from_words(0x3fe62e42, 0xfee00000) # 6.93147180369123816490e-01
static var LN2LO := from_words(0x3dea39ef, 0x35793c76) # 1.90821492927058770002e-10
static var INVLN2 := from_words(0x3ff71547, 0x652b82fe) # 1.44269504088896338700e+00
static var P1 := from_words(0x3fc55555, 0x5555553e) # 1.66666666666666019037e-01
static var P2 := from_words(0xbf66c16c, 0x16bebd93) # -2.77777777770155933842e-03
static var P3 := from_words(0x3f11566a, 0xaf25de2c) # 6.61375632143793436117e-05
static var P4 := from_words(0xbebbbd41, 0xc5d26bf1) # -1.65339022054652515390e-06
static var P5 := from_words(0x3e663769, 0x72bea4d0) # 4.13813679705723846039e-08
static var E := from_words(0x4005bf0a, 0x8b145769) # 2.718281828459045

static func js_exp(x: float) -> float:
	var hx := high(x)
	var xsb := (hx >> 31) & 1
	hx &= 0x7fffffff
	if hx >= 0x40862E42:
		if hx >= 0x7ff00000:
			return exp(x)
		if x > O_THRESHOLD:
			return INF
		if x < U_THRESHOLD:
			return 0.0
	var hi := 0.0
	var lo := 0.0
	var k := 0
	if hx > 0x3fd62e42:
		if hx < 0x3FF0A2B2:
			if x == 1.0:
				return E
			hi = x - (LN2HI if xsb == 0 else -LN2HI)
			lo = LN2LO if xsb == 0 else -LN2LO
			k = 1 - xsb - xsb
		else:
			k = int(INVLN2 * x + (0.5 if xsb == 0 else -0.5))
			var t := float(k)
			hi = x - t * LN2HI
			lo = t * LN2LO
		x = hi - lo
	elif hx < 0x3e300000:
		return 1.0 + x
	else:
		k = 0
	var t2 := x * x
	var twopk := from_words(0x3ff00000 + (k << 20), 0) if k >= -1021 else from_words(0x3ff00000 + ((k + 1000) << 20), 0)
	var c := x - t2 * (P1 + t2 * (P2 + t2 * (P3 + t2 * (P4 + t2 * P5))))
	if k == 0:
		return 1.0 - ((x * c) / (c - 2.0) - x)
	var y := 1.0 - ((lo - (x * c) / (2.0 - c)) - hi)
	if k >= -1021:
		if k == 1024:
			return y * 2.0 * from_words(0x7fe00000, 0)
		return y * twopk
	return y * twopk * from_words(0x01700000, 0)

# ===== hypot（V8 と同じ順で足す） =====
static func js_hypot(a: float, b: float) -> float:
	a = absf(a)
	b = absf(b)
	var mx := maxf(a, b)
	if mx == 0.0:
		return 0.0
	if is_inf(mx):
		return INF
	var sum := 0.0
	var comp := 0.0
	var n := a / mx
	var summand := n * n - comp
	var pre := sum + summand
	comp = (pre - sum) - summand
	sum = pre
	n = b / mx
	summand = n * n - comp
	pre = sum + summand
	comp = (pre - sum) - summand
	sum = pre
	return sqrt(sum) * mx

# ===== log（fdlibm の e_log.c）・pow（正の数どうし。exp(y×log(x)) で、どの機械でも同じ答え） =====
static var LG1 := from_words(0x3fe55555, 0x55555593) # 6.666666666666735130e-01
static var LG2 := from_words(0x3fd99999, 0x9997fa04) # 3.999999999940941908e-01
static var LG3 := from_words(0x3fd24924, 0x94229359) # 2.857142874366239149e-01
static var LG4 := from_words(0x3fcc71c5, 0x1d8e78af) # 2.222219843214978396e-01
static var LG5 := from_words(0x3fc74664, 0x96cb03de) # 1.818357216161805012e-01
static var LG6 := from_words(0x3fc39a09, 0xd078c69f) # 1.531383769920937332e-01
static var LG7 := from_words(0x3fc2f112, 0xdf3e5244) # 1.479819860511658591e-01
static var LOG_LN2HI := from_words(0x3fe62e42, 0xfee00000) # 6.93147180369123816490e-01
static var LOG_LN2LO := from_words(0x3dea39ef, 0x35793c76) # 1.90821492927058770002e-10

static func js_log(x: float) -> float:
	var hx := high(x)
	var lx := low(x)
	var k := 0
	if hx < 0x00100000:
		if ((hx & 0x7fffffff) | lx) == 0:
			return -INF
		if hx < 0:
			return NAN
		k -= 54
		x *= 18014398509481984.0  # 2の54乗（とても小さい数）
		hx = high(x)
		lx = low(x)
	if hx >= 0x7ff00000:
		return x + x
	k += (hx >> 20) - 1023
	hx &= 0x000fffff
	var i := (hx + 0x95f64) & 0x100000
	x = from_words(hx | (i ^ 0x3ff00000), lx)
	k += i >> 20
	var f := x - 1.0
	var dk := float(k)
	if (0x000fffff & (2 + hx)) < 3:
		if f == 0.0:
			return 0.0 if k == 0 else dk * LOG_LN2HI + dk * LOG_LN2LO
		var r0 := f * f * (0.5 - 0.33333333333333333 * f)
		return f - r0 if k == 0 else dk * LOG_LN2HI - ((r0 - dk * LOG_LN2LO) - f)
	var s := f / (2.0 + f)
	var z := s * s
	var ii := hx - 0x6147a
	var w := z * z
	var j := 0x6b851 - hx
	var t1 := w * (LG2 + w * (LG4 + w * LG6))
	var t2 := z * (LG1 + w * (LG3 + w * (LG5 + w * LG7)))
	ii |= j
	var r := t2 + t1
	if ii > 0:
		var hfsq := 0.5 * f * f
		if k == 0:
			return f - (hfsq - s * (hfsq + r))
		return dk * LOG_LN2HI - ((hfsq - (s * (hfsq + r) + dk * LOG_LN2LO)) - f)
	if k == 0:
		return f - s * (f - r)
	return dk * LOG_LN2HI - ((s * (f - r) - dk * LOG_LN2LO) - f)

# x は0以上。x＝0なら0（y＞0のとき）
static func js_pow_pos(x: float, y: float) -> float:
	if x == 0.0:
		return 0.0
	if x == 1.0 or y == 0.0:
		return 1.0
	return js_exp(y * js_log(x))
