#!/bin/sh
# Rebuilds the bundled font with just the characters used in lib/.
# Usage: tool/subset_font.sh 'NotoSerifTC[wght].ttf'   (needs: pip install fonttools)
# Run it again after adding Chinese text; missing characters fall back to the phone's font.
set -e
cat lib/*.dart lib/*/*.dart > /tmp/castlegps-chars.txt
fonttools varLib.instancer "$1" wght=700 -o /tmp/castlegps-bold.ttf
pyftsubset /tmp/castlegps-bold.ttf --text-file=/tmp/castlegps-chars.txt --unicodes=U+0020-007E,U+3000-3002,U+FF01-FF1F --output-file=assets/fonts/NotoSerifTC-Subset.ttf
