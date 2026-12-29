import SwiftUI
import UIKit

/// A read-only link to one month, for someone without a Fişlik account.
/// `url` comes back only when the link is created: the server keeps a hash.
struct MonthShare: Decodable, Identifiable, Equatable {
    let id: String
    let period: String
    let createdAt: Date
    let expiresAt: Date
    var url: String?
}

/// Makes and closes share links of the active company's month.
struct ShareLinkSection: View {
    let period: Period

    @State private var days = 30
    @State private var created: MonthShare?
    @State private var active: [MonthShare] = []
    @State private var working = false
    @State private var closing: String?
    @State private var copied = false
    @State private var error: String?
    @State private var sharing: ShareFile?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Bağlantıyı açan kişi yalnızca \(period.title) fişlerini görür ve indirir. Üye olması gerekmez, bir şey değiştiremez.")
                .fFont(12.5, .semibold).foregroundStyle(FColor.muted).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            if let url = created?.url.flatMap(URL.init(string:)) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(url.absoluteString).fFont(12.5, .semibold).foregroundStyle(FColor.ink).lineLimit(2).textSelection(.enabled)
                    Text("Bu bağlantı bir daha gösterilmez; şimdi gönder ya da kopyala.").fFont(11.5, .semibold).foregroundStyle(FColor.muted)
                    Button { sharing = ShareFile(url: url) } label: { FButtonLabel(title: "Bağlantıyı gönder", icon: .share) }
                        .buttonStyle(.f(.primary, height: 52, fontSize: 15, radius: 16))
                    Button(copied ? "Kopyalandı" : "Kopyala") {
                        UIPasteboard.general.url = url
                        copied = true
                    }
                    .buttonStyle(.fSecondary)
                }
                .padding(14)
                .fCard(radius: 16)
            } else {
                HStack {
                    Text("Geçerlilik").fFont(12.5, .semibold).foregroundStyle(FColor.muted)
                    Spacer()
                    FSegmented(options: [(7, "7 gün"), (30, "30 gün"), (90, "90 gün")], selection: $days, height: 34).fixedSize()
                }
                Button(action: create) { FButtonLabel(title: "Bağlantı oluştur", icon: .share, loading: working) }
                    .buttonStyle(.f(.primary, height: 52, fontSize: 15, radius: 16))
                    .disabled(working)
                    .accessibilityIdentifier("create-share-link")
            }

            if let error { Text(error).fFont(12, .semibold).foregroundStyle(FColor.danger) }

            if !active.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AÇIK BAĞLANTILAR").fEyebrow()
                    FGroupedCard {
                        ForEach(Array(active.enumerated()), id: \.element.id) { i, share in
                            if i > 0 { RowDivider() }
                            HStack {
                                Text("\(TR.longDay(share.expiresAt)) tarihine kadar").fFont(13, .semibold)
                                Spacer()
                                Button(closing == share.id ? "Kapatılıyor…" : "Kapat") { close(share) }
                                    .fFont(13, .heavy)
                                    .foregroundStyle(FColor.danger)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                                    .disabled(closing != nil)
                                    .accessibilityLabel("\(TR.longDay(share.expiresAt)) tarihli bağlantıyı kapat")
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                }
            }
        }
        .task { await reload() }
        .sheet(item: $sharing) { ShareSheet(items: [$0.url]) }
    }

    private func reload() async {
        if let all = try? await API.monthShares() { active = all.filter { $0.period == period.raw } }
    }

    private func create() {
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                created = try await API.createMonthShare(period, days: days)
                copied = false
                await reload()
            } catch let e as APIError { error = e.message } catch {}
        }
    }

    private func close(_ share: MonthShare) {
        closing = share.id
        error = nil
        Task {
            defer { closing = nil }
            do {
                try await API.closeMonthShare(share.id)
                if created?.id == share.id { created = nil }
                active.removeAll { $0.id == share.id }
            } catch let e as APIError { error = e.message } catch {}
        }
    }
}
