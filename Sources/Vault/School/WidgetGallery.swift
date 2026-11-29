#if DEBUG
import SwiftUI

/// Simulator only (`-WLWidgets`): the widget's pictures at their real sizes, so the
/// UI tour can photograph them (the simulator can't screenshot a lock screen).
struct WidgetGallery: View {
    private let samples = ClassWidgetSamples.entries()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                lockScreen
                homeScreen
            }
            .padding(20)
        }
        .background(Color.black.ignoresSafeArea())
    }

    private var lockScreen: some View {
        VStack(alignment: .leading, spacing: 14) {
            caption("Kilit ekranı")
            ForEach(samples, id: \.label) { sample in
                VStack(alignment: .leading, spacing: 8) {
                    ClassInlineView(entry: sample.entry)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .frame(width: 300, alignment: .leading)
                    HStack(spacing: 12) {
                        ClassCircularView(entry: sample.entry, inApp: true)
                            .frame(width: 72, height: 72)
                        ClassRectangularView(entry: sample.entry)
                            .frame(width: 170, height: 76)
                    }
                }
                .foregroundStyle(.white)
                .tint(.white)
                .padding(12)
                .background(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityIdentifier("widget-lock-\(sample.label)")
            }
        }
    }

    private var homeScreen: some View {
        VStack(alignment: .leading, spacing: 14) {
            caption("Ana ekran")
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                LazyVGrid(columns: [GridItem(.fixed(160)), GridItem(.fixed(160))], alignment: .leading, spacing: 14) {
                    ForEach(samples, id: \.label) { sample in
                        ClassSmallView(entry: sample.entry)
                            .padding(16)
                            .frame(width: 160, height: 160)
                            .background(WidgetPalette.cream, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                }
                .environment(\.colorScheme, scheme)
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.white.opacity(0.6))
    }
}
#endif
