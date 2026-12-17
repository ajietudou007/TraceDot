import SwiftUI
import UIKit

private func plateColorSwift(_ argb: UInt32) -> Color {
    Color(uiColor: plateColor(argb))
}

private enum PlateSheet: Identifiable {
    case levelList
    case rightList
    case custom(colored: Bool, right: Bool)
    case settings
    case elecFill
    case gallery

    var id: String {
        switch self {
        case .levelList: return "levelList"
        case .rightList: return "rightList"
        case .custom(let colored, let right): return "custom-\(colored)-\(right)"
        case .settings: return "settings"
        case .elecFill: return "elecFill"
        case .gallery: return "gallery"
        }
    }
}

/// 列车水牌制作工坊（功能对齐安卓 V6.3.0：六套车厢水牌 + 四套电子水牌点阵屏）
struct PlateWorkshopView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var st: PlateState = PlateStore.load()
    @State private var error: String?
    @State private var saving = false
    @State private var sheet: PlateSheet?
    @State private var galleryTick = 0

    @State private var group = "car"
    @State private var elec: ElecState = ElecStore.load()
    @State private var elecPlaying = true
    @State private var elecSaving = false
    @State private var elecMp4Busy = false
    @State private var elecProgress = 0
    @State private var elecResetToken = 0

    @State private var previewImage: UIImage?
    @State private var renderTask: Task<Void, Never>?

    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private var curTpl: PlateTpl {
        PlateCatalog.templates[min(max(st.cur, 0), PlateCatalog.templates.count - 1)]
    }
    private var key: String { curTpl.key }
    private var d: [String: String] { st.data[key] ?? PlateCatalog.defaultsFor(key) }
    private var links: [String: String] { PlateCatalog.pinLinks[key] ?? [:] }
    private var elecTpl: ElecTpl {
        ElecCatalog.templates[min(max(elec.cur, 0), ElecCatalog.templates.count - 1)]
    }

    // MARK: - 状态操作

    private func commit(_ nst: PlateState) {
        st = nst
        PlateStore.save(nst)
        error = nil
    }

    private func update(_ block: (inout [String: String]) -> Void) {
        var m = st.data[key] ?? PlateCatalog.defaultsFor(key)
        block(&m)
        var data = st.data
        data[key] = m
        var nst = st
        nst.data = data
        commit(nst)
    }

    private func setFlag(_ k: String, _ v: Bool) {
        update { $0[k] = v ? "1" : "0" }
    }

    private func onCn(_ k: String, _ raw: String, _ max: Int) {
        let v = PlateText.filterStation(raw, max)
        let hasCjk = v.contains { PlateText.isCjk($0) }
        let official = hasCjk ? PlatePinyin.shared.stationPy(v) : nil
        update { m in
            m[k] = v
            if let pk = links[k] {
                if let official {
                    m.removeValue(forKey: "man_\(pk)")
                    m[pk] = official.uppercased()
                } else if hasCjk && m["man_\(pk)"] != "1" {
                    m[pk] = PlatePinyin.shared.translate(v)
                }
            }
        }
    }

    private func onPin(_ k: String, _ raw: String, _ max: Int) {
        let v = PlateText.filterPin(raw, max)
        update { m in
            m[k] = v
            m["man_\(k)"] = "1"
        }
    }

    private func onRegen(_ cnK: String, _ pinK: String) {
        update { m in
            m[pinK] = PlatePinyin.shared.translate(m[cnK] ?? "")
            m.removeValue(forKey: "man_\(pinK)")
        }
    }

    private func onNum(_ k: String, _ raw: String, _ max: Int, _ cnMode: Bool = false) {
        let v = PlateText.filterNum(raw, cnMode: cnMode, max)
        update { $0[k] = v }
    }

    private func commitElec(_ nst: ElecState) {
        elec = nst
        ElecStore.save(nst)
    }

    private func setElec(_ k: String, _ v: String) {
        var f = elec.fields
        f[k] = v
        commitElec(ElecState(cur: elec.cur, fields: f))
    }

    private func showToast(_ s: String) {
        toast = s
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { toast = nil }
        }
    }

    private func clearPlateFields() {
        update { m in
            let keep: Set<String> = ["level", "customLevel", "customColor", "right", "customRightLevel", "customRightColor"]
            for k in Array(m.keys) where !keep.contains(k) { m[k] = "" }
            for k in ["exMode", "diff", "cnNum", "flipped", "align"] where m[k] != nil { m[k] = "0" }
        }
        showToast("已清空当前模板的填写内容")
    }

    private func schedulePreview() {
        renderTask?.cancel()
        let snapKey = key
        let snapD = d
        renderTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 20_000_000)
            if Task.isCancelled { return }
            previewImage = PlateRenderer.render(key: snapKey, d: snapD, outWidth: 1100)
        }
    }

    // MARK: - 保存

    private func doSave() {
        if let err = PlateRules.validate(key, d) {
            error = err
            showToast(err)
            return
        }
        if saving { return }
        let fmt = st.fmt
        let tplName = curTpl.name
        let title = PlateRules.title(key, d)
        let snap = d
        let rk = key
        error = nil
        saving = true
        Task {
            let result: PlateSaveResult? = await Task.detached(priority: .userInitiated) {
                let img = PlateRenderer.render(key: rk, d: snap, outWidth: 2000)
                guard let item = PlateGallery.addFromBitmap(img, tplName: tplName, title: title, fmt: fmt) else {
                    return nil
                }
                let exported = await PlateGallery.exportItem(item)
                return PlateSaveResult(item: item, exported: exported)
            }.value
            await MainActor.run {
                saving = false
                if let result {
                    galleryTick += 1
                    showToast(result.exported
                              ? "已保存为 \(fmt.uppercased()) · 已收入图库并导出到相册"
                              : "已保存为 \(fmt.uppercased()) · 已收入图库（相册未导出）")
                } else {
                    error = "保存失败，请重试"
                    showToast("保存失败，请重试")
                }
            }
        }
    }

    private func doElecGifSave() {
        if elecSaving || elecMp4Busy { return }
        elecSaving = true
        let wasPlaying = elecPlaying
        elecPlaying = false
        let tpl = elecTpl
        let snap = elec.fields
        showToast("正在生成 GIF 动画…")
        Task {
            let data = await Task.detached(priority: .userInitiated) {
                ElecGifEncoder.encode(tplId: tpl.id, fields: snap)
            }.value
            let ok = await PlateGallery.exportImageDataToPhotos(data, fmt: "gif")
            await MainActor.run {
                elecSaving = false
                elecPlaying = wasPlaying
                showToast(ok ? "已保存 GIF · 已导出到相册" : "GIF 导出失败，请检查相册权限")
            }
        }
    }

    private func doElecMp4Save() {
        if elecMp4Busy || elecSaving { return }
        elecMp4Busy = true
        elecProgress = 0
        let wasPlaying = elecPlaying
        elecPlaying = false
        let tpl = elecTpl
        let snap = elec.fields
        showToast("正在导出 MP4 动画…")
        Task {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("plate_elec_export.mp4")
            var ok = false
            do {
                try await Task.detached(priority: .userInitiated) {
                    try await ElecMp4Encoder.encode(tplId: tpl.id, fields: snap, outURL: tmp) { p in
                        Task { @MainActor in elecProgress = p }
                    }
                }.value
                let exported = await PlateGallery.exportVideoToPhotos(tmp)
                try? FileManager.default.removeItem(at: tmp)
                ok = exported
            } catch {
                ok = false
            }
            await MainActor.run {
                elecMp4Busy = false
                elecPlaying = wasPlaying
                showToast(ok ? "已导出 MP4 · 已保存到相册" : "MP4 导出失败，请重试")
            }
        }
    }

    private func elecQuickFillTrain() {
        let no = elec.fields.ps("no").uppercased()
        if let hit = ElecCatalog.demoTrain[no] {
            let cn = "\(hit.0)站—\(hit.1)站"
            let en = "\(ElecCatalog.stationEn(hit.0))—\(ElecCatalog.stationEn(hit.1))"
            var f = elec.fields
            f["cn"] = cn
            f["en"] = en
            commitElec(ElecState(cur: elec.cur, fields: f))
            showToast("已按 \(no) 填好起终点")
        } else {
            sheet = .elecFill
        }
    }

    // MARK: - 页面

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack(alignment: .bottom) {
            WsGroupedBackground(scheme: scheme)

            VStack(spacing: 0) {
                topBar(c)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        previewSection(c)
                        typeGroup(c)
                        if group == "car" {
                            carForm(c)
                        } else {
                            elecForm(c)
                        }
                        Spacer().frame(height: 4)
                    }
                    .padding(.bottom, 18)
                }
                .scrollIndicators(.hidden)

                bottomBar(c)
            }

            if let toast {
                JddToastBanner(text: toast)
                    .padding(.bottom, 96)
                    .transition(.opacity)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if previewImage == nil {
                previewImage = PlateRenderer.render(key: key, d: d, outWidth: 1100)
            }
        }
        .onChange(of: st) { _ in schedulePreview() }
        .sheet(item: $sheet) { s in
            sheetView(s, c)
        }
    }

    private func topBar(_ c: JddPalette) -> some View {
        HStack(spacing: 8) {
            JddIconButton(icon: JddIcon.chevronLeft, desc: "返回") { dismiss() }
            VStack(alignment: .leading, spacing: 2) {
                Text("列车水牌制作")
                    .font(JddFont.sectionTitle)
                    .kerning(1.2)
                    .foregroundColor(c.navy)
                Text(group == "car"
                     ? "\(curTpl.name) · \(curTpl.spec) · 迹点点工坊"
                     : "电子水牌 · \(elecTpl.name) · \(elecTpl.code)")
                    .font(JddFont.caption)
                    .kerning(0.6)
                    .foregroundColor(c.text3)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            JddIconButton(icon: "photo.on.rectangle", desc: "我的水牌图库") { sheet = .gallery }
            JddIconButton(icon: JddIcon.settings, desc: "设置") { sheet = .settings }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private func previewSection(_ c: JddPalette) -> some View {
        let dims = PlateRenderer.dimsOf(key, d)
        let carAspect = CGFloat(PlateRenderer.W) / dims.h
        return VStack(spacing: 0) {
            WsPreviewBox {
                if group == "car" {
                    if let img = previewImage {
                        Image(uiImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(carAspect, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        Color.clear
                            .aspectRatio(carAspect, contentMode: .fit)
                    }
                } else {
                    PlateElecPreview(t: elecTpl, fields: elec.fields, playing: elecPlaying, resetToken: elecResetToken)
                }
            }

            HStack(spacing: 0) {
                Circle().fill(c.blue).frame(width: 5, height: 5)
                Spacer().frame(width: 7)
                Text(group == "car"
                     ? "实时预览 · 修改即刷新"
                     : "点阵屏实时预览 · \(elecPlaying ? "播放中" : "已暂停")")
                    .font(JddFont.caption)
                    .kerning(0.8)
                    .foregroundColor(c.text3)
                Spacer()
                Text(group == "car" ? "\(st.fmt.uppercased()) · 高清导出" : "1200×\(elecTpl.h) · MP4 / GIF")
                    .font(JddFont.caption)
                    .kerning(0.8)
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 16)
            .padding(.top, 7)
            .padding(.bottom, 8)
        }
    }

    /// 水牌类型与模板：设置风格卡片——分段切换 + 横向模板芯片条。
    private func typeGroup(_ c: JddPalette) -> some View {
        WsGroupBox(group == "car" ? "水牌类型 · 6 套模板" : "水牌类型 · 4 套模板") {
            WsSegmented(
                labels: ["车厢水牌", "电子水牌"],
                selected: Binding(
                    get: { group == "car" ? "车厢水牌" : "电子水牌" },
                    set: { group = ($0 == "车厢水牌") ? "car" : "elec" }
                )
            )
            .padding(.horizontal, 12)
            .padding(.top, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    if group == "car" {
                        ForEach(Array(PlateCatalog.templates.enumerated()), id: \.offset) { i, t in
                            JddChip(text: t.name, active: st.cur == i) {
                                if st.cur != i {
                                    var n = st
                                    n.cur = i
                                    commit(n)
                                }
                            }
                        }
                    } else {
                        ForEach(Array(ElecCatalog.templates.enumerated()), id: \.offset) { i, t in
                            JddChip(text: "\(t.tab) · \(t.name)", active: elec.cur == i) {
                                if elec.cur != i {
                                    commitElec(ElecState(cur: i, fields: elec.fields))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
    }

    // MARK: - 底栏

    private func bottomBar(_ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(c.line2).frame(height: 1)
            VStack(alignment: .leading, spacing: 0) {
                if let error {
                    Text(error)
                        .font(JddFont.bodySm)
                        .foregroundColor(c.danger)
                        .padding(.bottom, 6)
                }
                if group == "car" {
                    HStack(alignment: .center, spacing: 10) {
                        Button {
                            doSave()
                        } label: {
                            HStack(spacing: 6) {
                                if saving {
                                    ProgressView().tint(.white).scaleEffect(0.8)
                                } else {
                                    Image(systemName: JddIcon.download).font(.system(size: 13, weight: .semibold))
                                }
                                Text("保存水牌图片 · \(st.fmt.uppercased())")
                                    .font(JddFont.button)
                                    .kerning(0.96)
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: JddRadius.r3, style: .continuous).fill(c.blue))
                            .opacity(saving ? 0.6 : 1)
                        }
                        .buttonStyle(.plain)
                        .disabled(saving)

                        PlateMiniButton(title: "清空", width: 62, enabled: !saving) { clearPlateFields() }
                    }
                    Text("保存后收入「我的水牌图库」并导出到相册")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.top, 7)
                } else {
                    HStack(alignment: .center, spacing: 10) {
                        Button {
                            doElecMp4Save()
                        } label: {
                            HStack(spacing: 6) {
                                if elecMp4Busy {
                                    ProgressView().tint(.white).scaleEffect(0.8)
                                } else {
                                    Image(systemName: JddIcon.download).font(.system(size: 13, weight: .semibold))
                                }
                                Text("保存 MP4").font(JddFont.button).kerning(0.96)
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: JddRadius.r3, style: .continuous).fill(c.blue))
                            .opacity((elecSaving || elecMp4Busy) ? 0.55 : 1)
                        }
                        .buttonStyle(.plain)
                        .disabled(elecSaving || elecMp4Busy)

                        PlateMiniButton(title: "保存 GIF", width: 78, busy: elecSaving,
                                        enabled: !(elecSaving || elecMp4Busy)) { doElecGifSave() }
                    }
                    HStack(spacing: 8) {
                        PlateMiniButton(title: elecPlaying ? "暂停" : "继续") {
                            elecPlaying.toggle()
                        }
                        PlateMiniButton(title: "按车次填起终点") { elecQuickFillTrain() }
                        Spacer(minLength: 0)
                        PlateMiniButton(title: "恢复默认") {
                            elecResetToken += 1
                            elecPlaying = true
                            commitElec(ElecState())
                            showToast("已恢复电子水牌默认内容")
                        }
                    }
                    .padding(.top, 8)
                    Text(elecMp4Busy
                         ? "正在导出 MP4… \(elecProgress)%（H.264 · 30 fps）"
                         : (elecSaving ? "正在生成 GIF…" : "电子水牌实时点阵动画 · 保存 MP4 到相册，或保存 GIF 到相册"))
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.top, 7)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 10)
        }
        .background(c.bg)
    }

    // MARK: - 车厢水牌表单

    @ViewBuilder
    private func carForm(_ c: JddPalette) -> some View {
        switch key {
        case "standard": standardForm(c)
        case "t1": t1Form(c)
        case "t2", "t2a": t2Form(c)
        case "t3": t3Form(c)
        case "t4": t4Form(c)
        default: standardForm(c)
        }
    }

    private func levelValueText(right: Bool, colored: Bool) -> String {
        let dd = d
        let idx = dd.pint(right ? "right" : "level", right ? (colored ? PlateCatalog.defaultLevel : PlateCatalog.defaultRight) : PlateCatalog.defaultLevel)
        if idx == 0 {
            return "\(dd.ps(right ? "customRightLevel" : "customLevel", "快速"))（自定义）"
        }
        if right && !colored {
            let names = PlateCatalog.levelNames
            return (idx - 1 >= 0 && idx - 1 < names.count) ? names[idx - 1] : "快速"
        }
        let p = (idx >= 0 && idx < PlateCatalog.levels.count) ? PlateCatalog.levels[idx] : PlateCatalog.levels[PlateCatalog.defaultLevel]
        return p.showing
    }

    @ViewBuilder
    private func levelCardSingle(_ c: JddPalette) -> some View {
        WsGroupBox("等级与配色", footer: "原版 22 色预设 · 可自定义") {
            PlateSelectRow(
                label: "等级与颜色",
                swatch: plateColorSwift(d.levelInfo().color),
                value: levelValueText(right: false, colored: true)
            ) { sheet = .levelList }
        }
    }

    @ViewBuilder
    private func standardForm(_ c: JddPalette) -> some View {
        let dd = d
        let lv = dd.levelInfo()
        let idx = dd.pint("level", PlateCatalog.defaultLevel)
        WsGroupBox("等级与配色", footer: "原版 22 色预设 · 可自定义") {
            PlateSelectRow(
                label: dd.pflag("diff") ? "左侧等级与颜色" : "等级与颜色",
                swatch: plateColorSwift(lv.color),
                value: levelValueText(right: false, colored: true)
            ) { sheet = .levelList }
            if dd.pflag("diff") {
                WsDivider()
                PlateSelectRow(
                    label: "右侧等级与颜色",
                    swatch: plateColorSwift(dd.rightColoredInfo().color),
                    value: levelValueText(right: true, colored: true)
                ) { sheet = .rightList }
            }
            WsDivider()
            PlateChipFlow(spacing: 8, lineSpacing: 8) {
                JddChip(text: "两侧单独设等级", active: dd.pflag("diff")) { setFlag("diff", !dd.pflag("diff")) }
                JddChip(text: "始发 / 终到站各两行", active: dd.pflag("exMode")) { setFlag("exMode", !dd.pflag("exMode")) }
                JddChip(text: "中文车次", active: dd.pflag("cnNum")) { setFlag("cnNum", !dd.pflag("cnNum")) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }

        WsGroupBox("站名与拼音", footer: dd.pflag("exMode") ? "始发 / 终到各两行" : "") {
            PlateCnField(label: "中文始发站", value: dd.ps("start"), placeholder: "北京南") { onCn("start", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_startEn") == "1" ? "始发站拼音 · 手动" : "始发站拼音 · 自动",
                       value: dd.ps("startEn"), placeholder: "自动生成拼音") { onPin("startEn", $0, 30) }
                onRegen: { onRegen("start", "startEn") }
            WsDivider()
            PlateCnField(label: "中文终到站", value: dd.ps("end"), placeholder: "上海") { onCn("end", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_endEn") == "1" ? "终到站拼音 · 手动" : "终到站拼音 · 自动",
                       value: dd.ps("endEn"), placeholder: "自动生成拼音") { onPin("endEn", $0, 30) }
                onRegen: { onRegen("end", "endEn") }
            if dd.pflag("exMode") {
                WsDivider()
                PlateCnField(label: "中文始发站2", value: dd.ps("startEx"), placeholder: "北京") { onCn("startEx", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_startEnEx") == "1" ? "始发站2拼音 · 手动" : "始发站2拼音 · 自动",
                           value: dd.ps("startEnEx"), placeholder: "自动生成拼音") { onPin("startEnEx", $0, 30) }
                    onRegen: { onRegen("startEx", "startEnEx") }
                WsDivider()
                PlateCnField(label: "中文终到站2", value: dd.ps("endEx"), placeholder: "上海虹桥") { onCn("endEx", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_endEnEx") == "1" ? "终到站2拼音 · 手动" : "终到站2拼音 · 自动",
                           value: dd.ps("endEnEx"), placeholder: "自动生成拼音") { onPin("endEnEx", $0, 30) }
                    onRegen: { onRegen("endEx", "endEnEx") }
            }
        }

        WsGroupBox("车次信息", footer: dd.pflag("cnNum") ? "中文车次" : "字母 + 数字") {
            let cnMode = dd.pflag("cnNum")
            let max = cnMode ? 12 : 8
            PlateField(label: "车次第一行", value: dd.ps("num1"), placeholder: cnMode ? "如 复兴号" : "如 G1", keyboard: .asciiCapable) {
                onNum("num1", $0, max, cnMode)
            }
            WsDivider()
            PlateField(label: "车次第二行", value: dd.ps("num2"), placeholder: cnMode ? "如 动车组" : "选填，如 G2", keyboard: .asciiCapable) {
                onNum("num2", $0, max, cnMode)
            }
        }
    }

    @ViewBuilder
    private func t1Form(_ c: JddPalette) -> some View {
        let dd = d
        levelCardSingle(c)
        WsGroupBox("第一组（左侧）", footer: "始发 → 终到") {
            PlateCnField(label: "中文始发站1", value: dd.ps("s1"), placeholder: "北京") { onCn("s1", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_se1") == "1" ? "始发站1拼音 · 手动" : "始发站1拼音 · 自动",
                       value: dd.ps("se1"), placeholder: "自动生成拼音") { onPin("se1", $0, 30) }
                onRegen: { onRegen("s1", "se1") }
            WsDivider()
            PlateCnField(label: "中文终到站1", value: dd.ps("e1"), placeholder: "上海") { onCn("e1", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_ee1") == "1" ? "终到站1拼音 · 手动" : "终到站1拼音 · 自动",
                       value: dd.ps("ee1"), placeholder: "自动生成拼音") { onPin("ee1", $0, 30) }
                onRegen: { onRegen("e1", "ee1") }
            WsDivider()
            PlateField(label: "车次1第一行", value: dd.ps("n11"), placeholder: "如 G1", keyboard: .asciiCapable) { onNum("n11", $0, 8) }
            WsDivider()
            PlateField(label: "车次1第二行", value: dd.ps("n12"), placeholder: "选填，如 G2", keyboard: .asciiCapable) { onNum("n12", $0, 8) }
        }
        WsGroupBox("第二组（右侧）", footer: "始发 → 终到") {
            PlateCnField(label: "中文始发站2", value: dd.ps("s2"), placeholder: "南京") { onCn("s2", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_se2") == "1" ? "始发站2拼音 · 手动" : "始发站2拼音 · 自动",
                       value: dd.ps("se2"), placeholder: "自动生成拼音") { onPin("se2", $0, 30) }
                onRegen: { onRegen("s2", "se2") }
            WsDivider()
            PlateCnField(label: "中文终到站2", value: dd.ps("e2"), placeholder: "杭州") { onCn("e2", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_ee2") == "1" ? "终到站2拼音 · 手动" : "终到站2拼音 · 自动",
                       value: dd.ps("ee2"), placeholder: "自动生成拼音") { onPin("ee2", $0, 30) }
                onRegen: { onRegen("e2", "ee2") }
            WsDivider()
            PlateField(label: "车次2第一行", value: dd.ps("n21"), placeholder: "如 G3", keyboard: .asciiCapable) { onNum("n21", $0, 8) }
            WsDivider()
            PlateField(label: "车次2第二行", value: dd.ps("n22"), placeholder: "选填，如 G4", keyboard: .asciiCapable) { onNum("n22", $0, 8) }
        }
    }

    @ViewBuilder
    private func t2Form(_ c: JddPalette) -> some View {
        let dd = d
        let flipped = dd.pflag("flipped")
        WsGroupBox("等级与配色", footer: "原版 22 色预设 · 可自定义") {
            PlateSelectRow(
                label: "等级与颜色",
                swatch: plateColorSwift(dd.levelInfo().color),
                value: levelValueText(right: false, colored: true)
            ) { sheet = .levelList }
            WsDivider()
            VStack(alignment: .leading, spacing: 6) {
                JddChip(text: "左右翻转排布", active: flipped) { setFlag("flipped", !flipped) }
                Text(flipped ? "当前：左侧一始发，右侧两终到" : "当前：左侧两始发，右侧一终到")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        WsGroupBox("站名与拼音") {
            if !flipped {
                PlateCnField(label: "中文始发站1", value: dd.ps("s1"), placeholder: "北京") { onCn("s1", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_se1") == "1" ? "始发站1拼音 · 手动" : "始发站1拼音 · 自动",
                           value: dd.ps("se1"), placeholder: "自动生成拼音") { onPin("se1", $0, 30) }
                    onRegen: { onRegen("s1", "se1") }
                WsDivider()
                PlateCnField(label: "中文始发站2", value: dd.ps("s2"), placeholder: "北京西") { onCn("s2", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_se2") == "1" ? "始发站2拼音 · 手动" : "始发站2拼音 · 自动",
                           value: dd.ps("se2"), placeholder: "自动生成拼音") { onPin("se2", $0, 30) }
                    onRegen: { onRegen("s2", "se2") }
                WsDivider()
                PlateCnField(label: "中文终到站", value: dd.ps("e1"), placeholder: "上海") { onCn("e1", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_ee1") == "1" ? "终到站拼音 · 手动" : "终到站拼音 · 自动",
                           value: dd.ps("ee1"), placeholder: "自动生成拼音") { onPin("ee1", $0, 30) }
                    onRegen: { onRegen("e1", "ee1") }
            } else {
                PlateCnField(label: "中文始发站", value: dd.ps("s1"), placeholder: "北京") { onCn("s1", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_se1") == "1" ? "始发站拼音 · 手动" : "始发站拼音 · 自动",
                           value: dd.ps("se1"), placeholder: "自动生成拼音") { onPin("se1", $0, 30) }
                    onRegen: { onRegen("s1", "se1") }
                WsDivider()
                PlateCnField(label: "中文终到站1", value: dd.ps("e1"), placeholder: "上海") { onCn("e1", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_ee1") == "1" ? "终到站1拼音 · 手动" : "终到站1拼音 · 自动",
                           value: dd.ps("ee1"), placeholder: "自动生成拼音") { onPin("ee1", $0, 30) }
                    onRegen: { onRegen("e1", "ee1") }
                WsDivider()
                PlateCnField(label: "中文终到站2", value: dd.ps("e2"), placeholder: "上海虹桥") { onCn("e2", $0, 4) }
                WsDivider()
                PlateField(label: dd.ps("man_ee2") == "1" ? "终到站2拼音 · 手动" : "终到站2拼音 · 自动",
                           value: dd.ps("ee2"), placeholder: "自动生成拼音") { onPin("ee2", $0, 30) }
                    onRegen: { onRegen("e2", "ee2") }
            }
        }
        WsGroupBox("车次信息", footer: "字母 + 数字") {
            PlateField(label: "车次第一行", value: dd.ps("n1"), placeholder: "如 G1", keyboard: .asciiCapable) { onNum("n1", $0, 8) }
            WsDivider()
            PlateField(label: "车次第二行", value: dd.ps("n2"), placeholder: "选填，如 G2", keyboard: .asciiCapable) { onNum("n2", $0, 8) }
        }
    }

    @ViewBuilder
    private func t3Form(_ c: JddPalette) -> some View {
        let dd = d
        WsGroupBox("等级与配色", footer: "左带色 · 右仅名称") {
            PlateSelectRow(
                label: "左侧主等级（带颜色）",
                swatch: plateColorSwift(dd.levelInfo().color),
                value: levelValueText(right: false, colored: true)
            ) { sheet = .levelList }
            WsDivider()
            PlateSelectRow(
                label: "右侧等级（仅名称）",
                swatch: nil,
                value: levelValueText(right: true, colored: false)
            ) { sheet = .rightList }
            WsDivider()
            PlateChipFlow(spacing: 8, lineSpacing: 8) {
                JddChip(text: "三站等宽对齐", active: dd.pflag("align")) { setFlag("align", !dd.pflag("align")) }
                JddChip(text: "底部附加条", active: dd.pflag("exMode")) { setFlag("exMode", !dd.pflag("exMode")) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        WsGroupBox("站名与拼音", footer: "三站：始发 → 终到/始发 → 终到") {
            PlateCnField(label: "中文始发站", value: dd.ps("s"), placeholder: "北京") { onCn("s", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_se") == "1" ? "始发站拼音 · 手动" : "始发站拼音 · 自动",
                       value: dd.ps("se"), placeholder: "自动生成拼音") { onPin("se", $0, 30) }
                onRegen: { onRegen("s", "se") }
            WsDivider()
            PlateCnField(label: "中文终到/始发站", value: dd.ps("m"), placeholder: "上海") { onCn("m", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_me") == "1" ? "终到/始发站拼音 · 手动" : "终到/始发站拼音 · 自动",
                       value: dd.ps("me"), placeholder: "自动生成拼音") { onPin("me", $0, 30) }
                onRegen: { onRegen("m", "me") }
            WsDivider()
            PlateCnField(label: "中文终到站", value: dd.ps("e"), placeholder: "杭州") { onCn("e", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_ee") == "1" ? "终到站拼音 · 手动" : "终到站拼音 · 自动",
                       value: dd.ps("ee"), placeholder: "自动生成拼音") { onPin("ee", $0, 30) }
                onRegen: { onRegen("e", "ee") }
        }
        WsGroupBox("左侧路徽车次", footer: "第一组") {
            PlateField(label: "车次第一行", value: dd.ps("n11"), placeholder: "如 G1", keyboard: .asciiCapable) { onNum("n11", $0, 8) }
            WsDivider()
            PlateField(label: "车次第二行", value: dd.ps("n12"), placeholder: "选填，如 G2", keyboard: .asciiCapable) { onNum("n12", $0, 8) }
        }
        WsGroupBox("右侧路徽车次", footer: "第二组") {
            PlateField(label: "车次第一行", value: dd.ps("n21"), placeholder: "如 G3", keyboard: .asciiCapable) { onNum("n21", $0, 8) }
            WsDivider()
            PlateField(label: "车次第二行", value: dd.ps("n22"), placeholder: "选填，如 G4", keyboard: .asciiCapable) { onNum("n22", $0, 8) }
        }
        if dd.pflag("exMode") {
            WsGroupBox("底部附加条", footer: "附加始发 → 附加终到 + 附加车次") {
                PlateCnField(label: "附加始发站", value: dd.ps("es"), placeholder: "北京南") { onCn("es", $0, 4) }
                WsDivider()
                PlateCnField(label: "附加终到站", value: dd.ps("eEx"), placeholder: "上海虹桥") { onCn("eEx", $0, 4) }
                WsDivider()
                PlateField(label: "附加车次", value: dd.ps("ne"), placeholder: "如 G123", keyboard: .asciiCapable) { onNum("ne", $0, 8) }
            }
        }
    }

    @ViewBuilder
    private func t4Form(_ c: JddPalette) -> some View {
        let dd = d
        WsGroupBox("等级与配色", footer: "左带色 · 右仅名称") {
            PlateSelectRow(
                label: dd.pflag("exMode") ? "顶条左侧等级（带颜色）" : "左侧等级（带颜色）",
                swatch: plateColorSwift(dd.levelInfo().color),
                value: levelValueText(right: false, colored: true)
            ) { sheet = .levelList }
            WsDivider()
            PlateSelectRow(
                label: dd.pflag("exMode") ? "顶条右侧等级（仅名称）" : "右侧等级（仅名称）",
                swatch: nil,
                value: levelValueText(right: true, colored: false)
            ) { sheet = .rightList }
            WsDivider()
            PlateChipFlow(spacing: 8, lineSpacing: 8) {
                JddChip(text: "附加等级顶条", active: dd.pflag("exMode")) { setFlag("exMode", !dd.pflag("exMode")) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        WsGroupBox("第一组（左侧）", footer: "始发 → 终到") {
            PlateCnField(label: "中文始发站1", value: dd.ps("s1"), placeholder: "北京") { onCn("s1", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_se1") == "1" ? "始发站1拼音 · 手动" : "始发站1拼音 · 自动",
                       value: dd.ps("se1"), placeholder: "自动生成拼音") { onPin("se1", $0, 30) }
                onRegen: { onRegen("s1", "se1") }
            WsDivider()
            PlateCnField(label: "中文终到站1", value: dd.ps("e1"), placeholder: "上海") { onCn("e1", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_ee1") == "1" ? "终到站1拼音 · 手动" : "终到站1拼音 · 自动",
                       value: dd.ps("ee1"), placeholder: "自动生成拼音") { onPin("ee1", $0, 30) }
                onRegen: { onRegen("e1", "ee1") }
            WsDivider()
            PlateField(label: "车次1第一行", value: dd.ps("n11"), placeholder: "如 G1", keyboard: .asciiCapable) { onNum("n11", $0, 8) }
            WsDivider()
            PlateField(label: "车次1第二行", value: dd.ps("n12"), placeholder: "选填，如 G2", keyboard: .asciiCapable) { onNum("n12", $0, 8) }
        }
        WsGroupBox("第二组（右侧）", footer: "始发 → 终到") {
            PlateCnField(label: "中文始发站2", value: dd.ps("s2"), placeholder: "南京") { onCn("s2", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_se2") == "1" ? "始发站2拼音 · 手动" : "始发站2拼音 · 自动",
                       value: dd.ps("se2"), placeholder: "自动生成拼音") { onPin("se2", $0, 30) }
                onRegen: { onRegen("s2", "se2") }
            WsDivider()
            PlateCnField(label: "中文终到站2", value: dd.ps("e2"), placeholder: "杭州") { onCn("e2", $0, 4) }
            WsDivider()
            PlateField(label: dd.ps("man_ee2") == "1" ? "终到站2拼音 · 手动" : "终到站2拼音 · 自动",
                       value: dd.ps("ee2"), placeholder: "自动生成拼音") { onPin("ee2", $0, 30) }
                onRegen: { onRegen("e2", "ee2") }
            WsDivider()
            PlateField(label: "车次2第一行", value: dd.ps("n21"), placeholder: "如 G3", keyboard: .asciiCapable) { onNum("n21", $0, 8) }
            WsDivider()
            PlateField(label: "车次2第二行", value: dd.ps("n22"), placeholder: "选填，如 G4", keyboard: .asciiCapable) { onNum("n22", $0, 8) }
        }
    }

    // MARK: - 电子水牌表单

    @ViewBuilder
    private func elecForm(_ c: JddPalette) -> some View {
        let f = elec.fields
        WsGroupBox("车次与车厢", footer: "车次 / 车厢号 / 排号 / 时刻直接显示在点阵屏上") {
            PlateField(label: "车次", value: f.ps("no"), placeholder: "G1", keyboard: .asciiCapable) {
                setElec("no", PlateText.filterNum($0, cnMode: false, 8))
            }
            WsDivider()
            PlateField(label: "车厢号", value: f.ps("car"), placeholder: "1", keyboard: .numberPad) {
                setElec("car", String($0.filter { $0.isNumber }.prefix(4)))
            }
            WsDivider()
            PlateField(label: "起始排号", value: f.ps("seatA"), placeholder: "1", keyboard: .numberPad) {
                setElec("seatA", String($0.filter { $0.isNumber }.prefix(4)))
            }
            WsDivider()
            PlateField(label: "结束排号", value: f.ps("seatB"), placeholder: "10", keyboard: .numberPad) {
                setElec("seatB", String($0.filter { $0.isNumber }.prefix(4)))
            }
            WsDivider()
            PlateField(label: "时刻（CRH3C／380B 用）", value: f.ps("time"), placeholder: "12:25", keyboard: .asciiCapable) {
                let filtered = $0.filter { ch in ch.isNumber || ch == ":" || ch == "：" }.replacingOccurrences(of: "：", with: ":")
                setElec("time", String(filtered.prefix(5)))
            }
        }
        WsGroupBox("屏显内容", footer: "中英文按各自秒数循环滚动") {
            PlateField(label: "中文内容", value: f.ps("cn"), placeholder: "北京南站—上海虹桥站") {
                setElec("cn", String($0.prefix(60)))
            }
            WsDivider()
            PlateField(label: "英文内容", value: f.ps("en"), placeholder: "Beijingnan Station—Shanghaihongqiao Station", keyboard: .asciiCapable) {
                setElec("en", String($0.prefix(90)))
            }
            WsDivider()
            PlateField(label: "中文时长（秒）", value: f.ps("cnDur"), placeholder: "10", keyboard: .numberPad) {
                setElec("cnDur", String($0.filter { $0.isNumber }.prefix(2)))
            }
            WsDivider()
            PlateField(label: "英文时长（秒）", value: f.ps("enDur"), placeholder: "10", keyboard: .numberPad) {
                setElec("enDur", String($0.filter { $0.isNumber }.prefix(2)))
            }
            WsDivider()
            PlateChipFlow(spacing: 8, lineSpacing: 8) {
                JddChip(text: "中英文滚动显示", active: (f["scroll"] ?? "1") != "0") {
                    setElec("scroll", (f["scroll"] ?? "1") != "0" ? "0" : "1")
                }
                JddChip(text: "显示电显外框", active: (f["frame"] ?? "1") != "0") {
                    setElec("frame", (f["frame"] ?? "1") != "0" ? "0" : "1")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    // MARK: - 弹层

    @ViewBuilder
    private func sheetView(_ s: PlateSheet, _ c: JddPalette) -> some View {
        switch s {
        case .levelList:
            levelListSheet(colored: true, forRight: false)
        case .rightList:
            levelListSheet(colored: key == "standard", forRight: true)
        case .custom(let colored, let right):
            PlateCustomEditorSheet(
                colored: colored,
                initialLevel: d.ps(right ? "customRightLevel" : "customLevel", "快速"),
                initialColor: d.ps(right ? "customRightColor" : "customColor", "#ff3145")
            ) { lv, hex in
                update { m in
                    if right {
                        m["right"] = "0"
                        m["customRightLevel"] = lv
                        if colored { m["customRightColor"] = hex }
                    } else {
                        m["level"] = "0"
                        m["customLevel"] = lv
                        m["customColor"] = hex
                    }
                }
                sheet = nil
            }
        case .settings:
            PlateSettingsSheet(
                fmt: st.fmt,
                onFmt: { f in
                    var n = st
                    n.fmt = f
                    commit(n)
                },
                onClearAll: {
                    PlateStore.resetAll()
                    ElecStore.reset()
                    PlateGallery.clear()
                    st = PlateState()
                    elec = ElecState()
                    elecResetToken += 1
                    elecPlaying = true
                    galleryTick += 1
                    sheet = nil
                    showToast("已清空全部草稿与图库")
                }
            )
        case .elecFill:
            PlateElecFillSheet { from, to in
                let cn = "\(from)站—\(to)站"
                let en = "\(ElecCatalog.stationEn(from))—\(ElecCatalog.stationEn(to))"
                var f = elec.fields
                f["cn"] = cn
                f["en"] = en
                commitElec(ElecState(cur: elec.cur, fields: f))
                sheet = nil
                showToast("已填入起终点：\(cn)")
            }
        case .gallery:
            PlateGallerySheet()
        }
    }

    private func levelListSheet(colored: Bool, forRight: Bool) -> some View {
        let def = forRight ? (colored ? PlateCatalog.defaultLevel : PlateCatalog.defaultRight) : PlateCatalog.defaultLevel
        let cur = d.pint(forRight ? "right" : "level", def)
        let title = forRight ? (colored ? "选择右侧等级与颜色" : "选择右侧等级名称") : "选择等级与颜色"
        let subtitle = forRight
            ? (colored ? "与左侧相同的一套配色预设" : "右侧只显示等级名称，不套颜色")
            : "原版 22 个配色预设 · 索引 0 为自定义等级文字与颜色"
        return PlateSheetShell(title: title, subtitle: subtitle, detents: [.large]) {
            VStack(spacing: 0) {
                PlateLevelOptionRow(
                    color: nil,
                    title: "自定义…",
                    subtitle: cur == 0
                        ? "当前：\(d.ps(forRight ? "customRightLevel" : "customLevel", "快速"))（使用中）"
                        : (forRight && !colored ? "手动输入 2 或 4 个汉字" : "手动输入 2 或 4 个汉字并自选颜色"),
                    selected: cur == 0
                ) {
                    sheet = .custom(colored: colored, right: forRight)
                }
                if forRight && !colored {
                    ForEach(Array(PlateCatalog.levelNames.enumerated()), id: \.offset) { idx0, name in
                        let i = idx0 + 1
                        let chars = Array(name)
                        let sub: String = chars.count == 2
                            ? "\(chars[0]) \(chars[1])"
                            : "\(String(chars[0..<min(2, chars.count)])) \(String(chars.dropFirst(min(2, chars.count))))"
                        PlateLevelOptionRow(color: nil, title: name, subtitle: sub, selected: cur == i) {
                            update { $0["right"] = "\(i)" }
                            sheet = nil
                        }
                    }
                } else {
                    ForEach(Array(PlateCatalog.levels.dropFirst().enumerated()), id: \.offset) { idx0, lv in
                        let i = idx0 + 1
                        PlateLevelOptionRow(color: plateColorSwift(lv.color), title: lv.showing, subtitle: "印字：\(lv.level)", selected: cur == i) {
                            update { $0[forRight ? "right" : "level"] = "\(i)" }
                            sheet = nil
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 通用表单组件

/// 设置风格文本行：左侧标签 + 右侧对齐输入，可带「重新生成」按钮。
private struct PlateField: View {
    let label: String
    let value: String
    var placeholder: String = ""
    var keyboard: UIKeyboardType = .default
    let onChange: (String) -> Void
    var onRegen: (() -> Void)? = nil
    @Environment(\.colorScheme) private var scheme

    init(label: String, value: String, placeholder: String = "", keyboard: UIKeyboardType = .default,
         onChange: @escaping (String) -> Void, onRegen: (() -> Void)? = nil) {
        self.label = label
        self.value = value
        self.placeholder = placeholder
        self.keyboard = keyboard
        self.onChange = onChange
        self.onRegen = onRegen
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 15 * JddFont.scale))
                .foregroundColor(c.text)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .layoutPriority(1)
            Spacer(minLength: 8)
            TextField(placeholder, text: Binding(get: { value }, set: { onChange($0) }))
                .font(.system(size: 15 * JddFont.scale, weight: .medium))
                .foregroundColor(c.text)
                .multilineTextAlignment(.trailing)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .textFieldStyle(.plain)
            if let onRegen {
                Button(action: onRegen) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13))
                        .foregroundColor(c.blue)
                        .frame(width: 24, height: 30)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 46)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 设置风格中文站名行：右侧输入 + 聚焦时在行下方展开站名联想。
private struct PlateCnField: View {
    let label: String
    let value: String
    var placeholder: String = ""
    let onChange: (String) -> Void
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool
    @State private var picked = false

    private var hits: [PlateStationItem] {
        guard focused && !picked else { return [] }
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return [] }
        return PlateStations.shared.match(v, limit: 8).filter { $0.name.count <= 4 }
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 15 * JddFont.scale))
                    .foregroundColor(c.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                TextField(placeholder, text: Binding(get: { value }, set: { picked = false; onChange($0) }))
                    .font(.system(size: 15 * JddFont.scale, weight: .medium))
                    .foregroundColor(c.text)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($focused)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 46)

            if !hits.isEmpty {
                WsDivider()
                VStack(spacing: 0) {
                    ForEach(Array(hits.enumerated()), id: \.element.name) { index, h in
                        Button {
                            picked = true
                            focused = false
                            onChange(h.name)
                        } label: {
                            HStack(spacing: 8) {
                                Text("站")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(c.blue)
                                    .frame(width: 22, height: 22)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(c.blueSoft))
                                Text(h.name)
                                    .font(.system(size: 15 * JddFont.scale))
                                    .foregroundColor(c.text)
                                Spacer(minLength: 6)
                                if !h.py.isEmpty {
                                    Text(h.py.uppercased())
                                        .font(JddFont.caption)
                                        .foregroundColor(c.text3)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 42)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if index < hits.count - 1 {
                            WsDivider()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: focused) { f in
            if f { picked = false }
        }
    }
}

/// 设置风格跳转行：左侧标签 + 右侧色点 / 当前值 / chevron。
private struct PlateSelectRow: View {
    let label: String
    let swatch: Color?
    let value: String
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 15 * JddFont.scale))
                    .foregroundColor(c.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer(minLength: 8)
                if let swatch {
                    Circle()
                        .fill(swatch)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(c.line2, lineWidth: 1))
                }
                Text(value)
                    .font(.system(size: 15 * JddFont.scale))
                    .foregroundColor(c.text2)
                    .lineLimit(1)
                Image(systemName: JddIcon.chevronRight)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 辅助小按钮：34 高、11 圆角、surface 底细描边，作为主按钮旁的次级操作。
private struct PlateMiniButton: View {
    let title: String
    var width: CGFloat? = nil
    var busy: Bool = false
    var enabled: Bool = true
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: { if enabled && !busy { action() } }) {
            HStack(spacing: 4) {
                if busy {
                    ProgressView().tint(c.text).scaleEffect(0.7)
                }
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .kerning(0.4)
                    .lineLimit(1)
            }
            .foregroundColor(c.text)
            .padding(.horizontal, 12)
            .frame(width: width)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(c.line, lineWidth: 1))
            .opacity(enabled ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!enabled || busy)
    }
}

/// 自动换行的胶囊芯片容器：表单里的开关选项与其它工坊统一用 JddChip 呈现。
private struct PlateChipFlow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineH: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW {
                x = 0
                y += lineH + lineSpacing
                lineH = 0
            }
            x += s.width + spacing
            lineH = max(lineH, s.height)
        }
        let w = maxW.isFinite ? maxW : max(0, x - spacing)
        return CGSize(width: w, height: y + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineH: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX {
                x = bounds.minX
                y += lineH + lineSpacing
                lineH = 0
            }
            sv.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            lineH = max(lineH, s.height)
        }
    }
}

private struct PlateLevelOptionRow: View {
    let color: Color?
    let title: String
    let subtitle: String
    let selected: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(color ?? c.surface2)
                    Circle().stroke(color == nil ? c.line : c.line2, lineWidth: 1)
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(c.text)
                    if !subtitle.isEmpty {
                        Text(subtitle).font(JddFont.caption).foregroundColor(c.text3)
                    }
                }
                Spacer(minLength: 6)
                if selected {
                    Image(systemName: JddIcon.check)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(c.blue)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 电子水牌预览

private struct PlateElecPreview: View {
    let t: ElecTpl
    let fields: [String: String]
    let playing: Bool
    let resetToken: Int
    @State private var image: UIImage?
    @State private var clock: Int64 = 0
    @State private var last: Date?
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var renderScale: CGFloat {
        (t.id == "crh2a" || t.id == "crh3c") ? 0.78 : 0.85
    }

    var body: some View {
        ZStack {
            plateColorSwift(0xFF041220)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.medium)
                    .aspectRatio(contentMode: .fit)
            }
        }
        .aspectRatio(CGFloat(t.w) / CGFloat(t.h), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .onAppear { draw() }
        .onReceive(timer) { now in
            guard playing else { return }
            if let last { clock += Int64(now.timeIntervalSince(last) * 1000) }
            last = now
            draw()
        }
        .onChange(of: t.id) { _ in
            clock = 0; last = nil; draw()
        }
        .onChange(of: fields) { _ in draw() }
        .onChange(of: playing) { _ in
            last = nil
            if playing { draw() }
        }
        .onChange(of: resetToken) { _ in
            clock = 0; last = nil; draw()
        }
    }

    private func draw() {
        image = ElecRenderer.render(tplId: t.id, fields: fields, timeMs: clock, staticMode: false, scale: renderScale)
    }
}

// MARK: - 弹层容器与内容

private struct PlateSheetShell<Content: View>: View {
    let title: String
    let subtitle: String
    var detents: Set<PresentationDetent> = [.medium, .large]
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(JddFont.sectionTitle)
                        .foregroundColor(c.text)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                }
                Spacer(minLength: 6)
                Button { dismiss() } label: {
                    Image(systemName: JddIcon.close)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.text2)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(c.surface))
                        .overlay(Circle().stroke(c.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
        }
        .background(JddPageBackground(scheme: scheme))
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }
}

private struct PlateCustomEditorSheet: View {
    let colored: Bool
    let onSave: (String, String) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var hex: String
    @State private var touched = false

    init(colored: Bool, initialLevel: String, initialColor: String, onSave: @escaping (String, String) -> Void) {
        self.colored = colored
        self.onSave = onSave
        _text = State(initialValue: initialLevel)
        _hex = State(initialValue: initialColor.uppercased())
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        let validLevel = PlateText.validCustomLevel(text)
        let validColor = hex.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil
        let parsed = parseHexColor(hex, fallback: 0xFFFF3145)
        PlateSheetShell(
            title: "自定义等级",
            subtitle: colored ? "2 或 4 个汉字 + 自定义颜色，直接印在水牌上" : "输入 2 或 4 个汉字，仅显示等级名称",
            detents: [.large]
        ) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    PlateField(label: "等级文字", value: text, placeholder: "如 快速 / 直达特快") { raw in
                        touched = true
                        text = PlateText.filterCn(raw, 4)
                    }
                    if touched && !validLevel {
                        Text("等级须为 2 或 4 个汉字")
                            .font(JddFont.caption)
                            .foregroundColor(c.danger)
                    }
                }
                if colored {
                    Text("预设色板")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
                        ForEach(Array(PlateCatalog.swatches.enumerated()), id: \.offset) { _, argb in
                            let selected = validColor && parsed == argb
                            Button {
                                hex = plateHexString(argb).uppercased()
                            } label: {
                                Circle()
                                    .fill(plateColorSwift(argb))
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(Circle().stroke(selected ? c.navy : c.line2, lineWidth: selected ? 2 : 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        PlateField(label: "HEX 颜色", value: hex, placeholder: "#FF3145", keyboard: .asciiCapable) { raw in
                            let filtered = raw.uppercased().filter { ($0 >= "0" && $0 <= "9") || ($0 >= "A" && $0 <= "F") }
                            hex = "#" + String(filtered.prefix(6))
                        }
                        if hex.count != 7 {
                            Text("请输入 6 位十六进制颜色，如 #FF3145")
                                .font(JddFont.caption)
                                .foregroundColor(c.danger)
                        }
                    }
                }
                HStack(spacing: 10) {
                    JddButton(title: "取消", kind: .secondary) { dismiss() }
                    JddButton(title: "确定", enabled: validLevel && (!colored || validColor)) {
                        let col = validColor ? plateHexString(parsed).uppercased() : "#FF3145"
                        onSave(text, col)
                        dismiss()
                    }
                }
                .padding(.top, 2)
            }
        }
    }
}

private struct PlateSettingsSheet: View {
    let fmt: String
    let onFmt: (String) -> Void
    let onClearAll: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var confirm = false

    var body: some View {
        let c = JddPalette.of(scheme)
        PlateSheetShell(title: "设置", subtitle: "导出格式与本地数据", detents: [.large]) {
            VStack(alignment: .leading, spacing: 0) {
                Text("导出格式")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(c.text)
                HStack(spacing: 8) {
                    JddChip(text: "PNG 无损", active: fmt == "png") { onFmt("png") }
                    JddChip(text: "JPG 高质", active: fmt == "jpg") { onFmt("jpg") }
                    JddChip(text: "BMP 24位", active: fmt == "bmp") { onFmt("bmp") }
                }
                .padding(.top, 8)
                Text("导出尺寸：宽 2000 px（按模板比例自动定高）\n保存后同时写入相册，并收入「我的水牌图库」（最多保留 40 张）\n输入内容自动保存为草稿，下次进入继续编辑")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .lineSpacing(4)
                    .padding(.top, 14)
                JddButton(title: "清空全部草稿与图库", icon: JddIcon.trash, kind: .danger) {
                    confirm = true
                }
                .padding(.top, 18)
                Text("列车水牌制作 · 迹点点工坊\n功能对齐安卓 V6.3.0「列车水牌制作」，界面使用迹点点设计语言重新布局。")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                    .lineSpacing(3)
                    .padding(.top, 14)
            }
        }
        .alert("清空全部数据？", isPresented: $confirm) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { onClearAll() }
        } message: {
            Text("将清除车厢水牌与电子水牌草稿、我的水牌图库。已导出到相册的图片/视频不受影响。")
        }
    }
}

private struct PlateElecFillSheet: View {
    let onFill: (String, String) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var from = ""
    @State private var to = ""
    @State private var err: String?

    var body: some View {
        let c = JddPalette.of(scheme)
        PlateSheetShell(title: "按站名填起终点", subtitle: "离线环境未内置全国车次库；输入站名 / 全拼 / 首字母选择始发与终到") {
            VStack(alignment: .leading, spacing: 10) {
                PlateCnField(label: "始发站", value: from, placeholder: "如：北京南") {
                    from = PlateText.filterStation($0, 8)
                    err = nil
                }
                PlateCnField(label: "终到站", value: to, placeholder: "如：上海虹桥") {
                    to = PlateText.filterStation($0, 8)
                    err = nil
                }
                if let err {
                    Text(err).font(JddFont.caption).foregroundColor(c.danger)
                }
                JddButton(title: "填入屏显内容") {
                    var fa = from.trimmingCharacters(in: .whitespacesAndNewlines)
                    var ta = to.trimmingCharacters(in: .whitespacesAndNewlines)
                    if fa.hasSuffix("站") { fa.removeLast() }
                    if ta.hasSuffix("站") { ta.removeLast() }
                    if fa.isEmpty || ta.isEmpty {
                        err = "请填写始发站和终到站"
                    } else {
                        onFill(fa, ta)
                    }
                }
                .padding(.top, 4)
            }
        }
    }
}

// MARK: - 图库

private struct PlateGallerySheet: View {
    @Environment(\.colorScheme) private var scheme
    private struct ViewBox: Identifiable {
        let item: PlateGalleryItem
        var id: String { item.id }
    }
    @State private var items: [PlateGalleryItem] = []
    @State private var thumbs: [String: UIImage] = [:]
    @State private var viewBox: ViewBox?

    var body: some View {
        let c = JddPalette.of(scheme)
        PlateSheetShell(
            title: "我的水牌图库",
            subtitle: "本机保存 \(items.count) / 40 张 · 点击查看大图或重新导出",
            detents: [.large]
        ) {
            if items.isEmpty {
                Text("还没有保存过水牌。\n填好内容后点「保存水牌图片」，这里会自动收录。")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .padding(.vertical, 18)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 0) {
                            ZStack {
                                c.surface2
                                if let thumb = thumbs[item.id] {
                                    Image(uiImage: thumb)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .aspectRatio(2.2, contentMode: .fit)
                            .clipped()

                            HStack(spacing: 4) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(JddFont.caption)
                                        .foregroundColor(c.text)
                                        .lineLimit(1)
                                    Text("\(item.tpl) · \(item.fmt.uppercased())")
                                        .font(JddFont.caption)
                                        .foregroundColor(c.text3)
                                }
                                Spacer(minLength: 2)
                                Button {
                                    PlateGallery.delete(item.id)
                                    reload()
                                } label: {
                                    Image(systemName: JddIcon.trash)
                                        .font(.system(size: 13))
                                        .foregroundColor(c.text3)
                                        .frame(width: 30, height: 30)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.leading, 8)
                            .padding(.trailing, 2)
                            .padding(.vertical, 4)
                        }
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(c.line, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            viewBox = ViewBox(item: item)
                        }
                    }
                }
            }
        }
        .onAppear { reload() }
        .sheet(item: $viewBox) { box in
            PlateGalleryViewerSheet(item: box.item)
                .onDisappear { reload() }
        }
    }

    private func reload() {
        let list = PlateGallery.list()
        items = list
        var map: [String: UIImage] = [:]
        for it in list {
            if let img = PlateGallery.loadThumb(it, maxWidth: 480) {
                map[it.id] = img
            }
        }
        thumbs = map
    }
}

private struct PlateGalleryViewerSheet: View {
    let item: PlateGalleryItem
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var full: UIImage?
    @State private var exporting = false
    @State private var toast: String?

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack(alignment: .bottom) {
            PlateSheetShell(
                title: item.title,
                subtitle: "\(item.tpl) · \(item.fmt.uppercased()) · 宽 2000 px 原图已存本机与相册",
                detents: [.large]
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack {
                        c.surface2
                        if let full {
                            Image(uiImage: full)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } else {
                            ProgressView()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.surface2))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(c.line, lineWidth: 1))

                    HStack(spacing: 10) {
                        JddButton(title: exporting ? "导出中…" : "再导出一份", icon: JddIcon.download, enabled: !exporting) {
                            exporting = true
                            Task {
                                let ok = await PlateGallery.exportItem(item)
                                await MainActor.run {
                                    exporting = false
                                    toast = ok ? "已导出到相册" : "导出失败，请检查相册权限"
                                }
                            }
                        }
                        JddButton(title: "删除", icon: JddIcon.trash, kind: .danger) {
                            PlateGallery.delete(item.id)
                            dismiss()
                        }
                    }
                    .padding(.top, 14)
                }
            }
            if let toast {
                JddToastBanner(text: toast)
                    .padding(.bottom, 40)
            }
        }
        .onAppear {
            full = PlateGallery.loadThumb(item, maxWidth: 1080)
        }
        .onChange(of: toast) { t in
            guard t != nil else { return }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                toast = nil
            }
        }
    }
}
