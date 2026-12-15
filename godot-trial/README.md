# Godot 試作（中を作る・ためしに営業）

HTML 版のゲームを Godot 4 に移したらどうなるかを見るための、小さな試作です。ゲーム本体（`index.html`）はこのフォルダーを読みません。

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
- `scripts/room_comfort.gd`：住みごこち（`company-core.js` の `roomComfort`）と、営業できるかの判定
- `scripts/main.gd`・`scripts/grid_view.gd`：画面
- `art/`・`fonts/`：ゲーム本体の絵とフォントのコピー

## JS と同じ答えになるかを確かめる
リポジトリのルートで：

```sh
node godot-trial/tools/make_fixtures.cjs
godot --headless --path godot-trial --script res://tests/compare.gd
```

1つ目が本物の JS で 5つの形 × 4つの条件（20件・800人）を歩かせて `tests/fixtures.json` に書き、2つ目が Godot で同じ入力を歩かせて、1歩ずつ（マス・できごと・体力・ストレス・楽しさ）くらべます。
