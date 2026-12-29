extends "res://scripts/ui/dialog_view.gd"
# 決算書の小窓（books-view.js の書き写し）：損益計算書・貸借対照表・キャッシュフロー計算書・仕訳帳。
# 数字は Core の帳簿（state.books）から作る。今期の途中も「今期（途中）」として同じ形で見られる。

signal show_rating(index: int)

const Ledger = preload("res://scripts/ui/ledger.gd")
const Rating = preload("res://scripts/core/company_rating.gd")
const Story = preload("res://scripts/story/story.gd")
const PL_ORDER := {"sales": ["soulGain", "mine", "farmGain", "stallSales", "innSales"], "cost": ["monsterUse", "farmFeed", "treasureUse", "stallCost"], "sga": ["upkeep", "salary", "ad", "train", "hire", "research", "repair", "move", "depreciation", "goodwill", "shopOpen", "trip", "tonic", "innOpen", "castle"], "other": ["drops", "shopSales", "fx", "goldFx", "swapFx", "prize", "gift", "rareFind", "dividend", "event", "disposal", "other"]}
const LEADS := {"pl": "この期に、どれだけもうかったか", "bs": "期の終わりに、会社が何を持ち、何を借りているか", "cf": "お金（魔貨）が、どこから入って、どこへ出たか", "journal": "取引を、借方と貸方に分けて書いた記録"}

var period = "now"   # 決算の番号 か "now"

func setup() -> void:
	tab = "pl"
	var n: int = G.state.books.reports.size()
	period = n - 1 if n else "now"

func report():
	if str(period) == "now":
		return Core.interimReport(G.state, G.price_fn())
	var list: Array = G.state.books.reports
	return list[int(period)] if int(period) < list.size() else null

static func num(v) -> String:
	return G.bookNumber(float(v))

static func acc_name(k: String) -> String:
	return Core.bookAccounts[k].name if Core.bookAccounts.has(k) else k

# 月末の報告と同じ、紙の帳簿の見た目（ledger.gd）
func rebuild() -> void:
	super()
	if _content != null:
		panel.add_theme_stylebox_override("panel", Ledger.new())
		Ledger.on_paper(_content)

func before_build() -> void:
	tabs = [["pl", "損益計算書"], ["bs", "貸借対照表"], ["cf", "キャッシュフロー"], ["journal", "仕訳帳"], ["notes", "豆知識"]]
	if tab == "":
		tab = "pl"
	var r = report()
	if r == null:
		period = "now"
		r = report()
	title = "%s（%s〜%sか月目）" % ["今期の途中の数字" if r.get("interim") else "第%s期　決算書" % Core.js_str(r.year), Core.js_str(r.from), Core.js_str(r.to)]

# ===== 簿記の豆知識：読みたい人が ここで開く（自動では出さない） =====
var note_id := ""

func _notes(box: VBoxContainer) -> void:
	var list: Array = Story.notes()
	var open := list.filter(func(n): return n.when.call(G.state))
	hint(box, "ミルカの簿記の豆知識。題を押すと読めます（%d / %d）。経営が進むと増えます。" % [open.size(), list.size()])
	var r := row(box, 6)
	for n in list:
		var can: bool = open.has(n)
		var name: String = Story.sceneTitle(n.id).trim_prefix("簿記：")
		var b := choice(r, name if can else "？？？", note_id == n.id, func(): note_id = n.id; rebuild(), 0, 34)
		b.disabled = not can
		if not can:
			b.tooltip_text = n.hint
	if not open.any(func(n): return n.id == note_id):
		return
	var c := card(box)
	small(c, Story.sceneTitle(note_id).trim_prefix("簿記："), 18, UI.GOLD)
	for l in Story.storyLines(note_id):
		var who: String = Story.CAST[l.who].name if Story.CAST.has(l.get("who", "")) else ""
		text(c, "%s%s" % ["[color=#f3dca0]%s[/color]　" % who if who != "" else "", UI.esc(Story.plain(str(l.text)).replace("\n", ""))], 16, 1060)

