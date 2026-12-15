import SwiftUI

/// 应用根视图：一级 tab + 二级页导航栈 + 悬浮液态玻璃底栏。
struct RootView: View {

    @EnvironmentObject private var app: AppState

    private var tabItems: [JddTabItem] {
        JddTab.allCases.map { JddTabItem(id: $0.rawValue, label: $0.label, icon: $0.icon) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $app.path) {
                rootContent
                    // 各页自带页头，一级页不占用系统导航栏
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: JddRoute.self) { route in
                        destination(route)
                    }
            }

            // 只有一级 tab 显示底栏；任何二级页都隐去
            if app.path.isEmpty {
                JddTabBar(items: tabItems, current: app.tab.rawValue) { key in
                    if let tab = JddTab(rawValue: key) {
                        app.select(tab)
                    }
                }
                .padding(.bottom, 12)
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        switch app.tab {
        case .map:
            MapScreen()
        case .plans:
            PlansScreen()
        case .album:
            AlbumScreen()
        case .profile:
            ProfileScreen()
        case .studios:
            StudiosScreen { kind in app.push(.workshop(kind)) }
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
        case let .workshop(kind):
            WorkshopPlaceholderView(kind: kind)
        }
    }
}
