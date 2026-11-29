import SwiftUI
import WidgetKit

/// The lock-screen and home-screen pictures of the next class. Compiled into the
/// widget extension and (for the simulator gallery) into the app.
struct ClassWidgetEntry: TimelineEntry {
    let date: Date
    let moment: ClassMoment
    let hasTimetable: Bool
}

/// The app's room colours, repeated here because the widget doesn't compile the app's style file.
enum WidgetPalette {
    static let cream = dynamic(0xF5F1E8, 0x141815)
    static let sage = dynamic(0x426B57, 0x86B89A)
    static let ink = dynamic(0x23271F, 0xEEF0E9)
    static let ink2 = dynamic(0x585C53, 0xC3C9C1)
    static let ink3 = dynamic(0x6B6E65, 0x99A399)
    static let track = dynamic(0xE3DDCF, 0x2E3730)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

private let turkish = Locale(identifier: "tr_TR")

/// "EE 204 · Z-12" (the room only when the timetable has one).
private func codeAndRoom(_ item: FeedClass) -> String {
    item.room.isEmpty ? item.code : "\(item.code) · \(item.room)"
}

/// "1 saat 20 dakika sonra", counting down live.
private func untilText(_ date: Date) -> Text {
    Text(date, style: .relative) + Text(" sonra")
}

// MARK: - Lock screen: rectangular

struct ClassRectangularView: View {
    let entry: ClassWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            switch entry.moment {
            case .ongoing(let item, let next):
                Text("Derstesin")
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .widgetAccentable()
                Text(codeAndRoom(item))
                    .font(.headline)
                    .lineLimit(1)
                ProgressView(timerInterval: item.start...item.end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .widgetAccentable()
                Group {
                    if let next {
                        Text("Sonra \(next.code) · \(ClassFeed.clock(next.start))")
                    } else {
                        Text("Bitiş \(ClassFeed.clock(item.end))")
                    }
                }
                .font(.caption)
                .lineLimit(1)
            case .upcoming(let item, _):
                let today = Calendar.current.isDate(item.start, inSameDayAs: entry.date)
                Text("\(ClassFeed.dayLabel(item.start, now: entry.date)) \(ClassFeed.clock(item.start))")
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .widgetAccentable()
                Text(codeAndRoom(item))
                    .font(.headline)
                    .lineLimit(1)
                Group {
                    if today {
                        untilText(item.start)
                    } else {
                        Text(item.name)
                    }
                }
                .font(.caption)
                .lineLimit(2)
            case .none:
                Text("Dersler")
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .widgetAccentable()
                Text(entry.hasTimetable ? "Yakında ders yok" : "Program eklenmedi")
                    .font(.headline)
                    .lineLimit(1)
                Text(entry.hasTimetable ? "Keyfine bak" : "Watchlink'te Biz → Ders programı")
                    .font(.caption)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.locale, turkish)
    }
}

// MARK: - Lock screen: circular

struct ClassCircularView: View {
    let entry: ClassWidgetEntry
    /// The simulator gallery draws it inside the app, where AccessoryWidgetBackground isn't available.
    var inApp = false

    var body: some View {
        Group {
            switch entry.moment {
            case .ongoing(let item, _):
                ProgressView(timerInterval: item.start...item.end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    ringLabel(top: "bitiş", bottom: ClassFeed.clock(item.end))
                }
                .progressViewStyle(.circular)
                .widgetAccentable()
            case .upcoming(let item, let since) where Calendar.current.isDate(item.start, inSameDayAs: entry.date):
                // The ring empties as the class comes closer (from the previous class, or three hours before).
                let from = min(since ?? item.start.addingTimeInterval(-3 * 3600), entry.date)
                ProgressView(timerInterval: from...item.start, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    ringLabel(top: shortCode(item.code), bottom: ClassFeed.clock(item.start))
                }
                .progressViewStyle(.circular)
                .widgetAccentable()
            case .upcoming(let item, _):
                ZStack {
                    ringBackground
                    ringLabel(top: String(ClassFeed.dayLabel(item.start, now: entry.date).prefix(3)),
                              bottom: ClassFeed.clock(item.start))
                }
            case .none:
                ZStack {
                    ringBackground
                    Image(systemName: "graduationcap")
                        .font(.title3)
                        .widgetAccentable()
                }
            }
        }
        .environment(\.locale, turkish)
    }

    @ViewBuilder private var ringBackground: some View {
        if inApp {
            Circle().fill(.white.opacity(0.18))
        } else {
            AccessoryWidgetBackground()
        }
    }

