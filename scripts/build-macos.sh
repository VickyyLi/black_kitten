#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
arch="$(uname -m)"
app="$work/值班小猫.app"
res="$app/Contents/Resources"
bin="$app/Contents/MacOS"
src="$root/desktop"
mkdir -p "$work/swift" "$bin" "$res/Character/stickers" "$res/Bags" "$res/Hei" "$res/Music" "$res/Postcards"

# Swift requires the file containing the top-level AppKit entry point to be main.swift.
install -m 644 "$src/DutyCat.swift" "$work/swift/main.swift"
install -m 644 "$src"/{DailyRecommendations,Music,LetterWriter,PostcardStop,Travel}.swift "$work/swift/"
(
  cd "$work/swift"
  xcrun --sdk macosx swiftc -O -module-name DutyCat -target "$arch-apple-macos26.0" \
    -file-prefix-map "$work=." *.swift -lsqlite3 -o "$bin/DutyCat"
)

install -m 644 "$src/Info.plist" "$app/Contents/Info.plist"
install -m 644 "$src"/{desk_event,pet_renderer_feed}.py "$res/"
install -m 644 "$root"/{rig,motion,pose-player}.js "$src"/{pet.html,pocket.js} "$res/Character/"
install -m 644 "$root"/stickers/*.{gif,png,js} "$res/Character/stickers/"
install -m 644 "$src"/Bags/*.svg "$res/Bags/"
install -m 644 "$src/Hei/taskball.png" "$src/Hei/表情来源.txt" "$res/Hei/"
install -m 644 "$src"/Music/{sources,tracks}.json "$res/Music/"
install -m 644 "$src"/Postcards/*.{svg,json} "$res/Postcards/"

/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --deep --strict "$app"
archive="xiaohei-macos-$arch.zip"
# Store UTF-8 names and executable permissions, without Finder metadata.
/usr/bin/python3 - "$app" "$work/$archive" <<'PY'
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

app = Path(sys.argv[1])
with ZipFile(sys.argv[2], "w", compression=ZIP_DEFLATED) as archive:
    for path in sorted(app.rglob("*")):
        if path.is_file():
            archive.write(path, path.relative_to(app.parent))
PY
mkdir -p "$root/dist"
mv "$work/$archive" "$root/dist/$archive"
printf '%s\n' "$root/dist/$archive"
