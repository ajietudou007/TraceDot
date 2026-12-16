import Photos
import SwiftUI
import UIKit

/// S03 全屏地图：真横屏、左侧数据栏 + 右侧等比放大的同一张图（对齐安卓 `MapFullScreen`）。
struct MapFullScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var selected = ""
    @State private var mapPaneSize: CGSize = .zero
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private var stats: MapStats {
        app.cachedStats(key: "all") { MapStatsBuilder.build(app.records) }
    }

    var body: some View {
        let s = stats
        ZStack(alignment: .bottom) {
            (scheme == .dark ? JddPalette.of(scheme).bg : Color(hex: 0xF7FAFF))
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar(s)
                GeometryReader { geo in
                    let panelW = min(248, max(196, geo.size.width * 0.26))
                    HStack(spacing: 12) {
                        dataPanel(s, width: panelW)
                        GeometryReader { paneGeo in
                            FullMapRightPane(
                                stats: s,
                                selected: $selected,
                                scheme: scheme,
                                skipIntro: false
                            )
                            .onAppear { mapPaneSize = paneGeo.size }
                            .onChange(of: paneGeo.size) { newValue in mapPaneSize = newValue }
                        }
                    }
                    .padding(12)
                }
            }

            if let toast {
                JddToastBanner(text: toast)
                    .padding(.bottom, 18)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            enterLandscape()
            if selected.isEmpty {
                selected = s.pins.contains { $0.name == "北京" }
                    ? "北京"
                    : (s.pins.max(by: { $0.count < $1.count })?.name ?? "")
            }
        }
        .onDisappear {
            exitLandscape()
        }
    }

    // MARK: - 顶栏

    private func topBar(_ s: MapStats) -> some View {
        let c = JddPalette.of(scheme)
        let dark = scheme == .dark
        return HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: JddIcon.chevronLeft)
                        .font(.system(size: 12, weight: .semibold))
                    Text("退出全屏")
                        .font(JddFont.button)
                        .kerning(0.96)
                }
                .foregroundColor(c.text)
                .padding(.leading, 7)
                .padding(.trailing, 11)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 10).fill(dark ? c.surface2 : Color.white))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("退出全屏")

            VStack(alignment: .leading, spacing: 3) {
                Text("行程地图")
                    .font(JddFont.detailTitle)
                    .foregroundColor(c.text)
                Text("\(s.range) · \(s.total) 张票根")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            mfButton("重置视角") {
                selected = s.pins.contains { $0.name == "北京" }
                    ? "北京"
                    : (s.pins.max(by: { $0.count < $1.count })?.name ?? "")
            }
            mfButton("导出图片") { exportImage(s) }
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(dark ? c.bg.opacity(0.96) : Color.white.opacity(0.985))
    }

    private func mfButton(_ title: String, action: @escaping () -> Void) -> some View {
        let c = JddPalette.of(scheme)
        return Button(action: action) {
            Text(title)
                .font(JddFont.button)
                .kerning(0.96)
                .foregroundColor(c.text2)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(scheme == .dark ? c.surface2 : Color.white))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(c.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 左侧数据栏

    private func dataPanel(_ s: MapStats, width: CGFloat) -> some View {
        let c = JddPalette.of(scheme)
        let dark = scheme == .dark
        let visitedPins = s.pins.filter { $0.count > 0 }.sorted { $0.count > $1.count }
        return VStack(alignment: .leading, spacing: 0) {
            Text("行程概览")
                .font(JddFont.eyebrow)
                .foregroundColor(c.text3)
            HStack(alignment: .bottom, spacing: 2) {
                Text("\(s.lit)")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(c.text)
                Text("座城市")
                    .font(JddFont.caption)
                    .foregroundColor(c.text2)
                    .padding(.bottom, 2)
            }
            .padding(.top, 5)

            VStack(spacing: 0) {
                mfStat("票根", "\(s.total)", "张")
                mfStat("累计里程", fmtInt(s.km), "公里")
                mfStat("跨城", "\(s.trips)", "段")
            }
            .padding(.top, 6)

            Text("去过的城市")
                .font(JddFont.eyebrow)
                .foregroundColor(c.text3)
                .padding(.top, 10)
                .padding(.bottom, 3)

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(visitedPins.indices, id: \.self) { i in
                        let pin = visitedPins[i]
                        HStack {
                            Text(pin.name)
                                .font(JddFont.caption)
                                .foregroundColor(c.text)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("\(pin.count) 张")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                        }
                        .padding(.vertical, 5)
                    }
                    if visitedPins.isEmpty {
                        Text("还没有点亮的城市")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                    }
                }
            }
            .scrollIndicators(.hidden)

            Text("点城市钉可高亮 · 退出后保留选择")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .padding(.top, 4)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(width: width, height: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(dark ? c.surface.opacity(0.90) : Color.white.opacity(0.82))
        )
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.line, lineWidth: 1))
    }

    private func mfStat(_ label: String, _ value: String, _ unit: String) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(spacing: 0) {
            HStack(alignment: .bottom) {
                Text(label)
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                Spacer()
                HStack(alignment: .bottom, spacing: 2) {
                    Text(value)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundColor(c.text)
                    Text(unit)
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.bottom, 1)
                }
            }
            .padding(.vertical, 3)
            Rectangle().fill(c.line2).frame(height: 1)
        }
    }

    // MARK: - 导出 / 提示 / 横屏

    private func exportImage(_ s: MapStats) {
        let size = mapPaneSize.width > 10 ? mapPaneSize : CGSize(width: 560, height: 320)
        let content = FullMapRightPane(
            stats: s,
            selected: .constant(selected),
            scheme: scheme,
            skipIntro: true
        )
        .frame(width: size.width, height: size.height)
        .environment(\.colorScheme, scheme)

        let renderer = ImageRenderer(content: content)
        renderer.scale = UIScreen.main.scale
        guard let img = renderer.uiImage else {
            showToast("导出失败")
            return
        }
        Task { @MainActor in
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                showToast("未获得相册权限，无法导出")
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: img)
                }
                showToast("已导出到相册")
            } catch {
                showToast("导出失败")
            }
        }
    }

    private func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [text] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if !Task.isCancelled, toast == text { toast = nil }
        }
    }

    private func enterLandscape() {
        AppDelegate.orientationLock = .landscape
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape)) { _ in }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    private func exitLandscape() {
        AppDelegate.orientationLock = .portrait
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }
}

