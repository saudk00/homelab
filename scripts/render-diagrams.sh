#!/usr/bin/env bash
# The GitHub mobile app doesn't render Mermaid, so the README embeds PNGs.
# Edit docs/diagrams/*.mmd, run this, commit both files.
set -euo pipefail
cd "$(dirname "$0")/.."

for f in docs/diagrams/*.mmd; do
  echo "==> $f"
  npx -y -p @mermaid-js/mermaid-cli@12.2.0 mmdc -q -i "$f" -o "${f%.mmd}.png" -b '#0d1117' -s 3
done
