import SwiftUI
import WidgetKit

/// Sonraki ders: the next class of this phone's own timetable, on the lock screen
/// (inline, circular, rectangular) and the home screen (small). The app writes the
/// next four weeks of classes into the App Group; the timeline changes at every
/// class start and end, and the countdowns tick by themselves in between.
@main
struct WatchlinkWidgets: WidgetBundle {
    var body: some Widget {
        NextClassWidget()
    }
}

struct NextClassWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ClassFeed.widgetKind, provider: NextClassProvider()) { entry in
            NextClassView(entry: entry)
                .containerBackground(for: .widget) { WidgetPalette.cream }
        }
        .configurationDisplayName("Sonraki ders")
        .description("Bir sonraki dersine ne kadar kaldığını gösterir.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall])
    }
}

struct NextClassView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ClassWidgetEntry

    var body: some View {
        switch family {
        case .accessoryRectangular: ClassRectangularView(entry: entry)
        case .accessoryCircular: ClassCircularView(entry: entry)
        case .accessoryInline: ClassInlineView(entry: entry)
        default: ClassSmallView(entry: entry)
        }
    }
}

struct NextClassProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClassWidgetEntry {
        ClassWidgetSamples.entries()[0].entry
    }

    func getSnapshot(in context: Context, completion: @escaping (ClassWidgetEntry) -> Void) {
        let now = Date()
        let feed = ClassFeed.read()
        if context.isPreview && feed.classes.isEmpty {
            completion(ClassWidgetSamples.entries(now: now)[0].entry)
        } else {
            completion(ClassWidgetEntry(date: now, moment: ClassFeed.moment(at: now, in: feed.classes),
                                        hasTimetable: feed.hasTimetable))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClassWidgetEntry>) -> Void) {
        let now = Date()
        let feed = ClassFeed.read()
        let dates = ClassFeed.timeline(from: now, classes: feed.classes)
        let entries = dates.map {
            ClassWidgetEntry(date: $0, moment: ClassFeed.moment(at: $0, in: feed.classes), hasTimetable: feed.hasTimetable)
        }
        // After the last change point, ask again (the app also reloads it whenever the list changes).
        completion(Timeline(entries: entries, policy: .after(dates.last ?? now.addingTimeInterval(6 * 3600))))
    }
}
