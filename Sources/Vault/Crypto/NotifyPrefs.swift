import Foundation

/// Notification settings the app writes and the notification extension reads,
/// through the App Group's shared defaults. Per phone: each person sets their own.
enum NotifyPrefs {
    private static let defaults = UserDefaults(suiteName: SharedPairKey.accessGroup)
    private static let camouflageKey = "wl.notify.camouflage"

    /// Gizli bildirimler: messages from the partner arrive as an ordinary-looking
    /// app notice, so only this phone's owner knows who wrote.
    static var camouflage: Bool {
        get { defaults?.bool(forKey: camouflageKey) ?? false }
        set { defaults?.set(newValue, forKey: camouflageKey) }
    }

    /// What a camouflaged message says instead. Nothing that could worry or look like phishing
    /// (no cargo, bank or sign-in alerts).
    static let decoys = [
        "Beklediğin indirim geldi 🎉",
        "Bunu görmüş müydün? 👀",
        "Sepetindeki ürün tükenmek üzere",
        "Haftanın önerileri hazır ✨",
        "Sana özel bir fırsat var",
        "Bugün kaçırmaman gereken bir şey var",
        "Yeni bir rozet kazandın 🏅",
        "Listen güncellendi",
        "Bir şeye göz atmayı unutma",
        "Günün sürprizi seni bekliyor 🎁",
        "Takip ettiğin şeyde yeni bir gelişme var",
        "Bu hafta neler oldu, bir bak",
    ]

    static func decoy() -> String { decoys.randomElement() ?? decoys[0] }
}
