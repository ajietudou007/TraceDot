import Combine
import SwiftUI

/// 一级 tab。顺序与安卓底栏一致：地图 / 计划 / 珍藏 / 我的，工坊是最右侧的加号。
enum JddTab: String, CaseIterable, Identifiable {
    case map, plans, album, profile, studios

    var id: String { rawValue }

    var label: String {
        switch self {
        case .map: return "地图"
        case .plans: return "计划"
        case .album: return "珍藏"
        case .profile: return "我的"
        case .studios: return "工坊"
        }
    }

    var icon: String {
        switch self {
        case .map: return JddIcon.map
        case .plans: return JddIcon.calendar
        case .album: return JddIcon.ticket
        case .profile: return JddIcon.user
        case .studios: return JddIcon.plus
        }
    }
}

/// 二级页路由。
enum JddRoute: Hashable {
    case mapFull
    case ticketDetail(String)
    case planDetail(String)
    /// 工坊：`editing` 有值时为「编辑既有票根」。
    case workshop(WorkshopKind, String?)
    /// 列车水牌制作工坊（V6.3.0）
    case plate
}

enum WorkshopKind: String, Hashable, CaseIterable {
    case rail, flight, transit, venue

    var title: String {
        switch self {
        case .rail: return "火车票工坊"
        case .flight: return "登机牌工坊"
        case .transit: return "交通票据工坊"
        case .venue: return "影演票据工坊"
        }
    }

    /// 按票种的 kind / mode 反查工坊（编辑入口用）。
    static func of(_ record: TicketRecord) -> WorkshopKind {
        switch record.kindValue {
        case "火车": return .rail
        case "航班": return .flight
        case "电影", "景区", "演唱会": return .venue
        default: break
        }
        switch record.mode ?? "" {
        case "train": return .rail
        case "flight": return .flight
        case "movie", "scenic", "concert": return .venue
        default: return .transit
        }
    }
}

/// 导航状态独立出来：切换 tab / 压栈只刷新根容器，不惊动各页面的数据视图重算。
final class AppNavigation: ObservableObject {
    @Published var tab: JddTab = .map
    @Published var path: [JddRoute] = []
}

/// 全站状态：tab、二级页栈、两份本地存储。
final class AppState: ObservableObject {

    let nav = AppNavigation()

    var tab: JddTab {
        get { nav.tab }
        set { nav.tab = newValue }
    }
    var path: [JddRoute] {
        get { nav.path }
        set { nav.path = newValue }
    }

    let tickets: TicketStore
    let plans: PlanStore
    let settings: AppSettings

    private var cancellables: Set<AnyCancellable> = []

    init(tickets: TicketStore = TicketStore(),
         plans: PlanStore = PlanStore(),
         settings: AppSettings = AppSettings()) {
        self.tickets = tickets
        self.plans = plans
        self.settings = settings

        // 两份存储都是独立对象：这里把它们的变更转发给 AppState，
        // 收藏、删除、补算里程后整页才会跟着刷新。
        tickets.objectWillChange
            .merge(with: plans.objectWillChange)
            .sink { [weak self] _ in
                guard let self else { return }
                DispatchQueue.main.async { self.objectWillChange.send() }
            }
            .store(in: &cancellables)
    }

    var records: [TicketRecord] { tickets.records }

    func select(_ tab: JddTab) {
        if tab == .studios {
            // 工坊是加号入口：直接进工坊页（它本身也是一级 tab）
            nav.tab = .studios
            nav.path.removeAll()
            return
        }
        if nav.tab != tab {
            nav.path.removeAll()
        }
        nav.tab = tab
    }

    func push(_ route: JddRoute) {
        nav.path.append(route)
    }

    func popToRoot() {
        nav.path.removeAll()
    }

    /// 外观偏好（主题色 / 字号 / 界面大小）变更后触发全页重绘。
    func notifyAppearance() {
        objectWillChange.send()
    }

