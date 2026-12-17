import SwiftUI

// MARK: - 字段模型

/// 工坊表单字段。key 与 `TicketRecord` 的字段名对齐，提交时按 key 取值。
/// 与安卓 `WorkshopKit.kt` 的 WsField / RoadField 同一套语义。
enum WsFieldKind: Equatable {
    case text
    case number
    case time
    case date
    case options([String])
}

struct WsField: Identifiable {
    let key: String
    let label: String
    var placeholder: String = ""
    var required: Bool = false
    var mono: Bool = false
    /// 独占一行（原点原型里的 span2）
    var full: Bool = false
    var kind: WsFieldKind = .text

    var id: String { key }

    init(_ key: String, _ label: String, placeholder: String = "", required: Bool = false,
         mono: Bool = false, full: Bool = false, kind: WsFieldKind = .text) {
        self.key = key
        self.label = label
        self.placeholder = placeholder
        self.required = required
        self.mono = mono
        self.full = full
        self.kind = kind
    }
}

struct WsSection: Identifiable {
    let title: String
    let en: String
    let fields: [WsField]

    var id: String { title }

    init(_ title: String, en: String = "", fields: [WsField]) {
        self.title = title
        self.en = en
        self.fields = fields
    }
}

// MARK: - 取值辅助

/// 表单值容器：所有输入都是字符串，提交时按需窄化成 double / int。
struct WsValues {
    var raw: [String: String] = [:]

    subscript(key: String) -> String {
        get { raw[key] ?? "" }
        set { raw[key] = newValue }
    }

    func text(_ key: String) -> String? {
        let v = (raw[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? nil : v
    }

    func double(_ key: String) -> Double? {
        guard let v = text(key) else { return nil }
        return Double(v.replacingOccurrences(of: ",", with: ""))
    }

    func int(_ key: String) -> Int? {
        guard let v = text(key) else { return nil }
        return Int(v)
    }
}

// MARK: - 日期文本

enum WsDate {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func string(_ date: Date) -> String { formatter.string(from: date) }

    static func date(_ text: String) -> Date? {
        formatter.date(from: text.trimmingCharacters(in: .whitespaces))
    }

    static func today() -> String { string(Date()) }
}

// MARK: - iOS 设置风格基础件

/// 分组列表页底色：浅色用系统分组灰、深色回落深底，保留极淡品牌氛围。
struct WsGroupedBackground: View {
    let scheme: ColorScheme

    var body: some View {
        ZStack {
            (scheme == .dark ? Color(hex: 0x0B1017) : Color(hex: 0xF2F4F8)).ignoresSafeArea()
            if scheme == .dark {
                RadialGradient(
                    colors: [Color(hex: 0x5E9EFF, alpha: 0.14), .clear],
                    center: UnitPoint(x: 0.85, y: 0.03),
                    startRadius: 8,
                    endRadius: 340
                )
                .ignoresSafeArea()
            } else {
                RadialGradient(
                    colors: [Color(hex: 0x5E9EFF, alpha: 0.10), .clear],
                    center: UnitPoint(x: 0.85, y: 0.03),
                    startRadius: 8,
                    endRadius: 360
                )
                .ignoresSafeArea()
            }
        }
    }
}

/// 设置风格分组：小标题在上、圆角卡片居中、说明脚注在下（对应系统「设置」的分组列表）。
struct WsGroupBox<Content: View>: View {
    let title: String
    var footer: String = ""
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme

    init(_ title: String, footer: String = "", @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(JddFont.groupTitle)
                .kerning(0.72)
                .foregroundColor(c.text2)
                .padding(.horizontal, 14)

            VStack(spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.card))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(c.line2, lineWidth: 0.8))
            .jddShadow(1.5, scheme: scheme)

            if !footer.isEmpty {
                Text(footer)
                    .font(.system(size: 11 * JddFont.scale))
                    .foregroundColor(c.text3)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, 1)
            }
        }
        .padding(.horizontal, 16)
    }
}

