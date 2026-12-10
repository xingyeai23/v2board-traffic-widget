import SwiftUI
import AppKit

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragNSView { DragNSView() }
    func updateNSView(_ nsView: DragNSView, context: Context) {}

    final class DragNSView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
}

@available(macOS 26.0, *)
struct LiquidGlassWidgetView: View {
    @ObservedObject var fetcher: TrafficFetcher
    let onOpenWebView: () -> Void
    let onTogglePinMode: () -> Void
    let onClose: () -> Void
    let isPinnedToDesktop: Bool

    private var todayItem: DailyTrafficItem? {
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        return fetcher.dailyItems.first(where: { $0.id == fmt.string(from: Date()) }) ?? fetcher.dailyItems.first
    }

    private var recent7Days: [DailyTrafficItem] { Array(fetcher.dailyItems.prefix(7).reversed()) }
    private var recent5Days: [DailyTrafficItem] { Array(fetcher.dailyItems.prefix(5)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar.padding(.bottom, 16)
            if fetcher.showSettings {
                settingsSection
            } else if !recent7Days.isEmpty {
                heroSection
                hairline
                chartSection
                hairline
                historySection
            } else {
                statusSection
            }
        }
        .padding(20)
        .frame(width: 344)
        .background(WindowDragArea())
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .padding(12)
        .fixedSize(horizontal: true, vertical: true)
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("流量统计").font(.system(size: 15, weight: .semibold))
                subtitleView
            }
            Spacer()
            HStack(spacing: 4) {
                iconButton(systemName: isPinnedToDesktop ? "pin.fill" : "pin", tint: isPinnedToDesktop ? .accentColor : .secondary, help: isPinnedToDesktop ? "取消置顶" : "窗口置顶", action: onTogglePinMode)
                iconButton(systemName: "arrow.clockwise", tint: .secondary, help: "立即刷新", action: { fetcher.refresh() })
                Menu {
                    Button("打开网页 / 登录验证") { onOpenWebView() }
                    Button(fetcher.showSettings ? "返回流量面板" : "账号设置") {
                        withAnimation(.easeOut(duration: 0.18)) { fetcher.showSettings.toggle() }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(width: 26, height: 26).contentShape(Circle())
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("更多选项")
                iconButton(systemName: "xmark", tint: .secondary, help: "隐藏窗口", action: onClose)
            }
        }
    }