func build(box: VBoxContainer) -> void:
	if tab == "notes":
		_notes(box)
		return
	var r: Dictionary = report()
	var top := row(box, 6)
	var reports: Array = G.state.books.reports
	for i in reports.size():
		choice(top, "第%s期" % Core.js_str(reports[i].year), str(period) == str(i), func(): period = i; rebuild(), 0, 34)
	choice(top, "今期（途中）", str(period) == "now", func(): period = "now"; rebuild(), 0, 34)
	var rated = null if r.get("interim") else Rating.rate(r)
	if rated != null:
		btn(top, "格付け %s（発表会をもう一度）" % rated.grade, func(): show_rating.emit(int(period)), 0, 34)
	for it in [["現金", r.cf.close], ["利益", r.pl.net], ["純資産", r.close.equity]]:  # いちばん見たい3つは、年のならびの右に1行で
		var c := hbox(top, 6)
		c.custom_minimum_size = Vector2(0, 34)
		small(c, "　" + it[0], 14, UI.MUTED)
		small(c, num(it[1]), 20, UI.BAD if it[1] < 0 else UI.TEXT)
	var lead := "%s　（単位：魔貨）" % LEADS[tab]
	if not tab in ["pl", "cf"]:
		hint(box, lead)
	match tab:
		"pl", "cf":  # 表の右に、ひとこと
			var two := hbox(box, 16)
			var left := vbox(two, 700, 0)
			var right := vbox(two, 374, 10)
			hint(right, lead, 374)
			_say(right, r, 374)
			if tab == "pl":
				_pl(left, right, r)
			else:
				_cf(left, r)
			return
		"bs": _bs(box, r)
		"journal": _journal(box, r)
	_say(box, r, BODY_W)

func _say(box: Control, r: Dictionary, w: float) -> void:
	var c := card(box, w)
	small(c, "ミルカのひとこと", 15, UI.GOLD)
	text(c, "\n".join(advice(r).map(func(t): return "・" + t)), 15, w - 30)

# ===== 表 =====
var _grid: GridContainer

func _table(box: Control, cols := 2, w := 700.0) -> GridContainer:
	var p := PanelContainer.new()
	var sb := UI.box(Color("#f6ecd2"), UI.LINE, 2, 4)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(w, 0)
	box.add_child(p)
	_grid = GridContainer.new()
	_grid.columns = cols
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 3)
	p.add_child(_grid)
	_grid.draw.connect(_rules.bind(_grid))
	_grid.sort_children.connect(_grid.queue_redraw)
	return _grid

# 帳簿の罫線：1行ごとに細い線、合計の上は濃い線、いちばん下の合計の下は二重線
func _rules(g: GridContainer) -> void:
	for i in range(0, g.get_child_count(), g.columns):
		var c: Control = g.get_child(i)
		var y := c.position.y + c.size.y + 1.5
		var kind: String = c.get_meta("kind", "")
		if kind in ["sum", "total", "grand"]:
			g.draw_line(Vector2(0, c.position.y - 1.5), Vector2(g.size.x, c.position.y - 1.5), Color("#7d6340"), 1)
		if kind == "grand":
			g.draw_line(Vector2(0, y), Vector2(g.size.x, y), Color("#7d6340"), 1)
			g.draw_line(Vector2(0, y + 3), Vector2(g.size.x, y + 3), Color("#7d6340"), 1)
		else:
			g.draw_line(Vector2(0, y), Vector2(g.size.x, y), Color(0.65, 0.55, 0.41, 0.45), 1)

func _cell(s: String, kind := "", right := false, w := 0.0) -> Label:
	var l := Label.new()
	l.text = s
	var size := 15
	var col := Color("#2a1a08")
	if kind == "head":
		col = Color("#6a4a20")
	elif kind == "sum":
		col = Color("#4a3418")
	elif kind == "total":
		size = 16
	elif kind == "grand":
		size = 17
	elif kind == "memo":
		size = 13
		col = Color("#7a6548")
	if right and s.begins_with("▲"):  # マイナスは赤いインク
		col = Ledger.RED
	l.set_meta("kind", kind)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))  # 明るい紙の上の濃い字：影をつけると二重に見える
	if right:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if w > 0:
		l.custom_minimum_size = Vector2(w, 0)
	_grid.add_child(l)
	return l

