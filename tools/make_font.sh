#!/bin/bash
# Web 版に同梱する日本語フォントを、画面に出す文字だけに絞って作る。要 curl, uv
# 文言に新しい文字を足したら実行し直す (--checks が不足を知らせる)
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
SRC=https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans
mkdir -p assets/fonts
curl -fsSL --retry 3 -o "$tmp/font.otf" "$SRC/SubsetOTF/JP/NotoSansJP-Bold.otf"
curl -fsSL --retry 3 -o assets/fonts/OFL.txt "$SRC/LICENSE"
cat scripts/hud.gd scripts/game.gd scripts/stages.gd scripts/touch_controls.gd scripts/texts.gd > "$tmp/chars.txt"
uv tool run --from fonttools pyftsubset "$tmp/font.otf" --text-file="$tmp/chars.txt" --unicodes=U+0020-007E \
  --output-file=assets/fonts/NotoSansJP-Bold-subset.otf
ls -l assets/fonts/NotoSansJP-Bold-subset.otf
