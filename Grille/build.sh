#!/bin/zsh
# Compile GTM (Grille : Terminal Management, ex-Grille 3) et l installe dans ~/Applications
# SANS_INSTALL=1 ./build.sh : compile seulement dans build/ (utilisé par paquet.sh)
set -e
cd "$(dirname "$0")"
NAME="GTM"; EXE=Grille3; ID=com.roman.gtm
swift build -c release
APP="build/$NAME.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/$EXE "$APP/Contents/MacOS/$EXE"
# tmux embarqué (compilé dans ~/Outils/tmux-build) : chaque case tourne dedans et survit à l'app
cp vendor/tmux "$APP/Contents/Resources/tmux" && codesign --force -s - "$APP/Contents/Resources/tmux"
/Applications/Xcode.app/Contents/Developer/usr/bin/actool "$PWD/AppIcon.icon" --compile "$PWD/$APP/Contents/Resources" --app-icon AppIcon \
  --platform macosx --target-device mac --minimum-deployment-target 26.0 --output-partial-info-plist "$PWD/build/icon.plist" >/dev/null
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDisplayName</key><string>$NAME</string>
	<key>CFBundleExecutable</key><string>$EXE</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundleIconName</key><string>AppIcon</string>
	<key>CFBundleIdentifier</key><string>$ID</string>
	<key>CFBundleName</key><string>$NAME</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>3.2</string>
	<key>LSMinimumSystemVersion</key><string>26.0</string>
	<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --deep -s - "$APP"
[ -n "$SANS_INSTALL" ] && { echo "OK -> build/$NAME.app (pas installé)"; exit 0; }
rm -rf ~/Applications/"$NAME.app" && cp -R "$APP" ~/Applications/
echo "OK -> ~/Applications/$NAME.app"
