<div align="center">

# V2Board / Xboard Traffic Widget for macOS

**原生 macOS Liquid Glass 流量统计悬浮窗 & WidgetKit 桌面小组件**
*A native macOS Liquid Glass floating dashboard and WidgetKit desktop widget for V2Board / Xboard panels.*

![macOS](https://img.shields.io/badge/macOS-26.0%2B-000000?style=flat-square&logo=apple&logoColor=white)
![Arch](https://img.shields.io/badge/Arch-Apple%20Silicon%20%28arm64%29-333333?style=flat-square)
![SwiftUI](https://img.shields.io/badge/SwiftUI-Liquid%20Glass-007AFF?style=flat-square)
![WidgetKit](https://img.shields.io/badge/WidgetKit-Small%20%7C%20Medium%20%7C%20Large-34C759?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)

[简体中文](#简体中文) · [English](#english)

</div>

---

## 📸 界面预览 / Screenshots

<table>
  <tr>
    <td align="center" width="38%">
      <img src="assets/app-floating.png" alt="Floating Liquid Glass Window" width="250" /><br/>
      <sub><b>Liquid Glass 悬浮窗</b><br/>置顶 · 倍率明细 · 账号设置</sub>
    </td>
    <td align="center" width="62%">
      <img src="assets/widget-large.png" alt="Large Widget" width="250" /><br/>
      <sub><b>大尺寸桌面小组件 (Large)</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="assets/widget-small.png" alt="Small Widget" width="160" /><br/>
      <sub><b>小尺寸桌面小组件 (Small)</b></sub>
    </td>
    <td align="center">
      <img src="assets/widget-medium.png" alt="Medium Widget" width="320" /><br/>
      <sub><b>中尺寸桌面小组件 (Medium)</b></sub>
    </td>
  </tr>
</table>

---

<a id="简体中文"></a>

## 简体中文

### ✨ 核心特性

- **原生 Liquid Glass 界面**：基于 macOS 26+ SwiftUI `.glassEffect()` 打造，支持无边框悬浮窗拖拽、窗口置顶、菜单栏常驻及等宽数字排版。
- **真·WidgetKit 桌面小组件**：原生支持**小（Small）/ 中（Medium）/ 大（Large）**三种尺寸，通过本地快照服务与 App Group 与主程序实时同步。
- **每日计费流量与倍率统计**：自动按日聚合上行/下行与节点倍率（如 `0.1x`、`2.0x`），展示今日计费流量、近 7 日柱状图与周期总配额进度。
- **Cloudflare 自动过盾**：内置 `WKWebView` 自动处理 Cloudflare 5 秒盾与中英文安全验证页；仅当需要手动点选时自动弹出验证窗口，通过并同步完成后自动关闭。
- **通用面板支持与本地隐私**：适配标准 V2Board / Xboard 面板；账号、密码与流量缓存仅保存在本机 `UserDefaults`，不经过任何第三方服务器。

### 📋 环境要求

- **系统**：macOS 26.0+（Apple Silicon / `arm64`）
- **编译工具**：Xcode Command Line Tools（系统自带 `swiftc` 即可，无需完整 Xcode）

### 🚀 编译与安装

```bash
git clone https://github.com/xingyeai23/v2board-traffic-widget.git
cd v2board-traffic-widget
chmod +x build.sh
./build.sh /Applications/TrafficWidget.app
open /Applications/TrafficWidget.app
```

`build.sh` 会编译主程序与 `TrafficWidgetExtension.appex` 插件，完成本地 ad-hoc 签名并输出到指定路径（默认为 `/Applications/TrafficWidget.app`）。

### 🛠 使用方法

1. 打开应用后，点击右上角 **··· → 账号设置**，填写面板地址（例如 `https://panel.example.com`）、邮箱和密码，点击 **保存并同步**。
2. 若目标站点开启了 Cloudflare 人机验证或登录图形验证码，在弹出的网页窗口中完成一次验证即可，同步成功后窗口会自动关闭。
3. 添加桌面小组件：在 macOS 桌面空白处右键 → **编辑小组件** → 搜索 **流量统计 / Traffic Widget**，选择小、中或大尺寸拖到桌面。

### 🔌 面板兼容性

- **开箱即用**：绝大多数标准 V2Board / Xboard 面板（`/api/v1/passport/auth/login`、`/api/v1/user/stat/getTrafficLog`、`/api/v1/user/getSubscribe`）。
- **需手动登录一次**：开启了登录图形验证码或 2FA 的面板，可在弹出的网页窗口中手动登录一次以获取会话凭证。
- **暂不支持**：SSPanel-UIM、3x-ui、Marzban、Hiddify 等非 V2Board / Xboard 架构面板。

---

<a id="english"></a>

## English

### ✨ Features

- **Native Liquid Glass UI**: Built with macOS 26+ SwiftUI `.glassEffect()`, with borderless window dragging, always-on-top pinning, menu bar controls, and tabular figures.
- **Native WidgetKit Extension**: Small, Medium, and Large desktop widgets, synced with the app through a local snapshot server and an App Group.
- **Daily Billed Traffic & Rate Breakdown**: Aggregates daily upload/download usage together with node multipliers (e.g. `0.1x`, `2.0x`), and renders today's billed traffic, a 7-day bar chart, and billing-cycle quota progress.
- **Cloudflare Challenge Handling**: An embedded `WKWebView` handles Cloudflare interstitials and both English and Chinese challenge pages automatically. An interactive window opens only when manual interaction is required, then closes itself once the sync succeeds.
- **Broad Panel Support, Local-First Privacy**: Works with standard V2Board / Xboard panels. Credentials and traffic cache stay in the local `UserDefaults` and never leave your Mac.

### 📋 Requirements

- macOS 26.0+ (Apple Silicon / `arm64`)
- Xcode Command Line Tools (`swiftc`; a full Xcode installation is not required)

### 🚀 Build & Run

```bash
git clone https://github.com/xingyeai23/v2board-traffic-widget.git
cd v2board-traffic-widget
chmod +x build.sh
./build.sh /Applications/TrafficWidget.app
open /Applications/TrafficWidget.app
```

`build.sh` compiles the main app and the `TrafficWidgetExtension.appex` bundle, ad-hoc signs them, and writes the result to the given path (defaults to `/Applications/TrafficWidget.app`).

### 🛠 Usage

1. Click **··· → 账号设置** in the floating widget, enter your panel URL (e.g. `https://panel.example.com`), email, and password, then click **保存并同步**.
2. If the panel uses a Cloudflare challenge or a login CAPTCHA, complete it once in the web window that appears; the window closes automatically after a successful sync.
3. To add the desktop widget: right-click your Desktop → **Edit Widgets** → search for **Traffic Widget**, then drag a Small, Medium, or Large widget onto the Desktop.

### 🔌 Panel Compatibility

- **Ready to use**: most standard V2Board / Xboard panels (`/api/v1/passport/auth/login`, `/api/v1/user/stat/getTrafficLog`, `/api/v1/user/getSubscribe`).
- **One manual login**: panels with a login CAPTCHA or 2FA — sign in once in the web window to obtain a session token.
- **Not supported**: SSPanel-UIM, 3x-ui, Marzban, Hiddify, and other non-V2Board / Xboard architectures.

---

## 📄 License

[MIT](LICENSE)