func _row2(label: String, value, kind := "") -> void:
	_cell(("　" if kind == "" else "") + label, kind, false, 480)
	_cell("" if value == null else num(value), kind, true, 140)

func _rows(lines: Dictionary, keys: Array, sign := 1) -> void:
	for k in keys:
		if lines.get(k):
			_row2(acc_name(k), lines[k] * sign)

func _pl(box: VBoxContainer, side: Control, r: Dictionary) -> void:
	var l: Dictionary = r.pl.lines
	var p: Dictionary = r.pl
	_table(box)
	var pad: StyleBox = _grid.get_parent().get_theme_stylebox("panel")
	pad.content_margin_top = 4
	pad.content_margin_bottom = 6
	_grid.add_theme_constant_override("v_separation", 0)  # いちばん下の「当期純利益」まで1画面に出す
	_row2("Ⅰ　売上高", null, "head")
	_rows(l, PL_ORDER.sales)
	_row2("売上高　合計", p.sales, "sum")
	_row2("Ⅱ　売上原価", null, "head")
	_rows(l, PL_ORDER.cost, -1)
	_row2("売上原価　合計", -p.cost, "sum")
	_row2("売上総利益（あらり）", p.gross, "total")
	_row2("Ⅲ　販売費及び一般管理費", null, "head")
	_rows(l, PL_ORDER.sga, -1)
	_row2("販売費及び一般管理費　合計", -p.sga, "sum")
	_row2("営業利益", p.operating, "total")
	_row2("Ⅳ　営業外・特別の損益（本業以外）", null, "head")
	_rows(l, PL_ORDER.other)
	_row2("営業外・特別の損益　合計", p.other, "sum")
	_row2("当期純利益", p.net, "grand")
	if r.absorb:
		hint(side, "ヴィータの取り込み（ヴェルの魔力に）%s魔貨は、もうけから出したもの（費用ではない）なので、利益のたくわえから 引きます。" % num(r.absorb), 374)

func _bs(box: VBoxContainer, r: Dictionary) -> void:
	var o: Dictionary = r.open
	var c: Dictionary = r.close
	var two := hbox(box, 14)
	var bs_row := func(label: String, k, kind := ""):
		_cell(("　" if kind == "" else "") + label, kind, false, 260)
		_cell(num(o[k]) if k is String else num(k[0]), kind, true, 90)
		_cell(num(c[k]) if k is String else num(k[1]), kind, true, 90)
	var left := vbox(two, 545, 4)
	small(left, "資産の部（持っているもの）", 15, UI.GOLD)
	_table(left, 3, 545)
	_cell("", "head", false, 260)
	_cell("期首", "head", true, 90)
	_cell("期末", "head", true, 90)
	for it in [["現金（魔貨）", "cash"], ["外貨（ゴールド、1ゴールド＝1魔貨）", "gold"], ["ヴィータ（棚卸資産）", "souls"], ["素材", "material"], ["魔物在庫（倉庫・配置）", "monsters"], ["商品（宝箱の中身・街の店の棚）", "chest"], ["建物（ダンジョン・工場）", "buildings"], ["子会社株式（純資産＋のれん）", "subs"]]:
		bs_row.call(it[0], it[1])
	bs_row.call("資産　合計", "assets", "grand")
	var right := vbox(two, 545, 4)
	small(right, "負債・純資産の部（借り・元手・たくわえ）", 15, UI.GOLD)
	_table(right, 3, 545)
	_cell("", "head", false, 260)
	_cell("期首", "head", true, 90)
	_cell("期末", "head", true, 90)
	bs_row.call("借入金（魔界銀行のあと払い）", "debt")
	bs_row.call("負債　合計", "debt", "sum")
	bs_row.call("元手（資本金）", "capital")
	bs_row.call("利益のたくわえ（利益剰余金）", "retained")
	bs_row.call("純資産　合計", "equity", "sum")
	bs_row.call("負債・純資産　合計", [o.debt + o.equity, c.debt + c.equity], "grand")
	hint(box, "ヴィータは在庫（資産）ですが、人間に返す約束の借り（負債）でもあります。ヴェルが魔王になったら、集めたヴィータは 人間に返ります。期末の在庫ぶん %s魔貨は、いつか返すもの。今は約束なので、表の合計には 入れていません（簿外の負債）。" % num(c.souls))
	hint(box, "左（資産）と右（負債＋純資産）の合計は、いつも同じになります（貸借一致）。「棚卸資産」「在庫」「商品」は、売ったり 使ったりするために 持っている物のこと。長く働く魔物は、動物園の動物と同じく「備品」に振り替える 考え方もあります。")

