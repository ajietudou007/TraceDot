import SwiftUI

/// 启动门禁页：与安卓 `ActivationScreen.kt` 同一定位——提交云端激活码才进主界面。
/// iOS 端多给一个「本机体验模式」出口：不上云、不写 token，只用于没有服务端凭证时
/// 先跑通本地票根与票面渲染（README 里写明了它与正式激活的差别）。
struct ActivationScreen: View {

    @ObservedObject var store: ActivationStore

    @Environment(\.colorScheme) private var scheme
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false
    @FocusState private var focused: Bool

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            JddPageBackground(scheme: scheme)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: [c.blue, c.blueDeep],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                            Image(systemName: JddIcon.ticket)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 44, height: 44)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("迹点点")
                                .font(JddFont.pageTitle)
                                .foregroundColor(c.text)
                            Text("TRACE DOT · V\(ActivationStore.appVersion())")
                                .font(JddFont.eyebrow)
                                .kerning(1.6)
                                .foregroundColor(c.text3)
                        }
                    }
                    .padding(.top, 40)

                    Text("输入激活码后开始使用")
                        .font(JddFont.sectionTitle)
                        .foregroundColor(c.text)
                        .padding(.top, 6)

                    if let reason = store.revokeReason {
                        Text("需要重新激活：\(reason)")
                            .font(JddFont.caption)
                            .foregroundColor(c.danger)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(c.dangerSoft))
                    }

                    TextField("激活码", text: $code)
                        .font(.system(size: 15, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12).fill(c.card))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(c.line, lineWidth: 1))

                    if let error {
                        Text(error)
                            .font(JddFont.caption)
                            .foregroundColor(c.danger)
                    }

                    JddButton(title: busy ? "正在验证…" : "激活并进入", icon: JddIcon.check, enabled: !busy) {
                        Task { await submit() }
                    }

                    JddButton(title: "本机体验模式", kind: .secondary, enabled: !busy) {
                        store.startTrial()
                    }

                    Text("体验模式不联网、不写云端凭证：票根、计划、票面渲染都在本机，功能与正式版一致，只是不参与云端账号体系。拿到激活码后可在「我的 → 设置与关于」里重新激活。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.top, 2)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear { focused = true }
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        focused = false
        error = await store.activate(input: code)
        busy = false
    }
}
