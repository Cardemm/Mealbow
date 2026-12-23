import SwiftUI
import WidgetKit

private struct WidgetMeal: Decodable {
    let date: Date
    let categories: [String]
    let children: [String]?
}

private struct RainbowCategory: Identifiable {
    let name: String
    let color: Color
    let segments: Int
    var id: String { name }

    static let all: [RainbowCategory] = [
        .init(name: "Meat", color: .red, segments: 1),
        .init(name: "Vegetables", color: .green, segments: 3),
        .init(name: "Rice", color: .pink, segments: 1),
        .init(name: "Pasta", color: .yellow, segments: 1),
        .init(name: "Fish", color: .blue, segments: 2),
        .init(name: "Eggs", color: .orange, segments: 1),
        .init(name: "Beans", color: .gray, segments: 1)
    ]
}

private struct RainbowEntry: TimelineEntry {
    let date: Date
    let meals: [WidgetMeal]
    let isAvailable: Bool
}

private struct RainbowProvider: TimelineProvider {
    func placeholder(in context: Context) -> RainbowEntry {
        RainbowEntry(date: Date(), meals: [
            WidgetMeal(date: Date(), categories: ["Meat", "Vegetables", "Fish"], children: ["Marcos"]),
            WidgetMeal(date: Date(), categories: ["Vegetables", "Rice", "Eggs"], children: ["Marcos"])
        ], isAvailable: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (RainbowEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RainbowEntry>) -> Void) {
        let now = Date()
        // Ask again at the next local midnight so a new week is shown on Monday.
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1,
                                             to: Calendar.current.startOfDay(for: now)) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: [entry(for: now)], policy: .after(tomorrow)))
    }

    private func entry(for date: Date) -> RainbowEntry {
        guard let defaults = UserDefaults(suiteName: "group.com.cardemm.mealbow"),
              let data = defaults.data(forKey: "mealbow.meals.v1"),
              let meals = try? JSONDecoder().decode([WidgetMeal].self, from: data) else {
            return RainbowEntry(date: date, meals: [], isAvailable: false)
        }
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else {
            return RainbowEntry(date: date, meals: [], isAvailable: false)
        }
        return RainbowEntry(date: date, meals: meals.filter {
            $0.date >= interval.start && $0.date < interval.end
                && ($0.children?.contains("Marcos") ?? true)
        }, isAvailable: true)
    }
}

private struct RainbowGraphic: View {
    let meals: [WidgetMeal]

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width - 10, proxy.size.height * 2 - 10)
            let stroke = max(3, width / 25)
            let spacing = stroke * 1.45
            ForEach(Array(RainbowCategory.all.enumerated()), id: \.element.id) { index, category in
                let radius = width / 2 - CGFloat(index) * spacing
                let count = meals.filter { $0.categories.contains(category.name) }.count
                ForEach(0..<category.segments, id: \.self) { segment in
                    let gap = category.segments == 1 ? 0.0 : 0.025
                    let from = Double(segment) / Double(category.segments) + (segment == 0 ? 0 : gap)
                    let to = Double(segment + 1) / Double(category.segments) - (segment == category.segments - 1 ? 0 : gap)
                    Path { path in
                        path.addArc(center: CGPoint(x: proxy.size.width / 2, y: proxy.size.height - stroke / 2),
                                    radius: radius, startAngle: .degrees(180 + 180 * from),
                                    endAngle: .degrees(180 + 180 * to), clockwise: false)
                    }
                    .stroke(segment < count ? category.color : category.color.opacity(0.15),
                            style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                }
            }
        }
        .accessibilityLabel("Weekly rainbow")
        .accessibilityValue(RainbowCategory.all.map { category in
            let count = min(category.segments, meals.filter { $0.categories.contains(category.name) }.count)
            return "\(category.name): \(count) of \(category.segments)"
        }.joined(separator: ", "))
    }
}

private struct RainbowWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RainbowEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("This week").font(.headline)
                Spacer(minLength: 0)
                if family == .systemMedium {
                    Text("Mealbow").font(.caption).foregroundStyle(.secondary)
                }
            }
            if entry.isAvailable {
                RainbowGraphic(meals: entry.meals)
                Text("\(entry.meals.count) of 14 meals planned")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                Spacer(minLength: 0)
                Text("Open Mealbow to see your rainbow.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .containerBackground(.background, for: .widget)
    }
}

@main
struct MealbowRainbowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MealbowRainbowWidget", provider: RainbowProvider()) { entry in
            RainbowWidgetView(entry: entry)
        }
        .configurationDisplayName("Weekly Rainbow")
        .description("See your current week's food categories and planned meals.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
