import SwiftUI

private typealias Room = WatchlinkStyle.Room

/// The developer's own notices: a title and a line, sent as written to her phone,
/// this one, or both. Only shown to the account the server lets through; the push
/// Worker checks again before anything reaches Apple. Not end-to-end encrypted:
/// Apple carries the text as it is.
struct DevNoticeSheet: View {
    let store: WatchlinkStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var message = ""
    @State private var toPartner = true
    @State private var toMe = false
    @State private var sending = false
    @State private var status: String?
    @State private var sentCount = 0

    private static let titleLimit = 60
    private static let messageLimit = 300

    private var partner: String { store.partnerName.isEmpty ? "Partnerin" : store.partnerName }
    private var ready: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (toPartner || toMe) && !sending
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Başlık", text: $title)
                        .onChange(of: title) { _, text in if text.count > Self.titleLimit { title = String(text.prefix(Self.titleLimit)) } }
                    TextField("Mesaj", text: $message, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: message) { _, text in if text.count > Self.messageLimit { message = String(text.prefix(Self.messageLimit)) } }
                } footer: {
                    Text("Olduğu gibi gider; gizli bildirimler açık olsa bile. Uçtan uca şifreli değildir, özel bir şey yazma.")
                }
                Section("Kime") {
                    Toggle(partner, isOn: $toPartner).tint(Room.sageDeep)
                    Toggle("Bana", isOn: $toMe).tint(Room.sageDeep)
                }
                Section {
                    Button {
                        Task { await send() }
                    } label: {
                        HStack {
                            Text(sending ? "Gönderiliyor…" : "Gönder")
                            Spacer()
                            if sending { ProgressView() }
                        }
                    }
                    .disabled(!ready)
                    if let status {
                        Text(status).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Geliştirici bildirimi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Bitti") { dismiss() } }
            }
            .sensoryFeedback(.success, trigger: sentCount)
        }
    }

    private func send() async {
        sending = true
        status = nil
        let problem = await store.sendDevNotice(
            title: title.trimmingCharacters(in: .whitespaces),
            body: message.trimmingCharacters(in: .whitespacesAndNewlines),
            toPartner: toPartner, toMe: toMe)
        sending = false
        if let problem {
            status = problem
        } else {
            status = "Gönderildi."
            sentCount += 1
            message = ""
        }
    }
}
