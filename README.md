# V2Board / Xboard Traffic Widget (macOS)

A native macOS Liquid Glass floating dashboard and WidgetKit desktop widget for tracking daily billed traffic on V2Board / Xboard panels — including panels protected by Cloudflare.

## Features

- **Native Liquid Glass UI**: Built with macOS 26+ SwiftUI `.glassEffect()` and native AppKit window dragging.
- **Real WidgetKit Desktop Widget**: Supports Small, Medium, and Large sizes synced via a local snapshot server + App Group.
- **Cloudflare-Ready**: Uses an embedded `WKWebView` with automatic `reloadFromOrigin()` challenge handling and auto-close on sync.
- **Universal Panel Support**: Works with any standard V2Board / Xboard panel (`/api/v1/user/stat/getTrafficLog` & `/api/v1/user/getSubscribe`).

## Requirements

- macOS 26.0+ (Apple Silicon / arm64)
- Xcode Command Line Tools (`swiftc`)

## Build & Run

```bash
chmod +x build.sh
./build.sh
open /Applications/TrafficWidget.app
```

1. Open the app, click **⋯ → 账号设置**, and enter your panel URL (e.g. `https://panel.example.com`), email, and password.
2. Right-click your Desktop → **Edit Widgets** and search for **Traffic Widget** to add the native WidgetKit widget.

## License

MIT
