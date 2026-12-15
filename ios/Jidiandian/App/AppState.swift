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
    case workshop(WorkshopKind)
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
}

/// 全站状态：tab、二级页栈、两份本地存储。
final class AppState: ObservableObject {

    @Published var tab: JddTab = .map
    @Published var path: [JddRoute] = []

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
            self.tab = .studios
            path.removeAll()
            return
        }
        if self.tab != tab {
            path.removeAll()
        }
        self.tab = tab
    }

    func push(_ route: JddRoute) {
        path.append(route)
    }

    func popToRoot() {
        path.removeAll()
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
        didSet { defaults.set(fontScale, forKey: Key.fontScale) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Key.theme) ?? "auto"
        theme = ["auto", "light", "dark"].contains(stored) ? stored : "auto"
        let name = defaults.string(forKey: Key.profileName) ?? ""
        profileName = name.isEmpty ? "TraceDot用户" : name
        profileAvatar = defaults.string(forKey: Key.profileAvatar) ?? "0"
        fontScale = defaults.object(forKey: Key.fontScale) as? Int ?? 100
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
