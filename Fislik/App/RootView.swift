import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack {
            FColor.bg.ignoresSafeArea()
            switch app.phase {
            case .launching:
                LaunchView()
            case .onboarding:
                OnboardingView()
            case .auth:
                AuthFlowView()
            case .locked:
                FaceIDLockView()
            case .companySetup:
                CompanySetupView()
            case .main:
                MainView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: app.phase)
        .task { await app.start() }
    }
}

/// Shown while the stored session is restored.
struct LaunchView: View {
    var body: some View {
        VStack(spacing: 22) {
            FislikMark(height: 64)
            ProgressView()
                .controlSize(.regular)
                .tint(FColor.brand)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fişlik yükleniyor")
    }
}

/// Role-specific tab shell.
struct MainView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            // A row of its own (not a safe-area inset): the tab screens draw
            // their headers into the top safe area, so an inset would sit on
            // top of them.
            if updates.showBanner {
                UpdateBanner(checker: updates)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Group {
                if app.isAccountant {
                    AccountantTabView()
                } else {
                    ClientTabView()
                }
            }
        }
        .animation(.easeOut(duration: 0.25), value: updates.showBanner)
        .sheet(isPresented: Bindable(updates).showSheet) {
            UpdateSheet(checker: updates)
        }
        .overlay(alignment: .bottom) {
            if app.sessionExpired {
                SessionExpiredBanner { app.signOutLocally() }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 92)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: app.sessionExpired)
        .task {
            NotificationsStore.shared.app = app
            NotificationsStore.shared.startPolling()
            PushManager.shared.onOpen = { [weak app] type, payload in
                guard let app else { return }
                app.pendingLink = AppModel.link(forNotification: type, payload: payload)
                Task { await NotificationsStore.shared.refresh() }
            }
            await registerForPush()
            await updates.check()
        }
        .task {
            // The switches may have been changed on another device.
            if let remote = try? await API.preferences() { NotificationPrefs.current = remote }
            LocalNotifier.syncReminders(for: app.user)
        }
        // Sent, reopened by a new receipt, or a new company became active.
        .onChange(of: ReceiptStore.shared.state(.current).submission) { LocalNotifier.syncReminders(for: app.user) }
        .onChange(of: CompanyStore.shared.activeId) { LocalNotifier.syncReminders(for: app.user) }
        // Clients are asked once they have seen a receipt read, so the prompt
        // comes with a reason; accountants work from notifications right away.
        .onChange(of: app.isAccountant || receipts.hasReadReceipt, initial: true) { _, ready in
            if ready { Task { await askForPushOnce() } }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                NotificationsStore.shared.startPolling()
                UploadQueue.shared.pump()
                LocalNotifier.syncReminders(for: app.user)
                Task { await updates.check() }
            case .background:
                NotificationsStore.shared.stopPolling()
            default: break
            }
        }
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var updates = UpdateChecker.shared
    @State private var receipts = ReceiptStore.shared
    @AppStorage("pushAsked") private var pushAsked = false

    private func registerForPush() async {
        if await PushManager.shared.authorizationStatus() == .authorized {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    /// iOS shows the permission prompt only once per install.
    private func askForPushOnce() async {
        #if DEBUG
        if DemoMode.isOn { return }
        #endif
        guard !pushAsked else { return }
        pushAsked = true
        _ = await PushManager.shared.requestAuthorization()
    }
}

/// 2AC bottom card — "Oturum süresi doldu".
struct SessionExpiredBanner: View {
    let onLogin: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            FIconTile(icon: .lock, size: 38, iconSize: 18, tint: FColor.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text("Oturum süresi doldu").fFont(14, .heavy)
                Text("Güvenlik için tekrar giriş yapman gerekiyor.").fFont(12, .medium).foregroundStyle(FColor.muted)
            }
            Spacer(minLength: 0)
            Button(action: onLogin) {
                HStack(spacing: 5) {
                    Icon(.scanFace, size: 15)
                    Text("Giriş")
                }
                .fFont(13, .bold)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(FColor.brand, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(FColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(FColor.line))
        .shadow(color: .black.opacity(0.15), radius: 20, y: 10)
    }
}
