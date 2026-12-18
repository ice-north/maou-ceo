#!/usr/bin/env bash
# 自動プレイでバランスを点検する（ゲームの数字は変えない）。リポジトリのどこから呼んでもよい。
#   godot/tools/autoplay.sh               30の種 × 9の遊び方 × 24か月。結果を tools/autoplay-report.md に書く（4つ同時で4分ほど）
#   godot/tools/autoplay.sh --seeds 10    種の数を変える
#   godot/tools/autoplay.sh --only バランス型   1つの遊び方だけ
# Godot は GODOT=<実行ファイル> でえらべる。同時に動かす数は JOBS=<数>（ふだんは CPU の数、最大4）。
set -u
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
if ! command -v "$GODOT" >/dev/null 2>&1; then
	GODOT="$(godot/tools/setup_godot.sh | tail -1)"
fi
if [ ! -d godot/.godot ]; then
	timeout 600 "$GODOT" --headless --path godot --import >/dev/null 2>&1
fi
SEEDS=30
EXTRA=()
while [ $# -gt 0 ]; do
	case "$1" in
		--seeds) SEEDS="$2"; shift 2 ;;
		*) EXTRA+=("$1"); shift ;;
	esac
done
CPUS=$(nproc 2>/dev/null || echo 2)
JOBS="${JOBS:-$(( CPUS < 4 ? CPUS : 4 ))}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
t0=$SECONDS
FILES=()
for ((i = 0; i < JOBS; i++)); do
	timeout 3600 "$GODOT" --headless --path godot --script res://tools/autoplay.gd -- --seeds "$SEEDS" --part "$i" --parts "$JOBS" --json "$TMP/part$i.bin" "${EXTRA[@]}" >"$TMP/log$i.txt" 2>&1 &
	FILES+=("$TMP/part$i.bin")
done
wait
for ((i = 0; i < JOBS; i++)); do
	if grep -q "SCRIPT ERROR" "$TMP/log$i.txt"; then
		echo "スクリプトのエラー（$i）："
		grep -A3 "SCRIPT ERROR" "$TMP/log$i.txt" | head -20
		exit 1
	fi
done
LIST=$(IFS=,; echo "${FILES[*]}")
OUT="$("$GODOT" --headless --path godot --script res://tools/autoplay.gd -- --report "$LIST" --out "$PWD/tools/autoplay-report.md" "${EXTRA[@]}" 2>&1)"
echo "$OUT" | grep -v "^Godot Engine\|^$"
if echo "$OUT" | grep -q "SCRIPT ERROR"; then
	exit 1
fi
echo "$((SECONDS - t0))秒"
