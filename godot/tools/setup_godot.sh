#!/usr/bin/env bash
# Godot を入れる（Linux の x86_64 だけ。AI の作業用のクラウドや CI で使う）。もう入っていれば何もしない。
#   godot/tools/setup_godot.sh    → 入れた実行ファイルの場所を最後の行に出す
# 入れる先は ~/.cache/maou-godot/godot。check.sh は、godot が見つからなければこれを自分で呼ぶ。
# Windows や Mac では https://godotengine.org/ から Godot 4.4 以降を入れる。
set -euo pipefail
VERSION="4.4.1-stable"
DIR="${HOME}/.cache/maou-godot"
BIN="${DIR}/godot"

if [ -x "$BIN" ]; then
	echo "$BIN"
	exit 0
fi
if [ "$(uname -s)" != "Linux" ] || [ "$(uname -m)" != "x86_64" ]; then
	echo "この道具は Linux（x86_64）だけです。https://godotengine.org/ から Godot 4.4 以降を入れてください。" >&2
	exit 1
fi
mkdir -p "$DIR"
ZIP="${DIR}/godot.zip"
curl -fsSL --retry 3 -o "$ZIP" "https://github.com/godotengine/godot/releases/download/${VERSION}/Godot_v${VERSION}_linux.x86_64.zip"
unzip -o -q "$ZIP" -d "$DIR"
mv "${DIR}/Godot_v${VERSION}_linux.x86_64" "$BIN"
rm -f "$ZIP"
chmod +x "$BIN"
echo "$BIN"
