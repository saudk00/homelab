#!/usr/bin/env bash
# The GitHub mobile app can't show SVG in a README, so the README embeds PNGs.
# The diagrams are hand-written SVG. Edit docs/diagrams/*.svg, run this, commit both.
# Text is drawn with the fonts on the machine that renders, so check the PNGs before committing.
set -euo pipefail
cd "$(dirname "$0")/../docs/diagrams"

for f in *.svg; do
  echo "==> $f"
  rsvg-convert -z 2 -o "${f%.svg}.png" "$f"
done
