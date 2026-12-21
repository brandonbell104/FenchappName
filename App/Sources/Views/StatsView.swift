import FrenchCore
import SwiftUI

struct StatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let p = model.progress, now = Date()
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(Int((model.coverage * 100).rounded()))%").font(.system(size: 60, weight: .bold, design: .rounded)).foregroundStyle(Theme.blue)
                        Text("of everyday spoken French is made of words you’ve learned").font(.system(.headline, design: .rounded))
                        ProgressView(value: min(1, model.coverage)).tint(Theme.gold).accessibilityHidden(true)
                        Text("Measured on 50 million words of film dialogue. All 2,000 words reach about 84%.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .card()
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        tile("\(p.learnedCount)", "words learned", "character.book.closed.fill", Theme.blue)
                        tile("\(p.masteredCount)", "words mastered", "crown.fill", Theme.gold)
                        tile("\(p.streak(now: now))", "day streak", "flame.fill", Theme.red)
                        tile("\(p.xp)", "points", "bolt.fill", Theme.green)
                    }
                    week
                }
                .padding(16)
                .readable()
            }
            .background(Theme.page.ignoresSafeArea())
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsView() } label: { Image(systemName: "gearshape.fill") }.accessibilityLabel("Settings")
                }
            }
        }
    }

    private func tile(_ value: String, _ label: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.system(.title, design: .rounded).bold())
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var week: some View {
        let days = (0..<7).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }
        let values = days.map { model.progress.xp(on: $0) }
        let goal = model.settings.dailyGoal
        let top = max(goal, values.max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Text("This week").font(.system(.title3, design: .rounded).bold())
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(zip(days, values)), id: \.0) { day, value in
                    VStack(spacing: 6) {
                        Text("\(value)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(value >= goal ? Theme.gold : Theme.blue.opacity(0.75))
                            .frame(height: max(4, 100 * CGFloat(value) / CGFloat(top)))
                        Text(day, format: .dateTime.weekday(.narrow)).font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide)))
                    .accessibilityValue("\(value) points")
                }
            }
            .frame(height: 150, alignment: .bottom)
            Text("Gold days reached your goal of \(goal) points.").font(.footnote).foregroundStyle(.secondary)
        }
        .card()
    }
}