func _cf(box: VBoxContainer, r: Dictionary) -> void:
	var l: Dictionary = r.cf.lines
	var name_of := func(k: String) -> String:
		return "そのほかの入出金" if k == "settle" else "維持費・給料の支払い" if k == "upkeep" else "ヴィータを売った収入" if k == "fx" else acc_name(k)
	var rows := func(sec: String):
		for k in l:
			if Core.bookAccounts.has(k) and Core.bookAccounts[k].cf == sec:
				_row2(name_of.call(k), l[k])
	_table(box)
	_row2("Ⅰ　営業活動によるキャッシュ・フロー", null, "head")
	rows.call("op")
	_row2("営業活動　合計", r.cf.op, "sum")
	_row2("Ⅱ　投資活動によるキャッシュ・フロー", null, "head")
	rows.call("inv")
	_row2("投資活動　合計", r.cf.inv, "sum")
	_row2("Ⅲ　財務活動によるキャッシュ・フロー", null, "head")
	if r.cf.fin:
		_row2("あと払いで借りた（魔界銀行）" if r.cf.fin > 0 else "あと払いを返した（魔界銀行）", r.cf.fin)
	_row2("財務活動　合計", r.cf.fin, "sum")
	_row2("現金の増減", r.cf.change, "total")
	_row2("期首の現金", r.cf.open)
	_row2("期末の現金", r.cf.close, "grand")

static func monster_name(id: String) -> String:
	for m in G.MONSTERS:
		if m.id == id:
			return m.name
	return "魔物"

