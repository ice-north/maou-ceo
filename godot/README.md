# Godot 版（ゲーム本体）

このフォルダーが「魔王CEOのダンジョンカンパニー」の本体です（Godot 4.4 以降）。開き方はルートの `README.md`、テスト・ファイル構成は `docs/development.md`、移行の記録は `MIGRATION.md`、台本の書き方は `story/README.md`。

- ダンジョンのテスター：`scenes/tester.tscn` を開くか、`godot --path godot -- --tester`（ゲームのセーブは使わず、形は `user://dungeon_tester.json`）
- テストをまとめて回す：`tools/check.sh`（`--quick` で速いものだけ）。Godot がなければ `tools/setup_godot.sh` が Linux 用を入れる
- 台本エディター：`tools/scenario-editor/index.html`（ブラウザーで開く道具。ゲームは読まない。`.gdignore` で Godot からは見えない）
