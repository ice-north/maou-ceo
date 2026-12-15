# Godot 版（移行中）

HTML 版のゲームを Godot 4 へ移している途中のものです。画面はいまは「中を作る」と「ためしに営業」だけ動きます。HTML 版は凍結し、これからはこちらが本体です。ゲーム本体（`index.html`）はこのフォルダーを読みません。進め方と状態は `MIGRATION.md`。

## できること
- 20×20 の方眼紙に、掘る・入口・宝箱・ボス・魔物の巣・たいまつ・見張り・ワナ・回復の泉・けす（右クリックでも）を置く
- おてほん（一本道・バイパス）、全部うめる、元にもどす（Ctrl+Z）
- 形を変えるたびに、40人ぶんの予想（帰り方・満足度）を出す
- 「ためしに営業」で10人の冒険者を方眼紙の上に歩かせる（緑の体力のバーと、ひとこと）

条件は固定です：Lv1の冒険者、スライム6匹、大スライムのボス、宝箱に銀貨2つと回復薬1つ。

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
- `scripts/core/js_math.gd`：JS と最後の1桁まで同じ `sin`・`cos`・`exp`・`hypot`
- `scripts/core/core_data.gd`：`company-core.js` の表（`tools/export_data.cjs` が作る。直接書きかえない）
- `scripts/main.gd`・`scripts/grid_view.gd`：画面
- `art/`・`fonts/`：ゲーム本体の絵とフォントのコピー

## JS と同じ答えになるかを確かめる
リポジトリのルートで：

```sh
node godot/tools/export_data.cjs
node godot/tools/make_fixtures.cjs
node godot/tools/core_fixtures.cjs
node godot/tools/month_fixtures.cjs
godot --headless --path godot --script res://tests/compare.gd
godot --headless --path godot --script res://tests/core_compare.gd
godot --headless --path godot --script res://tests/month_compare.gd
godot --headless --path godot --script res://tests/storage_test.gd
```

`make_fixtures.cjs` は本物の JS で 5つの形 × 4つの条件（20件・800人）を歩かせ、`compare.gd` が Godot で同じ入力を歩かせて1歩ずつ（マス・できごと・体力・ストレス・楽しさ）くらべます。`core_fixtures.cjs` は `company-core.js` の関数をいろいろな入力で約6500回呼んで答えと呼んだあとの状態を記録し、`core_compare.gd` が同じ関数を Godot で呼んでくらべます。`month_fixtures.cjs` はゲーム全体を JS で読み、7つの種で建てる・魔物と宝・公開・月を進める・魂を売る・精算などを最大12か月くり返して記録し、`month_compare.gd` が同じ操作を Godot でくり返して、地図と、操作ごとの答え・状態全体・セーブの検証の答えをくらべます。月を進めたときと予想のときは巡回観察の入力・再生計画・魔物の場所と体力も、ところどころで保存する形と、こわしたセーブ53通りの検証もくらべます。`storage_test.gd` はセーブのバックアップ・古いセーブ・枠を Godot だけで確かめます。