    // MARK: - 派生统计缓存

    private var statsCache: [String: (revision: Int, stats: MapStats)] = [:]

    /// 按记录版本号缓存 MapStats：「我的」「地图」「全屏地图」反复重建时不再重复解析城市与聚合。
    func cachedStats(key: String = "all", _ build: () -> MapStats) -> MapStats {
        let rev = tickets.revision
        if let hit = statsCache[key], hit.revision == rev { return hit.stats }
        let value = build()
        if statsCache.count >= 8 { statsCache.removeAll(keepingCapacity: true) }
        statsCache[key] = (rev, value)
        return value
    }

    /// 「预估里程」写回：只补 km 为空的记录。
    func applyEstimates(_ records: [TicketRecord]) {
        for r in records { tickets.save(r) }
    }

    /// 一键补算里程（与安卓 calcKm 同一套估算系数）。
    func estimateAllKm() -> Int {
        var count = 0
        for r in records where (r.km ?? 0) <= 0 {
            guard MapStatsBuilder.routeCities(r) != nil,
                  let km = MapStatsBuilder.estimateKm(r) else { continue }
            var copy = r
            copy.km = Double(km)
            copy.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
            tickets.save(copy)
            count += 1
        }
        return count
    }
}

/// 单值偏好：主题、昵称、头像、字号档位。key 与 5.5 / 安卓 DataStore 对齐。
final class AppSettings: ObservableObject {

    private enum Key {
        static let theme = "jdd-theme.v1"
        static let profileName = "jdd-profile-name.v1"
        static let profileAvatar = "jdd-profile-avatar.v1"
        static let fontScale = "jdd-font-scale.v1"
        static let colorMode = "jdd-color-mode.v1"
        static let uiScale = "jdd-ui-scale.v1"
    }

    @Published var theme: String {
        didSet { defaults.set(theme, forKey: Key.theme) }
    }
    @Published var profileName: String {
        didSet { defaults.set(profileName, forKey: Key.profileName) }
    }
    @Published var profileAvatar: String {
        didSet { defaults.set(profileAvatar, forKey: Key.profileAvatar) }
    }
    @Published var fontScale: Int {
        didSet {
            defaults.set(fontScale, forKey: Key.fontScale)
            JddRuntime.fontScale = Double(fontScale) / 100.0
        }
    }
    @Published var colorMode: String {
        didSet {
            defaults.set(colorMode, forKey: Key.colorMode)
            JddRuntime.colorMode = colorMode
        }
    }
    @Published var uiScale: Int {
        didSet { defaults.set(uiScale, forKey: Key.uiScale) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Key.theme) ?? "auto"
        theme = ["auto", "light", "dark"].contains(stored) ? stored : "auto"
        let name = defaults.string(forKey: Key.profileName) ?? ""
        profileName = name.isEmpty ? "TraceDot用户" : name
        profileAvatar = defaults.string(forKey: Key.profileAvatar) ?? "0"
        let storedFont = defaults.object(forKey: Key.fontScale) as? Int ?? 100
        fontScale = [90, 100, 112, 124].contains(storedFont) ? storedFont : 100
        let storedColor = defaults.string(forKey: Key.colorMode) ?? "dynamic"
        colorMode = JddColorSeed.seed(for: storedColor) != nil || storedColor == "dynamic" ? storedColor : "dynamic"
        let storedUi = defaults.object(forKey: Key.uiScale) as? Int ?? 100
        uiScale = min(110, max(80, storedUi))
        // 在首个视图求值前写入运行时外观，避免首帧用默认色板/字号
        JddRuntime.colorMode = colorMode
        JddRuntime.fontScale = Double(fontScale) / 100.0
    }

    var colorScheme: ColorScheme? {
        switch theme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    /// 票面合计：整数不带小数，四位以上加千分位。
    func displayName(fallback: String) -> String {
        profileName.isEmpty ? fallback : profileName
    }
}