/// 行间细分隔线：左侧缩进 16，和系统设置列表一致。
struct WsDivider: View {
    var inset: CGFloat = 16
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Rectangle()
            .fill(c.line2)
            .frame(height: 0.6)
            .padding(.leading, inset)
    }
}

/// 预览限位框：固定高度的预览区，内部等比缩放并居中，
/// 避免长票面占半屏、短水牌只露一条。
struct WsPreviewBox<Content: View>: View {
    var height: CGFloat = 210
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .frame(height: height)
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.card))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(c.line2, lineWidth: 0.8))
            .jddShadow(1.5, scheme: scheme)
            .padding(.horizontal, 16)
            .padding(.top, 10)
    }
}

/// 设置风格行：左侧标题、右侧内容（值 / 输入 / 选择），最小高 46。
struct WsRow<Content: View>: View {
    let label: String
    var required: Bool = false
    var minHeight: CGFloat = 46
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 15 * JddFont.scale))
                    .foregroundColor(c.text)
                if required {
                    Text("*")
                        .font(.system(size: 15 * JddFont.scale))
                        .foregroundColor(c.orange)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .layoutPriority(1)

            Spacer(minLength: 8)

            content()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: minHeight)
    }
}

// MARK: - 工坊骨架（iOS 设置风格）

/// 工坊通用骨架：顶栏 + 票面预览 + 票面参数分组 + 分节设置卡 + 吸底保存。
struct WorkshopScaffold<Params: View, Form: View>: View {

    let title: String
    let preview: TicketRecord
    let serial: String
    let editing: Bool
    var error: String?
    let onBack: () -> Void
    let onSave: () -> Void
    var onExport: (() -> Void)? = nil
    @ViewBuilder var params: () -> Params
    @ViewBuilder var form: () -> Form

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(spacing: 0) {
            topBar

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    WsPreviewBox {
                        TicketFaceView(record: preview, mode: "preview", corner: 14)
                    }

                    WsGroupBox("票面参数") {
                        params()
                    }

                    form()

                    if let error {
                        Text(error)
                            .font(JddFont.bodySm)
                            .foregroundColor(c.danger)
                            .padding(.horizontal, 16)
                    }

                    Text("票根编号 \(serial) · 存入后进入珍藏册与账本")
                        .font(JddFont.caption)
                        .kerning(0.8)
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                }
                .padding(.bottom, 26)
            }
            .scrollIndicators(.hidden)

            saveBar
        }
        .background(WsGroupedBackground(scheme: scheme))
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var topBar: some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 8) {
            JddIconButton(icon: JddIcon.chevronLeft, desc: "返回") { onBack() }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(JddFont.sectionTitle)
                    .kerning(0.8)
                    .foregroundColor(c.navy)
                Text(editing ? "编辑既有票根" : "新建票根 · 实时渲染")
                    .font(JddFont.caption)
                    .kerning(0.8)
                    .foregroundColor(c.text3)
            }
            Spacer(minLength: 4)
            if let onExport {
                JddIconButton(icon: JddIcon.download, desc: "导出票面到相册", tint: c.blue) {
                    onExport()
                }
            } else {
                Color.clear.frame(width: 38, height: 38)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var saveBar: some View {
        let c = JddPalette.of(scheme)
        return VStack(spacing: 0) {
            Rectangle().fill(c.line2).frame(height: 1)
            JddButton(title: editing ? "保存修改" : "存入珍藏册", icon: JddIcon.check) { onSave() }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
        }
        .background(c.bg.opacity(0.94))
    }
}

// MARK: - 表单字段（设置风格单列行）

/// 字段分组：每行一条设置项，行间细分隔线。
struct WsFieldRows: View {

    let fields: [WsField]
    @Binding var values: WsValues

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(fields.enumerated()), id: \.element.id) { index, field in
                WsFieldRow(field: field, values: $values)
                if index < fields.count - 1 {
                    WsDivider()
                }
            }
        }
    }
}

private struct WsFieldRow: View {

    let field: WsField
    @Binding var values: WsValues
    @Environment(\.colorScheme) private var scheme

