#!/usr/bin/env bash
# The GitHub mobile app can't render diagram source, so the README embeds PNGs.
# Edit docs/diagrams/*.d2 (or the older *.mmd), run this, commit source and image together.
set -euo pipefail
cd "$(dirname "$0")/../docs/diagrams"

for f in *.d2; do
  name=${f%.d2}
  [[ "$name" == "theme" ]] && continue
  echo "==> $f"
  d2 --layout elk --elk-nodeNodeBetweenLayers=35 \
    --elk-padding="[top=25,left=25,bottom=25,right=25]" --pad 40 "$f" "$name.svg"
  # rsvg draws icons blank unless this charset marker is removed
  sed 's/; charset=utf-8;base64/;base64/g' "$name.svg" | rsvg-convert -z 2 -o "$name.png"
done

for f in *.mmd; do
  [[ -e "$f" ]] || continue
  echo "==> $f"
  npx -y -p @mermaid-js/mermaid-cli@12.2.0 mmdc -q -i "$f" -o "${f%.mmd}.png" -b '#0d1117' -s 3
done
