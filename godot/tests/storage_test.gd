extends SceneTree
# セーブ（company_storage.gd と game_core.gd のセーブ枠）のたしかめ。JS の company-core.test.cjs・audit.test.cjs のセーブのテストと同じことを Godot で。
# 使い方：godot --headless --path godot --script res://tests/storage_test.gd

const G = preload("res://scripts/core/game_core.gd")
const WG = preload("res://scripts/core/world_gen.gd")
const Storage = preload("res://scripts/core/company_storage.gd")
const Core = preload("res://scripts/core/company_core.gd")

var failures := 0
var passed := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
		printerr("ちがう：" + what)

func _init() -> void:
	var v := func(s): return G.validCompany(s)
	G.state = G.initialState(11)
	G.prepareCompany()
	check(G.validCompany(G.state), "新しいゲームは正しい状態")
	# inspect：なし・こわれた・古い・正しい
	check(Storage.inspect(null, v) == "empty", "なし")
	check(Storage.inspect(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]), v) == "broken", "でたらめなバイト列はこわれている")
	check(Storage.inspect(var_to_bytes("text"), v) == "broken", "辞書でない")
	check(Storage.inspect(var_to_bytes({"version": 25, "state": {}}), v) == "old", "古い形式")
	check(Storage.inspect(var_to_bytes({"version": Storage.VERSION, "state": {}}), v) == "broken", "今の形式でも中身がおかしい")
	check(Storage.inspect(Storage.encode(Storage.snapshot(G.state)), v) == "ok", "正しいセーブ")

	# 保存しない項目
	G.state.reportOpen = true
	G.state.selected = "dungeon-1"
	G.state.build.armed = true
	var snap := Storage.snapshot(G.state)
	check(not snap.has("reportOpen") and not snap.has("vitaValue") and snap.selected == null and snap.build.armed == false, "画面の開閉や作り直せる値は保存しない")
	check(G.state.build.armed == true, "snapshot は元の状態を変えない")
	G.state.build.armed = false

	# 保存：同じなら false、古いセーブは一度だけ -old に、月がかわると -backup に、手動はいつも -backup
	var store := Storage.MemoryStorage.new()
	var old_raw := var_to_bytes({"version": 25, "state": {"turn": 1}})
	store.set_item("k", old_raw)
	check(Storage.save(store, "k", G.state, v, false) == true, "保存できる")
	check(store.get_item("k-old") == old_raw, "古いセーブを -old に残す")
	check(store.get_item("k-backup") == null, "古いセーブはバックアップにしない")
	check(Storage.save(store, "k", G.state, v, false) == false, "同じなら保存しない")
	G.state.maka += 1
	check(Storage.save(store, "k", G.state, v, false) == true and store.get_item("k-backup") == null, "同じ月の自動保存はバックアップを作らない")
	var first = store.get_item("k")
	G.state.turn = 2
	check(Storage.save(store, "k", G.state, v, false) == true and store.get_item("k-backup") == first, "月が変わると前のセーブをバックアップ")
	store.set_item("k", var_to_bytes({"version": 24, "state": {}}))
	Storage.save(store, "k", G.state, v, false)
	check(store.get_item("k-old") == old_raw, "-old は一度だけ（上書きしない）")
	var before = store.get_item("k")
	G.state.maka += 1
	Storage.save(store, "k", G.state, v, true)
	check(store.get_item("k-backup") == before, "手動保存はいつもバックアップ")
	var bad: Dictionary = G.state.duplicate(true)
	bad.maka = -5
	var keep = store.get_item("k")
	check(Storage.save(store, "k", bad, v, false) == null and store.get_item("k") == keep, "正しくない状態は保存しない（前のセーブはそのまま）")
	var loaded = Storage.load(store, "k", v)
	check(loaded != null and loaded.maka == G.state.maka and loaded.turn == 2, "読み込める")
	check(Storage.load(store, "nothing", v) == null, "ないものは null")

	# セーブ枠：えらぶ → 新しいゲームを保存 → もう一度えらぶと読み込み → 消す
	G.storage = Storage.MemoryStorage.new()
	G.saveReady = false
	G.persistCompany()
	check(G.storage.items.is_empty(), "枠を選ぶまで保存しない")
	check(G.chooseSlot(4) == false, "ない枠は選べない")
	check(G.chooseSlot(2, 4242) == "new" and G.state.seed == 4242, "空の枠は新しいゲーム")
	check(G.storage.items.has(G.SAVE_KEY + "-slot2"), "枠2のキー")
	check(G.savedStatus(false, 2) == "ok" and G.savedStatus(false, 1) == "empty", "枠ごとの状態")
	G.state.maka = 777
	G.state.reportOpen = true
	G.persistCompany(true)
	check(G.storage.items.has(G.SAVE_KEY + "-slot2-manual") and G.state.log[0] == "手動セーブしました。", "手動セーブ")
	G.state.maka = 1
	check(G.loadCompany(true) and G.state.maka == 777 and G.state.reportOpen == false and G.state.has("vitaValue"), "手動セーブを読み込むと画面の値を作り直す")
	var sum := G.slotSummary(2)
	check(sum.status == "ok" and sum.turn == 1 and sum.stores == 0 and sum.rank == "とある魔族", "枠の見出し")
	check(G.chooseSlot(2) == "loaded" and G.state.seed == 4242, "セーブのある枠は読み込む")
	G.storage.set_item(G.slotKey(3), var_to_bytes({"version": 20, "state": {}}))
	check(G.slotSummary(3).status == "old", "古い枠")
	G.deleteSlot(2)
	check(G.savedStatus(false, 2) == "empty" and G.savedStatus(true, 2) == "empty", "枠を消す")

	# ファイルに書いて読みもどす（user:// の下の、テスト用のフォルダー）
	var files := Storage.FileStorage.new("user://storage_test")
	G.state = G.initialState(90210)
	G.prepareCompany()
	Storage.save(files, "t", G.state, v, false)
	var back = Storage.load(files, "t", v)
	check(back != null and var_to_str(back) == var_to_str(Storage.snapshot(G.state)), "ファイルに書いて読みもどしても同じ")
	files.remove_item("t")
	check(files.get_item("t") == null, "ファイルを消せる")
	DirAccess.remove_absolute("user://storage_test")

	# ネームド冒険者の記録：正しい形だけを受けつける
	G.state = G.initialState(11)
	G.prepareCompany()
	check(G.state.named == {"met": {}, "plan": null, "last": null}, "新しいゲームのネームド冒険者の記録は からっぽ")
	G.state.named.met["pico"] = {"visits": 1, "friend": 1, "gone": false}
	check(G.validCompany(G.state), "会った記録は正しい")
	G.state.named.met["nobody"] = {"visits": 1, "friend": 1, "gone": false}
	check(not G.validCompany(G.state), "いないネームド冒険者はだめ")
	G.state.named.met.erase("nobody")
	G.state.named.met["pico"].friend = 9
	check(not G.validCompany(G.state), "なかよし度が大きすぎるのはだめ")
	G.state.named.met["pico"].friend = 1
	G.state.named.plan = {"id": "pico", "dungeonId": "dungeon-1", "month": G.state.turn + 1}
	check(not G.validCompany(G.state), "ちがう月の予定はだめ")
	G.state.named.plan = null
	G.state.erase("named")
	check(not G.validCompany(G.state), "ネームド冒険者の記録がないとだめ")
	G.state = G.initialState(11)
	G.prepareCompany()
	# あとつぎ（version 38から形は同じ）：あとつぎの記録も正しい
	G.state.named.met["miko"] = {"visits": 1, "friend": 0, "gone": false}
	check(G.validCompany(G.state), "あとつぎの記録は正しい")
	# お忍びで街へ行った月（version 38から）：新しいゲームは 0。先の月・ないときはこわれたセーブ
	check(G.state.incognitoMonth == 0, "新しいゲームのお忍びの月は 0")
	G.state.incognitoMonth = G.state.turn + 1
	check(not G.validCompany(G.state), "先の月のお忍びはだめ")
	G.state.erase("incognitoMonth")
	check(not G.validCompany(G.state), "お忍びの月がないとだめ")
	G.state.incognitoMonth = G.state.turn
	check(G.validCompany(G.state), "今月のお忍びは正しい")
	# 街の店（version 39）：新しいゲームは開いていない。開く前の棚・ないとき・開いていないのに「街の店で売る」はこわれたセーブ
	check(G.state.townShop == {"built": false, "stock": 0, "lastSold": 0}, "新しいゲームの街の店は開いていない")
	G.state.townShop.stock = 5
	check(not G.validCompany(G.state), "開く前の棚に品物があるのはだめ")
	G.state.townShop.built = true
	check(G.validCompany(G.state), "開いた店の棚は正しい")
	G.state.townShop.stock = -1
	check(not G.validCompany(G.state), "棚がマイナスはだめ")
	# ゴールド（version 40）：新しいゲームは0。マイナス・小数・ないときはこわれたセーブ
	G.state.townShop = {"built": false, "stock": 0, "lastSold": 0}
	check(G.state.gold == 0 and G.validCompany(G.state), "新しいゲームのゴールドは0")
	G.state.gold = -1
	check(not G.validCompany(G.state), "ゴールドがマイナスはだめ")
	G.state.gold = 1.5
	check(not G.validCompany(G.state), "ゴールドが小数はだめ")
	G.state.erase("gold")
	check(not G.validCompany(G.state), "ゴールドがないとだめ")
	G.state.gold = 0
	G.state.erase("townShop")
	check(not G.validCompany(G.state), "街の店の記録がないとだめ")
	G.state.townShop = {"built": false, "stock": 0, "lastSold": 0}
	# ヴィータ（version 41）：新しいゲームは0。マイナス・小数・ないときはこわれたセーブ。魂の在庫（soulLots）はもうない
	check(G.state.vita == 0 and not G.state.has("soulLots") and G.validCompany(G.state), "新しいゲームのヴィータは0")
	G.state.vita = -1
	check(not G.validCompany(G.state), "ヴィータがマイナスはだめ")
	G.state.vita = 2.5
	check(not G.validCompany(G.state), "ヴィータが小数はだめ")
	G.state.erase("vita")
	check(not G.validCompany(G.state), "ヴィータがないとだめ")
	G.state.vita = 0
	# version 40 → 41 の読みかえ：魂を決まった量のヴィータに（ふつう10・銀30・金120・虹1000）、魔力は10倍
	var old_s: Dictionary = Storage.snapshot(G.state)
	old_s.erase("vita")
	old_s.soulLots = [{"id": "normal", "quality": "普通", "count": 3}, {"id": "silver", "quality": "銀", "count": 2}, {"id": "gold", "quality": "金", "count": 1}, {"id": "rainbow", "quality": "虹", "count": 1}]
	old_s.lord.power = 25
	var old_bytes := var_to_bytes({"version": 40, "state": old_s})
	check(Storage.inspect(old_bytes, v) == "ok", "version 40 のセーブは読みかえて読める")
	var moved = Storage.decode(old_bytes, v)
	check(moved != null and moved.state.vita == 3 * 10 + 2 * 30 + 120 + 1000 and moved.state.lord.power == 250 and not moved.state.has("soulLots"), "魂はヴィータに、魔力は10倍に読みかえる")
	var broken_s: Dictionary = old_s.duplicate(true)
	broken_s.soulLots = [{"id": "purple", "count": 1}]
	check(Storage.inspect(var_to_bytes({"version": 40, "state": broken_s}), v) == "old", "知らない魂のある version 40 は読みかえない（古い形式）")
	check(old_s.has("soulLots") and old_s.lord.power == 25, "読みかえは元のセーブを変えない")

	# version 41 → 42：社員に「えらんだ道」と「物語を見た月」がふえる
	var s41: Dictionary = G.initialState(11)
	for p in s41.people:
		p.erase("path")
		p.erase("storyTurn")
	check(Storage.inspect(var_to_bytes({"version": 41, "state": s41}), v) == "ok" and Storage.decode(var_to_bytes({"version": 41, "state": s41}), v).state.people[0].path == "", "version 41 のセーブは、まだ道を選んでいない社員として読める")
	check(not v.call(s41), "道の項目がない社員は、今の形式ではだめ")
	var s42: Dictionary = G.initialState(11)
	check(v.call(s42), "新しいゲームの社員は正しい")
	s42.people[0].path = "guard"
	check(v.call(s42), "ポヨンの「守りのボス」は正しい")
	s42.people[0].path = "wind"
	check(not v.call(s42), "その種族にない道はだめ")
	s42.people[0].path = ""
	s42.people[0].storyTurn = -1
	check(not v.call(s42), "物語を見た月がマイナスはだめ")

	# 評価の口コミ：直近50人の★（1〜5）で、評価はその平均
	G.state = G.initialState(11)
	var chest := Core.emptyChest()
	chest.coins = 3
	var d := G.newDungeon({"id": "dungeon-1", "name": "t", "x": G.state.map.cities[0].x, "y": G.state.map.cities[0].y, "terrain": "plains", "size": 1, "kind": "cave", "ruinId": null, "investedMaterials": 0, "rooms": Core.emptyRooms(), "chest": chest})
	G.state.dungeons = [d]
	G.prepareCompany()
	check(d.scores == [] and d.rating == Core.REVIEW_START, "新しいダンジョンは口コミなし・初めの評価")
	check(G.validCompany(G.state), "口コミなしの店は正しい")
	# 落とし物の扱い（version 35）：新しい店は「売る」。知らない値・ないときはこわれたセーブ
	check(d.dropPolicy == "sell", "新しい店の落とし物は「売る」")
	d.dropPolicy = "toss"
	check(not G.validCompany(G.state), "落とし物の扱いが知らない値ならだめ")
	d.erase("dropPolicy")
	check(not G.validCompany(G.state), "落とし物の扱いがないとだめ")
	d.dropPolicy = "return"
	check(G.validCompany(G.state), "街に返す は正しい")
	d.dropPolicy = "shop"
	check(not G.validCompany(G.state), "街の店を開いていないのに「街の店で売る」はだめ")
	G.state.townShop.built = true
	check(G.validCompany(G.state), "街の店を開いていれば「街の店で売る」は正しい")
	G.state.townShop.built = false
	d.dropPolicy = "sell"
	# 版43：店ごとに、うわさ（rumors）がふえる
	check(d.rumors == {} and G.validCompany(G.state), "新しい店は、うわさがない")
	d.rumors = {"60": ["trap", 40]}
	check(G.validCompany(G.state), "うわさのある店も正しい")
	# かんたんなしかけ4つ：置いた店・よびがねのうわさも、いまの形のまま保存できる（版は上げない）
	var plain_rooms: Array = d.rooms.duplicate()
	var plain_rumors: Dictionary = d.rumors
	var free: Array = range(2500).filter(func(i): return d.rooms[i] == "" and i % 50 in range(2, 9) and i / 50 in range(2, 9) and not d.rocks.has(i))
	for k in 7:
		d.rooms[free[k]] = ["scare", "bell", "fadelight", "gate_r", "gate_l", "gate_u", "gate_d"][k]
	d.rumors = {str(free[1]): ["bell", 40]}
	var kept = Storage.decode(var_to_bytes({"version": Storage.VERSION, "state": G.state}), G.validCompany)
	check(kept != null and kept.state.dungeons[0].rooms == d.rooms and kept.state.dungeons[0].rumors == d.rumors, "しかけを置いた店は、保存して読んでも同じ")
	d.rooms = plain_rooms
	d.rumors = plain_rumors
	check(Storage.decode(var_to_bytes({"version": 43, "state": G.state}), G.validCompany).state.dungeons[0].rumors == {"60": ["trap", 40]}, "うわさは、保存して読んでも同じ")
	d.rumors = {"60": ["trap", 400]}
	check(not G.validCompany(G.state), "おかしな うわさの店はだめ")
	d.erase("rumors")
	check(not G.validCompany(G.state), "うわさの項目がない店は、今の形式ではだめ")
	var moved43 = Storage.decode(var_to_bytes({"version": 42, "state": G.state}), G.validCompany)
	check(moved43 != null and moved43.state.dungeons[0].rumors == {} and not d.has("rumors"), "version 42 のセーブは、うわさのない店として読める")
	d.rumors = {}
	# 版48：店ごとに、育つ常連（patrons・patronMap・patronNews）がふえる
	check(d.patrons == [] and d.patronMap == {} and d.patronNews == [], "新しい店は、常連がいない")
	d.patrons = [{"name": "ジャック", "type": "fighter", "job": "warrior", "trait": "brave", "level": 8, "visits": 6, "deep": 1, "tired": 2, "cold": 1}]
	d.patronMap = {"60": "lair"}
	d.patronNews = ["常連のジャックがLv8になった"]
	check(G.validCompany(G.state), "常連のいる店も正しい")
	check(Storage.decode(var_to_bytes({"version": 48, "state": G.state}), G.validCompany).state.dungeons[0].patrons == d.patrons, "常連は、保存して読んでも同じ")
	for wrong in [["level", 0], ["name", "だれか"], ["type", "x"], ["cold", 2], ["deep", 4], ["visits", 1.5]]:
		var was = d.patrons[0][wrong[0]]
		d.patrons[0][wrong[0]] = wrong[1]
		check(not G.validCompany(G.state), "おかしな常連はだめ（%s）" % wrong[0])
		d.patrons[0][wrong[0]] = was
	d.patronMap = {"60": "path"}
	check(not G.validCompany(G.state), "おかしな 見なれた作りはだめ")
	for k in ["patrons", "patronMap", "patronNews"]:
		d.erase(k)
	check(not G.validCompany(G.state), "常連の項目がない店は、今の形式ではだめ")
	var moved48 = Storage.decode(var_to_bytes({"version": 47, "state": G.state}), G.validCompany)
	check(moved48 != null and moved48.state.dungeons[0].patrons == [], "version 47 のセーブは、常連のいない店として読める")
	d.patrons = []
	d.patronMap = {}
	d.patronNews = []
	# 版44：店ごとに、売店の店番（clerkId）と回復薬のねだん（stallPrice）がふえる
	check(d.clerkId == null and d.stallPrice == "normal" and G.validCompany(G.state), "新しい店は、店番がいない")
	# 小ばなしがふえても、会話をぜんぶ見たセーブは正しい
	var few: Array = G.state.talksSeen
	G.state.talksSeen = preload("res://scripts/story/story.gd").talks().map(func(t): return t.id)
	check(G.state.talksSeen.size() > 85 and G.validCompany(G.state), "会話をぜんぶ見たセーブも読める（%d）" % G.state.talksSeen.size())
	G.state.talksSeen = few
	# 版60：称号が10に。前の称号は、同じ名前の称号になる
	for pair in [[0, "とある魔族"], [1, "ダンジョンの主"], [2, "魔物の首領"], [3, "魔将"], [4, "魔王候補"], [5, "魔王"]]:
		var s60: Dictionary = G.state.duplicate(true)
		s60.lord.rank = pair[0]
		s60.lord.celebrated = pair[0]
		var moved60 = Storage.decode(var_to_bytes({"version": 59, "state": s60}), G.validCompany)
		check(moved60 != null and Core.ranks[moved60.state.lord.rank].name == pair[1] and moved60.state.lord.celebrated == moved60.state.lord.rank, "version 59 の称号%d → %s" % pair)
	# 版59：社員の who（人物表）と、hired.taken
	var s59: Dictionary = G.state.duplicate(true)
	check(s59.people[0].who == "poyon" and G.validCompany(s59), "最初の社員に who がある")
	for bad59 in ["", "nobody", "zerii", 3]:
		s59.people[0].who = bad59
		check(G.validCompany(s59) == (str(bad59) in ["", "zerii"]), "who＝%s" % str(bad59))
	s59.people[0].who = "poyon"
	var twin := Core.makePerson(s59, {"name": "ポヨン", "race": "大スライム"})
	s59.people.append(twin)
	check(not G.validCompany(s59), "同じ人が2人いるセーブはだめ")
	twin.name = "モチ"
	twin.who = ""
	s59.hired = {"turn": s59.turn, "taken": ["kiki"], "posted": 0}
	check(G.validCompany(s59), "今月 雇った人の記録")
	s59.hired.taken = [1]
	check(not G.validCompany(s59), "番号の記録は、もう使わない")
	for p59 in s59.people:
		p59.erase("who")
	var moved59 = Storage.decode(var_to_bytes({"version": 58, "state": s59}), G.validCompany)
	check(moved59 != null and moved59.state.people[0].who == "poyon" and moved59.state.people[1].who == "" and moved59.state.hired.taken == [], "version 58 のセーブは、種族の1人目を人物表の人にして読める")
	# 版58：社員の探索（trip・tripLast・finds）と、町のにぎわい（towns・townNews）
	var s58: Dictionary = G.state
	check(s58.trip == null and s58.tripLast == null and s58.finds == [] and s58.towns == {} and s58.townNews == [], "新しい会社は、探索も町の点もない")
	var free58 := Core.makePerson(s58, {"name": "たび", "race": "ゴブリン", "likes": "boss"})
	s58.people.append(free58)
	var trip58 := {"place": "ruin", "who": [free58.id], "left": 2, "start": s58.turn, "back": {free58.id: ["", "general"]}}
	s58.trip = trip58
	s58.tripLast = {"turn": s58.turn, "place": "rock", "grade": "good", "who": [free58.id], "text": "帰ってきた"}
	s58.finds = ["vein"]
	s58.towns = {"city-1": 12}
	s58.townNews = ["町が育った"]
	var back58 = Storage.decode(var_to_bytes({"version": Storage.VERSION, "state": s58}), G.validCompany)
	check(back58 != null and back58.state.trip == trip58 and back58.state.towns == {"city-1": 12}, "探索と町を保存できる")
	for ng in [["trip", {}], ["trip", {"place": "moon", "who": [free58.id], "left": 1, "start": 1, "back": {free58.id: null}}], ["trip", {"place": "rock", "who": ["person-999"], "left": 1, "start": 1, "back": {"person-999": null}}], ["trip", {"place": "rock", "who": [free58.id], "left": 3, "start": 1, "back": {free58.id: null}}], ["trip", {"place": "rock", "who": [free58.id], "left": 1, "start": 1, "back": {free58.id: ["", "boss"]}}],
			["finds", ["gold"]], ["finds", ["vein", "vein"]], ["towns", {"town": 3}], ["towns", {"city-1": 0}], ["towns", {"city-1": 1.5}], ["townNews", ["<b>"]], ["tripLast", {}]]:
		var keep58 = s58[ng[0]]
		s58[ng[0]] = ng[1]
		check(not G.validCompany(s58), "おかしな %s はだめ（%s）" % ng)
		s58[ng[0]] = keep58
	s58.people.erase(free58)
	check(not G.validCompany(s58), "いない社員の探索はだめ")
	for k58 in ["trip", "tripLast", "finds", "towns", "townNews"]:
		s58.erase(k58)
	var moved58 = Storage.decode(var_to_bytes({"version": 57, "state": s58}), G.validCompany)
	check(moved58 != null and moved58.state.trip == null and moved58.state.finds == [] and moved58.state.towns == {}, "version 57 のセーブは、探索も町の点もない会社として読める")
	s58.merge({"trip": null, "tripLast": null, "finds": [], "towns": {}, "townNews": []}, true)
	# 版57：強壮薬（tonic）と、宿の薬湯（inn.herb）がふえる
	check(G.state.dungeons.all(func(q): return q.tonic == "" and not q.inn.herb), "新しい店は、強壮薬も薬湯もない")
	var q57: Dictionary = G.state.dungeons[0]
	for tv in ["on", "tired"]:
		q57.tonic = tv
		var back57 = Storage.decode(var_to_bytes({"version": Storage.VERSION, "state": G.state}), G.validCompany)
		check(back57 != null and back57.state.dungeons[0].tonic == tv, "強壮薬のようす（%s）を保存できる" % tv)
	for tv in ["strong", null, 1]:
		q57.tonic = tv
		check(not G.validCompany(G.state), "おかしな強壮薬はだめ（%s）" % [tv])
	for q in G.state.dungeons:
		q.erase("tonic")
		q.inn.erase("herb")
	var moved57 = Storage.decode(var_to_bytes({"version": 56, "state": G.state}), G.validCompany)
	check(moved57 != null and moved57.state.dungeons.all(func(q): return q.tonic == "" and q.inn.herb == false), "version 56 のセーブは、強壮薬も薬湯もないとして読める")
	for q in G.state.dungeons:
		q.tonic = ""
		q.inn.herb = false
	# 版56：魔導薬局の一覧（pharmacies）と、宿の温泉（inn.spa）がふえる
	check(G.state.pharmacies == [] and G.validCompany(G.state), "新しい会社は、魔導薬局がない")
	var pharm := {"id": "pharmacy-901", "investedMaterials": 30, "name": "魔導薬局", "x": 100, "y": 100, "terrain": "forest"}
	G.state.pharmacies = [pharm]
	var back56 = Storage.decode(var_to_bytes({"version": Storage.VERSION, "state": G.state}), G.validCompany)
	check(back56 != null and back56.state.pharmacies == [pharm], "魔導薬局を保存できる")
	G.state.pharmacies = [pharm, pharm.duplicate()]
	check(not G.validCompany(G.state), "薬局が2つある会社はだめ")
	var bad_land: Dictionary = pharm.duplicate()
	bad_land.terrain = "sea"
	G.state.pharmacies = [bad_land]
	check(not G.validCompany(G.state), "おかしな薬局はだめ")
	G.state.erase("pharmacies")
	for q in G.state.dungeons:
		q.inn.erase("spa")
	var moved56 = Storage.decode(var_to_bytes({"version": 55, "state": G.state}), G.validCompany)
	check(moved56 != null and moved56.state.pharmacies == [] and moved56.state.dungeons.all(func(q): return q.inn.spa == false), "version 55 のセーブは、薬局も温泉もない会社として読める")
	G.state.pharmacies = []
	for q in G.state.dungeons:
		q.inn.spa = false
	# 版55：魔物飼育場の一覧（farms）がふえる
	check(G.state.farms == [] and G.validCompany(G.state), "新しい会社は、飼育場がない")
	var farm := {"id": "farm-900", "investedMaterials": 48, "name": "魔物飼育場1", "x": 100, "y": 100, "terrain": "forest", "breed": "spider:lv1", "grown": 1, "total": 12, "last": {"key": "spider:lv1", "count": 12, "hungry": false}}
	G.state.farms = [farm]
	var back55 = Storage.decode(var_to_bytes({"version": Storage.VERSION, "state": G.state}), G.validCompany)
	check(back55 != null and back55.state.farms == [farm], "飼育場を保存できる")
	for wrong in [["breed", "dragon:lv1"], ["breed", "spider:lv2"], ["grown", -1], ["grown", 9], ["total", 1.5], ["last", {}], ["terrain", "sea"], ["investedMaterials", null]]:
		var odd: Dictionary = farm.duplicate(true)
		odd[wrong[0]] = wrong[1]
		G.state.farms = [odd]
		check(not G.validCompany(G.state), "おかしな飼育場はだめ（%s）" % [wrong])
	G.state.erase("farms")
	var moved55 = Storage.decode(var_to_bytes({"version": 54, "state": G.state}), G.validCompany)
	check(moved55 != null and moved55.state.farms == [], "version 54 のセーブは、飼育場のない会社として読める")
	G.state.farms = []
	# 版54：広さの研究をしていた会社は、総務部のはじめの人が迷宮建築士に。なくなった資格は消えるか、魔導薬師になる
	var old54: Dictionary = G.state.duplicate(true)
	old54.demons = {"training": 4}
	old54.people[0].licenses = ["trapper", "glare2", "service2", "service1"]
	old54.people[0].tries = {"glare1": 1, "boki3": 1}
	old54.exam = {"person": old54.people[0].id, "license": "torch", "cheer": -1}
	var back54 = Storage.decode(var_to_bytes({"version": 53, "state": old54}), G.validCompany)
	check(back54 != null and back54.state.people[0].licenses == ["trapper", "herbalist", "architect", "architect1"] and back54.state.people[0].tries == {"boki3": 1} and back54.state.exam == null and not back54.state.has("demons"), "前の版の資格と広さの研究を引きつぐ")
	# 版53：受けている試験（exam）・落ちた回数（tries）・経歴（career）がふえ、資格はいくつでも持てる
	var pp: Dictionary = G.state.people[0]
	var keep_l: Array = pp.licenses
	pp.licenses = ["trapper", "boki3"]
	G.state.exam = {"person": pp.id, "license": "architect", "cheer": -1}
	pp.tries = {"architect": 2}
	pp.career = {"boss": 3, "pr": 1, "general": 2}
	var back53 = Storage.decode(var_to_bytes({"version": Storage.VERSION, "state": G.state}), G.validCompany)
	check(back53 != null and back53.state.exam == G.state.exam and back53.state.people[0].career == pp.career, "試験の途中・経歴・2つの資格を保存できる")
	pp.licenses = ["trapper", "trapper"]
	check(not G.validCompany(G.state), "同じ資格を2つ持つのはだめ")
	pp.licenses = keep_l
	for wrong in [{"person": "x", "license": "trapper", "cheer": -1}, {"person": pp.id, "license": "x", "cheer": -1}, {"person": pp.id, "license": "trapper", "cheer": 3}]:
		G.state.exam = wrong
		check(not G.validCompany(G.state), "おかしな試験はだめ（%s）" % [wrong])
	G.state.exam = null
	pp.tries = {}
	pp.career = {"king": 1}
	check(not G.validCompany(G.state), "ない役職の経歴はだめ")
	G.state.erase("exam")
	for q in G.state.people:
		q.erase("tries")
		q.erase("career")
	var moved53 = Storage.decode(var_to_bytes({"version": 52, "state": G.state}), G.validCompany)
	check(moved53 != null and moved53.state.exam == null and moved53.state.people[0].career == {}, "version 52 のセーブも読める")
	G.state.exam = null
	for q in G.state.people:
		q.tries = {}
		q.career = {}
	# 版52：研修を受けた月（trainTurn）と、先月の経験（gain）がふえる
	var grower: Dictionary = G.state.people[0]
	check(grower.trainTurn == 0 and grower.gain == Core.emptyGain(), "初めの社員は、まだ育っていない")
	for wrong in [null, {}, {"xp": -1, "up": 0, "why": ""}, {"xp": 0, "up": 0, "why": 3}]:
		grower.gain = wrong
		check(not G.validCompany(G.state), "おかしな成長の記録はだめ（%s）" % [wrong])
	grower.gain = Core.emptyGain()
	grower.trainTurn = G.state.turn + 1
	check(not G.validCompany(G.state), "先の月に研修を受けているのはだめ")
	for p in G.state.people:
		p.erase("gain")
		p.erase("trainTurn")
	var moved52 = Storage.decode(var_to_bytes({"version": 51, "state": G.state}), G.validCompany)
	check(moved52 != null and moved52.state.people[0].gain == Core.emptyGain(), "version 51 のセーブの社員も、続きから育てられる")
	for p in G.state.people:
		p.gain = Core.emptyGain()
		p.trainTurn = 0
	# 版61：城の玉座の間（throne）がふえる
	check(G.state.throne == null, "新しいゲームに、玉座の間はない")
	G.state.throne = Core.newThrone(G.state)
	check(not G.validCompany(G.state), "城がないのに玉座の間があるのはだめ")
	G.state.castle = 2
	check(G.validCompany(G.state), "城には玉座の間がある")
	if G.state.dungeons.size():
		var seat61: Dictionary = G.state.dungeons[0]
		var keep61 = seat61.bossId
		seat61.bossId = Core.LORD_ID
		check(G.validCompany(G.state), "ヴェルはボスになれる")
		var back61 = Storage.decode(var_to_bytes({"version": Storage.VERSION, "state": G.state}), G.validCompany)
		check(back61 != null and back61.state.throne == G.state.throne, "ヴェルがボスのまま、保存して読める")
		var clerk61 = seat61.clerkId
		seat61.bossId = keep61
		seat61.clerkId = Core.LORD_ID
		check(not G.validCompany(G.state), "ヴェルは店番にはなれない")
		seat61.clerkId = clerk61
	for wrong in [["level", 99], ["injury", -1], ["wage", 5], ["months", 0.5], ["name", "だれか"], ["guard", 1]]:
		var keep_v = G.state.throne[wrong[0]]
		G.state.throne[wrong[0]] = wrong[1]
		check(not G.validCompany(G.state), "おかしな玉座の間はだめ（%s）" % [wrong])
		G.state.throne[wrong[0]] = keep_v
	# 版62：魔王城と、守りきった月（throne.guard）
	if G.state.dungeons.size():
		var kind62 = G.state.dungeons[0].kind
		var rocks62 = G.state.dungeons[0].rocks
		G.state.dungeons[0].kind = "castle"
		G.state.dungeons[0].rocks = []
		check(not G.validCompany(G.state), "本社が魔王城になる前に、魔王城があるのはだめ")
		G.state.castle = 3
		check(G.validCompany(G.state), "本社が魔王城なら、地図に魔王城が1つある")
		G.state.castle = 2
		G.state.dungeons[0].kind = kind62
		G.state.dungeons[0].rocks = rocks62
	G.state.throne.erase("guard")
	check(not G.validCompany(G.state), "guard がないのはだめ")
	var moved62 = Storage.decode(var_to_bytes({"version": 61, "state": G.state}), G.validCompany)
	check(moved62 != null and moved62.state.throne.guard == 0, "version 61 のセーブは、まだ守りきっていないとして読める")
	G.state.throne = null
	check(not G.validCompany(G.state), "城に玉座の間がないのはだめ")
	G.state.castle = 0
	G.state.erase("throne")
	var moved61 = Storage.decode(var_to_bytes({"version": 60, "state": G.state}), G.validCompany)
	check(moved61 != null and moved61.state.throne == null, "version 60 のセーブは、玉座の間がないとして読める")
	G.state.throne = null
	# 版63：来年の方針と、帳簿チェック
	var keep63: Dictionary = G.state.books.duplicate(true)
	for wrong in [{"id": "x", "goal": 5}, {"id": "cash", "goal": 0}, {"id": "cash"}, "cash"]:
		G.state.books.policy = wrong
		check(not G.validCompany(G.state), "おかしな方針はだめ（%s）" % [wrong])
	G.state.books.policy = {"id": "cash", "goal": 5}
	check(G.validCompany(G.state), "正しい方針は通る")
	for k in ["policy", "checks", "checked", "mark", "monthly"]:
		G.state.books = keep63.duplicate(true)
		G.state.books.erase(k)
		check(not G.validCompany(G.state), "%s がないのはだめ" % k)
		var moved63 = Storage.decode(var_to_bytes({"version": 62, "state": G.state}), G.validCompany)
		check(moved63 != null and moved63.state.books.has(k), "version 62 のセーブは、%s を足して読める" % k)
	G.state.books = keep63
	# 版65：ゴーレムが ただで掘った数
	var old64: Dictionary = G.state.duplicate(true)
	for x in old64.dungeons:
		x.erase("golem")
	check(old64.dungeons.is_empty() or not G.validCompany(old64), "golem のない店の保存はだめ")
	var moved65 = Storage.decode(var_to_bytes({"version": 64, "state": old64}), G.validCompany)
	check(moved65 != null and moved65.state.dungeons.all(func(x): return x.golem == {"turn": 0, "n": 0}), "version 64 のセーブは、golem を足して読める")
	# 版66：先月 営業した形
	var old65: Dictionary = G.state.duplicate(true)
	for x in old65.dungeons:
		x.erase("ranRooms")
	check(old65.dungeons.is_empty() or not G.validCompany(old65), "ranRooms のない店の保存はだめ")
	var moved66 = Storage.decode(var_to_bytes({"version": 65, "state": old65}), G.validCompany)
	check(moved66 != null and moved66.state.dungeons.all(func(x): return x.ranRooms == {}), "version 65 のセーブは、ranRooms を足して読める")
	# 版67：世界の形の作り方。前のセーブは、前の作り方のまま
	var old66: Dictionary = G.state.duplicate(true)
	check(old66.map.shape == WG.SHAPE, "新しい世界は、今の作り方")
	old66.map.erase("shape")
	check(not G.validCompany(old66), "shape のない地図の保存はだめ")
	var moved67 = Storage.decode(var_to_bytes({"version": 66, "state": old66}), G.validCompany)
	check(moved67 != null and moved67.state.map.shape == 1, "version 66 のセーブは、前の作り方として読める")
	# 版68：帳簿の「気になる行」（company_slack.gd）
	var old67: Dictionary = G.state.duplicate(true)
	old67.erase("slack")
	for x in old67.dungeons:
		x.erase("slack")
	check(not G.validCompany(old67), "slack のない保存はだめ")
	var moved68 = Storage.decode(var_to_bytes({"version": 67, "state": old67}), G.validCompany)
	check(moved68 != null and moved68.state.slack.case == null and moved68.state.dungeons.all(func(x): return x.slack.id == ""), "version 67 のセーブは、まだ何も起きていないとして読める")
	var probe := func(sd: int) -> Array:
		var out := []
		for i in 60:
			out.append(WG.elevation(1700 + i * 37, 1500 + (i * 131) % 700, sd, G.WORLD_W, G.WORLD_H))
		return out
	var e_new: Array = probe.call(55446)
	WG.use_shape(55446, 1)
	var e_old: Array = probe.call(55446)
	WG.use_shape(55446, WG.SHAPE)
	check(e_new != e_old and probe.call(55446) == e_new, "作り方の番号で形が変わり、もどせる")
	# 最初の土地の大陸は、枠からはなれている（海岸が枠の線でまっすぐ切れない）
	for sd in [7932, 55446, 95041, 102960, 110879]:
		for b in WG.plan(sd, G.WORLD_W, G.WORLD_H).blobs.filter(func(x): return x.get("home", false)):
			check(WG.home_margin(b.x, b.y, G.WORLD_W, G.WORLD_H) > 400, "大陸のまん中は、枠から遠い（種%d）" % sd)
	check(Core.validRanRooms({"5": "path"}) and not Core.validRanRooms({"5": "nazo"}) and not Core.validRanRooms({"-1": "path"}) and not Core.validRanRooms({"05": "path"}) and not Core.validRanRooms({5: "path"}) and not Core.validRanRooms(null), "おかしな形の記録はだめ")
	# 版51：本社の段階（castle）がふえる
	check(G.state.castle == 0, "新しいゲームの本社は小屋")
	for wrong in [null, -1, Core.CASTLES.size(), 0.5]:
		G.state.castle = wrong
		check(not G.validCompany(G.state), "おかしな本社はだめ（%s）" % [wrong])
	G.state.erase("castle")
	var moved51 = Storage.decode(var_to_bytes({"version": 50, "state": G.state}), G.validCompany)
	check(moved51 != null and moved51.state.castle == 0, "version 50 のセーブは、小屋として読める")
	G.state.castle = 0
	# 版69：お金でヴィータを買えなくして、今月 買った数（fx）がなくなった
	check(not G.state.has("fx"), "新しいゲームに、ヴィータを買った記録はない")
	for old_v in [[49, null], [68, {"turn": 3, "vita": 40}]]:
		var old69: Dictionary = G.state.duplicate(true)
		if old_v[1] != null:
			old69.fx = old_v[1]
			old69.dungeons[0].rooms = Core.simpleRooms()
			old69.dungeons[0].rooms[old69.dungeons[0].rooms.find("path")] = "converter"
		var moved69 = Storage.decode(var_to_bytes({"version": old_v[0], "state": old69}), G.validCompany)
		check(moved69 != null and not moved69.state.has("fx") and not moved69.state.dungeons[0].rooms.has("converter"), "version %d のセーブは、買った記録をすて、ヴィータ変換器を 床にもどして読める" % old_v[0])
	# 版70：先月の記録に「どの直しが効いたか」
	var last70: Dictionary = d.last
	var good70 := {"was": {"reach": 30, "vita": 1.0, "down": 5, "score": 80}, "now": {"reach": 60, "vita": 1.8, "down": 8, "score": 82}, "diff": [{"id": "reach", "good": true, "size": 3.0, "what": "宝箱を奥へ動かした", "cells": [405]}]}
	d.last = last70.merged({"change": good70})
	check(G.validCompany(G.state), "効いた直しの記録がある店も正しい")
	check(Storage.decode(var_to_bytes({"version": 69, "state": G.state}), G.validCompany) != null, "version 69 のセーブも読める")
	for wrong in [null, {}, good70.merged({"diff": []}, true), good70.merged({"was": {}}, true), good70.merged({"diff": [{"id": "money", "good": true, "size": 1.0, "what": "", "cells": []}]}, true), good70.merged({"diff": [{"id": "vita", "good": true, "size": 1.0, "what": "", "cells": [-1]}]}, true)]:
		d.last = last70.merged({"change": wrong})
		check(not G.validCompany(G.state), "おかしな記録はだめ（%s）" % [wrong])
	d.last = last70
	# 版49：店ごとに、生還者の宿（inn）と店主（hostId）がふえる
	check(d.inn == {"built": false, "price": "normal", "spa": false, "herb": false} and d.hostId == null, "新しい店は、宿がない")
	d.inn = {"built": true, "price": "rip", "spa": true, "herb": false}
	check(G.validCompany(G.state), "宿のある店も正しい")
	for wrong in [{"built": true, "price": "free", "spa": false, "herb": false}, {"built": 1, "price": "normal", "spa": false, "herb": false}, {"built": false, "price": "normal", "spa": true, "herb": false}, {"built": true, "price": "normal"}, {"built": true, "price": "normal", "spa": false, "herb": true}, null]:
		d.inn = wrong
		check(not G.validCompany(G.state), "おかしな宿はだめ（%s）" % [wrong])
	d.erase("inn")
	d.erase("hostId")
	check(not G.validCompany(G.state), "宿の項目がない店は、今の形式ではだめ")
	var moved49 = Storage.decode(var_to_bytes({"version": 48, "state": G.state}), G.validCompany)
	check(moved49 != null and moved49.state.dungeons[0].inn == Core.emptyInn() and moved49.state.dungeons[0].hostId == null, "version 48 のセーブは、宿のない店として読める")
	d.inn = Core.emptyInn()
	d.hostId = null
	d.stallPrice = "free"
	check(not G.validCompany(G.state), "知らない回復薬の値段はだめ")
	d.erase("stallPrice")
	d.erase("clerkId")
	check(not G.validCompany(G.state), "売店の項目がない店は、今の形式ではだめ")
	var moved44 = Storage.decode(var_to_bytes({"version": 43, "state": G.state}), G.validCompany)
	check(moved44 != null and moved44.state.dungeons[0].clerkId == null and moved44.state.dungeons[0].stallPrice == "normal", "version 43 のセーブは、店番のいない店として読める")
	# 版45（会話は1か月に2場面まで）：その月に見た会話 talkLog。先の月・見ていない会話・ないときはこわれたセーブ
	d.clerkId = null
	d.stallPrice = "normal"
	check(G.state.talkLog == {"turn": 0, "ids": []} and G.validCompany(G.state), "新しいゲームは、今月まだ会話を見ていない")
	for broken in [null, {"turn": G.state.turn + 1, "ids": []}, {"turn": 0, "ids": ["nest"]}, {"turn": 0}]:
		G.state.talkLog = broken
		check(not G.validCompany(G.state), "おかしな会話の記録はだめ（%s）" % [broken])
	G.state.erase("talkLog")
	var moved45 = Storage.decode(var_to_bytes({"version": 44, "state": G.state}), G.validCompany)
	check(moved45 != null and moved45.state.talkLog == {"turn": 0, "ids": []}, "version 44 のセーブは、今月まだ会話を見ていないとして読める")
	G.state.talkLog = {"turn": 0, "ids": []}
	var moved46 = Storage.decode(var_to_bytes({"version": 45, "state": G.state}), G.validCompany)
	check(moved46 is Dictionary and moved46.version == Storage.VERSION, "版45（階が1つだけのころ）のセーブを引きつぐ")
	var one: Dictionary = d.duplicate(true)
	var at := 5 * Core.GRID_W + 5
	d.rooms = d.rooms + Core.emptyRooms()
	d.rooms[at] = "stairs"
	d.rooms[at + Core.GRID_CELLS] = "stairs"
	var moved47 = Storage.decode(var_to_bytes({"version": 46, "state": G.state}), G.validCompany)
	check(moved47 is Dictionary and moved47.state.dungeons[G.state.dungeons.find(d)].rooms[at + Core.GRID_CELLS] == "landing", "版46（階が2つまでのころ）の階段の出口を引きつぐ")
	d.rooms = one.rooms
	d.clerkId = d.bossId
	d.stallPrice = "rip"
	check(d.bossId == null or not G.validCompany(G.state), "ボスと店番の掛け持ちはだめ")
	d.clerkId = null
	check(G.validCompany(G.state), "ボッタクリの値段も正しい")
	d.stallPrice = "normal"
	Core.addReviews(d, [5.0, 4.2, 1.0])
	check(G.validCompany(G.state) and d.rating == 3.4, "口コミの平均が評価（%s）" % d.rating)
	d.rating = 4.0
	check(not G.validCompany(G.state), "評価が口コミの平均とちがうのはだめ")
	d.rating = 3.4
	d.scores.append(7.0)
	check(not G.validCompany(G.state), "★5をこえる口コミはだめ")
	d.scores = []
	for i in Core.REVIEW_MAX + 1:
		d.scores.append(3.0)
	d.rating = 3.0
	check(not G.validCompany(G.state), "%d人をこえる口コミはだめ" % Core.REVIEW_MAX)
	d.erase("scores")
	check(not G.validCompany(G.state), "口コミの記録がないとだめ")
	d.scores = []
	d.rating = Core.REVIEW_START
	check(G.validCompany(G.state), "口コミをもどすと正しい")
	# ワナの作動率：毎回・1/2・1/3・1/5 だけ
	check(d.trapRate == {"trap": 1, "pit": 1}, "新しいダンジョンのワナは毎回動く")
	d.trapRate = {"trap": 5, "pit": 2}
	check(G.validCompany(G.state), "作動率を変えた店は正しい")
	d.trapRate = {"trap": 4, "pit": 1}
	check(not G.validCompany(G.state), "選べない作動率はだめ")
	d.trapRate = {"trap": 1}
	check(not G.validCompany(G.state), "落とし穴の作動率がないとだめ")
	d.erase("trapRate")
	check(not G.validCompany(G.state), "作動率の記録がないとだめ")
	d.trapRate = Core.emptyTrapRate()
	# ワナの種類：{"マスの番号": 種類}。矢のワナは書かない
	check(d.trapKinds == {} and G.validCompany(G.state), "新しいダンジョンのワナの種類は空（みんな矢のワナ）")
	d.trapKinds = {"12": "weight", "40": "double"}
	check(G.validCompany(G.state), "ワナの種類を決めた店は正しい")
	d.trapKinds = {"12": "fire"}
	check(not G.validCompany(G.state), "ないワナの種類はだめ")
	d.trapKinds = {"12": "arrow"}
	check(not G.validCompany(G.state), "矢のワナは書かない")
	d.trapKinds = {"-1": "seal"}
	check(not G.validCompany(G.state), "方眼紙の外のマスはだめ")
	d.trapKinds = {"012": "seal"}
	check(not G.validCompany(G.state), "マスの番号の書き方がちがうとだめ")
	d.erase("trapKinds")
	check(not G.validCompany(G.state), "ワナの種類の記録がないとだめ")
	d.trapKinds = {}
	# 募集：hired.posted は募集を出した月（0＝出していない）
	check(G.state.hired.get("posted") == 0 and G.validCompany(G.state), "新しいゲームは まだ募集を出していない")
	G.state.hired.posted = G.state.turn
	check(G.validCompany(G.state), "今月 募集を出したセーブは正しい")
	G.state.hired.posted = G.state.turn + 1
	check(not G.validCompany(G.state), "先の月の募集はだめ")
	G.state.hired.posted = 1.5
	check(not G.validCompany(G.state), "月が整数でない募集はだめ")
	G.state.hired.erase("posted")
	check(not G.validCompany(G.state), "募集の記録がないとだめ")
	G.state.hired.posted = 0
	# 店番：店の役職。いない人や、ほかの役職と掛け持ちはだめ
	check(d.has("clerkId") and d.clerkId == null and G.validCompany(G.state), "新しいダンジョンの店番はいない")
	d.clerkId = "person-999"
	check(not G.validCompany(G.state), "いない社員を店番にはできない")
	d.clerkId = d.bossId
	check(d.bossId == null or not G.validCompany(G.state), "ボスと店番の掛け持ちはだめ")
	d.erase("clerkId")
	check(not G.validCompany(G.state), "店番の記録がないとだめ")
	d.clerkId = null
	check(G.validCompany(G.state), "店番をもどすと正しい")
	# まねっこダンジョン（M&A）：はじめは0。形のまちがいはだめ
	check(G.state.copycats == [] and G.validCompany(G.state), "初めは まねっこダンジョンがない")
	G.state.copycats.append({"id": "copy-1", "name": "まねっこ洞くつ", "x": 100.0, "y": 100.0, "kind": "cave", "size": 1, "from": d.id, "month": 1, "owned": false, "bought": 0, "profit": 8, "upkeep": 5, "assets": 40, "goodwill": 64, "goodwillLeft": 0.0, "lastIncome": 0})
	check(G.validCompany(G.state), "まねっこダンジョンのある会社は正しい")
	G.state.copycats[0].erase("lastIncome")
	check(not G.validCompany(G.state), "まねっこの項目が足りないとだめ")
	G.state.copycats[0].lastIncome = 0
	G.state.copycats[0].month = 999
	check(not G.validCompany(G.state), "これからできる まねっこはだめ")
	G.state.copycats = []
	G.state.erase("copycats")
	check(not G.validCompany(G.state), "まねっこの記録がないとだめ")
	G.state.copycats = []
	# 外の土地：はじめは開いていない（open が false、outer に街・資源・廃墟）。形のまちがいはだめ。開いたあとも保存して読める
	var mp: Dictionary = G.state.map
	check(mp.open == false and mp.outer.cities.size() > 0 and G.validCompany(G.state), "初めは外の土地が開いていない")
	mp.open = 0
	check(not G.validCompany(G.state), "外の土地が開いたかは true か false だけ")
	mp.open = false
	var hidden: Dictionary = mp.outer
	mp.erase("outer")
	check(not G.validCompany(G.state), "しまってある外の土地の記録がないとだめ")
	mp.outer = {"cities": hidden.cities, "resources": hidden.resources}
	check(not G.validCompany(G.state), "しまってある外の土地の項目が足りないとだめ")
	mp.outer = hidden
	mp.outer.cities.append(mp.cities[0].duplicate())
	check(not G.validCompany(G.state), "同じ番号の街が2つあるのはだめ")
	mp.outer.cities.pop_back()
	mp.open = true
	check(not G.validCompany(G.state), "開いたのに、しまってある街が残っているのはだめ")
	mp.open = false
	Core.openFrontier(G.state)
	check(G.validCompany(G.state), "外の土地を開いた会社は正しい")
	var opened_store := Storage.MemoryStorage.new()
	Storage.save(opened_store, "k", G.state, v, false)
	var reread = Storage.load(opened_store, "k", v)
	check(reread is Dictionary and reread.map.open == true and reread.map.cities.size() == mp.cities.size() and reread.map.outer.cities.is_empty(), "外の土地を開いたセーブを読みなおしても開いたまま")

	if failures:
		printerr("セーブの確かめ：%d か所ちがいました（%d 通過）" % [failures, passed])
		quit(1)
	else:
		print("セーブの確かめ：すべて通りました（%d）" % passed)
		quit(0)
