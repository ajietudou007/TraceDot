import SwiftUI

@main
struct JidiandianApp: App {

    @StateObject private var settings: AppSettings
    @StateObject private var app: AppState

    init() {
        let settings = AppSettings()
        _settings = StateObject(wrappedValue: settings)
        _app = StateObject(wrappedValue: AppState(settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(settings.colorScheme)
                .tint(JddPalette.of(settings.colorScheme ?? .light).blue)
                .onAppear {
                    // 底图路径 50 万字符、城市词表 34 万字节：都在后台先热一次，
                    // 进地图页 / 算统计时直接命中缓存。
                    DispatchQueue.global(qos: .userInitiated).async {
                        _ = CityBook.shared
                        ChinaMap.preload()
                    }
                }
        }
    }
}
