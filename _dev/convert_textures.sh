#!/bin/bash
# convert_textures.sh <addon-root>
# 3.3.5a loads only BLP/TGA with power-of-two edges. For every PNG and TGA:
# resample (sips) to the next power of two (max 1024; normalized texcoords
# stay valid because the whole image is scaled), write as uncompressed 32-bit
# TGA (tga_normalize.pl), delete the PNG. A PNG whose .tga twin already exists
# is left alone (the code references the TGA).
set -u
ROOT="$1"; HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"
p2() { local n=$1 p=1; while [ $p -lt $n ]; do p=$((p*2)); done; [ $p -gt 1024 ] && p=1024; echo $p; }
conv=0; skip=0; fail=0
while IFS= read -r -d '' f; do
  ext="${f##*.}"; base="${f%.*}"; out="$base.tga"
  lower=$(echo "$ext" | tr 'A-Z' 'a-z')
  if [ "$lower" = "png" ] && { [ -e "$base.tga" ] || [ -e "$base.TGA" ]; }; then skip=$((skip+1)); continue; fi
  [ "$lower" = "tga" ] && out="$f"
  read -r w h < <(sips -g pixelWidth -g pixelHeight "$f" 2>/dev/null | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w, h}')
  if [ -z "${w:-}" ]; then echo "FAIL (read) $f"; fail=$((fail+1)); continue; fi
  W=$(p2 "$w"); H=$(p2 "$h")
  if sips -s format tga -z "$H" "$W" "$f" --out "$TMP/x.tga" >/dev/null 2>&1 && perl "$HERE/tga_normalize.pl" "$TMP/x.tga" "$TMP/y.tga"; then
    mv "$TMP/y.tga" "$out"
    [ "$lower" = "png" ] && rm "$f"
    conv=$((conv+1))
  else
    echo "FAIL $f"; fail=$((fail+1))
  fi
done < <(find "$ROOT" \( -iname '*.png' -o -iname '*.tga' \) -not -path '*/_dev/*' -print0)
rm -rf "$TMP"
echo "converted: $conv  skipped (tga twin): $skip  failed: $fail"
