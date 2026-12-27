#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
python3 - "$root" "$work" <<'PY'
import sys
from pathlib import Path
root=Path(sys.argv[1]);tmp=Path(sys.argv[2])
source=(root/"Source/ManquCursor.swift").read_text()
marker='guard let url = Bundle.main.url(forResource:"spritesheet"'
assert marker in source
(tmp/"Demo.swift").write_text(source[:source.index(marker)]+'\n'+(root/"tools/DemoDriver.swift").read_text())
PY
xcrun swiftc -O -swift-version 5 "$work/Demo.swift" -o "$work/render"
output="${1:-$root/Manqu-Cursor-Demo.mp4}"
"$work/render" "$root/Source/Resources/spritesheet.webp" | ffmpeg -hide_banner -loglevel error -y -f rawvideo -pixel_format rgba -video_size 1280x720 -framerate 30 -i - -c:v libx264 -pix_fmt yuv420p -preset fast -crf 19 -movflags +faststart "$output"
printf '%s\n' "$output"
