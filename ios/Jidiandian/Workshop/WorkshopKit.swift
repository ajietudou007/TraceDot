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

// MARK: - 工坊骨架

/// 原型 S09 的通用骨架：顶栏（返回 / 居中标题 / 实时状态）+ 吸顶票面 + 票面参数 + 分节字段卡 + 吸底保存。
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
                VStack(alignment: .leading, spacing: 14) {
                    // 吸顶票面：与安卓一致，票面在滚动区最上方，顶栏吸顶不随页面滚走
                    TicketFaceView(record: preview, mode: "preview", corner: 12)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)

                    paramsCard
                    form()

                    if let error {
                        Text(error)
                            .font(JddFont.caption)
                            .foregroundColor(c.danger)
                            .padding(.horizontal, 4)
                    }

                    Text("票根编号 \(serial) · 存入后进入珍藏册与账本")
                        .font(JddFont.caption)
                        .kerning(0.8)
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            saveBar
        }
        .background(JddPageBackground(scheme: scheme))
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var topBar: some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 10) {
            JddIconButton(icon: JddIcon.chevronLeft, desc: "返回") { onBack() }
            Spacer(minLength: 0)
            VStack(spacing: 1) {
                Text(title)
                    .font(JddFont.sectionTitle)
                    .kerning(0.7)
                    .foregroundColor(c.text)
                Text(editing ? "编辑既有票根" : "新建票根")
                    .font(JddFont.caption)
                    .kerning(1.2)
                    .foregroundColor(c.text3)
            }
            Spacer(minLength: 0)
            if let onExport {
                JddIconButton(icon: JddIcon.download, desc: "导出票面到相册", tint: c.blue) {
                    onExport()
                }
            } else {
                Color.clear.frame(width: 38, height: 38)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var paramsCard: some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                JddSectionHead(title: "票面参数")
                Spacer(minLength: 0)
                Text("实时渲染")
                    .font(JddFont.eyebrow)
                    .kerning(1.6)
                    .foregroundColor(c.text3)
            }
            params()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .padding(.horizontal, 16)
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

// MARK: - 表单字段

struct WsFieldGrid: View {

    let fields: [WsField]
    @Binding var values: WsValues
    @Environment(\.colorScheme) private var scheme

    /// 按原型分行：`full` 独占一行，其余两两成行。
    private var rows: [[WsField]] {
        var out: [[WsField]] = []
        var buffer: [WsField] = []
        for f in fields {
            if f.full {
                if !buffer.isEmpty { out.append(buffer); buffer = [] }
                out.append([f])
            } else {
                buffer.append(f)
                if buffer.count == 2 { out.append(buffer); buffer = [] }
            }
        }
        if !buffer.isEmpty { out.append(buffer) }
        return out
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                HStack(alignment: .top, spacing: 10) {
                    ForEach(row) { field in
                        WsFieldInput(field: field, values: $values)
                    }
                    if row.count == 1 && !row[0].full {
                        Spacer(minLength: 0).frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}

private struct WsFieldInput: View {

    let field: WsField
    @Binding var values: WsValues
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool

    private var value: Binding<String> {
        Binding(
            get: { values[field.key] },
            set: { values[field.key] = $0 }
        )
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                Text(field.label)
                    .font(JddFont.caption)
                    .kerning(0.8)
                    .foregroundColor(c.text3)
                if field.required {
                    Text("*").font(JddFont.caption).foregroundColor(c.orange)
                }
                Spacer(minLength: 0)
            }

            switch field.kind {
            case .date:
                dateField(c)
            case let .options(options):
                optionsField(c, options: options)
            default:
                TextField(field.placeholder.isEmpty ? field.label : field.placeholder, text: value)
                    .font(field.mono ? .system(size: 14, weight: .regular).monospacedDigit() : JddFont.body)
                    .foregroundColor(c.text)
                    .keyboardType(field.kind == .number ? .decimalPad : .default)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .padding(.horizontal, 10)
                    .frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 10).fill(c.surface))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? c.blue : c.line, lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dateField(_ c: JddPalette) -> some View {
        HStack(spacing: 6) {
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
            if values[field.key].isEmpty {
                Button("今天") { values[field.key] = WsDate.today() }
                    .font(JddFont.caption)
                    .foregroundColor(c.blue)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 42)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.line, lineWidth: 1))
    }

    private func optionsField(_ c: JddPalette, options: [String]) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button(option) { values[field.key] = option }
            }
        } label: {
            HStack(spacing: 4) {
                Text(values[field.key].isEmpty ? (field.placeholder.isEmpty ? "请选择" : field.placeholder) : values[field.key])
                    .font(JddFont.body)
                    .foregroundColor(values[field.key].isEmpty ? c.text3 : c.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: JddIcon.chevronDown)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 10).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.line, lineWidth: 1))
        }
    }
}

// MARK: - 样式选择（票面模板 / 票种）

struct WsStyleChips: View {

    let title: String
    let options: [(String, String)]
    @Binding var selection: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(JddFont.caption)
                .kerning(0.8)
                .foregroundColor(JddPalette.of(scheme).text3)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(options.indices, id: \.self) { index in
                        let option = options[index]
                        JddChip(text: option.1, active: selection == option.0) { selection = option.0 }
                    }
                }
            }
        }
    }
}

/// 分段选择（票种切换，原型 .seg）：白底等分格，选中蓝底白字。
struct WsSegmented: View {

    let labels: [String]
    @Binding var selected: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 4) {
            ForEach(labels, id: \.self) { label in
                let on = label == selected
                Button {
                    selected = label
                } label: {
                    Text(label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(on ? .white : c.text)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 9).fill(on ? c.blue : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 13).fill(c.bg))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(c.line, lineWidth: 1))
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
