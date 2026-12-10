#!/bin/bash
set -e
APP_DIR="${1:-/Applications/TrafficWidget.app}"
EXT_DIR="$APP_DIR/Contents/PlugIns/TrafficWidgetExtension.appex"

mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$EXT_DIR/Contents/MacOS" "$EXT_DIR/Contents/Resources"
cp Info.plist "$APP_DIR/Contents/Info.plist"
cp ExtensionInfo.plist "$EXT_DIR/Contents/Info.plist"
printf 'APPL????' > "$APP_DIR/Contents/PkgInfo"
printf 'XPC!????' > "$APP_DIR/Contents/PkgInfo"

swiftc -O -parse-as-library -target arm64-apple-macosx26.0 \
  -framework AppKit -framework SwiftUI -framework WebKit -framework WidgetKit -framework Network \
  Sources/Models.swift Sources/LocalSnapshotServer.swift Sources/TrafficFetcher.swift Sources/LiquidGlassWidgetView.swift Sources/AppMain.swift \
  -o "$APP_DIR/Contents/MacOS/TrafficWidget"

swiftc -O -parse-as-library -application-extension -target arm64-apple-macosx26.0 \
  -framework WidgetKit -framework SwiftUI -Xlinker -e -Xlinker _NSExtensionMain \
  Sources/Models.swift Sources/WidgetExtension.swift \
  -o "$EXT_DIR/Contents/MacOS/TrafficWidgetExtension"

chmod +x "$APP_DIR/Contents/MacOS/TrafficWidget" "$EXT_DIR/Contents/MacOS/TrafficWidgetExtension"
xattr -cr "$APP_DIR"
codesign --force --sign - --entitlements ExtensionEntitlements.plist "$EXT_DIR"
codesign --force --sign - --entitlements AppEntitlements.plist "$APP_DIR"
echo "Built: $APP_DIR"
