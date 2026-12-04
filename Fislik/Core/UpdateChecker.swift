import Foundation
import Observation
import UIKit

/// Compares the running build with the live App Store version (public iTunes
/// lookup, no user data sent) and drives the "update available" prompts.
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    static let appStoreId = "6829452540"
    static let storeURL = URL(string: "itms-apps://apps.apple.com/app/id\(appStoreId)")!

    struct Release: Equatable {
        let version: String
        let notes: String?
    }

    /// Set when the store has a newer version this device can install.
    private(set) var available: Release?
    /// Shown once per new version; afterwards only the banner.
    var showSheet = false
    /// Epoch seconds until which the banner stays hidden for `available`.
    private var snoozedUntil: Double = 0

    @ObservationIgnored private var lastCheck = Date.distantPast
    @ObservationIgnored private let defaults = UserDefaults.standard
    private static let throttle: TimeInterval = 6 * 3600
    private static let snooze: TimeInterval = 3 * 24 * 3600

    var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// Banner is hidden while snoozed for this version.
    var showBanner: Bool {
        guard available != nil, !showSheet else { return false }
        return Date().timeIntervalSince1970 > snoozedUntil
    }

    func check(force: Bool = false) async {
        #if DEBUG
        // `-fakeUpdate 9.9` previews the prompts without the store.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-fakeUpdate"), i + 1 < args.count {
            if available == nil {
                available = Release(version: args[i + 1], notes: "• Çektiğin fişleri gör ve kırp.\n• Küçük iyileştirmeler.")
                showSheet = true
            }
            return
        }
        if DemoMode.isOn { return }
        #endif
        guard force || Date().timeIntervalSince(lastCheck) > Self.throttle else { return }
        lastCheck = Date()
        guard let release = await Self.lookup() else { return }
        guard Self.isVersion(release.version, newerThan: current) else {
            available = nil
            return
        }
        if let minOS = release.minimumOS, Self.isVersion(minOS, newerThan: UIDevice.current.systemVersion) { return }
        available = Release(version: release.version, notes: release.notes)
        snoozedUntil = defaults.double(forKey: "updateSnoozedUntil.\(release.version)")
        let seenKey = "updatePromptSeen.\(release.version)"
        if !defaults.bool(forKey: seenKey) {
            defaults.set(true, forKey: seenKey)
            showSheet = true
        }
    }

    func snooze() {
        guard let available else { return }
        snoozedUntil = Date().timeIntervalSince1970 + Self.snooze
        defaults.set(snoozedUntil, forKey: "updateSnoozedUntil.\(available.version)")
        showSheet = false
    }

    func openStore() {
        UIApplication.shared.open(Self.storeURL)
    }

    // MARK: Lookup

    private struct LookupResponse: Decodable {
        struct Result: Decodable {
            let version: String
            let releaseNotes: String?
            let minimumOsVersion: String?
        }
        let results: [Result]
    }

    private static func lookup() async -> (version: String, notes: String?, minimumOS: String?)? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            URLQueryItem(name: "id", value: appStoreId),
            URLQueryItem(name: "country", value: "tr"),
            // Defeats the CDN cache that can lag behind a release by hours.
            URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970 / 600))),
        ]
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "GET"
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let result = try? JSONDecoder().decode(LookupResponse.self, from: data).results.first else { return nil }
        return (result.version, result.releaseNotes, result.minimumOsVersion)
    }

    /// Numeric dotted-version comparison: "1.10" > "1.9", "1.4" == "1.4.0".
    nonisolated static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