/// 右侧地图区：放大的中国地图 + 紧凑图例 + 南海诸岛附图 + 注脚。
/// 同时用作「导出图片」的渲染内容。
private struct FullMapRightPane: View {
    let stats: MapStats
    @Binding var selected: String
    let scheme: ColorScheme
    var skipIntro: Bool = false

    var body: some View {
        let c = JddPalette.of(scheme)
        let dark = scheme == .dark
        ZStack {
            (dark ? c.bg : Color(hex: 0xF7FAFF))

            ChinaMapView(stats: stats, selected: $selected, full: true, fillHeight: true, skipIntro: skipIntro)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 左下：紧凑图例
            VStack {
                Spacer()
                HStack {
                    compactLegend(c, dark: dark)
                        .padding(.leading, 9)
                        .padding(.bottom, 9)
                    Spacer()
                }
            }

            // 右下：附图 + 注脚
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Text("示意图 · 依据公开地理边界")
                            .font(.system(size: 9))
                            .kerning(0.7)
                            .foregroundColor(c.text3)
                        NanhaiInset(width: 96)
                    }
                    .padding(.trailing, 10)
                    .padding(.bottom, 10)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func compactLegend(_ c: JddPalette, dark: Bool) -> some View {
        HStack(spacing: 8) {
            legendItem(fill: .white, stroke: c.line3, strokeWidth: 1.2, size: 7, label: "未到访")
            legendItem(fill: Color(hex: 0xF2913E), stroke: .white.opacity(0.9), strokeWidth: 2.5, size: 8, label: "到过 1–2")
            legendItem(fill: Color(hex: 0xE0552A), stroke: .white.opacity(0.9), strokeWidth: 2.5, size: 9, label: "常来 3–4")
            legendItem(fill: Color(hex: 0xB23A1B), stroke: .white.opacity(0.9), strokeWidth: 2.5, size: 10, label: "主场 5+")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(dark ? c.surface.opacity(0.94) : Color.white.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(c.line, lineWidth: 1))
    }

    private func legendItem(
        fill: Color,
        stroke: Color,
        strokeWidth: CGFloat,
        size: CGFloat,
        label: String
    ) -> some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 5) {
            Circle()
                .fill(fill)
                .overlay(Circle().stroke(stroke, lineWidth: strokeWidth))
                .frame(width: size, height: size)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(c.text2)
                .lineLimit(1)
        }
    }
}
