#!/bin/bash
# Poly Haven (CC0) の素材を assets/ に取得する。要 curl, jq
set -euo pipefail
cd "$(dirname "$0")/../assets"
UA="generic-asset-client/1.0"
api() { curl -fsS --retry 3 -A "$UA" "https://api.polyhaven.com/files/$1"; }
get() { # url dest md5
  case "$1" in https://dl.polyhaven.org/*) ;; *) echo "unexpected url: $1" >&2; exit 1;; esac
  case "$2" in *..*|/*) echo "unexpected path: $2" >&2; exit 1;; esac
  if [ -f "$2" ] && [ "$(md5 -q "$2" 2>/dev/null || md5sum "$2" | cut -d' ' -f1)" = "$3" ]; then return; fi
  mkdir -p "$(dirname "$2")"
  curl -fsS --retry 3 -A "$UA" "$1" -o "$2"
  [ "$(md5 -q "$2" 2>/dev/null || md5sum "$2" | cut -d' ' -f1)" = "$3" ] || { echo "md5 mismatch: $2" >&2; exit 1; }
  echo "$2"
}
for a in leafy_grass forest_ground_04 stony_dirt_path rock_face asphalt_02 pine_bark clay_roof_tiles_02 white_plaster_rough_01; do
  api "$a" | jq -r --arg a "$a" '[["diff",.Diffuse],["nor",.nor_gl],["arm",.arm]][]|"\(.[1]["2k"].jpg.url) textures/\($a)_\(.[0]).jpg \(.[1]["2k"].jpg.md5)"' |
  while read -r u d m; do get "$u" "$d" "$m"; done
done
api kloofendal_48d_partly_cloudy_puresky | jq -r '.hdri["4k"].hdr|"\(.url) sky/sky_4k.hdr \(.md5)"' |
  while read -r u d m; do get "$u" "$d" "$m"; done
for a in grass_medium_01 shrub_03 shrub_04 fern_02 boulder_01 namaqualand_boulder_02 rock_07 rock_09 dead_tree_trunk tree_stump_01 concrete_road_barrier_02; do
  api "$a" | jq -r --arg a "$a" '.gltf["1k"].gltf|"\(.url) models/\($a)/\($a).gltf \(.md5)", (.include|to_entries[]|"\(.value.url) models/\($a)/\(.key) \(.value.md5)")' |
  while read -r u d m; do get "$u" "$d" "$m"; done
done
# 木は本体が巨大なので枝葉テクスチャだけ
api fir_tree_01 | jq -r 'to_entries[]|select(.key|test("^twig_(alpha|diff|nor_gl)$"))|.key as $k|.value["1k"]|(.png // .jpg)|"\(.url) textures/\($k).\(.url|split(".")|last) \(.md5)"' |
  while read -r u d m; do get "$u" "$d" "$m"; done
# 草木の透過マップ (glTF には含まれない)
for a in grass_medium_01 shrub_03 shrub_04 fern_02; do
  api "$a" | jq -r --arg a "$a" '.Alpha["1k"].png|"\(.url) models/\($a)/textures/\($a)_alpha_1k.png \(.md5)"' |
  while read -r u d m; do get "$u" "$d" "$m"; done
done
