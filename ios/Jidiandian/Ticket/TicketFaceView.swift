import SwiftUI
import UIKit

/// 票面视图：交给 `TicketFaceRenderer` 用 5.5 的 canvas 渲染器出图。
///
/// 三种状态都如实呈现：出图中（骨架）、成图、失败（说明文案）。
/// 不做任何本地「伪票面」绘制——票面只有 5.5 渲染器一个来源。
struct TicketFaceView: View {

    let record: TicketRecord
    var mode: String = "album"
    /// 圆角与投影：工坊预览与详情页共用同一套纸感。
    var corner: CGFloat = 14
    var showsShadow: Bool = true

    @Environment(\.colorScheme) private var scheme
    @State private var image: UIImage?
    @State private var failed = false
    @State private var loading = true

    /// 任务 key 直接使用送进渲染器的完整字段 JSON（不含 thumb/adjust/tk）：
    /// 工坊里改席别、车厢、座位、检票口、姓名、备注、站台等任意字段都会触发重新出图，
    /// 和 `TicketFaceRenderer` 的缓存 key 同一份输入，不会再出现「表单变了票面不变」。
    private var renderKey: String {
        TicketFaceRenderer.renderJson(record) ?? "\(mode)|\(record.id)|\(record.updatedAt ?? 0)"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                    .modifier(FaceShadow(enabled: showsShadow, scheme: scheme))
            } else if failed {
                VStack(spacing: 6) {
                    Text("这张票面暂时没有出图")
                        .font(JddFont.cardTitle)
                        .foregroundColor(c.text)
                    Text("渲染器未就绪或资源缺失；记录本身已完整保存，重新进入或导出时会再试一次。")
                        .font(JddFont.caption)
                        .multilineTextAlignment(.center)
                        .foregroundColor(c.text3)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .background(RoundedRectangle(cornerRadius: corner).fill(c.surface2))
                .overlay(RoundedRectangle(cornerRadius: corner).stroke(c.line2, lineWidth: 1))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: corner)
                        .fill(scheme == .dark ? c.surface2 : Color(hex: 0x132F58, alpha: 0.04))
                    if loading {
                        ProgressView().tint(c.blue)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .overlay(RoundedRectangle(cornerRadius: corner).stroke(c.line2, lineWidth: 1))
            }
        }
        .task(id: renderKey) {
            await load()
        }
    }

    @MainActor
    private func load() async {
        loading = true
        failed = false
        // 工坊实时预览随输入变化，防抖 240ms，避免每敲一个字都排队光栅化
        if mode == "preview" {
            try? await Task.sleep(nanoseconds: 240_000_000)
            if Task.isCancelled { return }
        }
        let out = await TicketFaceRenderer.shared.image(for: record, mode: mode)
        if Task.isCancelled { return }
        image = out
        failed = out == nil
        loading = false
    }
}

private struct FaceShadow: ViewModifier {
    let enabled: Bool
    let scheme: ColorScheme

    func body(content: Content) -> some View {
        if enabled {
            content.jddShadow(8, scheme: scheme)
        } else {
            content
        }
    }
}
