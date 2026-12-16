import SwiftUI

/// 旅行计划（原型 S04）：页头 + 计划卡列表 + 空态示范需求。
/// 「开始规划」直接进入已实现的 AI 规划页（AiPlanView），生成后落库并跳到计划详情。
struct PlansScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var showAiPlan = false
    @State private var aiInitialNeed = ""

    /// 原型 AI_EXAMPLES：空态里可直接点开的示范需求。
    private let examples = [
        "国庆去成都 4 天，两个人，预算 5000，想吃当地小吃、少爬山，住春熙路附近。",
        "下周末去杭州 2 天，带孩子，节奏慢一点，每天两个点就够。",
        "请 3 天假去京都，一个人，想拍照、逛老街区，别排太满。",
    ]

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    JddPageHeader(title: "旅行计划", subtitle: "\(app.plans.plans.count) 份计划 · 智能协助排程")
                    if !app.plans.plans.isEmpty {
                        Button {
                            aiInitialNeed = ""
                            showAiPlan = true
                        } label: {
                            Image(systemName: JddIcon.plus)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(c.blue))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("AI 规划行程")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 8)

                if app.plans.plans.isEmpty {
                    emptyState
                } else {
                    ForEach(app.plans.plans) { plan in
                        PlanRowCard(plan: plan) { app.push(.planDetail(plan.id)) }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 5)
                    }
                    Text("— 计划里的每一段，抵达后都能存成票根 —")
                        .font(JddFont.caption)
                        .kerning(1.4)
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 18)
                }
            }
            .padding(.bottom, JddSpace.contentBottom)
        }
        .scrollIndicators(.hidden)
        .background(JddPageBackground(scheme: scheme))
        .fullScreenCover(isPresented: $showAiPlan) {
            AiPlanView(
                onBack: { showAiPlan = false },
                initialNeed: aiInitialNeed,
                onSaved: { id in
                    showAiPlan = false
                    app.push(.planDetail(id))
                }
            )
            .environmentObject(app)
        }
    }

    private var emptyState: some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 0) {
            // 原型 .pe-mark：一条细线 + 左端一个圈
            ZStack(alignment: .topLeading) {
                Rectangle().fill(c.line).frame(width: 64, height: 1).padding(.leading, 11).padding(.top, 4)
                Circle().stroke(c.line3, lineWidth: 1).frame(width: 7, height: 7).padding(.top, 1)
            }
            .frame(width: 64, height: 9)

            Text("尚未开始")
                .font(JddFont.caption)
                .kerning(2)
                .foregroundColor(c.text3)
                .padding(.top, 16)
            Text("还没有旅行计划")
                .font(JddFont.sectionTitle)
                .foregroundColor(c.text)
                .padding(.top, 8)
            Text("说清楚去哪、几天、和谁、预算多少，AI 会先给一份能改的草稿。")
                .font(JddFont.bodySm)
                .foregroundColor(c.text2)
                .padding(.top, 8)

            Button {
                aiInitialNeed = ""
                showAiPlan = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: JddIcon.plus).font(.system(size: 13, weight: .semibold))
                    Text("用 AI 规划行程").font(JddFont.button).kerning(0.96)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.blue))
            }
            .buttonStyle(.plain)
            .padding(.top, 20)

            Text("这些可以直接试")
                .font(JddFont.eyebrow)
                .kerning(1.6)
                .foregroundColor(c.text3)
                .padding(.top, 28)
                .padding(.bottom, 6)

            ForEach(examples.indices, id: \.self) { index in
                let text = examples[index]
                Button {
                    aiInitialNeed = text
                    showAiPlan = true
                } label: {
                    HStack(spacing: 10) {
                        Text(text)
                            .font(JddFont.bodySm)
                            .foregroundColor(c.text2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: JddIcon.chevronRight)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(c.text3)
                    }
                    .padding(.vertical, 11)
                }
                .buttonStyle(.plain)
                if index != examples.count - 1 {
                    Rectangle().fill(c.line2).frame(height: 1)
                }
            }

            Text("— 计划里的每一段，抵达后都能存成票根 —")
                .font(JddFont.caption)
                .kerning(1.4)
                .foregroundColor(c.text3)
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 40)
    }
}

// MARK: - 计划卡

private struct PlanRowCard: View {
    let plan: TravelPlan
    let onTap: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 0) {
            cover
                .frame(width: 92)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(plan.title.isEmpty ? "未命名行程" : plan.title)
                        .font(JddFont.cardTitle)
                        .foregroundColor(c.navy)
                        .lineLimit(1)
                    if plan.ai {
                        Text("AI 草稿")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(c.orangeDeep)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(c.orange.opacity(0.07)))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(c.orange.opacity(0.30), lineWidth: 1))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 9)

                Text(planDesc)
                    .font(JddFont.caption)
                    .foregroundColor(c.text2)
                    .lineLimit(1)
                    .padding(.top, 4)

                HStack(spacing: 4) {
                    ForEach(planTags.prefix(2), id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 9))
                            .foregroundColor(c.text3)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(c.surface2))
                    }
                    Spacer(minLength: 0)
                    Text("草稿")
                        .font(JddFont.caption)
                        .kerning(0.5)
                        .foregroundColor(c.text3)
                }
                .padding(.top, 7)

                Text(createText)
                    .font(JddFont.caption)
                    .kerning(0.5)
                    .foregroundColor(c.text3)
                    .padding(.top, 5)
                    .padding(.bottom, 9)
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 96)
        .background(RoundedRectangle(cornerRadius: 14).fill(c.bg))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.line, lineWidth: 1))
        .jddShadow(2, scheme: scheme)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }

    private var cover: some View {
        let c = JddPalette.of(scheme)
        let first = plan.days.first?.items.first?.title ?? plan.title
        return ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [c.blueSoft, c.surface2],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            VStack(alignment: .leading, spacing: 4) {
                Text("\(plan.dayCount) 天")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(c.blueDeep)
                Text(first.isEmpty ? "未命名" : first)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(c.text)
                    .lineLimit(2)
            }
            .padding(9)
        }
        .padding(5)
    }

    private var planDesc: String {
        if let want = plan.wantDays, want > 0 {
            return "\(want) 天 · \(plan.spotCount) 个地点 · 草稿"
        }
        return "\(plan.dayCount) 天 · \(plan.spotCount) 个地点 · 草稿"
    }

    private var planTags: [String] {
        var tags: [String] = []
        if plan.days.count > 0 { tags.append("\(plan.days.count) 天") }
        if plan.spotCount > 0 { tags.append("\(plan.spotCount) 地点") }
        if !plan.need.isEmpty { tags.append(plan.need) }
        return tags.isEmpty ? ["草稿"] : tags
    }

    private var createText: String {
        let d = plan.createdDate
        if d.count >= 10 {
            return String(d.dropFirst(5)).replacingOccurrences(of: "-", with: ".") + " 创建"
        }
        return String(plan.id.suffix(4)).uppercased()
    }
}