# 仕訳帳：この期の取引を、借方（左）と貸方（右）にまとめて書く
static func journal_entries(r: Dictionary) -> Array:
	var l: Dictionary = r.pl.lines
	var c: Dictionary = r.cf.lines
	var out: Array = []
	var add := func(debit: String, credit: String, v, note := ""):
		var n := G.js_round(absf(float(v)))
		if n:
			out.append({"debit": debit, "credit": credit, "n": n, "note": note})
	if l.get("soulGain"):
		add.call("ヴィータ（棚卸資産）", "ヴィータの獲得高", l.soulGain, "冒険者から集めたヴィータを、いつもの値段で記帳")
	if l.get("drops"):
		add.call("外貨（ゴールド）", "雑収入", l.drops, "生きて帰った冒険者の落とし物を売った（本業以外のもうけ）")
	if l.get("fees"):
		add.call("現金", "雑収入", l.fees, "有料の回復泉の料金と、おみやげの代金")
	if l.get("stallSales"):
		add.call("現金", "売店の売上", l.stallSales, "ダンジョンの売店で、弱った冒険者に回復薬を売った")
	if l.get("innSales"):
		add.call("外貨（ゴールド）", "宿の売上", l.innSales, "けがをして帰った冒険者が、宿に泊まってゴールドではらった")
	if l.get("stallCost"):
		add.call("回復薬の仕入れ（売上原価）", "現金", l.stallCost, "売れた回復薬の仕入れの代金")
	if l.get("mine"):
		add.call("素材", "素材の産出", l.mine, "工場で掘った素材")
	if l.get("farmGain"):
		add.call("魔物在庫", "育てた魔物", l.farmGain, "飼育場で育った魔物を、いつもの値段で記帳")
	if l.get("farmFeed"):
		add.call("魔物のエサ（売上原価）", "ヴィータ（棚卸資産）", l.farmFeed, "飼育場の魔物が食べたヴィータ")
	if l.get("monsterUse"):
		add.call("魔物消耗費", "魔物在庫", l.monsterUse, "戦って減った魔物（在庫から費用へ）")
	if l.get("treasureUse"):
		add.call("宝の持ち出し（売上原価）", "商品（宝箱の中身）", l.treasureUse, "冒険者が持ち帰った宝（お客さんに渡した商品の原価）")
	if l.get("dividend"):
		add.call("現金", "受取配当金", l.dividend, "子会社が送ってきた、その月のもうけ")
	if l.get("goodwill"):
		add.call("のれん償却", "子会社株式", l.goodwill, "買ったときの のれん（かせぐ力の値段）を、%dか月かけて少しずつ費用にする" % Core.GOODWILL_AMORT)
	if l.get("rareFind"):
		add.call("商品（宝箱の中身）", "掘り出し物（受贈益）", l.rareFind, "宝箱補充係が見つけた冒険者の落とし物を、宝箱に入れた")
	if l.get("upkeep"):
		add.call("維持費・運搬費", "現金・借入金" if r.cf.fin > 0 else "現金", l.upkeep, "ダンジョンの維持費と社員の給料")
	for k in ["ad", "train", "hire", "research", "repair", "move"]:
		if l.get(k):
			add.call(acc_name(k), "素材" if k == "repair" else "現金・素材", l[k])
	if l.get("depreciation"):
		add.call("減価償却費", "建物", l.depreciation, "建物のねうちを毎月少しずつ減らす")
	if c.get("fx"):
		var gain: float = l.get("fx", 0)
		add.call("現金", "ヴィータ（棚卸資産）", c.fx - gain, "ヴィータを売り買いした（いつもの値段の分）")
		if gain:
			add.call("現金" if gain > 0 else "為替差損", "為替差益" if gain > 0 else "ヴィータ（棚卸資産）", gain, "レートがいつもとちがった分")
	if l.get("shopSales"):
		add.call("外貨（ゴールド）", "街の店の売上", l.shopSales, "街の店で回収品がふつうより高く売れた分（棚のねうちは商品から外貨へ）")
	if c.get("goldFx") or l.get("goldFx"):
		var g: float = l.get("goldFx", 0)
		var at_par: float = float(c.get("goldFx", 0)) - g
		if at_par > 0:
			add.call("現金", "外貨（ゴールド）", at_par, "ゴールドを魔貨にかえた（1ゴールド＝1魔貨の分）")
		elif at_par < 0:
			add.call("外貨（ゴールド）", "現金", at_par, "魔貨でゴールドを買った（1ゴールド＝1魔貨の分）")
		if g:
			add.call("現金" if g > 0 else "為替差損", "為替差益" if g > 0 else "現金", g, "両替のレートと手数料の分")
	if l.get("swapFx"):
		add.call("外貨・ヴィータ" if l.swapFx > 0 else "為替差損", "為替差益" if l.swapFx > 0 else "外貨・ヴィータ", l.swapFx, "ヴィータとゴールドをかえたときの、レートと手数料の分")
	var buys: Dictionary = r.get("buys", {})
	var named := 0
	for id in buys:
		named += G.js_round(buys[id])
	var cash := G.js_round(-float(c.get("monsterBuy", 0)))
	for id in buys:
		add.call("魔物在庫（%s）" % monster_name(id), "現金", buys[id], "魔物を仕入れた")
	if cash - named:
		add.call("魔物在庫", "現金", cash - named, "魔物を仕入れた")
	if l.get("monsterDeal"):
		add.call("魔物在庫" if l.monsterDeal > 0 else "魔物の仕入れの差額", "魔物の仕入れの差額" if l.monsterDeal > 0 else "魔物在庫", l.monsterDeal, "相場や魔物管理部のおかげで、いつもの値段より安く（高く）買えた分")
	if c.get("materialBuy"):
		add.call("素材", "現金", c.materialBuy, "素材を買った")
	if r.get("invest"):
		add.call("建物", "素材・現金", r.invest, "建てた・掘った・広げた")
	if l.get("gift"):
		add.call("素材・魔物", "もらい物（受贈益）", l.gift)
	if l.get("event"):
		add.call("持ち物" if l.event > 0 else "できごとの損益", "できごとの損益" if l.event > 0 else "持ち物", l.event)
	if l.get("disposal"):
		add.call("現金・素材" if l.disposal > 0 else "建物の除却損", "建物", l.disposal, "建物をこわした")
	if r.get("absorb"):
		add.call("利益のたくわえ", "ヴィータ（棚卸資産）", r.absorb, "ヴィータを取り込んで、ヴェルの魔力にした")
	if r.cf.fin > 0:
		add.call("現金", "借入金", r.cf.fin, "払いきれない分を魔界銀行に借りた（あと払い）")
	if r.cf.fin < 0:
		add.call("借入金", "現金", r.cf.fin, "魔界銀行に返した")
	return out

