extends SceneTree
# 店の詳細が、どのタブもスクロールなしで1画面におさまるか（いちばん情報が多い月で）。本物の画面で文字の高さをはかる。セーブは MemoryStorage。
#   xvfb-run godot --path godot --resolution 1280x720 --script res://tests/detail_fit.gd [-- <写真のフォルダ>]
const G = preload("res://scripts/core/game_core.gd")
const Core = preload("res://scripts/core/company_core.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Story = preload("res://scripts/story/story.gd")

var out := ""
var bad := 0

# 見えている文字の数（絵の記号・色の記号はのぞく）
func letters(n: Node) -> int:
	var c := 0
	if n is RichTextLabel:
		c = n.get_parsed_text().replace("\n", "").replace("　", "").length()
	elif n is Label or n is Button:
		c = String(n.text).replace("\n", "").length()
	for k in n.get_children():
		c += letters(k)
	return c

func fits(game, when: String) -> void:
	for t in game.DETAIL_TABS if not OS.get_cmdline_user_args().has("report") else []:
		game._set_detail_tab(t[0])
		for i in 4:
			await process_frame
		var c: Control = game.detail_scroll.get_child(0)
		var ok: bool = c.size.y <= game.detail_scroll.size.y and c.size.x <= game.DETAIL_W + 2
		print("%s %s：%s %d×%d　%d字" % ["ok" if ok else "はみ出し", when, t[1], c.size.x, c.size.y, letters(c)])
		bad += 0 if ok else 1
		if out != "":
			root.get_texture().get_image().save_png("%s/fit_%s_%s.png" % [out, when, t[0]])

func report_fits(game, when: String, shot: String) -> void:
	game.refresh(false)
	for i in 30:
		for c in game.get_children():
			if c is Control and c != game.modal and c.get_index() > game.modal.get_index() and c.size.x > 1000:
				c.hide()  # 決算発表会が上に重なる月も、月の結果を見る
		await process_frame
	var rc: Control = game.modal_scroll.get_child(0)
	var fit: bool = rc.size.y <= game.modal_scroll.size.y
	var small := 99
	if not fit:
		print("　".join(rc.get_children().map(func(c): return "%s %d" % [c.get_class().left(8), c.size.y])))
	for t in rc.find_children("*", "RichTextLabel", true, false):
		small = mini(small, t.get_theme_font_size("normal_font_size"))
	print("%s 月の結果 %s：高さ%d／%d　いちばん小さい字%d" % ["ok" if fit else "はみ出し", when, rc.size.y, game.modal_scroll.size.y, small])
	bad += 0 if fit else 1
	if out != "":
		root.get_texture().get_image().save_png("%s/fit_%s.png" % [out, shot])

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else ""
	G.storage = Storage.MemoryStorage.new()
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.screen.leave()
	app.screen.leave()
	await create_timer(0.8).timeout
	G.giveFirstStore = false
	app._on_slot(1)
	var game = app.screen
	while not game.map.map_ready:
		await process_frame
	var s: Dictionary = G.state
	s.introSeen = true
	for t in Story.talks():
		s.talksSeen.append(t.id)
	for k in s.unlocks:
		s.unlocks[k] = 1
	s.maka = 9000
	s.material = 900
	var city: Dictionary = s.map.cities[0]
	for r in range(60, 200, 10):
		for a in 16:
			var p := Vector2(city.x, city.y) + Vector2.from_angle(a * TAU / 16) * r
			if s.dungeons.is_empty() and G.isLand({"x": p.x, "y": p.y}) and G.cityAccess(p.x, p.y) != null:
				game._on_guide()
				game._arm_build()
				game._on_build_point(p)
	var d: Dictionary = s.dungeons[0]
	d.garrison = {"slime:lv1": 5}
	d.chest.coins = 20
	s.selected = {"type": "dungeon", "id": d.id}
	game.refresh(false)
	await fits(game, "公開前")
	s.townShop = {"built": true, "stock": 23, "lastSold": 12}
	d.opened = true
	d.dropPolicy = "shop"
	s.turn = 12
	s.named.plan = {"id": "pico", "dungeonId": d.id, "month": 12}
	s.copycats = []
	d.threat = 95.0
	d.integrity = 1
	d.rooms[d.rooms.find("path")] = "stall"
	d.stallPrice = "rip"
	if not s.talksSeen.has("inn"):
		s.talksSeen.append("inn")
	d.inn = {"built": true, "price": "rip", "spa": true, "herb": false}
	d.reviews = []
	for k in 8:
		d.reviews.append({"month": 12, "level": 8, "stars": 1 + k % 5, "text": "宝箱の中身がよくて、魔物との戦いも どきどきした。帰り道が少し 長くてつかれたけれど、また来たい。"})
	Core.addReviews(d, [5.0, 4.2, 2.6])
	d.last = {"visitors": 18, "souls": 9, "escaped": 9, "satisfied": 2, "pinch": 3, "stressed": 2, "bored": 2, "profit": -12, "margin": 0, "satisfaction": 23, "vita": 9, "vitaHurt": 5, "vitaKill": 4, "revenue": 2, "drops": 12, "cost": 28, "upkeep": 6, "monsterLoss": 6, "treasureTaken": 1,
		"reason": " / ".join(["満足度23（ストレスが多い）", "倒しすぎて人間が警戒し、お守りでヴィータを守った（とれる量が8%減った）", "入口の近くで いきなり 襲われた1人が 逃げ出した（ヴィータはとれず、口コミが悪い。強い魔物は奥に置こう）", "倒れた2人は、仲間が連れ帰った（上乗せは とれない）", "ピンチで逃げた4人が、あわてて装備やお金を落としていった", "せまい・くらい道でストレスがたまり、とちゅうで帰る人が多かった"])}
	game.last_numbers = true
	game.refresh(false)
	await fits(game, "くわしい数字")
	game.last_numbers = false
	d.name = "あいうえおかきくけこさしすせそたちつてとなにぬね"
	game.refresh(false)
	await fits(game, "情報の多い月")
	s.townShop = Core.emptyTownShop()
	d.dropPolicy = "sell"
	game.refresh(false)
	await fits(game, "街の店の前")
	if out != "":  # 名前を変えているところの写真
		d.name = "はじまりの洞くつ"
		game.renaming = str(d.id)
		game.detail_tab = "last"
		game.refresh(false)
		await fits(game, "名前を変える")
	# 下のボタン（12こ全部）が、枠の高さ98におさまるか
	s.selected = null
	for id in game.commands:
		var h: float = game.commands[id].get_combined_minimum_size().y
		if h > 98.0:
			bad += 1
			print("はみ出し 下のボタン %s %.1f" % [id, h])
	# 月の結果：ひとこと・わけ2枚・今月の判断が出ても、スクロールなしでおさまるか
	d.name = "はじまりの洞くつ"
	d.integrity = 100
	d.garrison = {"slime:lv1": 8}
	s.monthReport = []
	var busy := {}
	var busy_d := {}
	for k in 4:
		game._on_month()
		if game.report_wait:
			game.skip_tour()
		if G.pendingStoryEvent() != null:
			G.resolveStoryEvent(0)
			continue
		if s.settlement != null:
			s.reportOpen = true
			game.report_anim_month = int(s.settlement.month)
			game.refresh(false)
			await report_fits(game, "%dか月目" % int(s.settlement.month), "report_%d" % k)
			# ダンジョンが多い月・知らせがそろった月（いちばん こむとき）
			if int(s.monthReport[0].visitors) > 0:
				busy = s.monthReport[0].duplicate(true)
				busy_d = d.duplicate(true)
			if k == 3:
				# 2つの直しが、べつべつの数に効いた月（いちばん長い）
				busy.merge({"reachWas": 28, "reachNow": 53, "change": {"was": {"reach": 28, "vita": 1.0, "down": 24, "score": 40}, "now": {"reach": 53, "vita": 1.9, "down": 44, "score": 20}, "diff": [
					{"id": "down", "good": false, "size": 4.0, "what": "帰りに消えるあかりを3つ足した", "cells": [5]}, {"id": "score", "good": false, "size": 3.0, "what": "記念撮影スポットを手前へ動かした", "cells": [9]}]}}, true)
				busy_d.last = busy.duplicate(true)
				d.lastWalk = busy_d.lastWalk
				d.last = busy_d.last
				s.monthReport[0] = busy.duplicate(true)
				s.monthReport[0].name = "とても長い名前の魔王さまのダンジョン第百二十三号"
				d.patronNews = ["常連のレオン（Lv4）が、ボスの部屋で 倒れてしまった"]
				s.townNews = ["はじまりの村が、にぎわう町に 育ちました。来る冒険者が ふえます"]
				d.name = "とても長い名前の魔王さまのダンジョン第百二十三号"
				for n in [1, 2, 3, 5, 7]:
					while s.dungeons.size() < n:
						var dd: Dictionary = d.duplicate(true)
						dd.id = "fit-%d" % s.dungeons.size()
						s.dungeons.append(dd)
						var rr: Dictionary = busy.duplicate(true)
						rr.name = d.name
						rr.reason = ""  # 名前のある冒険者は、ひと月に1人だけ
						s.monthReport.append(rr)
					await report_fits(game, "ダンジョン%dつ・知らせ全部" % n, "report_many%d" % n)
				s.dungeons.resize(1)
				s.monthReport.resize(1)
			G.finishSettlement()
			game.refresh(false)
	print("詳細の高さ：%s" % ("すべて1画面におさまる" if bad == 0 else "%dこ はみ出す" % bad))
	quit(1 if bad else 0)
