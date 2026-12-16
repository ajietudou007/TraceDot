import SwiftUI

/// 成就徽章墙：按组展示，未解锁灰化，隐藏款未解锁时不露条件。
/// 数据与分组顺序照安卓 `AchievementSheet.kt` / `AchievementEngine`。
struct AchievementSheetView: View {

    let records: [TicketRecord]
    let onClose: () -> Void

    @Environment(\.colorScheme) private var scheme

    private var states: [AchievementState] { AchievementEngine.evaluate(records) }

    private var groups: [(String, [AchievementState])] {
        var order: [String] = []
        var map: [String: [AchievementState]] = [:]
        for st in states {
            let group = st.def.group
            if map[group] == nil { order.append(group) }
            map[group, default: []].append(st)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        let all = states
        let unlocked = all.filter { $0.unlocked }.count
        VStack(spacing: 0) {
            HStack {
                Button("关闭") { onClose() }
                    .font(JddFont.body)
                    .foregroundColor(c.blueDeep)
                Spacer()
                Text("已解锁 \(unlocked) / \(all.count)")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("成就徽章墙")
                            .font(JddFont.cardTitle)
                            .foregroundColor(c.text)
                        Text("乘坐、收藏与打卡会自动推进；隐藏成就达成后才显示条件。")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }

                    ForEach(groups.indices, id: \.self) { gi in
                        let group = groups[gi]
                        Text(group.0)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(c.text3)
                            .padding(.top, 12)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                  spacing: 10) {
                            ForEach(group.1) { st in
                                BadgeCard(st: st)
                            }
                        }
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .background(c.bg.ignoresSafeArea())
    }
}

private struct BadgeCard: View {

    let st: AchievementState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        let locked = !st.unlocked
        let hint = (locked && st.def.hidden) ? "隐藏成就" : st.def.desc
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle().fill(locked ? c.line2 : c.blue.opacity(0.16))
                Image(systemName: AchievementIcon.symbol(st.def.icon))
                    .font(.system(size: 17, weight: .regular))
                    .foregroundColor(locked ? c.text3 : c.blueDeep)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 0) {
                Text((locked && st.def.hidden) ? "???" : st.def.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(locked ? c.text3 : c.text)
                    .lineLimit(1)
                Spacer().frame(height: 2)
                Text(hint)
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer().frame(height: 8)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(c.line2)
                        Capsule()
                            .fill(locked ? c.line2 : c.blue)
                            .frame(width: max(0, geo.size.width * st.ratio))
                    }
                }
                .frame(height: 4)
                Spacer().frame(height: 4)
                Text(st.unlocked ? "已达成" : "\(st.progress) / \(st.def.target)")
                    .font(JddFont.caption)
                    .foregroundColor(st.unlocked ? c.blueDeep : c.text3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.surface))
    }
}
