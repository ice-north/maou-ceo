#!/usr/bin/env bash
# 説明書（docs/manual/）の絵を、表どおりに撮り直す。リポジトリのどこから呼んでもよい。
#   godot/tools/doc_shots.sh             表（docs/manual/screens.tsv・marks.tsv）の絵をみんな撮り直す
#   godot/tools/doc_shots.sh --sheet 30  撮る場面さがし：30コマごとに小さく撮って一覧にする（/tmp/maou-doc-sheet に出す。コミットしない）
# 画面の見た目が変わったら、これを流すだけで説明書の絵がそろう。撮った絵は pngquant で軽くする（あれば）。
# Godot は GODOT=<実行ファイル> でえらべる（なければ setup_godot.sh が入れる）。画面がいるので Linux では xvfb-run を使う。
set -eu
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
if ! command -v "$GODOT" >/dev/null 2>&1; then
	GODOT="$(godot/tools/setup_godot.sh | tail -1)"
fi
if [ ! -d godot/.godot ]; then
	timeout 600 "$GODOT" --headless --path godot --import >/dev/null 2>&1 || true
fi
OUT="$(pwd)/docs/manual/images"
EXTRA=()
if [ "${1:-}" = "--sheet" ]; then
	OUT="/tmp/maou-doc-sheet"
	EXTRA=(--sheet "${2:-30}")
	rm -rf "$OUT"
fi
mkdir -p "$OUT"
RUN=()
if command -v xvfb-run >/dev/null 2>&1; then
	RUN=(xvfb-run -a -s "-screen 0 1920x1080x24")
fi
LOG="$(mktemp)"
"${RUN[@]}" timeout 900 "$GODOT" --path godot --resolution 1920x1080 --script res://tools/doc_shot.gd -- \
	"$(pwd)/docs/manual/screens.tsv" "$(pwd)/docs/manual/marks.tsv" "$OUT" "${EXTRA[@]}" >"$LOG" 2>&1 || { tail -30 "$LOG"; echo "撮れませんでした"; exit 1; }
if grep -q "SCRIPT ERROR\|doc_shot:" "$LOG"; then
	grep "SCRIPT ERROR\|doc_shot:" -A3 "$LOG" | head -30
	echo "撮るとちゅうでエラーが出ました"
	exit 1
fi
grep "撮った" "$LOG" || true
# 動き（.rec_<名前>/ のコマ）を GIF にする。ffmpeg がなければ、とばして知らせる
for dir in "$OUT"/.rec_*; do
	[ -d "$dir" ] || continue
	name="$(basename "$dir" | sed 's/^\.rec_//')"
	if command -v ffmpeg >/dev/null 2>&1; then
		ffmpeg -loglevel error -y -framerate 10 -i "$dir/%04d.png" \
			-vf "split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" "$OUT/$name.gif"
		echo "GIF にした $name.gif"
	else
		echo "ffmpeg がないので $name.gif は作れませんでした"
	fi
	rm -rf "$dir"
done
if [ ${#EXTRA[@]} -eq 0 ] && command -v pngquant >/dev/null 2>&1; then
	pngquant --quality=75-95 --speed 1 --strip --skip-if-larger --force --ext .png "$OUT"/*.png || true
fi
# 見た目がほとんど変わっていない絵は、前の絵にもどす（撮り直すたびに全部の絵が履歴にたまり、リポジトリが重くなるため）
if [ ${#EXTRA[@]} -eq 0 ] && command -v compare >/dev/null 2>&1; then
	OLD="$(mktemp)"
	same=0
	for f in "$OUT"/*.png; do
		rel="docs/manual/images/$(basename "$f")"
		git cat-file -e "HEAD:$rel" 2>/dev/null || continue
		git show "HEAD:$rel" >"$OLD"
		diff="$(compare -metric AE -fuzz 6% "png:$OLD" "$f" null: 2>&1 | awk '{printf "%d", $1}' || true)"
		if [ "${diff:-999999}" -lt 2000 ]; then
			git checkout -q HEAD -- "$rel"
			same=$((same + 1))
		fi
	done
	rm -f "$OLD"
	# 動く絵は、同じ場面の写真が変わっていなければ もどす
	if git diff --quiet HEAD -- docs/manual/images/trial.png; then
		git checkout -q HEAD -- docs/manual/images/trial.gif
	fi
	echo "変わっていない絵 $same 枚は、前のまま"
fi
echo "絵のフォルダー：$OUT"
