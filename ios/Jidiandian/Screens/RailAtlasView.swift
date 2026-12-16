import Photos
import SwiftUI
import UIKit

/// 列车图鉴 tab：表单 + 卡片列表；点卡片打开图集与参数详情。
/// 封面只加载封面图，详情打开才加载完整实拍图集并自动预取前几张大图。
struct AtlasTab: View {

    @ObservedObject var model: QueryModel
    @ObservedObject var state: AtlasQueryState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                QCard(title: "查车型图鉴", en: "ATLAS") {
                    Spacer().frame(height: 10)
                    QField(title: "车型编号或名称", placeholder: "如 CR400AF / CR400BF", text: Binding(
                        get: { model.atlasKw },
                        set: { model.atlasKw = $0.uppercased() }
                    ), keyboard: .asciiCapable) {
                        model.queryAtlas()
                    }
                    Spacer().frame(height: 11)
                    QPrimaryButton("查询车型", loading: state.loading) {
                        model.queryAtlas()
                    }
                    Spacer().frame(height: 8)
                    QHint("数据来自第三方公开图鉴服务（train.idcmoss.cn），按车型编号检索，可能含封面与实拍图集。")
                }

                if state.loading {
                    QLoadingCard(model.atlasKw, "车型资料")
                } else if state.error != nil {
                    QErrorCard(title: state.title ?? "查询失败", message: state.error ?? "")
                } else if let list = state.data {
                    Text("共找到 \(list.count) 个车型")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.horizontal, 2)
                    ForEach(list) { m in
                        Button {
                            state.open = m
                        } label: {
                            atlasCard(m, c)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ATLAS")
                            .font(JddFont.eyebrow)
                            .kerning(1.4)
                            .foregroundColor(c.blueDeep)
                        Text("看看你坐过的车，长什么样")
                            .font(JddFont.sectionTitle)
                            .foregroundColor(c.text)
                        Text("输入车型编号，查封面与实拍图集。")
                            .font(JddFont.bodySm)
                            .foregroundColor(c.text2)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
                }
                Spacer().frame(height: 24)
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $state.open) { m in
            AtlasDetailView(m: m)
        }
    }

    private func atlasCard(_ m: RailGo.AtlasModel, _ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9).fill(c.surface3)
                    if m.cover.isEmpty {
                        TrainArt(color: c.surface3)
                    } else {
                        AsyncImage(url: URL(string: m.cover)) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            case .failure:
                                TrainArt(color: c.surface3)
                            default:
                                TrainArt(color: c.surface3)
                            }
                        }
                    }
                }
                .frame(width: 128, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(c.line2, lineWidth: 1))

                VStack(alignment: .leading, spacing: 5) {
                    Text(m.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(c.navy)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(m.mf)
                        .font(JddFont.caption)
                        .foregroundColor(c.text2)
                        .lineLimit(1)
                    Text("\(m.photos) 张实拍图")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        Text("编号 \(m.code)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(c.text2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .overlay(Capsule().stroke(c.line, lineWidth: 1))
                        Text(m.mf)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(c.text2)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .overlay(Capsule().stroke(c.line, lineWidth: 1))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !m.desc.isEmpty {
                Spacer().frame(height: 9)
                Text(m.desc)
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer().frame(height: 10)
            HStack(spacing: 4) {
                Text("查看图集与参数")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(c.blueDeep)
                Image(systemName: JddIcon.chevronRight)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(c.blueDeep)
                Spacer(minLength: 0)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
    }
}

/// 原生图鉴占位画（无封面 / 加载中 / 加载失败时使用）。
struct TrainArt: View {
    let color: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: [color.opacity(0.55), color.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "tram.fill")
                .font(.system(size: 24, weight: .regular))
                .foregroundColor(.white.opacity(0.55))
        }
    }
}

/// 车型图鉴详情：大图浏览 + 集度 + 参数 + 图集九宫格 + 下载原图。
struct AtlasDetailView: View {

    let m: RailGo.AtlasModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var photos: [RailGo.AtlasPhoto] = []
    @State private var total = 0
    @State private var idx = 0
    @State private var loadingPhotos = false
    @State private var photosError = ""
    @State private var saving = false
    @State private var toast: String?
    @State private var watched = -1

    private var current: RailGo.AtlasPhoto? {
        photos.indices.contains(idx) ? photos[idx] : nil
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack(alignment: .bottom) {
            c.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                // 页头
                HStack(spacing: 10) {
                    JddIconButton(icon: JddIcon.chevronLeft, desc: "关闭", tint: c.navy) { dismiss() }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("车型图鉴")
                            .font(JddFont.sectionTitle)
                            .foregroundColor(c.text)
                        Text("编号 \(m.code) · \(m.mf)")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                    Spacer(minLength: 0)
                    Text("ATLAS")
                        .font(JddFont.eyebrow)
                        .kerning(1.4)
                        .foregroundColor(c.text3)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        viewer(c)
                        infoCard(c)
                        gallery(c)
                        Spacer().frame(height: 26)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 22)
                }
                .scrollIndicators(.hidden)
            }
            if let toast {
                JddToastBanner(text: toast).padding(.bottom, 26)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { reloadPhotos() }
    }

    // MARK: - 大图

    @ViewBuilder
    private func viewer(_ c: JddPalette) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: JddRadius.r4).fill(Color(hex: 0x0E1622))
            // 主图
            if let cur = current {
                AsyncImage(url: URL(string: cur.full)) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                    case .failure:
                        VStack(spacing: 8) {
                            TrainArt(color: Color(hex: 0x1B2A3D))
                            Text("这张图加载失败了，换一张或稍后再试")
                                .font(JddFont.caption)
                                .foregroundColor(.white.opacity(0.7))
                        }
                    default:
                        VStack(spacing: 8) {
                            TrainArt(color: Color(hex: 0x1B2A3D))
                            Text("正在加载大图…")
                                .font(JddFont.caption)
                                .foregroundColor(.white.opacity(0.6))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            } else {
                VStack(spacing: 8) {
                    if loadingPhotos {
                        ProgressView().tint(.white)
                        Text("正在加载图集…").font(JddFont.caption).foregroundColor(.white.opacity(0.7))
                    } else {
                        Text("实拍图加载中…").font(JddFont.caption).foregroundColor(.white.opacity(0.6))
                    }
                }
            }

            // 左上：编号标签；右上：下载原图
            VStack {
                HStack(alignment: .top) {
                    Text("编号 \(m.code)")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                    Spacer(minLength: 0)
                    Button {
                        downloadOriginal()
                    } label: {
                        HStack(spacing: 4) {
                            if saving {
                                ProgressView().scaleEffect(0.6).tint(.white)
                            } else {
                                Image(systemName: "arrow.down.circle").font(.system(size: 11, weight: .semibold))
                            }
                            Text(saving ? "保存中…" : "下载原图")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                    }
                    .buttonStyle(.plain)
                    .disabled(saving || current == nil)
                }
                .padding(10)
                Spacer(minLength: 0)
                HStack {
                    if let cur = current, !cur.caption.isEmpty {
                        Text(cur.caption)
                            .font(JddFont.caption)
                            .foregroundColor(.white.opacity(0.9))
                            .lineLimit(2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.42)))
                    }
                    Spacer(minLength: 0)
                    if !photos.isEmpty {
                        Text("\(idx + 1) / \(photos.count)")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.black.opacity(0.45)))
                    }
                }
                .padding(10)
            }

            // 左右切换
            if photos.count > 1 {
                HStack {
                    viewerArrow("chevron.left", enabled: idx > 0, c: c) { watch(idx - 1) }
                    Spacer(minLength: 0)
                    viewerArrow("chevron.right", enabled: idx < photos.count - 1, c: c) { watch(idx + 1) }
                }
                .padding(.horizontal, 8)
            }
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: JddRadius.r4))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))

        if loadingPhotos {
            Text("正在同步完整图集…")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .padding(.horizontal, 2)
        } else if !photosError.isEmpty {
            Text(photosError)
                .font(JddFont.caption)
                .foregroundColor(c.danger)
                .padding(.horizontal, 2)
        }
    }

    private func viewerArrow(_ icon: String, enabled: Bool, c: JddPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.black.opacity(0.42)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.25)
    }

    // MARK: - 参数

    @ViewBuilder
    private func infoCard(_ c: JddPalette) -> some View {
        QCard(title: m.name, en: "PARAMETERS") {
            Spacer().frame(height: 10)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                      alignment: .leading, spacing: 9) {
                QKv("编号", m.code, c)
                QKv("名称", m.name, c)
                QKv("制造商", m.mf, c)
                QKv("代表色", m.color, c)
                QKv("实拍图", photos.isEmpty ? "\(m.photos) 张" : "\(photos.count) 张（共 \(total) 张）", c)
            }
            if !m.desc.isEmpty {
                Spacer().frame(height: 9)
                QHint(m.desc)
            }
        }
    }

    // MARK: - 图集

    @ViewBuilder
    private func gallery(_ c: JddPalette) -> some View {
        QCard(title: "实拍图集", en: photos.isEmpty ? "\(m.photos) 张" : "\(photos.count) / \(total)") {
            if photos.isEmpty {
                Text(loadingPhotos ? "正在加载图集…" : (photosError.isEmpty ? "封面即当前可用的实拍图。" : photosError))
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text3)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            } else {
                Spacer().frame(height: 10)
                let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 3)
                LazyVGrid(columns: columns, spacing: 7) {
                    ForEach(Array(photos.prefix(180).enumerated()), id: \.offset) { i, ph in
                        let on = i == idx
                        Button {
                            watch(i)
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 9).fill(c.surface3)
                                AsyncImage(url: URL(string: ph.small)) { phase in
                                    switch phase {
                                    case .success(let image):
                                        image.resizable().scaledToFill()
                                    case .failure:
                                        TrainArt(color: c.surface3)
                                    default:
                                        TrainArt(color: c.surface3)
                                    }
                                }
                            }
                            .frame(height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? c.blueDeep : c.line2, lineWidth: on ? 2 : 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer().frame(height: 8)
                QHint("点缩略图切换上方预览；已自动预取前 10 张大图。")
            }
        }
    }

    // MARK: - 图集加载 / 预取

    private func reloadPhotos() {
        let api = m.code
        if api.isEmpty { return }
        loadingPhotos = true
        photosError = ""
        Task {
            do {
                let (t, list) = try await RailGo.atlasPhotos(model: api)
                await MainActor.run {
                    if m.code != api { return }
                    total = t
                    photos = list
                    loadingPhotos = false
                    if idx >= photos.count { idx = 0 }
                    watched = idx
                    prefetch()
                }
            } catch let e as RailGo.RailError {
                await MainActor.run {
                    if m.code != api { return }
                    loadingPhotos = false
                    photosError = e.message
                }
            } catch {
                await MainActor.run {
                    if m.code != api { return }
                    loadingPhotos = false
                    photosError = "图集加载失败，请稍后重试。"
                }
            }
        }
    }

    private func watch(_ next: Int) {
        guard photos.indices.contains(next) else { return }
        idx = next
        watched = next
        prefetch()
    }

    private func prefetch() {
        guard watched >= 0 else { return }
        let start = watched
        let urls = photos.prefix(10).compactMap { $0.full }.filter { !$0.isEmpty }
        let snapshot = urls
        Task.detached(priority: .utility) {
            for s in snapshot {
                guard let url = URL(string: s) else { continue }
                var req = URLRequest(url: url)
                req.timeoutInterval = 12
                _ = try? await URLSession.shared.data(for: req)
            }
        }
        _ = start
    }

    // MARK: - 下载原图到相册

    private func downloadOriginal() {
        guard !saving, let cur = current, let url = URL(string: cur.full) else { return }
        saving = true
        Task {
            do {
                var req = URLRequest(url: url)
                req.timeoutInterval = 25
                let (data, response) = try await URLSession.shared.data(for: req)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200...299).contains(status), let image = UIImage(data: data) else {
                    throw NSError(domain: "atlas", code: status, userInfo: [NSLocalizedDescriptionKey: "这张图的下载地址失效了，换一张试试"])
                }
                let auth = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                guard auth == .authorized || auth == .limited else {
                    throw NSError(domain: "atlas", code: -1, userInfo: [NSLocalizedDescriptionKey: "未获得相册写入权限，请在系统设置里允许「添加照片」"])
                }
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
                await MainActor.run {
                    showToast("已保存到相册")
                }
            } catch {
                await MainActor.run {
                    showToast("保存失败：\(error.localizedDescription)")
                }
            }
            await MainActor.run { saving = false }
        }
    }

    private func showToast(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toast == text { toast = nil }
        }
    }
}