func _journal(box: VBoxContainer, r: Dictionary) -> void:
	var list := journal_entries(r)
	_table(box, 4, BODY_W)
	_cell("借方（左）", "head", false, 330)
	_cell("金額", "head", true, 110)
	_cell("貸方（右）", "head", false, 330)
	_cell("金額", "head", true, 110)
	for e in list:
		_cell(e.debit, "", false, 330)
		_cell(_comma(e.n), "", true, 110)
		_cell(e.credit, "", false, 330)
		_cell(_comma(e.n), "", true, 110)
		if e.note != "":
			_cell("　" + e.note, "memo")
			for i in 3:
				_cell("", "memo")
	if not list.size():
		_cell("この期の取引は まだありません。")
		for i in 3:
			_cell("")
	hint(box, "簿記では、ひとつの取引を左（借方：増えた物・使った費用）と右（貸方：減った 物・もうけ・借り）の両方に、同じ金額で書きます。")

static func _comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

# ミルカのひとこと：数字の読み方
static func advice(r: Dictionary) -> Array:
	var p: Dictionary = r.pl
	var c: Dictionary = r.close
	var margin: int = G.js_round(p.net / p.sales * 100) if p.sales else 0
	var own: int = G.js_round(c.equity / c.assets * 100) if c.assets > 0 else 0
	var tips: Array = []
	if p.net >= 0:
		tips.append("黒字です！ 売上のうち%d%%が もうけになりました。" % margin if p.operating > 0 and margin <= 100 else "黒字です！ 本業のほかのお金（落とし物など）に助けられました。")
	else:
		var worst := "upkeep"
		var low := 0.0
		for k in p.lines:
			if p.lines[k] < low:
				low = p.lines[k]
				worst = k
		tips.append("赤字です。費用（とくに%s）を見直そう。" % acc_name(worst))
	tips.append("持ち物のうち、自分のもの（純資産）は%d%%。%s" % [own, "借りが少なく、じょうぶな会社です。" if own >= 70 else "あと払いが多めです。早めに返そう。"])
	if r.cf.change < p.net:
		tips.append("もうけほどお金は 増えていません。ヴィータを売ると お金になります。")
	# 簿記のひとこと（台本の bokiTips から、月ごとに1つ）
	var memo: Array = Story.storyLines("bokiTips")
	if memo.size():
		var line: Dictionary = memo[int(G.state.get("turn", 1)) % memo.size()]
		tips.append("[color=#f3dca0]ミルカの簿記メモ：[/color]%s" % UI.esc(Story.plain(str(line.text)).replace("\n", "")))
	return tips
