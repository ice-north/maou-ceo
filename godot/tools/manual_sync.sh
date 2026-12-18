#!/usr/bin/env bash
# 説明書（docs/manual/）の取りこぼしを見つける。リポジトリのどこから呼んでもよい。
#   godot/tools/manual_sync.sh          説明書を合わせた版（docs/manual/README.md の頭の行）から今までに、
#                                       遊ぶ人に見えうる所を変えた commit を一覧にする
#   godot/tools/manual_sync.sh --count  件数だけ出す（check.sh が使う。分からなければ「?」）
#   godot/tools/manual_sync.sh --mark   説明書に反映し終えたら、合わせた版を今の HEAD に進める
# 「見えうる所」は下の WATCH。テストや文書だけの変更は数えない。
set -eu
cd "$(dirname "$0")/../.."
README="docs/manual/README.md"
WATCH=(godot/scripts godot/scenes godot/story/story_text.txt godot/art godot/fonts godot/project.godot)
BASE="$(sed -n 's/^合わせた版: main `\([0-9a-f]*\)`.*/\1/p' "$README" | head -1)"
if [ -z "$BASE" ]; then
	echo "$README に「合わせた版: main \`<commit>\`（日付）」の行がありません" >&2
	exit 1
fi
case "${1:-}" in
	--mark)
		HEAD="$(git rev-parse --short HEAD)"
		DATE="$(git log -1 --format=%cd --date=short HEAD)"
		sed -i "s/^合わせた版: main \`[0-9a-f]*\`.*/合わせた版: main \`$HEAD\`（$DATE）/" "$README"
		echo "合わせた版を $HEAD（$DATE）に進めました。$README をコミットしてください。"
		;;
	--count)
		if git cat-file -e "$BASE^{commit}" 2>/dev/null; then
			git log --no-merges --format=%h "$BASE..HEAD" -- "${WATCH[@]}" | wc -l | tr -d ' '
		else
			echo "?"
		fi
		;;
	*)
		if ! git cat-file -e "$BASE^{commit}" 2>/dev/null; then
			echo "合わせた版 $BASE が手元の履歴にありません（git fetch してから流してください）" >&2
			exit 1
		fi
		LIST="$(git log --no-merges --date=short --format='%h %cd %s' "$BASE..HEAD" -- "${WATCH[@]}")"
		if [ -z "$LIST" ]; then
			echo "説明書は最新です（合わせた版 $BASE から、遊ぶ人に見える所の変更はありません）"
		else
			echo "説明書に まだ反映していないかもしれない変更（合わせた版 $BASE から）："
			echo "$LIST"
			echo
			echo "見える変化を docs/manual/ に書き、絵は godot/tools/doc_shots.sh で撮り直し、終わったら --mark。"
		fi
		;;
esac
