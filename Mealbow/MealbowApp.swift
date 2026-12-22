import SwiftUI
import WidgetKit

enum Category: String, CaseIterable, Codable, Identifiable {
    case meat = "Meat", vegetables = "Vegetables", rice = "Rice", pasta = "Pasta"
    case fish = "Fish", eggs = "Eggs", beans = "Beans"
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .meat: .red
        case .vegetables: .green
        case .rice: .pink
        case .pasta: .yellow
        case .fish: .blue
        case .eggs: .orange
        case .beans: .gray
        }
    }
    var segments: Int {
        switch self {
        case .vegetables: 3
        case .fish: 2
        default: 1
        }
    }
}

enum MealTime: String, CaseIterable, Codable, Identifiable {
    case lunch = "Lunch", dinner = "Dinner"
    var id: String { rawValue }
}

struct Meal: Codable, Identifiable {
    var id: UUID = UUID()
    var date: Date
    var time: MealTime
    var name: String
    var categories: [Category]
}

@MainActor final class MealStore: ObservableObject {
    @Published var meals: [Meal] = [] { didSet { save() } }
    @Published var errorMessage: String?
    private let key = "mealbow.meals.v1"
    init() {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            publishWidgetSnapshot()
            return
        }
        do {
            meals = try JSONDecoder().decode([Meal].self, from: data)
            publishWidgetSnapshot()
        } catch { errorMessage = "Your saved meals could not be loaded. They have not been overwritten." }
    }
    private func save() {
        // Preserve unreadable data instead of replacing it with an empty list.
        guard errorMessage == nil else { return }
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(meals), forKey: key)
            publishWidgetSnapshot()
        } catch { errorMessage = "Your meals could not be saved." }
    }
    private func publishWidgetSnapshot() {
        guard let shared = UserDefaults(suiteName: "group.com.cardemm.mealbow"),
              let data = try? JSONEncoder().encode(meals) else { return }
        shared.set(data, forKey: key)
        WidgetCenter.shared.reloadTimelines(ofKind: "MealbowRainbowWidget")
    }
    func meal(on date: Date, time: MealTime) -> Meal? {
        meals.first { Calendar.current.isDate($0.date, inSameDayAs: date) && $0.time == time }
    }
    func set(_ meal: Meal) {
        meals.removeAll { Calendar.current.isDate($0.date, inSameDayAs: meal.date) && $0.time == meal.time }
        meals.append(meal)
    }
    func delete(on date: Date, time: MealTime) {
        meals.removeAll { Calendar.current.isDate($0.date, inSameDayAs: date) && $0.time == time }
    }
}

struct Slot: Identifiable {
    let date: Date
    let time: MealTime
    var id: String { "\(date.timeIntervalSince1970)-\(time.rawValue)" }
}

@main struct MealbowApp: App {
    @StateObject private var store = MealStore()
    var body: some Scene {
        WindowGroup { PlannerView().environmentObject(store) }
    }
}

