#!/bin/bash
# Rebuild docs/simulation_components_he.docx (needs GNU Octave, Python+matplotlib, Node + docx).
#   tools/docs/make_doc.sh [work_dir]
# Screenshots in docs/figures/ss_*.png (tools/doc_screenshots.m in MATLAB) are included when present.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
export DOCWORK="${1:-$(mktemp -d)}" DOCROOT="$ROOT"
mkdir -p "$DOCWORK"
# the document describes the DEFAULT parameters: set the user's settings aside meanwhile
SET="$ROOT/models/grid_settings.json"; BAK="$DOCWORK/grid_settings.json.bak"
[ -f "$SET" ] && mv "$SET" "$BAK"
trap '[ -f "$BAK" ] && mv "$BAK" "$SET"' EXIT
octave --no-gui -q "$HERE/dump.m"
xvfb-run -a octave --no-gui -q "$HERE/figs.m"
python3 "$HERE/diagrams.py" "$DOCWORK"
python3 "$HERE/shots.py" "$ROOT" "$DOCWORK"
node "$HERE/build.js" "$ROOT/docs/simulation_components_he.docx"
cd "$ROOT/docs" && zip -q -d simulation_components_he.docx '*/' || true
echo "docs/simulation_components_he.docx written (work files: $DOCWORK)"
