import Foundation
import Observation
import SwiftUI

/// Thread-safe copy of the token for the networking layer.
final class TokenBox: @unchecked Sendable {
    static let shared = TokenBox()
    private let lock = NSLock()
    private var _value: String?

    var value: String? {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}

/// Global session + navigation state.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case launching
        case onboarding
        case auth
        case locked          // Face ID gate
        case companySetup
        case main
    }

    enum DeepLink: Equatable {
        case invite(token: String)
        /// Company member invite: by link token (`/uye-davet/{token}`) or by membership id (push / in-app).
        case memberInvite(token: String)
        case memberInviteId(String)
        case passwordReset(token: String)
        case receipt(id: String, period: Period?)
        case camera
        case notifications
        case month(Period)
    }

    var phase: Phase = .launching
    var user: User?
    var sessionExpired = false
    var pendingLink: DeepLink?
    var unreadCount = 0
    /// Set when an invite just put the user in a company or grant; the tab
    /// views show the welcome screen for it, then clear it.
    var joined: JoinedViaInvite?
    /// A join waiting for the invite sheet to finish closing before the
    /// welcome cover is presented (SwiftUI drops a cover requested mid-dismiss).
    private var queuedJoin: JoinedViaInvite?

    @ObservationIgnored
    @AppStorage("onboardingDone") private var onboardingDone = false
    @ObservationIgnored
    @AppStorage("faceIDEnabled") var faceIDEnabled = false
    @ObservationIgnored
    @AppStorage("companySkipped") private var companySkipped = false

    private(set) var token: String? {
        didSet { TokenBox.shared.value = token }
    }

    init() {
        APIClient.shared.tokenProvider = { TokenBox.shared.value }
        APIClient.shared.companyIdProvider = { CompanyStore.storedActiveId() }
        APIClient.shared.onUnauthorized = { [weak self] in
            Task { @MainActor in self?.sessionExpired = true }
        }
    }

    var isAccountant: Bool { user?.role == .accountant }

    // MARK: Launch

    func start() async {
        #if DEBUG
        if DemoMode.isOn {
            onboardingDone = true
            token = DemoMode.token
            await restore()
            return
        }
        #endif
        if faceIDEnabled, Keychain.hasBiometricToken {
            phase = .locked
            return
        }
        if let stored = Keychain.token() {
            token = stored
            await restore()
        } else {
            // A cold start from an invite link skips the intro too.
            let openedInvite = pendingLink.flatMap(Self.inviteToken(of:)) != nil
            phase = onboardingDone || openedInvite ? .auth : .onboarding
        }
    }

    func unlockWithFaceID() async {
        guard let stored = await Keychain.biometricToken(reason: "Fişlik'e giriş yap") else { return }
        token = stored
        await restore()
    }

    private func restore() async {
        do {
            user = try await API.me()
            await routeAfterLogin()
        } catch APIError.unauthorized, APIError.server(401, _) {
            signOutLocally()
        } catch {
            // Offline: keep the session and show cached data.
            user = SessionCache.user
            phase = user == nil ? .auth : .main
        }
    }

    func finishOnboarding() {
        onboardingDone = true
        phase = .auth
    }

    // MARK: Auth

    func signedIn(_ auth: AuthResponse, inviteInProgress: Bool = false) async {
        token = auth.accessToken
        Keychain.saveToken(auth.accessToken)
        if faceIDEnabled { _ = Keychain.saveBiometricToken(auth.accessToken) }
        user = auth.user
        sessionExpired = false
        onboardingDone = true
        if let joinedViaInvite = auth.joinedViaInvite { joined = joinedViaInvite }
        await routeAfterLogin(inviteInProgress: inviteInProgress)
        if let joinedViaInvite = auth.joinedViaInvite { await didJoin(joinedViaInvite) }
    }

    private func routeAfterLogin(inviteInProgress: Bool = false) async {
        SessionCache.user = user
        if user?.role == .client {
            await CompanyStore.shared.load()
            await CompanyStore.shared.loadInvites()
        }
        if user?.role == .client, !companySkipped, !Self.skipsCompanySetup(joined: joined, inviteInProgress: inviteInProgress),
           (try? await API.company()) == .some(nil) {
            phase = .companySetup
        } else {
            phase = .main
        }
    }

    func companyDone(skipped: Bool) {
        if skipped { companySkipped = true }
        phase = .main
    }

    func setFaceID(_ enabled: Bool) {
        faceIDEnabled = enabled
        if enabled, let token {
            faceIDEnabled = Keychain.saveBiometricToken(token)
        } else {
            Keychain.deleteBiometricToken()
        }
    }

    /// The e-mail code was accepted: keep the fresh user and pull in what the
    /// verified address now unlocks (member invites, grants, notifications).
    func emailVerified(_ verified: User) {
        var updated = verified
        updated.impersonated = user?.impersonated ?? false
        user = updated
        SessionCache.user = updated
        Task {
            await CompanyStore.shared.loadInvites()
            await ReceiptStore.shared.refreshGrants()
            await NotificationsStore.shared.refresh()
        }
    }

    func signOut() async {
        if let deviceToken = PushManager.shared.deviceToken {
            try? await API.unregisterDevice(token: deviceToken)
        }
        signOutLocally()
    }

    func signOutLocally() {
        token = nil
        user = nil
        joined = nil
        queuedJoin = nil
        sessionExpired = false
        Keychain.clear()
        faceIDEnabled = false
        SessionCache.clear()
        ReceiptStore.shared.reset()
        NotificationsStore.shared.reset()
        BillingStore.shared.reset()
        CompanyStore.shared.reset()
        UploadQueue.shared.clearAll()
        Task { await ReceiptImageLoader.shared.clear() }
        PushManager.shared.setBadge(0)
        LocalNotifier.cancelReminders()
        WidgetData.clear()
        phase = .auth
    }

    /// Push payload → deep link (`type` + string payload values).
    static func link(forNotification type: String, payload: [String: String]) -> DeepLink? {
        let period = payload["period"].flatMap(Period.init)
        switch type {
        case "issue_opened":
            return payload["receipt_id"].map { .receipt(id: $0, period: period) }
        case "receipts_processed", "period_locked":
            return period.map { .month($0) }
        case "month_end_reminder":
            return .month(period ?? .current)
        case "uploads_finished", "weekly_digest":
            return .month(.current)
        case "member_invite":
            return payload["membership_id"].map { .memberInviteId($0) } ?? .notifications
        default:
            return .notifications
        }
    }

    // MARK: Deep links

    func handle(url: URL) {
        guard let link = Self.parse(url) else { return }
        pendingLink = link
        // Someone opening an invite link came for that invite, not the intro.
        if Self.inviteToken(of: link) != nil, phase == .onboarding {
            onboardingDone = true
            phase = .auth
        }
    }

    /// An invite put the user in a company or grant: make that company the
    /// active one (clients) and let the tab views show the welcome screen.
    func didJoin(_ result: JoinedViaInvite, deferWelcome: Bool = false) async {
        if deferWelcome { queuedJoin = result } else { joined = result }
        guard user?.role == .client, let companyId = result.companyId else { return }
        await CompanyStore.shared.load()
        CompanyStore.shared.select(companyId)
        if phase == .companySetup { phase = .main }
    }

    /// Shows the welcome cover for a join queued while a sheet was closing.
    func presentQueuedWelcome() {
        guard let queued = queuedJoin else { return }
        queuedJoin = nil
        joined = queued
    }

    /// The token of an invite link (either kind), nil for other links.
    static func inviteToken(of link: DeepLink) -> String? {
        switch link {
        case .invite(let token), .memberInvite(let token): token
        default: nil
        }
    }

    /// Joining through an invite replaces the new-user company setup.
    /// Logging in to accept an invite skips it too: the invite is accepted
    /// (or its sheet opens) right after, and setup would flash or block it.
    static func skipsCompanySetup(joined: JoinedViaInvite?, inviteInProgress: Bool = false) -> Bool {
        joined != nil || inviteInProgress
    }

    /// Accepts `https://fislik.selamet.dev/davet/{token}`, `/sifre-sifirla/{token}`, `/fis/{id}` and `fislik://…` equivalents.
    static func parse(_ url: URL) -> DeepLink? {
        var parts = url.pathComponents.filter { $0 != "/" }
        if url.scheme == "fislik", let host = url.host { parts.insert(host, at: 0) }
        guard let head = parts.first else { return nil }
        let arg = parts.count > 1 ? parts[1] : nil
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        switch head {
        case "davet": return arg.map { .invite(token: $0) }
        case "uye-davet": return arg.map { .memberInvite(token: $0) }
        case "sifre-sifirla": return arg.map { .passwordReset(token: $0) }
        case "fis":
            let period = query?.first { $0.name == "period" }?.value.flatMap(Period.init)
            return arg.map { .receipt(id: $0, period: period) }
        case "kamera": return .camera
        case "bildirimler": return .notifications
        case "ay": return arg.flatMap(Period.init).map { .month($0) }
        default: return nil
        }
    }
}
