#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

NAME=GitScheduler
APP=build/$NAME.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library \
    -target "$ARCH-apple-macos13.0" \
    Sources/*.swift \
    -o "build/obj/$NAME-$ARCH"
done
lipo -create build/obj/$NAME-arm64 build/obj/$NAME-x86_64 -output "$APP/Contents/MacOS/$NAME"
rm -rf build/obj

[ -f Resources/AppIcon.icns ] || swift scripts/make-icon.swift Resources/AppIcon.icns
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built: $APP ($(lipo -archs "$APP/Contents/MacOS/$NAME"))"

DO_INSTALL=false
DO_DMG=false
for ARG in "$@"; do
  case "$ARG" in
    --install) DO_INSTALL=true ;;
    --dmg) DO_DMG=true ;;
  esac
done

if $DO_DMG; then
  STAGE=build/dmg
  DMG=build/$NAME-$VERSION.dmg
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "Git Scheduler" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null 2> >(grep -v "deprecated" >&2)
  rm -rf "$STAGE"
  echo "DMG: $DMG"
fi

if $DO_INSTALL; then
  RUNNING=$(pgrep -f "/$NAME.app/Contents/MacOS/$NAME\$" || true)
  if [ -n "$RUNNING" ]; then
    echo "Git Scheduler уже запущен (PID $(echo $RUNNING)). Закройте его (меню → Выйти) и повторите установку." >&2
    exit 1
  fi
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/$NAME.app"
  cp -R "$APP" "$HOME/Applications/"
  echo "Installed: $HOME/Applications/$NAME.app"
fi
