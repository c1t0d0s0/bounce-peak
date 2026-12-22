#!/bin/bash
# Web 版を build/web に書き出す。元の素材は変えず、build/web_src に複製して画像を縮小する。
# 使い方: tools/build_web.sh [release|debug]   Godot の場所は GODOT で変えられる
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
MODE=${1:-release}
SRC=build/web_src
OUT=build/web
[ "$MODE" = release ] || OUT=build/web_$MODE

mkdir -p "$SRC" "$OUT"
touch build/.gdignore # エディターが複製を素材として読まないようにする
# 取り込み済みの画像は .godot に残し、2 回目以降を速くする
rsync -a --delete --checksum --exclude=.git --exclude=.github --exclude=/.godot --exclude=/build --exclude='*.import' ./ "$SRC/"

# 取り込み設定: 画像は 512px まで、空は 2K の非圧縮 HDR (どの端末でも読める)
git ls-files -co --exclude-standard '*.import' | while read -r f; do
  case "$f" in
    assets/sky/*) edit='s/^process\/size_limit=.*/process\/size_limit=2048/; s/^compress\/mode=.*/compress\/mode=3/; s/^mipmaps\/generate=.*/mipmaps\/generate=false/' ;;
    *.jpg.import|*.png.import) edit='s/^process\/size_limit=.*/process\/size_limit=512/' ;;
    *) edit='' ;;
  esac
  perl -pe "$edit" "$f" > "$SRC/$f.new"
  # Godot が書き足した結果と比べず、元の設定が変わったときだけ置き換える
  if cmp -s "$SRC/$f.new" "$SRC/$f.base"; then
    rm "$SRC/$f.new"
  else
    cp "$SRC/$f.new" "$SRC/$f"
    mv "$SRC/$f.new" "$SRC/$f.base"
  fi
done

"$GODOT" --headless --path "$SRC" --import
"$GODOT" --headless --path "$SRC" "--export-$MODE" "Web" "$PWD/$OUT/index.html"
[ -s "$OUT/index.pck" ] && [ -s "$OUT/index.wasm" ] || { echo "書き出しに失敗しました" >&2; exit 1; }
ls -l "$OUT"
# GitHub に置けるのは 1 ファイル 100 MB まで
[ "$(wc -c < "$OUT/index.pck")" -lt 100000000 ] || { echo "index.pck が 100 MB を超えています" >&2; exit 1; }