    private func iconButton(systemName: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName).font(.system(size: 12, weight: .medium)).foregroundStyle(tint).frame(width: 26, height: 26).contentShape(Circle())
        }.buttonStyle(.plain).help(help)
    }

    @ViewBuilder
    private var subtitleView: some View {
        switch fetcher.syncState {
        case .idle: Text("准备同步").font(.system(size: 11)).foregroundStyle(.secondary)
        case .unconfigured: Text("请先配置面板网址与账号").font(.system(size: 11)).foregroundStyle(.secondary)
        case .loading(let msg): Text(msg).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        case .needsChallenge: Text("需要人机验证，请在更多菜单打开网页").font(.system(size: 11, weight: .medium)).foregroundStyle(.orange).lineLimit(1)
        case .synced(let date): Text("更新于 \(timeString(date))").font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
        case .error(let msg): Text(msg).font(.system(size: 11)).foregroundStyle(.red).lineLimit(1)
        }
    }

    private var heroSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(todayLabelTitle).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    Text(todayItem?.billedFormatted ?? "--").font(.system(size: 36, weight: .bold, design: .rounded)).tracking(-0.8).monospacedDigit()
                }
                Spacer()
                if let item = todayItem {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("↑ \(ByteFormatter.format(item.uploadBytes))")
                        Text("↓ \(ByteFormatter.format(item.downloadBytes))")
                    }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            if let sub = fetcher.subscription, sub.totalBytes > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.primary.opacity(0.1))
                            Capsule().fill(Color.accentColor).frame(width: max(4, geo.size.width * sub.progress))
                        }
                    }.frame(height: 4)
                    HStack {
                        Text("已用 \(sub.usedFormatted) / \(sub.totalFormatted)")
                        Spacer()
                        if let day = sub.resetDay { Text("每月 \(day) 日重置") }
                    }.font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }.padding(.bottom, 16)
    }

    private var chartSection: some View {
        let maxBytes = max(recent7Days.map(\.billedBytes).max() ?? 1, 1)
        let hovered = recent7Days.first(where: { $0.id == fetcher.hoveredDayId })
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近 7 日计费流量").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                if let hovered { Text("\(hovered.dateLabel) · \(hovered.billedFormatted)").font(.system(size: 11.5, weight: .semibold)).monospacedDigit() }
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(recent7Days) { item in
                    let barHeight = max(6, CGFloat(item.billedBytes) / CGFloat(maxBytes) * 60)
                    let isLatest = item.id == recent7Days.last?.id
                    let isHovered = item.id == fetcher.hoveredDayId
                    VStack(spacing: 5) {
                        Text(ByteFormatter.formatCompactGB(item.billedBytes)).font(.system(size: 9.5, weight: .medium)).foregroundStyle(isLatest || isHovered ? .primary : .secondary).monospacedDigit().lineLimit(1)
                        RoundedRectangle(cornerRadius: 4).fill(isLatest ? Color.accentColor : Color.primary.opacity(isHovered ? 0.45 : 0.22)).frame(height: barHeight)
                        Text(item.dateLabel).font(.system(size: 10, weight: isLatest ? .semibold : .regular)).foregroundStyle(isLatest ? .primary : .secondary).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                    .onHover { inside in fetcher.hoveredDayId = inside ? item.id : nil }
                }
            }.frame(height: 96, alignment: .bottom)
        }.padding(.vertical, 14)
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("近期明细").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            VStack(spacing: 7) {
                ForEach(recent5Days) { item in
                    HStack(spacing: 8) {
                        Text(item.id).font(.system(size: 12.5, weight: .medium)).monospacedDigit()
                        if let rate = item.rateText { Text(rate).font(.system(size: 11)).foregroundStyle(.secondary) }
                        Spacer()
                        Text(item.billedFormatted).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                    }
                }
            }
        }.padding(.top, 14)
    }

    @ViewBuilder
    private var statusSection: some View {
        VStack(spacing: 12) {
            switch fetcher.syncState {
            case .unconfigured:
                Text("请填写 V2Board / Xboard 面板地址与账号").font(.system(size: 12)).foregroundStyle(.secondary)
                Button("去设置") { fetcher.showSettings = true }.buttonStyle(.borderedProminent).controlSize(.small)
            case .needsChallenge:
                Text("面板需要人机验证，请在内置网页完成一次点选。").font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("打开网页验证", action: onOpenWebView).buttonStyle(.borderedProminent).controlSize(.small)
            case .error(let msg):
                Text(msg).font(.system(size: 12)).foregroundStyle(.red).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button("重试") { fetcher.reloadFullPage() }.buttonStyle(.bordered).controlSize(.small)
                    Button("打开网页", action: onOpenWebView).buttonStyle(.bordered).controlSize(.small)
                }
            default:
                ProgressView().controlSize(.small)
                Text("正在获取每日计费流量...").font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 28)
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("面板与账号设置").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            TextField("", text: $fetcher.panelURL, prompt: Text(verbatim: "面板地址 (例如 https://panel.example.com)")).textFieldStyle(.roundedBorder).font(.system(size: 12))
            TextField("邮箱", text: $fetcher.email).textFieldStyle(.roundedBorder).font(.system(size: 12))
            SecureField("密码", text: $fetcher.password).textFieldStyle(.roundedBorder).font(.system(size: 12))
            HStack {
                if !fetcher.dailyItems.isEmpty {
                    Button("取消") { withAnimation(.easeOut(duration: 0.18)) { fetcher.showSettings = false } }.buttonStyle(.bordered).controlSize(.small)
                }
                Spacer()
                Button("保存并同步") {
                    withAnimation(.easeOut(duration: 0.18)) { fetcher.showSettings = false }
                    fetcher.reloadFullPage()
                }.buttonStyle(.borderedProminent).controlSize(.small)
            }.padding(.top, 4)
        }
    }

    private var hairline: some View { Rectangle().fill(.primary.opacity(0.08)).frame(height: 1) }

    private var todayLabelTitle: String {
        guard let item = todayItem else { return "今日计费流量" }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        return item.id == fmt.string(from: Date()) ? "今日计费流量" : "\(item.dateLabel) 计费流量"
    }

    private func timeString(_ date: Date) -> String {
        let fmt = DateFormatter(); fmt.dateFormat = "HH:mm"; return fmt.string(from: date)
    }
}