    private var value: Binding<String> {
        Binding(
            get: { values[field.key] },
            set: { values[field.key] = $0 }
        )
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        switch field.kind {
        case .date:
            WsRow(label: field.label, required: field.required) {
                dateControl(c)
            }
        case let .options(options):
            WsRow(label: field.label, required: field.required) {
                optionsControl(c, options: options)
            }
        default:
            WsRow(label: field.label, required: field.required) {
                TextField(
                    "",
                    text: value,
                    prompt: Text(field.placeholder.isEmpty ? "未填写" : field.placeholder)
                        .foregroundColor(c.text3)
                )
                .font(field.mono
                      ? .system(size: 15 * JddFont.scale, weight: .regular).monospacedDigit()
                      : .system(size: 15 * JddFont.scale))
                .foregroundColor(c.text)
                .multilineTextAlignment(.trailing)
                .keyboardType(field.kind == .number ? .decimalPad : .default)
                .autocorrectionDisabled()
                .frame(maxWidth: 232, alignment: .trailing)
            }
        }
    }

    private func dateControl(_ c: JddPalette) -> some View {
        HStack(spacing: 8) {
            if values[field.key].isEmpty {
                Button("今天") { values[field.key] = WsDate.today() }
                    .font(.system(size: 13 * JddFont.scale, weight: .medium))
                    .foregroundColor(c.blue)
            }
            DatePicker(
                "",
                selection: Binding(
                    get: { WsDate.date(values[field.key]) ?? Date() },
                    set: { values[field.key] = WsDate.string($0) }
                ),
                displayedComponents: .date
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }

    private func optionsControl(_ c: JddPalette, options: [String]) -> some View {
        let current = values[field.key]
        return Menu {
            ForEach(options, id: \.self) { option in
                Button(option) { values[field.key] = option }
            }
        } label: {
            HStack(spacing: 4) {
                Text(current.isEmpty ? (field.placeholder.isEmpty ? "请选择" : field.placeholder) : current)
                    .font(.system(size: 15 * JddFont.scale))
                    .foregroundColor(current.isEmpty ? c.text3 : c.text2)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(c.text3)
            }
        }
    }
}

// MARK: - 样式选择（票面模板 / 票种）

/// 票面模板 / 主题色选择：卡片内一行标题 + 横向芯片条。
struct WsStyleChips: View {

    let title: String
    let options: [(String, String)]
    @Binding var selection: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.system(size: 15 * JddFont.scale))
                .foregroundColor(c.text)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(options.indices, id: \.self) { index in
                        let option = options[index]
                        JddChip(text: option.1, active: selection == option.0) { selection = option.0 }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 分段选择（票种切换）：系统设置风格——浅灰轨道 + 白色选中滑块。
struct WsSegmented: View {

    let labels: [String]
    @Binding var selected: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 2) {
            ForEach(labels, id: \.self) { label in
                let on = label == selected
                Button {
                    selected = label
                } label: {
                    Text(label)
                        .font(.system(size: 13 * JddFont.scale, weight: on ? .semibold : .regular))
                        .foregroundColor(on ? c.text : c.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(c.card)
                                    .shadow(color: Color.black.opacity(scheme == .dark ? 0.4 : 0.12), radius: 2, y: 1)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.surface3))
    }
}

// MARK: - 提交辅助

enum WorkshopSave {

    /// 统一的入册写回：补 id / 时间戳 / 缩略图，然后交给 TicketStore。
    @MainActor
    static func commit(_ draft: TicketRecord, original: TicketRecord?, to app: AppState) async -> String {
        var record = draft
        if let original {
            record.id = original.id
            record.createdAt = original.createdAt ?? Int64(Date().timeIntervalSince1970 * 1000)
            record.addedAt = original.addedAt
        } else {
            record.id = UUID().uuidString.lowercased()
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            record.createdAt = now
            record.addedAt = now
        }
        record.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        record.sample = original?.sample
        // 封面流首帧：先用 5.5 渲染器出缩略图，失败也不阻塞入册
        record.thumb = await TicketFaceRenderer.shared.thumbDataURL(for: record) ?? original?.thumb
        app.tickets.save(record)
        return record.id
    }
}
