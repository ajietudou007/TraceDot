import SwiftUI
import UIKit

/// 系统分享面板（对应安卓 `Intent.ACTION_SEND` / `ShareSheet`）。
struct JddShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 空状态：图标 + 标题 + 说明。
struct JddEmptyState: View {
    let title: String
    let subtitle: String
    var icon: String = "tray"
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .regular))
                .foregroundColor(c.text3)
                .frame(width: 56, height: 56)
                .background(Circle().fill(c.surface2))
            Text(title)
                .font(JddFont.cardTitle)
                .foregroundColor(c.text)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
    }
}

/// 输入框样式：圆角 10、surface 底、聚焦蓝边。
struct JddInputModifier: ViewModifier {
    var focused: Bool = false
    var mono: Bool = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let c = JddPalette.of(scheme)
        content
            .font(mono ? .system(size: 14, weight: .regular).monospacedDigit() : JddFont.body)
            .foregroundColor(c.text)
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 10).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? c.blue : c.line, lineWidth: 1))
    }
}

extension View {
    func jddInput(focused: Bool = false, mono: Bool = false) -> some View {
        modifier(JddInputModifier(focused: focused, mono: mono))
    }
}

/// 页面内提示条（对应安卓 Toast）。
struct JddToastBanner: View {
    let text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Text(text)
            .font(JddFont.bodySm)
            .foregroundColor(c.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Capsule().fill(c.surface2))
            .overlay(Capsule().stroke(c.line2, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
    }
}

/// 二级页顶栏：返回 + 标题 + 右侧自定义按钮。
struct JddDetailBar<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.colorScheme) private var scheme

    init(title: String, onBack: @escaping () -> Void, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.onBack = onBack
        self.trailing = trailing
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 10) {
            JddIconButton(icon: JddIcon.chevronLeft, desc: "返回", tint: c.navy) { onBack() }
            Text(title)
                .font(JddFont.detailTitle)
                .foregroundColor(c.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, JddSpace.pageH)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }
}

extension JddDetailBar where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) {
        self.init(title: title, onBack: onBack) { EmptyView() }
    }
}

/// 当前展示在顶层的控制器：用于调起系统分享 / 打开链接等。
enum JddSystem {

    @MainActor
    static func presentShare(_ items: [Any]) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              let root = scene.keyWindow?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY, width: 1, height: 1)
        }
        top.present(vc, animated: true)
    }

    @MainActor
    static func openURL(_ raw: String) {
        guard let url = URL(string: raw), !raw.isEmpty else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - 数字格式（与安卓 ReportScreen / 原型 fmt 对齐）

enum JddNumber {

    /// 整数或一位小数，带千分位（`%,d` / `%,.1f`）。
    static func grouped(_ v: Double) -> String {
        if v == v.rounded() {
            return fmtInt(v)
        }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.1f", v)
    }

    /// 金额：两位小数，去尾零与小数点。
    static func money(_ v: Double) -> String {
        var s = String(format: "%.2f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        let intVal = Int(parts.first.map(String.init) ?? "0") ?? 0
        let intText = fmtInt(Double(intVal))
        return parts.count > 1 ? "\(intText).\(parts[1])" : intText
    }

    /// 折线图刻度：≥1000 用 k。
    static func moneyShort(_ v: Double) -> String {
        if v >= 1000 {
            return "¥" + String(format: "%.1fk", v / 1000)
        }
        return "¥" + String(format: "%.0f", v)
    }
}
