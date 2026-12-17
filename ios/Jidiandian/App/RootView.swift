import SwiftUI

/// 应用根视图：一级 tab + 二级页导航栈 + 悬浮液态玻璃底栏。
struct RootView: View {

    @EnvironmentObject private var app: AppState

    var body: some View {
        RootBody(nav: app.nav)
            .environmentObject(app)
    }
}

/// 监听导航状态的根内容：tab / path 变化只重算这一层，不触发各页面因 AppState 变更而整页重算。
private struct RootBody: View {

    @EnvironmentObject private var app: AppState
    @ObservedObject var nav: AppNavigation

    /// 访问过的 tab 常驻内存，切换只切可见性：避免每次重建整页、重绘地图、重解封面缩略图造成卡顿。
    @State private var visited: Set<JddTab> = [.map]

    private var tabItems: [JddTabItem] {
        JddTab.allCases.map { JddTabItem(id: $0.rawValue, label: $0.label, icon: $0.icon) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $nav.path) {
                ZStack {
                    MapScreen().tabLayer(nav.tab == .map)
                    if visited.contains(.plans) {
                        PlansScreen().tabLayer(nav.tab == .plans)
                    }
                    if visited.contains(.album) {
                        AlbumScreen().tabLayer(nav.tab == .album)
                    }
                    if visited.contains(.profile) {
                        ProfileScreen().tabLayer(nav.tab == .profile)
                    }
                    if visited.contains(.studios) {
                        StudiosScreen(
                            onOpen: { kind in app.push(.workshop(kind, nil)) },
                            onOpenPlate: { app.push(.plate) }
                        )
                        .tabLayer(nav.tab == .studios)
                    }
                }
                // 各页自带页头，一级页不占用系统导航栏
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: JddRoute.self) { route in
                    destination(route)
                }
            }

            // 只有一级 tab 显示底栏；任何二级页都隐去
            if nav.path.isEmpty {
                JddTabBar(items: tabItems, current: nav.tab.rawValue) { key in
                    if let tab = JddTab(rawValue: key) {
                        app.select(tab)
                    }
                }
                .padding(.bottom, 12)
                .transition(.opacity)
            }
        }
        .onChange(of: nav.tab) { tab in
            visited.insert(tab)
        }
        .onAppear {
            visited.insert(nav.tab)
        }
    }

    @ViewBuilder
    private func destination(_ route: JddRoute) -> some View {
        switch route {
        case .mapFull:
            MapFullScreen()
        case let .ticketDetail(id):
            TicketDetailView(recordId: id)
        case let .planDetail(id):
            PlanDetailView(planId: id)
        case let .workshop(kind, editingId):
            workshop(kind, editingId: editingId)
        case .plate:
            PlateWorkshopView()
        }
    }

    @ViewBuilder
    private func workshop(_ kind: WorkshopKind, editingId: String?) -> some View {
        let editing = editingId.flatMap { app.tickets.record(id: $0) }
        switch kind {
        case .rail: RailWorkshopView(editing: editing)
        case .flight: FlightWorkshopView(editing: editing)
        case .transit: TransitWorkshopView(editing: editing)
        case .venue: VenueWorkshopView(editing: editing)
        }
    }
}

private extension View {
    func tabLayer(_ visible: Bool) -> some View {
        self
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
            .zIndex(visible ? 1 : 0)
    }
}