    private func ringLabel(top: String, bottom: String) -> some View {
        VStack(spacing: 0) {
            Text(top)
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(bottom)
                .font(.system(size: 13, weight: .bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 2)
    }

    /// "EE 204" → "EE204": the ring's centre is small.
    private func shortCode(_ code: String) -> String { code.replacingOccurrences(of: " ", with: "") }
}

// MARK: - Lock screen: inline (above the clock)

struct ClassInlineView: View {
    let entry: ClassWidgetEntry

    var body: some View {
        Group {
            switch entry.moment {
            case .ongoing(let item, _):
                Label("\(item.code) · bitiş \(ClassFeed.clock(item.end))", systemImage: "graduationcap.fill")
            case .upcoming(let item, _):
                if Calendar.current.isDate(item.start, inSameDayAs: entry.date) {
                    Label("\(item.code) · \(ClassFeed.clock(item.start))", systemImage: "graduationcap")
                } else {
                    Label("\(ClassFeed.dayLabel(item.start, now: entry.date)) \(ClassFeed.clock(item.start)) · \(item.code)",
                          systemImage: "graduationcap")
                }
            case .none:
                Label(entry.hasTimetable ? "Yakında ders yok" : "Ders programı yok", systemImage: "graduationcap")
            }
        }
        .environment(\.locale, turkish)
    }
}

// MARK: - Home screen: small

struct ClassSmallView: View {
    let entry: ClassWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch entry.moment {
            case .ongoing(let item, let next):
                eyebrow("Şu an derste")
                title(item)
                Spacer(minLength: 6)
                ProgressView(timerInterval: item.start...item.end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(WidgetPalette.sage)
                Text(next.map { "Sonra \($0.code) · \(ClassFeed.clock($0.start))" } ?? "Bitiş \(ClassFeed.clock(item.end))")
                    .font(.caption)
                    .foregroundStyle(WidgetPalette.ink3)
                    .lineLimit(1)
                    .padding(.top, 5)
            case .upcoming(let item, _):
                let today = Calendar.current.isDate(item.start, inSameDayAs: entry.date)
                eyebrow("\(ClassFeed.dayLabel(item.start, now: entry.date)) \(ClassFeed.clock(item.start))")
                title(item)
                Spacer(minLength: 6)
                if today {
                    untilText(item.start)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WidgetPalette.sage)
                        .lineLimit(2)
                } else {
                    Text("Sonraki ders")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WidgetPalette.sage)
                }
            case .none:
                eyebrow("Dersler")
                Text(entry.hasTimetable ? "Yakında ders yok" : "Program eklenmedi")
                    .font(.system(size: 20, design: .serif))
                    .foregroundStyle(WidgetPalette.ink)
                Spacer(minLength: 6)
                Text(entry.hasTimetable ? "Keyfine bak." : "Biz → Ders programı")
                    .font(.caption)
                    .foregroundStyle(WidgetPalette.ink3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.locale, turkish)
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(WidgetPalette.sage)
            .padding(.bottom, 6)
    }

    private func title(_ item: FeedClass) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.code)
                .font(.system(size: 22, design: .serif))
                .foregroundStyle(WidgetPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(item.room.isEmpty ? item.name : "\(item.room) · \(item.name)")
                .font(.caption)
                .foregroundStyle(WidgetPalette.ink2)
                .lineLimit(2)
        }
    }
}

// MARK: - Sample data (widget gallery placeholder, simulator gallery)

enum ClassWidgetSamples {
    static func entries(now: Date = Date()) -> [(label: String, entry: ClassWidgetEntry)] {
        let first = FeedClass(code: "EE 204", name: "Elektronik Devreler", room: "Z-12",
                              start: now.addingTimeInterval(80 * 60), end: now.addingTimeInterval(190 * 60))
        let next = FeedClass(code: "EE 303", name: "Sinyaller ve Sistemler", room: "B-214",
                             start: now.addingTimeInterval(220 * 60), end: now.addingTimeInterval(330 * 60))
        let ongoing = FeedClass(code: "MATH 211", name: "Lineer Cebir", room: "A-105",
                                start: now.addingTimeInterval(-35 * 60), end: now.addingTimeInterval(75 * 60))
        let tomorrow = FeedClass(code: "PHYS 102", name: "Fizik II", room: "C-301",
                                 start: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
                                    .addingTimeInterval(9 * 3600),
                                 end: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
                                    .addingTimeInterval(11 * 3600))
        return [
            ("upcoming", ClassWidgetEntry(date: now, moment: .upcoming(first, since: now.addingTimeInterval(-40 * 60)), hasTimetable: true)),
            ("ongoing", ClassWidgetEntry(date: now, moment: .ongoing(ongoing, next: next), hasTimetable: true)),
            ("tomorrow", ClassWidgetEntry(date: now, moment: .upcoming(tomorrow, since: nil), hasTimetable: true)),
            ("empty", ClassWidgetEntry(date: now, moment: .none, hasTimetable: false)),
        ]
    }
}
