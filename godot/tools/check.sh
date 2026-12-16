#!/usr/bin/env bash
# テストをまとめて回す。リポジトリのどこから呼んでもよい。
#   godot/tools/check.sh           全部（JS のテスト → くらべる元を作る → Godot のテスト。5分ほど）
#   godot/tools/check.sh --quick   速いものだけ（時間のかかる core_compare・month_compare をとばす。1分ほど）
#   godot/tools/check.sh --js      JS のテストだけ（Godot がなくても回せる）
# Godot は GODOT=<実行ファイル> でえらべる（なければ godot。それもなければ setup_godot.sh が自分で入れる）。1つでも落ちたら、最後に落ちた名前を出して 1 で終わる。
set -u
cd "$(dirname "$0")/../.."

MODE="${1:-all}"
GODOT="${GODOT:-godot}"
FAILED=()
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

run() {  # run <名前> <コマンド...>
	local name="$1"
	shift
	local t0=$SECONDS
	if "$@" >"$LOG" 2>&1; then
		printf 'OK   %-22s %3d秒  %s\n' "$name" $((SECONDS - t0)) "$(grep -v '^$' "$LOG" | tail -1 | cut -c1-90)"
	else
		printf 'NG   %-22s %3d秒\n' "$name" $((SECONDS - t0))
		tail -25 "$LOG" | sed 's/^/     | /'
		FAILED+=("$name")
	fi
}

# GDScript に書きまちがいがあると headless の Godot が止まらないことがあるので、時間で切る
gd() {  # gd <秒> <テスト名>
	run "$2" timeout "$1" "$GODOT" --headless --path godot --script "res://tests/$2.gd"
}

run company-core.test node company-core.test.cjs
run audit.test node audit.test.cjs

if [ "$MODE" != "--js" ]; then
	# Godot がなければ、自分で入れる（Linux だけ。setup_godot.sh）
	if ! command -v "$GODOT" >/dev/null 2>&1; then
		if GODOT="$(godot/tools/setup_godot.sh | tail -1)" && [ -x "$GODOT" ]; then
			echo "Godot を入れました：$GODOT"
		else
			echo "Godot が見つからず、入れることもできませんでした（GODOT=<実行ファイル> でえらべます）。JS のテストだけなら --js"
			exit 1
		fi
	fi
	# はじめての場所では、絵とスクリプトを取りこむ
	if [ ! -d godot/.godot ]; then
		run import timeout 600 "$GODOT" --headless --path godot --import
	fi
	run export_data node godot/tools/export_data.cjs
	run export_story node godot/tools/export_story.cjs
	run make_fixtures node godot/tools/make_fixtures.cjs
	if [ -n "$(git status --porcelain godot/scripts/core/core_data.gd godot/story/story_text.txt 2>/dev/null)" ]; then
		echo "NG   作り直した core_data.gd か story_text.txt が、コミットされている物とちがいます（作り直してコミットしよう）"
		FAILED+=("generated")
	fi
	gd 120 compare
	gd 120 story_compare
	gd 120 storage_test
	gd 300 ui_test
	gd 300 ui_test_editor
	gd 300 ui_test_iso
	gd 300 ui_test_tester
	gd 300 ui_test_charts
	gd 300 ui_test_sound
	if [ "$MODE" != "--quick" ]; then
		run core_fixtures node godot/tools/core_fixtures.cjs
		run month_fixtures node godot/tools/month_fixtures.cjs
		gd 600 core_compare
		gd 900 month_compare
	fi
fi

if [ ${#FAILED[@]} -gt 0 ]; then
	echo "落ちたテスト：${FAILED[*]}"
	exit 1
fi
echo "すべて通りました"
