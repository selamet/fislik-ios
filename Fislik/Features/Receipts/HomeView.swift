import SwiftUI

enum ClientRoute: Hashable {
    case receipt(id: String)
    case search
    case credits
    case plan
    case reports
    case statements
    case company
    case notificationPrefs
    case changePassword
    case accountants
}

enum ClientSheet: Identifiable {
    case addReceipt
    case camera
    case submit
    case export
    case inviteAccountant
    case companySwitcher
    case inviteMember

    var id: String { "\(self)" }
}

/// Navigation + presentation state shared across client tabs.
@MainActor
@Observable
final class ClientRouter {
    enum Tab: Hashable { case receipts, accountant, notifications, profile }

    var tab: Tab = .receipts
    var receiptsPath: [ClientRoute] = []
    var profilePath: [ClientRoute] = []
    var notificationsPath: [ClientRoute] = []
    var companyPath: [ClientRoute] = []
    /// Member invite being reviewed (universal link, push or in-app banner).
    var memberInvite: AcceptMemberInviteView.Source?
    /// An invite link (either kind) opened while signed in.
    var inviteLink: InviteLinkToken?
    var sheet: ClientSheet?
    var period: Period = .current

    func open(_ route: ClientRoute) {
        tab = .receipts
        receiptsPath.append(route)
    }
}

