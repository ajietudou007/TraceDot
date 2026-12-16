import SwiftUI
import UIKit

/// 方向锁：默认仅竖屏；全屏地图页临时放开横屏，退出恢复竖屏。
final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .portrait

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        Self.orientationLock
    }
}

@main
@MainActor
struct JidiandianApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject private var settings: AppSettings
    @StateObject private var app: AppState
    @StateObject private var activation = ActivationStore.shared
    @StateObject private var gate = UpdateGate.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let settings = AppSettings()
        _settings = StateObject(wrappedValue: settings)
        _app = StateObject(wrappedValue: AppState(settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if activation.activated {
                        scaledRoot {
                            RootView()
                                .environmentObject(app)
                        }
                        .onAppear {
                            // 底图路径 50 万字符、城市词表 34 万字节：都在后台先热一次，
                            // 进地图页 / 算统计时直接命中缓存。
                            DispatchQueue.global(qos: .userInitiated).async {
                                _ = CityBook.shared
                                ChinaMap.preload()
                            }
                            // 冷启动恢复会话后立即拉一次云端资料，让等级 / 特殊称号（创始用户、测试达人）显示出来
                            if let session = CloudAccountStore.shared.session {
                                Task { await CloudAccountStore.shared.afterLogin(session, settings: settings) }
                            }
                        }
                    } else {
                        ActivationScreen(store: activation)
                    }
                }
                // 强制更新层位于最顶层：遮罩点击不消失，只有装完新版（或复检追平）才放行
                ForceUpdateGateView()
            }
            .preferredColorScheme(settings.colorScheme)
            .tint(JddPalette.of(settings.colorScheme ?? .light).blue)
            .onAppear { gate.onStart() }
        }
        .onChange(of: scenePhase) { phase in
            // 冷启动与回前台静默复检云端凭证 / 强制更新清单；断网时保持现状
            if phase == .active {
                Task { await activation.verify() }
                Task { await CloudAccountStore.shared.refreshProfile() }
                gate.onResume()
            }
        }
    }

    /// 界面大小（80%–110%）：按安卓改 density 的思路，把根视图放在缩小的逻辑画布上再等比放大。
    /// 结构必须保持恒定（始终是同一个 GeometryReader）：如果 100% 与非 100% 分支切换，
    /// 根视图身份会改变，导致设置面板被销毁、自动退回“我的”。
    private func scaledRoot<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
        let s = CGFloat(settings.uiScale) / 100.0
        return GeometryReader { geo in
            content()
                .frame(width: geo.size.width / s, height: geo.size.height / s, alignment: .topLeading)
                .scaleEffect(s, anchor: .topLeading)
        }
    }
}
