#!/bin/bash
# Builds, signs (ad-hoc) and packages Darth for Apple Silicon Macs.
#   bash scripts/build-mac.sh               build, make Darth.dmg, install to /Applications and open
#   bash scripts/build-mac.sh --no-install  build and make Darth.dmg only (used by CI)
set -euo pipefail
cd "$(dirname "$0")/.."
APP="Darth"
ARCH="${ARCH:-arm64}"
INSTALL=1
[[ "${1:-}" == "--no-install" ]] && INSTALL=0

if ! command -v npm >/dev/null 2>&1; then
  echo "Node.js isn't installed. Run: brew install node   then run this script again."
  exit 1
fi
[[ -d node_modules/@electron/packager ]] || { echo "→ Installing build tools…"; npm install --no-audit --no-fund; }

echo "→ Packaging $APP ($ARCH)…"
npx electron-packager . "$APP" \
  --platform=darwin --arch="$ARCH" \
  --icon=build/icon.icns --app-bundle-id=com.rahuldandona.darth \
  --app-category-type=public.app-category.music \
  --extend-info=build/extra.plist --out=dist --overwrite \
  --ignore='^/(?!src(/|$)|package\.json$).+'   # ship only src/ and package.json

BUNDLE="dist/$APP-darwin-$ARCH/$APP.app"

echo "→ Trimming Electron…"
# darth's UI is English only: drop Chromium's other UI translations (~40 MB).
EF="$BUNDLE/Contents/Frameworks/Electron Framework.framework/Versions/A"
find "$EF/Resources" "$BUNDLE/Contents/Resources" -maxdepth 1 -name '*.lproj' ! -name 'en.lproj' -exec rm -rf {} +
# SwiftShader is a software fallback for WebGL/Vulkan; darth only draws on a 2D canvas (~15 MB).
rm -f "$EF/Libraries/libvk_swiftshader.dylib" "$EF/Libraries/vk_swiftshader_icd.json"
echo "  app is now $(du -sh "$BUNDLE" | cut -f1)"

echo "→ Signing (ad-hoc)…"
xattr -cr "$BUNDLE"
codesign --force --deep --sign - "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE" && echo "  signature OK"

DMG="dist/$APP.dmg"
echo "→ Building ${DMG}…"
STAGE="$(mktemp -d)"
cp -R "$BUNDLE" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$APP" -srcfolder "$STAGE" -ov -format ULMO "$DMG" >/dev/null
rm -rf "$STAGE"
echo "  $(pwd)/$DMG"

if [[ $INSTALL == 1 ]]; then
  osascript -e "quit app \"$APP\"" 2>/dev/null || true
  echo "→ Installing to /Applications…"
  rm -rf "/Applications/$APP.app"
  cp -R "$BUNDLE" /Applications/
  echo "Done. Opening $APP."
  open "/Applications/$APP.app"
fi
