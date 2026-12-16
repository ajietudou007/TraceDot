import SwiftUI

/// 计划详情：按天列出行程点、天气、提示与行李清单。
struct PlanDetailView: View {
    let planId: String

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private var plan: TravelPlan? { app.plans.plan(id: planId) }

    var body: some View {
        let c = JddPalette.of(scheme)
        Group {
            if let plan {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(plan.title.isEmpty ? "未命名行程" : plan.title)
                                .font(JddFont.pageTitle)
                                .foregroundColor(c.text)
                            Text(subtitle(plan))
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                            if !plan.need.isEmpty {
                                Text(plan.need)
                                    .font(JddFont.bodySm)
                                    .foregroundColor(c.text2)
                                    .padding(.top, 2)
                            }
                        }

                        if !plan.weather.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("天气").font(JddFont.groupTitle).kerning(0.72).foregroundColor(c.text2)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(plan.weather, id: \.day) { w in
                                            VStack(spacing: 3) {
                                                Text("D\(w.day)")
                                                    .font(.system(size: 9, weight: .semibold))
                                                    .foregroundColor(c.text3)
                                                Text(w.text)
                                                    .font(JddFont.caption)
                                                    .foregroundColor(c.text)
                                                if let high = w.high, let low = w.low {
                                                    Text("\(Int(low))~\(Int(high))°")
                                                        .font(.system(size: 9).monospacedDigit())
                                                        .foregroundColor(c.text3)
                                                }
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 8)
                                            .background(RoundedRectangle(cornerRadius: 10).fill(c.card))
                                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.line2, lineWidth: 1))
                                        }
                                    }
                                }
                            }
                        }

                        ForEach(plan.days, id: \.day) { day in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Text("D\(day.day)")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(c.blue))
                                    Text(day.theme.isEmpty ? "第 \(day.day) 天" : day.theme)
                                        .font(JddFont.cardTitle)
                                        .foregroundColor(c.text)
                                    Spacer(minLength: 0)
                                }

                                ForEach(day.items.indices, id: \.self) { index in
                                    let item = day.items[index]
                                    HStack(alignment: .top, spacing: 10) {
                                        Text(item.time.isEmpty ? "—" : item.time)
                                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                            .foregroundColor(c.blueDeep)
                                            .frame(width: 44, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(JddFont.body)
                                                .foregroundColor(c.text)
                                            Text(planTypeLabel(item.type) + (item.note.isEmpty ? "" : " · " + item.note))
                                                .font(JddFont.caption)
                                                .foregroundColor(c.text3)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.card))
                            .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
                        }

                        if !plan.tips.isEmpty {
                            block("提示") {
                                ForEach(plan.tips.indices, id: \.self) { index in
                                    let tip = plan.tips[index]
                                    HStack(alignment: .top, spacing: 6) {
                                        Text("·").foregroundColor(c.orange)
                                        Text(tip).font(JddFont.bodySm).foregroundColor(c.text2)
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                        }

                        if !plan.packingGroups.isEmpty {
                            block("行李") {
                                ForEach(plan.packingGroups.indices, id: \.self) { index in
                                    let group = plan.packingGroups[index]
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(group.0)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(c.text3)
                                        Text(group.1.joined(separator: " · "))
                                            .font(JddFont.bodySm)
                                            .foregroundColor(c.text2)
                                    }
                                }
                            }
                        }

                        JddButton(title: "删除这份计划", kind: .danger) {
                            app.plans.delete(plan.id)
                            dismiss()
                        }
                        .padding(.top, 4)
                    }
                    .padding(20)
                    .padding(.bottom, 24)
                }
                .background(JddPageBackground(scheme: scheme))
            } else {
                Text("这份计划已经不存在")
                    .font(JddFont.cardTitle)
                    .foregroundColor(c.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(JddPageBackground(scheme: scheme))
            }
        }
        .navigationTitle("旅行计划")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func subtitle(_ plan: TravelPlan) -> String {
        var parts = ["\(plan.dayCount) 天", "\(plan.spotCount) 个地点"]
        if plan.ai { parts.append("AI 草稿") }
        if plan.createdDate.count >= 10 { parts.append(plan.createdDate) }
        return parts.joined(separator: " · ")
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(JddFont.groupTitle).kerning(0.72).foregroundColor(c.text2)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
    }
}
