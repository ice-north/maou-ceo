#!/usr/bin/env bash
# PV（宣伝の動画）を、表どおりに録画して mp4 にまとめる。リポジトリのどこから呼んでもよい。
#   godot/tools/pv.sh                      表（docs/pv/shots.tsv）の場面をみんな録画して、/tmp/maou-pv/pv.mp4 を作る
#   godot/tools/pv.sh --music <曲>          曲（mp3・wav・ogg など）を当てる。動画より長い曲は終わりでフェードアウト
#   godot/tools/pv.sh --out <ファイル.mp4>  できあがりの置き場所
#   godot/tools/pv.sh --again              録画しなおさず、前の録画（/tmp/maou-pv-work）から mp4 だけ作りなおす（曲だけ変えるとき）
#   godot/tools/pv.sh --sheet 30           場面さがし：30コマごとに小さく撮って一覧にする（/tmp/maou-pv-sheet）
# 1920×1080・30コマ／秒。場面と場面は 0.5 秒のフェードでつなぐ。音は、曲を当てないかぎり入れない。
# 動画はリポジトリに入れない（大きいので）。Godot は GODOT=<実行ファイル> でえらべる（なければ setup_godot.sh が入れる）。
set -eu
cd "$(dirname "$0")/../.."
ROOT="$(pwd)"
MUSIC=""
OUTFILE="/tmp/maou-pv/pv.mp4"
SHEET=""
AGAIN=""
while [ $# -gt 0 ]; do
	case "$1" in
		--music) MUSIC="$(realpath "$2")"; shift 2 ;;
		--out) OUTFILE="$(realpath -m "$2")"; shift 2 ;;
		--sheet) SHEET="${2:-30}"; shift 2 ;;
		--again) AGAIN=1; shift ;;
		*) echo "知らない指定: $1"; exit 1 ;;
	esac
done
if ! command -v ffmpeg >/dev/null 2>&1; then
	echo "ffmpeg がないので動画にできません（Linux なら apt で ffmpeg を入れる）"
	exit 1
fi
GODOT="${GODOT:-godot}"
if ! command -v "$GODOT" >/dev/null 2>&1; then
	GODOT="$(godot/tools/setup_godot.sh | tail -1)"
fi
if [ ! -d godot/.godot ]; then
	timeout 600 "$GODOT" --headless --path godot --import >/dev/null 2>&1 || true
fi
WORK="/tmp/maou-pv-work"
EXTRA=()
if [ -n "$SHEET" ]; then
	WORK="/tmp/maou-pv-sheet"
	EXTRA=(--sheet "$SHEET")
fi
LOG="$WORK/godot.log"
if [ -z "$AGAIN" ]; then
rm -rf "$WORK"
mkdir -p "$WORK"
RUN=()
if command -v xvfb-run >/dev/null 2>&1; then
	RUN=(xvfb-run -a -s "-screen 0 1920x1080x24")
fi
echo "録画しています（数十分かかります）…"
"${RUN[@]}" timeout 5400 "$GODOT" --path godot --resolution 1920x1080 --fixed-fps 30 --script res://tools/pv_shot.gd -- \
	"$ROOT/docs/pv/shots.tsv" - "$WORK" "${EXTRA[@]}" >"$LOG" 2>&1 || { tail -30 "$LOG"; echo "録画できませんでした"; exit 1; }
if grep -q "SCRIPT ERROR\|doc_shot:" "$LOG"; then
	grep "SCRIPT ERROR\|doc_shot:" -A3 "$LOG" | head -30
	echo "録画のとちゅうでエラーが出ました"
	exit 1
fi
fi
if [ -n "$SHEET" ]; then
	echo "一覧：$WORK/sheet_*.png（どの操作のあとかは sheet.txt）"
	exit 0
fi
# 場面（クリップ）を、録画した順に mp4 にする
FPS=30
FADE=0.5
NAMES=()
LENS=()
while read -r _ name count; do
	[ "$count" -gt 0 ] || continue
	ffmpeg -nostdin -loglevel error -y -framerate $FPS -i "$WORK/.clip_$name/%05d.jpg" \
		-c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "$WORK/$name.mp4"
	NAMES+=("$name")
	LENS+=("$(awk -v c="$count" -v f=$FPS 'BEGIN{printf "%.4f", c/f}')")
	echo "場面 $name：$(awk -v c="$count" -v f=$FPS 'BEGIN{printf "%.1f", c/f}') 秒"
done < <(grep "^クリップ " "$LOG")
if [ ${#NAMES[@]} -eq 0 ]; then
	echo "録画した場面がありません（表に clip: がない？）"
	exit 1
fi
# フェードでつなぐ（xfade）
INPUTS=()
for n in "${NAMES[@]}"; do INPUTS+=(-i "$WORK/$n.mp4"); done
FILTER=""
LAST="[0:v]"
TOTAL="${LENS[0]}"
for ((i = 1; i < ${#NAMES[@]}; i++)); do
	OFF="$(awk -v t="$TOTAL" -v f=$FADE 'BEGIN{printf "%.4f", t-f}')"
	FILTER+="${LAST}[$i:v]xfade=transition=fade:duration=$FADE:offset=$OFF[v$i];"
	LAST="[v$i]"
	TOTAL="$(awk -v t="$TOTAL" -v l="${LENS[$i]}" -v f=$FADE 'BEGIN{printf "%.4f", t+l-f}')"
done
mkdir -p "$(dirname "$OUTFILE")"
VIDEO="$WORK/video.mp4"
if [ ${#NAMES[@]} -eq 1 ]; then
	cp "$WORK/${NAMES[0]}.mp4" "$VIDEO"
else
	ffmpeg -loglevel error -y "${INPUTS[@]}" -filter_complex "${FILTER%;}" -map "$LAST" \
		-c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -r $FPS "$VIDEO"
fi
if [ -n "$MUSIC" ]; then
	FOUT="$(awk -v t="$TOTAL" 'BEGIN{printf "%.3f", (t>3?t-3:0)}')"
	ffmpeg -loglevel error -y -i "$VIDEO" -i "$MUSIC" -map 0:v -map 1:a -c:v copy -c:a aac -b:a 192k \
		-af "afade=t=out:st=$FOUT:d=3" -t "$TOTAL" "$OUTFILE"
else
	cp "$VIDEO" "$OUTFILE"
fi
echo "できあがり：$OUTFILE（$(awk -v t="$TOTAL" 'BEGIN{printf "%.1f", t}') 秒）"