struct PlannerView: View {
    @EnvironmentObject private var store: MealStore
    @State private var week = Calendar.current.startOfDay(for: Date())
    @State private var selectedSlot: Slot?
    @State private var confirmClear = false
    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }
    private var start: Date { calendar.dateInterval(of: .weekOfYear, for: week)!.start }
    private var days: [Date] { (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) } }
    private var weekMeals: [Meal] {
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return [] }
        return store.meals.filter { $0.date >= start && $0.date < end }
    }
    private func moveWeek(_ amount: Int) {
        if let date = calendar.date(byAdding: .weekOfYear, value: amount, to: start) { week = date }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        Button { moveWeek(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                        Spacer()
                        VStack(spacing: 3) {
                            Text("\(start.formatted(.dateTime.month(.abbreviated).day())) – \(days[6].formatted(.dateTime.month(.abbreviated).day().year()))")
                                .font(.headline)
                            if calendar.isDate(Date(), equalTo: start, toGranularity: .weekOfYear) {
                                Text("This week").font(.caption).foregroundStyle(.secondary)
                            } else {
                                Button("Back to this week") { week = Date() }.font(.caption)
                            }
                        }
                        Spacer()
                        Button { moveWeek(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    }
                    RainbowView(meals: weekMeals)
                        .frame(height: 180)
                        .accessibilityLabel("Weekly food categories")
                    Text("\(weekMeals.count) of 14 meals planned")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ForEach(days, id: \.self) { date in
                        VStack(spacing: 0) {
                            HStack {
                                Text(date.formatted(.dateTime.weekday(.wide))).font(.headline)
                                Text(date.formatted(.dateTime.day().month(.abbreviated))).foregroundStyle(.secondary)
                                Spacer()
                                if calendar.isDateInToday(date) {
                                    Text("TODAY").font(.caption.bold()).foregroundStyle(.tint)
                                }
                            }.padding()
                            ForEach(MealTime.allCases) { time in
                                Divider()
                                Button { selectedSlot = Slot(date: date, time: time) } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        Text(time.rawValue.uppercased())
                                            .font(.caption.bold()).foregroundStyle(.secondary)
                                            .frame(width: 58, alignment: .leading)
                                        if let meal = store.meal(on: date, time: time) {
                                            VStack(alignment: .leading, spacing: 7) {
                                                Text(meal.name).font(.body.weight(.semibold))
                                                Text(meal.categories.map(\.rawValue).joined(separator: " · "))
                                                    .font(.caption).foregroundStyle(.secondary)
                                            }
                                        } else {
                                            Label("Add meal", systemImage: "plus.circle")
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                    }.frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                                        .contentShape(Rectangle()).padding()
                                }.buttonStyle(.plain)
                            }
                        }
                        .background(.background, in: RoundedRectangle(cornerRadius: 16))
                    }
                }.padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Mealbow")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) { confirmClear = true } label: { Image(systemName: "trash") }
                        .disabled(weekMeals.isEmpty)
                        .accessibilityLabel("Clear this week")
                }
            }
            .confirmationDialog("Clear this week?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete all meals this week", role: .destructive) {
                    let ids = Set(weekMeals.map(\.id))
                    store.meals.removeAll { ids.contains($0.id) }
                }
            } message: { Text("This removes all meals from the displayed week.") }
            .sheet(item: $selectedSlot) { slot in MealEditor(slot: slot) }
            .safeAreaInset(edge: .bottom) {
                if let error = store.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(.white)
                        .padding().frame(maxWidth: .infinity).background(.red)
                }
            }
        }
    }
}

struct RainbowView: View {
    let meals: [Meal]
    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width - 30, proxy.size.height * 2 - 20)
            let stroke = max(8, width / 25)
            let spacing = stroke * 1.45
            ZStack {
                ForEach(Array(Category.allCases.enumerated()), id: \.element.id) { index, category in
                    let radius = width / 2 - CGFloat(index) * spacing
                    let count = meals.filter { $0.categories.contains(category) }.count
                    ForEach(0..<category.segments, id: \.self) { segment in
                        let gap = category.segments == 1 ? 0.0 : 0.025
                        let from = Double(segment) / Double(category.segments) + (segment == 0 ? 0 : gap)
                        let to = Double(segment + 1) / Double(category.segments) - (segment == category.segments - 1 ? 0 : gap)
                        Path { path in
                            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height - 12)
                            path.addArc(center: center, radius: radius,
                                        startAngle: .degrees(180 + 180 * from),
                                        endAngle: .degrees(180 + 180 * to), clockwise: false)
                        }
                        .stroke(segment < count ? category.color : category.color.opacity(0.15),
                                style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                    }
                }
            }
        }
    }
}

struct MealEditor: View {
    @EnvironmentObject private var store: MealStore
    @Environment(\.dismiss) private var dismiss
    let slot: Slot
    @State private var name = ""
    @State private var selected: Set<Category> = []
    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]
    var body: some View {
        NavigationStack {
            Form {
                Section("Meal name") {
                    TextField("What are you having?", text: $name)
                }
                Section("Food categories") {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(Category.allCases) { category in
                            Button {
                                if selected.contains(category) { selected.remove(category) }
                                else { selected.insert(category) }
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Circle().fill(category.color).frame(width: 12, height: 12)
                                    Text(category.rawValue).font(.subheadline.weight(.medium))
                                }
                                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                                .padding(10)
                                .background(selected.contains(category) ? category.color.opacity(0.12) : Color(uiColor: .secondarySystemGroupedBackground),
                                            in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .stroke(selected.contains(category) ? category.color : .clear, lineWidth: 2))
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(selected.contains(category) ? .isSelected : [])
                        }
                    }.padding(.vertical, 4)
                }
                if store.meal(on: slot.date, time: slot.time) != nil {
                    Section {
                        Button("Delete meal", role: .destructive) {
                            store.delete(on: slot.date, time: slot.time)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("\(slot.time.rawValue) · \(slot.date.formatted(.dateTime.weekday(.wide)))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.set(Meal(date: Calendar.current.startOfDay(for: slot.date), time: slot.time,
                                       name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                       categories: Category.allCases.filter { selected.contains($0) }))
                        dismiss()
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selected.isEmpty || store.errorMessage != nil)
                }
            }
            .onAppear {
                if let meal = store.meal(on: slot.date, time: slot.time) {
                    name = meal.name
                    selected = Set(meal.categories)
                }
            }
        }
    }
}
