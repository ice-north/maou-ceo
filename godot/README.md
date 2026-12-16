# Godot 版（移行中）

HTML 版のゲームを Godot 4 へ移している途中のものです。いまはタイトル・セーブえらび・地図の経営画面（建設・ダンジョンの詳細・月を進める・月末の精算）・中を作る・巡回観察が動きます。はじまりの物語・ミルカの案内・全画面の物語の場面も出ます。社員と会社（採用・任命・資格・店舗一覧・目標）・部署・製作部・決算書・成績表の画面もあります。テスター・相場のグラフ・効果音はこれからです。HTML 版は凍結し、これからはこちらが本体です。ゲーム本体（`index.html`）はこのフォルダーを読みません。進め方と状態は `MIGRATION.md`。

## できること
- タイトル →「はじめる」→ 3つのセーブ枠からえらぶ（セーブは `user://saves/`）
- 地図をホイールで拡大縮小・ドラッグで動かす。施設を押すと右に詳細
- 建設：ダンジョン（洞くつ・廃墟・塔、小中大）と素材を掘る工場。地図で場所をえらぶ
- ダンジョンの詳細：中を作る・魔物を買って置く・宝箱に入れる・公開する・のぞく（来月の予想の巡回）
- 中を作る：パーツを置く（右クリックで けす）、おてほん、元にもどす（Ctrl+Z）、予想、ためしに営業
- １か月進める → 月末のけっか → 支払い（両替所・おまかせ精算）。研究・素材のお店・記録

## 開き方
1. Godot 4.4 以降（ふつうの版、.NET 版でなくてよい）を https://godotengine.org/ から入れる
2. Godot を起動し、「インポート」でこのフォルダーの `project.godot` をえらぶ
3. 右上の ▶（F5）で動く

## 中身
- `scripts/dungeon_sim.gd`：冒険者のシミュレーション。`dungeon-sim.js` をそのまま書き写したもの。乱数も同じなので、同じ形・同じ種なら JS とまったく同じ足取りになる
- `scripts/core/company_core.gd`：`company-core.js` の書き写し（全部の関数）
- `scripts/core/game_core.gd`：地図・魔物・月の流れ（`game.js`・`experience.js`・`management.js` の、画面をのぞいた部分の書き写し）。セーブの検証（`validCompany`）とセーブ枠、巡回の入力 `patrolInput` も
- `scripts/core/company_storage.gd`：セーブ（`company-storage.js` の書き写し。中身は `var_to_bytes` のバイト列で `user://saves/` に置く）
- `scripts/patrol_core.gd`：巡回観察の再生計画（`patrol-core.js` の書き写し）
- `scripts/core/world_gen.gd`：世界の形（`world-gen.js` の書き写し）
- `scripts/story/story.gd`：物語と案内（`story-view.js` の、画面をのぞいた部分の書き写し）。台本は `story/story_text.txt`（`story-text.js` から `tools/export_story.cjs` が作る。直接書きかえない）
- `scripts/core/js_math.gd`：JS と最後の1桁まで同じ `sin`・`cos`・`exp`・`hypot`
- `scripts/core/core_data.gd`：`company-core.js` の表（`tools/export_data.cjs` が作る。直接書きかえない）
- `scripts/ui/`：画面（`app.gd` 入口・`title_screen.gd`・`game_screen.gd` 経営の画面・`map_view.gd` 地図・`rooms_editor.gd` 中を作る・`patrol_view.gd` 巡回観察・`ui.gd` 色と部品）。`scripts/grid_view.gd` は中を作る方眼紙
- `tests/ui_test.gd`：画面のボタンを本当に押して、状態と帳簿が正しく動くかをたしかめる（`godot --headless --path godot --script res://tests/ui_test.gd`。セーブはメモリー）
- `tests/ui_shot.gd`：画面を動かして写真をとる（`xvfb-run godot --path godot --script res://tests/ui_shot.gd -- <フォルダー>`。セーブはメモリーに書く）
- `tools/js_shots.cjs`：JS版と見くらべる。`MAOU_SHOT_STATE=1` をつけて `ui_shot.gd` を回すと写真ごとの状態（`.json`）も残るので、`node godot/tools/js_shots.cjs <フォルダー>` が JS版（`index.html`）を同じ状態にして写真をとり、上に JS・下に Godot をならべた `pair_<名前>.png` を作る（Playwright を使う）
- `art/`・`fonts/`：ゲーム本体の絵とフォントのコピー

## JS と同じ答えになるかを確かめる
まとめて回すには、リポジトリのどこからでも `godot/tools/check.sh`（`--quick` で速いものだけ）。1つずつ回すときは下のとおり。

リポジトリのルートで：

```sh
node godot/tools/export_data.cjs
node godot/tools/make_fixtures.cjs
node godot/tools/core_fixtures.cjs
node godot/tools/month_fixtures.cjs
node godot/tools/export_story.cjs
godot --headless --path godot --script res://tests/compare.gd
godot --headless --path godot --script res://tests/core_compare.gd
godot --headless --path godot --script res://tests/month_compare.gd
godot --headless --path godot --script res://tests/story_compare.gd
godot --headless --path godot --script res://tests/storage_test.gd
```

`make_fixtures.cjs` は本物の JS で 5つの形 × 4つの条件（20件・800人）を歩かせ、`compare.gd` が Godot で同じ入力を歩かせて1歩ずつ（マス・できごと・体力・ストレス・楽しさ）くらべます。`core_fixtures.cjs` は `company-core.js` の関数をいろいろな入力で約6500回呼んで答えと呼んだあとの状態を記録し、`core_compare.gd` が同じ関数を Godot で呼んでくらべます。`month_fixtures.cjs` はゲーム全体を JS で読み、7つの種で建てる・魔物と宝・公開・月を進める・魂を売る・精算などを最大12か月くり返して記録し、`month_compare.gd` が同じ操作を Godot でくり返して、地図と、操作ごとの答え・状態全体・セーブの検証の答えをくらべます。月を進めたときと予想のときは巡回観察の入力・再生計画・魔物の場所と体力も、ところどころで保存する形と、こわしたセーブ53通りの検証もくらべます。`storage_test.gd` はセーブのバックアップ・古いセーブ・枠を Godot だけで確かめます。