/// 2G / 2H / 2J / 2N — the client's month screen.
struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(ClientRouter.self) private var router
    @Environment(UploadQueue.self) private var uploads
    @State private var store = ReceiptStore.shared
    @State private var companies = CompanyStore.shared
    @State private var filter: ReceiptFilter = .all
    @State private var pickingPhotos = false
    @AppStorage("homeLayout") private var listLayout = false
    @AppStorage("accountantStepDismissed") private var accountantStepDismissed = false

    private var period: Period { router.period }
    private var isOffline: Bool { store.offline || !Connectivity.shared.isOnline }
    private var month: MonthState { store.state(period) }

    var body: some View {
        @Bindable var router = router
        let receipts = month.receipts
        let visible = receipts.filter { $0.matches(filter) }
        let dupes = receipts.duplicateIds

        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                header(receipts: receipts)
                    .padding(.bottom, 2)

                if isUploader {
                    FBanner(
                        icon: .circleAlert,
                        tone: .brand,
                        text: Text("Bu şirkette yalnızca ") + Text("senin yüklediğin").bold()
                            + Text(" fişleri görürsün. Muhasebeciye gönderimi şirket yöneticisi yapar.")
                    )
                }

                ForEach(companies.invites) { invite in
                    FBanner(
                        icon: .userPlus,
                        tone: .brand,
                        text: Text("\(invite.inviterName ?? invite.companyName) seni ") + Text(invite.companyName).bold() + Text(" ekibine davet etti")
                    ) {
                        FMiniButton(title: "Gör", height: 30) { router.memberInvite = .invite(invite) }
                    }
                }

                if !month.loaded, let error = store.error {
                    LoadErrorView(error: error, retry: { Task { await store.refreshAll(period) } }, onShowCache: store.hasCache(period) ? { store.showCache(period) } : nil)
                } else if month.loaded && receipts.isEmpty && uploads.items(for: period).isEmpty && !month.lock.locked {
                    EmptyMonthView(period: period, previous: store.state(period.previous)) {
                        router.sheet = .camera
                    } onGallery: {
                        pickingPhotos = true
                    } onPrevious: {
                        change(period.previous)
                    }
                } else {
                    content(receipts: receipts, visible: visible, dupes: dupes)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .refreshable { await store.refreshAll(period) }
        .background(FColor.bg.ignoresSafeArea())
        .fStatusBarBackdrop()
        .overlay(alignment: .bottomTrailing) {
            if !month.lock.locked && !(month.loaded && receipts.isEmpty && uploads.items(for: period).isEmpty) {
                CameraFAB { router.sheet = .addReceipt }
                    .padding(.trailing, 16)
                    .padding(.bottom, 16)
            }
        }
        .receiptPhotosPicker(isPresented: $pickingPhotos, period: period)
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .top) {
            if let notice = uploads.notice {
                FToast(text: notice) { uploads.notice = nil }
            }
        }
        .undoDeleteToast(store)
        .onChange(of: Connectivity.shared.isOnline) { _, online in
            if online { Task { await store.load(period, force: true) } }
        }
        // Re-runs on a company switch too: the store was reset for the new tenant.
        .task(id: "\(period.raw)|\(companies.activeId ?? "")") {
            await store.load(period)
            if store.credits == nil { await store.refreshCredits() }
            if BillingStore.shared.billing == nil { await BillingStore.shared.refresh() }
            if !store.grantsLoaded { await store.refreshGrants() }
            await store.load(period.previous)
        }
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
            if value.translation.width < -60, period < .current { change(period.next) }
            if value.translation.width > 60 { change(period.previous) }
        })
    }

    private func change(_ p: Period) {
        guard p <= .current else { return }
        withAnimation(.snappy) { router.period = p }
        filter = .all
    }

    // MARK: Header

    @ViewBuilder
    private func header(receipts: [Receipt]) -> some View {
        HStack {
            if let company = companies.active {
                CompanyHeaderButton(company: company) { router.sheet = .companySwitcher }
            } else {
                FislikLogo()
            }
            Spacer(minLength: 12)
            if isOffline {
                OfflinePill()
            } else {
                HStack(spacing: 8) {
                    FIconButton(icon: .search) { router.receiptsPath.append(.search) }
                        .accessibilityLabel("Ara")
                    FIconButton(icon: .bell, badge: app.unreadCount > 0 ? (app.unreadCount > 9 ? "9+" : "\(app.unreadCount)") : nil) {
                        router.tab = .notifications
                    }
                    .accessibilityLabel("Bildirimler")
                }
            }
        }
        .frame(height: 44)

        MonthTitleBar(period: period, canGoNext: period < .current, onChange: change) {
            HStack(spacing: 6) {
                Text(eyebrow(receipts: receipts))
                if month.lock.locked {
                    HStack(spacing: 4) {
                        Icon(.lock, size: 12)
                        Text("KAPALI")
                    }
                    .foregroundStyle(FColor.warning)
                }
            }
            .fFont(11, .heavy, tracking: 0.4)
            .foregroundStyle(FColor.muted)
        }
        .padding(.top, 6)
    }

    /// Uploaders only see (and own) what they uploaded in this company.
    private var isUploader: Bool { companies.active?.role == .uploader }

    /// Limit note. Managers are taken to the plan screen; uploaders cannot
    /// change the plan, so they are pointed at someone who can.
    @ViewBuilder
    private func limitBanner(_ tone: FBannerTone, _ icon: FIcon, _ message: String, cta: String) -> some View {
        if isUploader {
            FBanner(icon: icon, tone: tone, text: Text(message + " Planı şirket yöneticisi yükseltebilir."))
                .accessibilityIdentifier("limit-banner")
        } else {
            Button { router.receiptsPath.append(.plan) } label: {
                FBanner(icon: icon, tone: tone, text: Text(message)) {
                    Text(cta).fFont(12, .heavy).foregroundStyle(FColor.brand).fixedSize()
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("limit-banner")
        }
    }

    private func eyebrow(receipts: [Receipt]) -> String {
        let title = isUploader ? "YÜKLEDİKLERİM" : "FİŞLER"
        if isOffline, let at = month.updatedAt { return "\(title) · SON GÜNCELLEME \(TR.time(at))" }
        let uploading = uploads.items(for: period).filter { !$0.isDone }.count
        if uploading > 0 { return "\(title) · \(receipts.count + uploading) FİŞ" }
        if listLayout && !receipts.isEmpty { return "\(title) · \(receipts.count) FİŞ · \(TR.money(month.summary.totalAmount))" }
        if isUploader && !receipts.isEmpty { return "\(title) · \(receipts.count) FİŞ" }
        return title
    }

    // MARK: Content

    @ViewBuilder
    private func content(receipts: [Receipt], visible: [Receipt], dupes: Set<String>) -> some View {
        banners
        UploadProgressCard(period: period)

        if receipts.isEmpty && month.lock.locked {
            VStack(spacing: 6) {
                Icon(.inbox, size: 24).foregroundStyle(FColor.faint)
                Text("Bu ayda fiş yok").fFont(15, .heavy)
                Text("Yeni fişlerin ilk açık aya eklenir.").fFont(13, .medium).foregroundStyle(FColor.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        } else {
            monthBody(receipts: receipts, visible: visible, dupes: dupes)
        }
    }

    @ViewBuilder
    private func monthBody(receipts: [Receipt], visible: [Receipt], dupes: Set<String>) -> some View {
        HStack(spacing: 8) {
            CreditsPill(credits: store.credits) { router.receiptsPath.append(.credits) }
            Spacer(minLength: 0)
            if !month.lock.locked && !isUploader {
                Button { router.sheet = .submit } label: {
                    HStack(spacing: 6) {
                        Icon(.send, size: 14)
                        Text("Muhasebeciye gönder")
                    }
                    .fFont(12.5, .bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(FColor.brand, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .fBrandShadow()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(receipts.isEmpty)
            }
        }

        if !listLayout {
            HStack(spacing: 8) {
                FStatTile(title: "FİŞ", value: "\(receipts.count)")
                FStatTile(title: "ANALİZ", value: "\(month.summary.analyzedCount)", suffix: "/\(receipts.count)")
                FStatTile(title: "İŞLENEN", value: "\(receipts.filter(\.processed).count)", suffix: "/\(receipts.count)")
            }
            TotalsCard(summary: month.summary)
        }
        ReportsRow { router.receiptsPath.append(.reports) }
        if !receipts.isEmpty {
            ExportRow(canShareLink: !isUploader) { router.sheet = .export }
        }

        filterBar(receipts: receipts)

        if listLayout {
            ForEach(visible.groupedForList(period: period), id: \.title) { group in
                HStack {
                    Text("\(group.title) · \(group.receipts.count) FİŞ").fFont(11.5, .heavy, tracking: 0.3)
                    Spacer()
                    Text(TR.money(group.receipts.totalAmount)).fFont(11.5, .bold).monospacedDigit()
                }
                .foregroundStyle(FColor.muted)
                .padding(.horizontal, 2)
                .padding(.top, 4)
                FGroupedCard {
                    ForEach(Array(group.receipts.enumerated()), id: \.element.id) { i, r in
                        if i > 0 { RowDivider() }
                        Button { router.receiptsPath.append(.receipt(id: r.id)) } label: { ReceiptRow(receipt: r) }
                            .buttonStyle(.plain)
                    }
                }
            }
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                UploadPlaceholderCards(period: period)
                ForEach(visible) { r in
                    Button { router.receiptsPath.append(.receipt(id: r.id)) } label: {
                        ReceiptCard(receipt: r, duplicate: dupes.contains(r.id), dimmed: month.lock.locked)
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        if visible.isEmpty && !receipts.isEmpty {
            Text("Bu filtrede fiş yok.")
                .fFont(13, .semibold).foregroundStyle(FColor.muted)
                .frame(maxWidth: .infinity).padding(.vertical, 30)
        }
    }

    @ViewBuilder
    private var banners: some View {
        if month.lock.locked {
            FBanner(icon: .lock, tone: .warning, text: Text("Bu ay muhasebecin tarafından ") + Text("kapatıldı").fontWeight(.heavy) + Text(" — mevcut fişlerde değişiklik yapılamaz; yeni fişler ilk açık aya eklenir."))
        }
        if let credits = store.credits, period == .current {
            switch credits.limitState {
            case .full:
                limitBanner(.warning, .triangleAlert, "Bu ayın fiş limiti doldu (\(credits.used)/\(credits.limit ?? credits.used)). Yeni fişler yüklenir, okunmaları limit yenilenene ya da plan yükseltilene kadar bekler.", cta: "Planı yükselt →")
            case .near:
                limitBanner(.neutral, .clock, "Bu ay \(credits.remaining ?? 0) fiş hakkın kaldı (\(credits.used)/\(credits.limit ?? 0)). Limit dolunca fişler yüklenir ama okunmaları bekler.", cta: "Planlar →")
            case .ok:
                EmptyView()
            }
        }
        if store.needsAccountant && !isUploader && !accountantStepDismissed {
            AccountantStepCard { router.sheet = .inviteAccountant } onDismiss: { withAnimation { accountantStepDismissed = true } }
        }
        if let sent = month.submission?.lastSentAt {
            let processed = month.receipts.filter(\.processed).count
            let name = store.activeAccountant?.displayName
            let suffix = processed > 0 && name != nil ? " · \(name!) işledi (\(processed)/\(month.receipts.count))" : ""
            FBanner(icon: .circleCheck, tone: .success, text: Text("Gönderildi: \(TR.longDateTime(sent))\(suffix)"))
        }
    }

    private func filterBar(receipts: [Receipt]) -> some View {
        let unprocessed = receipts.filter { !$0.processed }.count
        let issues = receipts.filter { $0.openIssue != nil }.count
        return HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    FChip(title: "Tümü · \(receipts.count)", selected: filter == .all) { filter = .all }
                    FChip(title: unprocessed > 0 ? "İşlenmedi · \(unprocessed)" : "İşlenmedi", selected: filter == .unprocessed) { filter = .unprocessed }
                    FChip(title: "İşlendi", selected: filter == .processed) { filter = .processed }
                    FChip(title: issues > 0 ? "Sorunlu · \(issues)" : "Sorunlu", selected: filter == .issues) { filter = .issues }
                }
            }
            LayoutToggle(list: $listLayout)
        }
    }
}

extension View {
    /// Offers to take back the receipt `store` deleted last.
    func undoDeleteToast(_ store: ReceiptStore) -> some View { modifier(UndoDeleteToast(store: store)) }
}

private struct UndoDeleteToast: ViewModifier {
    let store: ReceiptStore
    @State private var failure: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let receipt = store.lastDeleted {
                FToast(text: "Fiş silindi", actionTitle: "Geri al", action: { undo(receipt) }) { store.lastDeleted = nil }
                    .id(receipt.id)
            } else if let failure {
                FToast(text: failure, icon: .circleAlert) { self.failure = nil }
            }
        }
    }

    private func undo(_ receipt: Receipt) {
        store.lastDeleted = nil
        Task {
            do { try await store.restore(receipt) } catch let e as APIError { failure = e.message } catch {}
        }
    }
}

/// Entry to the export sheet.
struct ExportRow: View {
    let canShareLink: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                FIconTile(icon: .share, size: 32, iconSize: 15)
                VStack(alignment: .leading, spacing: 1) {
                    Text(canShareLink ? "Dışa aktar ve paylaş" : "Dışa aktar").fFont(13.5, .heavy)
                    Text(canShareLink ? "Excel, PDF, ZIP ya da bağlantı" : "Excel, PDF ya da ZIP").fFont(11.5, .semibold).foregroundStyle(FColor.muted)
                }
                Spacer(minLength: 0)
                Icon(.chevronRight, size: 16).foregroundStyle(FColor.ink.opacity(0.3))
            }
            .foregroundStyle(FColor.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .fCard(radius: 14)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("export-row")
    }
}

/// The active company's own month in the export sheet.
struct OwnMonthExportSheet: View {
    let period: Period

    var body: some View {
        let company = CompanyStore.shared.active
        let receipts = ReceiptStore.shared.state(period).receipts
        ExportSheet(clientName: company?.name ?? "Fişlik", clientId: nil, period: period, all: receipts, filtered: receipts,
                    canShareLink: company?.role != .uploader)
    }
}

/// Shown after the first reading while there is no accountant to send to.
struct AccountantStepCard: View {
    let onInvite: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            FIconTile(icon: .userPlus, size: 40, iconSize: 18)
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sıradaki adım: muhasebecini ekle").fFont(14, .heavy)
                    Text("Fişlerini aynı anda görür, ay sonunda tek dokunuşla gönderirsin.")
                        .fFont(12.5, .medium).foregroundStyle(FColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(action: onInvite) { Text("Muhasebecini davet et") }
                    .buttonStyle(.f(.primary, height: 44, fontSize: 13.5, hPadding: 16))
                    .fixedSize()
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Icon(.x, size: 15).foregroundStyle(FColor.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kapat")
            .padding([.top, .trailing], -12)
        }
        .foregroundStyle(FColor.ink)
        .padding(14)
        .fCard(radius: 16)
        .accessibilityIdentifier("accountant-step")
    }
}

/// Grid / list switch.
struct LayoutToggle: View {
    @Binding var list: Bool

    var body: some View {
        HStack(spacing: 0) {
            segment(.layoutGrid, active: !list) { list = false }
            segment(.list, active: list) { list = true }
        }
        // The frame is drawn smaller than the 44 pt touch area.
        .background {
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            shape.fill(FColor.card).overlay(shape.strokeBorder(FColor.lineStrong)).padding(.vertical, 5)
        }
    }

    private func segment(_ icon: FIcon, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { withAnimation(.snappy) { action() } }) {
            Icon(icon, size: 14)
                .foregroundStyle(active ? .white : FColor.muted)
                .frame(width: 34, height: 28)
                .background(active ? FColor.brand : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel(icon == .list ? "Liste görünümü" : "Kart görünümü")
    }
}

/// "● Bu ay 12/50 analiz"
struct CreditsPill: View {
    let credits: Credits?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label)
            }
            .fFont(11, .heavy)
            .foregroundStyle(credits?.exhausted == true ? FColor.warning : FColor.muted)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(FColor.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(FColor.lineStrong))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var label: String {
        guard let credits else { return "Bu ay —" }
        if credits.unlimited { return "Bu ay \(credits.used) analiz · sınırsız" }
        return "Bu ay \(credits.used)/\(credits.limit ?? 0) analiz"
    }

    private var color: Color { credits?.exhausted == true ? FColor.warning : FColor.muted }
}

/// 2J
struct EmptyMonthView: View {
    let period: Period
    let previous: MonthState
    let onCamera: () -> Void
    let onGallery: () -> Void
    let onPrevious: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 36, style: .continuous).fill(FColor.brand.opacity(0.08))
                RoundedRectangle(cornerRadius: 4)
                    .fill(FColor.card)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(FColor.brand.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                    .frame(width: 62, height: 78)
                    .rotationEffect(.degrees(-6))
                Icon(.camera, size: 20)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(FColor.brand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: FColor.brand.opacity(0.6), radius: 10, y: 8)
                    .offset(x: 24, y: 24)
            }
            .frame(width: 132, height: 132)

            VStack(spacing: 6) {
                Text("Bu ay henüz fiş yok").fFont(18, .heavy, tracking: -0.3)
                Text("Aldığın ilk fişin fotoğrafını çek, gerisini Fişlik halletsin. Tutar ve KDV otomatik okunur.")
                    .fFont(13.5, .medium).foregroundStyle(FColor.muted).multilineTextAlignment(.center).lineSpacing(3)
                    .frame(maxWidth: 280)
            }

            HStack(spacing: 10) {
                Button(action: onCamera) { FButtonLabel(title: "Fiş Çek", icon: .camera) }
                    .buttonStyle(.f(.primary, height: 46, fontSize: 14, hPadding: 18))
                    .fixedSize()
                Button(action: onGallery) { FButtonLabel(title: "Galeriden Seç", icon: .images) }
                    .buttonStyle(.f(.secondary, height: 46, fontSize: 14, hPadding: 16))
                    .fixedSize()
            }

            if !previous.receipts.isEmpty {
                Button(action: onPrevious) {
                    HStack(spacing: 10) {
                        Icon(.chevronLeft, size: 16).foregroundStyle(FColor.muted)
                        (Text(period.previous.title).fontWeight(.heavy).foregroundColor(FColor.ink)
                         + Text(" · \(previous.receipts.count) fiş · \(TR.money(previous.summary.totalAmount))")
                         + (previous.submission?.lastSentAt != nil ? Text(" · ") + Text("Gönderildi").foregroundColor(FColor.success) : Text("")))
                            .fFont(12.5, .semibold)
                            .foregroundStyle(FColor.muted)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .fCard(radius: 14)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }
}

/// Dark "Çevrimdışı" pill (2AB).
struct OfflinePill: View {
    var body: some View {
        HStack(spacing: 6) {
            Icon(.zapOff, size: 14)
            Text("Çevrimdışı")
        }
        .fFont(12.5, .bold)
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .frame(height: 30)
        .background(Color(hex: 0x0C1A18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
