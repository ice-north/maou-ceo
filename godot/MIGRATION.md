# Godot 移行の計画

HTML 版（ルートの `index.html` と JS）は**凍結しました**（2026-12-15、ユーザーの決定）。これからの本体は Godot 版です。
HTML 版には機能を足さず、書き写すときの「お手本」としてだけ使います。すべての段階で **JS と同じ入力から同じ答えが出る**ことをテストで確かめます。
新しい機能は、移行が終わってから Godot 版に足します（それまでは JS と同じ答えを保つ）。

## 決まりごと
- 関数の名前・状態（`state`）の形・キーの名前は JS と同じにする（キャメルケースのまま）。セーブの JSON がそのまま読めるように。
- 表（パーツ・大きさ・資格など）は手で写さず、`tools/export_data.cjs` で `company-core.js` から `scripts/core/core_data.gd` を作る（自動生成。直接書きかえない）。
- 数のあつかいは JS に合わせる：`js_round`＝floor(x+0.5)、`imul` は16ビットに分けてかける、表のキーは文字列（`js_str`）。
- 乱数は mulberry32 を同じに書き写す。
- Godot 側を直したら、比べるテストを回す（下の「確かめ方」）。

## 段階
| 段階 | 中身 | 状態 |
|---|---|---|
| 0 | 冒険者のシミュレーション（`dungeon-sim.js` の `run`・`mood`）と、中を作る・ためしに営業の試作画面 | できた（22711歩すべて一致） |
| 1a | `company-core.js` の中を作る部分（大きさ・建設費・岩・パーツの段階と資格・おてほん・`roomStats`・`roomComfort`・`roomDanger`・`roomRating`・`placeRoom`・`undoRooms` など） | できた（6452回の呼び出しすべて一致） |
| 1b | 経済：魂のレートとニュース・魔物の相場とニュース・宝の中身と自作の宝・製作部・しかけをきたえる | できた |
| 1c | 会社：社員・採用候補・資格と試験・部署と効き目・称号・ライバル・今月のお題・認知度と噂・チャレンジと成績・`newCompany`・検証・`derive` | できた |
| 1d | 帳簿：`balanceSheet`・記帳・減価償却・決算・帳簿の検証 | できた（1a〜1d で `company-core.js` の関数135個、21501回の呼び出しがすべて一致） |
| 2 | ゲームの状態と月の流れ（`initialState`・`newDungeon`・`operatingMonth`・月末の精算・セーブ）。JS と同じ操作の列で何か月か進めて、状態がまったく同じかを比べる | これから |
| 2b | `dungeon-sim.js` の残り（`issues`・`sample`・`flow`）、`patrol-core.js` | これから |
| 3 | 世界の形（`world-gen.js`） | これから |
| 4 | 画面：中を作る（全部のパーツ）・巡回観察・地図・経営の小窓・物語と案内・タイトル・決算書・部署・製作部 | これから |
| 5 | 効果音とBGM・仕上げ・書き出し（Windows／Steam など） | これから |

## 確かめ方（リポジトリのルートで）
```sh
node godot/tools/export_data.cjs          # 表を作り直す
node godot/tools/make_fixtures.cjs        # シミュレーションの答えを JS で作る
node godot/tools/core_fixtures.cjs        # company-core の答えを JS で作る
godot --headless --path godot --script res://tests/compare.gd
godot --headless --path godot --script res://tests/core_compare.gd
```
`tests/fixtures.json`・`tests/core_fixtures.json` は大きいのでコミットしない。
GDScript に書きまちがいがあると headless の Godot が止まらないことがあるので、自動で回すときは `timeout` をつける。
