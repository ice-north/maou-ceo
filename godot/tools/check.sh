#!/usr/bin/env bash
# テストをまとめて回す。リポジトリのどこから呼んでもよい。
#   godot/tools/check.sh           全部（台本・セーブ・シミュレーション・自動プレイ・画面のボタン・テスター・画面の写真。5分ほど）
#   godot/tools/check.sh --quick   速いものだけ（画面を出すテスター・写真をとばす。1分ほど）
# Godot は GODOT=<実行ファイル> でえらべる（なければ godot。それもなければ setup_godot.sh が自分で入れる）。1つでも落ちたら、最後に落ちた名前を出して 1 で終わる。
# 画面を出すテスト（tester_test・ui_shot）は xvfb-run があるときだけ回す（写真は一時フォルダーに出して消す）。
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

# Godot がなければ、自分で入れる（Linux だけ。setup_godot.sh）
if ! command -v "$GODOT" >/dev/null 2>&1; then
	if GODOT="$(godot/tools/setup_godot.sh | tail -1)" && [ -x "$GODOT" ]; then
		echo "Godot を入れました：$GODOT"
	else
		echo "Godot が見つからず、入れることもできませんでした（GODOT=<実行ファイル> でえらべます）"
		exit 1
	fi
fi
# はじめての場所では、絵とスクリプトを取りこむ
if [ ! -d godot/.godot ]; then
	run import timeout 600 "$GODOT" --headless --path godot --import
fi
# 画面の写真をとる。スクリプトのエラーと「保存できませんでした」が出たら落とす
ui_shot() {  # ui_shot <写真のフォルダー>
	local log="$1.log"
	mkdir -p "$1"
	timeout 900 xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path godot --resolution 1280x720 --script res://tests/ui_shot.gd -- "$1" >"$log" 2>&1
	local code=$?
	cat "$log"
	if grep -q "SCRIPT ERROR\|保存できませんでした" "$log"; then
		echo "スクリプトのエラーか「保存できませんでした」が出ました"
		return 1
	fi
	local n
	n=$(ls "$1" | wc -l)
	echo "写真 $n 枚"
	if [ "$n" -lt 50 ]; then
		echo "写真が少なすぎます（とちゅうで止まった？）"
		return 1
	fi
	return $code
}

gd 120 story_test
gd 120 works_test
gd 120 rumor_lab_test
gd 300 storage_test
gd 600 sim_test  # たしかめる数が多い。GitHub の機械では2分をこえる
gd 300 autoplay_test
gd 300 ui_test
# 自動プレイの道具がこわれていないか（1つの種・1つの遊び方・6か月だけ）
autoplay_smoke() {
	local out
	out="$(timeout 300 "$GODOT" --headless --path godot --script res://tools/autoplay.gd -- --seeds 1 --only バランス型 --months 6 --json "$(mktemp)" 2>&1)"
	echo "$out"
	! echo "$out" | grep -q "SCRIPT ERROR" && echo "$out" | grep -q "1ゲームを"
}
run autoplay_smoke autoplay_smoke
if [ "$MODE" != "--quick" ]; then
	if command -v xvfb-run >/dev/null 2>&1; then
		SHOTS="$(mktemp -d)"
		mkdir -p "$SHOTS/tester"
		run tester_test timeout 600 xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path godot --resolution 1280x720 --script res://tests/tester_test.gd -- "$SHOTS/tester"
		run ui_shot ui_shot "$SHOTS/ui"
		rm -rf "$SHOTS"
	else
		echo "--   tester_test・ui_shot は xvfb-run がないので とばしました"
	fi
fi

# 説明書（docs/manual/）にまだ反映していない、遊ぶ人に見える変更の数（知らせるだけ。落とさない）
echo "--   説明書にまだ反映していない変更：$(godot/tools/manual_sync.sh --count 2>/dev/null || echo '?') 件（一覧は godot/tools/manual_sync.sh）"

if [ ${#FAILED[@]} -gt 0 ]; then
	echo "落ちたテスト：${FAILED[*]}"
	exit 1
fi
echo "すべて通りました"
