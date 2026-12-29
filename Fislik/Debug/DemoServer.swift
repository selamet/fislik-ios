#if DEBUG
import UIKit

/// Debug-only in-process API that serves the design's sample data.
/// Launch with `-demo client` or `-demo accountant`; nothing leaves the device.
enum DemoMode {
    static var role: UserRole? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-demo"), i + 1 < args.count else { return nil }
        return UserRole(rawValue: args[i + 1])
    }

    static var isOn: Bool { role != nil }
    /// `-demo-unverified`: the account starts with an unverified e-mail.
    static var verified = !ProcessInfo.processInfo.arguments.contains("-demo-unverified")
    /// `-demo-no-accountant`: a company that has not invited anyone yet.
    static let withoutAccountant = ProcessInfo.processInfo.arguments.contains("-demo-no-accountant")
    static let token = "demo-token"

    static func install() {
        guard isOn else { return }
        URLProtocol.registerClass(DemoURLProtocol.self)
    }
}

final class DemoURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host else { return false }
        return host == APIConfig.baseURL.host || host == "demo.fislik.local"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let (status, body, type) = DemoData.shared.respond(method: request.httpMethod ?? "GET", url: url, body: request.bodyData)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])!
        // Small delay so loading states are visible but screenshots stay fast.
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: body)
            self.client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private extension URLRequest {
    var bodyData: Data? {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }
}

/// Mutable sample dataset mirroring `fislik-shared.js` from the design.
final class DemoData: @unchecked Sendable {
    static let shared = DemoData()
    private let lock = NSLock()

    struct R {
        var id, merchant, legal: String
        var day: Int
        var total, vat: String
        var rates: [(Int, String)]
        var doc: String
        var processed: Bool
        var issue: String?
        var cat, pay: String
        var monthOffset = 0
        var pdf = false
        var dateMonthOffset = 0
        var byAccountant = false
        var status = "done"
        var taxId: String?
        var office: String?
        var number: String?
    }

    private var deletedReceipts: [R] = []
    private var receipts: [R] = [
        R(id: "r1", merchant: "Migros", legal: "Migros Ticaret A.Ş.", day: 24, total: "1482.35", vat: "246.52", rates: [(20, "198.12"), (10, "18.40"), (1, "30.00")], doc: "fis", processed: true, cat: "market", pay: "kredi_karti", taxId: "6220529513", office: "Büyük Mükellefler", number: "0042"),
        R(id: "r9", merchant: "ABDULLAH AKLAN UNLU MAMÜLLER SATIŞI", legal: "ABDULLAH AKLAN UNLU MAMÜLLER", day: 20, total: "450.00", vat: "40.91", rates: [(10, "40.91")], doc: "fis", processed: false, cat: "yemek", pay: "kredi_karti", number: "0029"),
        R(id: "r2", merchant: "Shell", legal: "Shell & Turcas Petrol A.Ş.", day: 23, total: "2350.00", vat: "391.67", rates: [(20, "391.67")], doc: "fis", processed: true, cat: "yakit", pay: "kredi_karti", taxId: "8150034725", office: "Boğaziçi", number: "1187"),
        R(id: "r3", merchant: "Trendyol", legal: "DSM Grup Danışmanlık İletişim ve Satış Tic. A.Ş.", day: 22, total: "899.90", vat: "149.98", rates: [(20, "149.98")], doc: "fatura", processed: false, issue: "Bu fatura şirket adına mı kesilmiş? VKN görünmüyor.", cat: "ofis", pay: "kredi_karti", office: "Maslak", number: "EAR2026000012345"),
        R(id: "r4", merchant: "A101", legal: "A101 Yeni Mağazacılık A.Ş.", day: 21, total: "236.70", vat: "21.52", rates: [(10, "21.52")], doc: "fis", processed: false, cat: "market", pay: "nakit", number: "3321"),
        R(id: "r5", merchant: "Starbucks", legal: "Shaya Kahve A.Ş.", day: 19, total: "310.00", vat: "28.18", rates: [(10, "28.18")], doc: "fis", processed: false, cat: "yemek", pay: "kredi_karti", dateMonthOffset: -1, number: "8812"),
        R(id: "r6", merchant: "Türk Telekom", legal: "Türk Telekomünikasyon A.Ş.", day: 15, total: "489.00", vat: "81.50", rates: [(20, "81.50")], doc: "fatura", processed: true, cat: "iletisim", pay: "bilinmiyor", pdf: true, byAccountant: true, taxId: "8760047021", office: "Ulus", number: "TTK2026000889912"),
        R(id: "r7", merchant: "Getir", legal: "Getir Perakende Lojistik A.Ş.", day: 12, total: "164.50", vat: "14.95", rates: [(10, "14.95")], doc: "fis", processed: false, cat: "market", pay: "kredi_karti", number: "5520"),
        R(id: "r8", merchant: "Getir", legal: "Getir Perakende Lojistik A.Ş.", day: 12, total: "164.50", vat: "14.95", rates: [(10, "14.95")], doc: "fis", processed: false, cat: "market", pay: "kredi_karti", number: "5520"),
        R(id: "p1", merchant: "Migros", legal: "Migros Ticaret A.Ş.", day: 30, total: "612.40", vat: "55.67", rates: [(10, "55.67")], doc: "fis", processed: true, cat: "market", pay: "kredi_karti", monthOffset: -1),
        R(id: "p2", merchant: "Migros Jet", legal: "Migros Ticaret A.Ş.", day: 12, total: "96.50", vat: "8.77", rates: [(10, "8.77")], doc: "fis", processed: true, cat: "market", pay: "nakit", monthOffset: -1),
    ]
    private var readIds: Set<String> = ["n3", "n4", "n5", "n6"]
    private var locked: Set<String> = []
    private var sentAt: [String: Date] = [:]
    private var shares: [[String: Any]] = []
    /// Manual expenses, created lazily for the current month.
    private lazy var expenses: [[String: Any]] = [
        expense("e1", day: 1, amount: "15000.00", vat: "2500.00", category: "kira", "Ofis kirası", recurring: true),
        expense("e2", day: 5, amount: "1249.90", vat: nil, category: "abonelik", "Tasarım yazılımı aboneliği"),
    ]

    private var rules: [[String: Any]] = [
        ["id": "rr1", "description": "Ofis kirası", "amount": "15000.00", "vat_amount": "2500.00", "category": "kira",
         "day_of_month": 1, "end_period": NSNull(), "active": true, "last_generated_period": NSNull(), "generating": true],
        ["id": "rr2", "description": "Araç leasing", "amount": "8750.00", "vat_amount": NSNull(), "category": "ulasim",
         "day_of_month": 31, "end_period": "2027-03", "active": false, "last_generated_period": NSNull(), "generating": false],
    ]

    /// One read statement whose line states change as the user acts on them.
    private var statementLines: [[String: Any]] = {
        func line(_ id: String, _ date: String, _ text: String, _ amount: String, _ state: String, _ match: [String: Any]? = nil) -> [String: Any] {
            ["id": id, "line_date": date, "description": text, "amount": amount, "state": state, "match": match ?? NSNull()]
        }
        return [
            line("sl1", "2026-10-02", "SHELL PETROL ALSANCAK", "1200.00", "matched", ["kind": "receipt", "id": "r2", "label": "Shell", "date": "2026-10-01"]),
            line("sl2", "2026-10-05", "MIGROS TICARET A.S.", "320.40", "missing"),
            line("sl3", "2026-10-14", "NETFLIX.COM", "229.99", "missing"),
            line("sl4", "2026-10-22", "ATM NAKIT CEKIM", "500.00", "ignored"),
        ]
    }()
    private var statementGone = false
    private var subscriptionsTracked: Set<String> = []
    private var subscriptionsDismissed: Set<String> = []

    private var subscriptions: [String: Any] {
        func sub(_ id: String, _ name: String, _ category: String, _ last: String, _ average: String, _ yearly: String,
                 _ months: Int, _ day: Int, _ change: Int) -> [String: Any] {
            ["id": id, "name": name, "category": category, "last_amount": last, "monthly_average": average,
             "yearly_estimate": yearly, "months_seen": months, "last_date": String(format: "%@-%02d", current.raw, day),
             "day_of_month": day, "price_change_percent": change, "price_increased": change > 10]
        }
        let all = [
            sub("ds1", "Adobe Creative Cloud", "abonelik", "1250.00", "1250.00", "15000.00", 6, 3, 0),
            sub("ds2", "Türk Telekom", "iletisim", "849.00", "712.25", "8547.00", 6, 12, 32),
            sub("ds3", "Netflix", "abonelik", "229.99", "229.99", "2759.88", 4, 5, 0),
        ].filter { !subscriptionsTracked.union(subscriptionsDismissed).contains($0["id"] as! String) }
        let total = all.reduce(Decimal(0)) { $0 + Decimal(string: $1["yearly_estimate"] as! String)! }
        return ["available": true, "items": all, "yearly_total": "\(total)",
                "dismissed_count": subscriptionsDismissed.count]
    }

    private func statementJSON(lines: Bool) -> [String: Any] {
        var out: [String: Any] = [
            "id": "st1", "file_name": "ekim-kredi-karti-ekstresi.pdf", "status": "done", "error": NSNull(),
            "created_at": iso(DemoClock.now), "line_count": statementLines.count,
            "missing_count": statementLines.filter { $0["state"] as? String == "missing" }.count,
            "first_date": "2026-10-02", "last_date": "2026-10-22",
        ]
        if lines { out["lines"] = statementLines }
        return out
    }

    private func ruleFrom(_ body: [String: Any], base: [String: Any]) -> [String: Any] {
        var rule = base
        for (key, value) in body {
            rule[key] = (value as? NSNumber).flatMap { key == "active" || key == "day_of_month" ? nil : "\($0.decimalValue)" } ?? value
        }
        rule["generating"] = rule["active"] as? Bool ?? true
        return rule
    }

    private func expense(_ id: String, day: Int, amount: String, vat: String?, category: String, _ description: String, recurring: Bool = false) -> [String: Any] {
        let date = String(format: "%@-%02d", current.raw, day)
        return ["id": id, "period": current.raw, "expense_date": date, "amount": amount, "vat_amount": vat ?? NSNull(),
                "category": category, "description": description, "created_by_name": "Ayşe Yıldırım",
                "created_at": iso(DemoClock.now), "recurring": recurring]
    }

    private func expenseFrom(_ body: [String: Any], id: String) -> [String: Any] {
        let date = body["expense_date"] as? String ?? current.raw + "-01"
        func text(_ value: Any?) -> Any { (value as? NSNumber).map { "\($0.decimalValue)" } ?? value ?? NSNull() }
        return ["id": id, "period": String(date.prefix(7)), "expense_date": date, "amount": text(body["amount"]),
                "vat_amount": text(body["vat_amount"]), "category": body["category"] as? String ?? "diger",
                "description": body["description"] as? String ?? "", "created_by_name": "Ayşe Yıldırım",
                "created_at": iso(Date()), "recurring": false]
    }
    private var companies: [[String: Any]] = [
        ["id": "co-1", "name": "Yıldırım Ticaret", "role": "owner", "member_count": 3],
        ["id": "co-2", "name": "Samli Danışmanlık Ltd.", "role": "admin", "member_count": 2],
        ["id": "co-3", "name": "Ekin Kafe", "role": "uploader", "member_count": 4],
    ]
    private var grants: [[String: Any]] = [
        ["id": "g1", "status": "active", "invited_email": "zeynep@kayamusavirlik.com", "direction": "outgoing", "counterpart_name": "Zeynep Kaya", "counterpart_email": "zeynep@kayamusavirlik.com", "invited_role": "accountant"],
        ["id": "g2", "status": "pending", "invited_email": "ayse@yildirimticaret.com", "direction": "incoming", "counterpart_name": "Mehmet Demir", "counterpart_email": "mehmet@demirmusavirlik.com", "invited_role": "client"],
        ["id": "g3", "status": "pending", "invited_email": "ali@ozturkmusavirlik.com", "direction": "outgoing", "counterpart_name": NSNull(), "counterpart_email": "ali@ozturkmusavirlik.com", "invited_role": "accountant"],
    ]

    private var current: Period { .current }

    private func iso(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        return f.string(from: d)
    }

    private func date(day: Int, monthOffset: Int, hour: Int = 14) -> Date {
        let p = current.adding(monthOffset)
        let today = Calendar.fislik.component(.day, from: DemoClock.now)
        let d = monthOffset == 0 ? min(day, max(today, 1)) : day
        return Calendar.fislik.date(from: DateComponents(year: p.year, month: p.month, day: d, hour: hour, minute: 3)) ?? Date()
    }

    private func json(_ r: R) -> [String: Any] {
        let period = current.adding(r.monthOffset)
        let receiptDate = date(day: r.day, monthOffset: r.monthOffset + r.dateMonthOffset)
        var extraction: [String: Any] = [
            "status": r.status, "merchant_name": r.merchant, "merchant_legal_name": r.legal,
            "receipt_date": DateParsing.dayString(receiptDate), "total_amount": r.total, "vat_total": r.vat,
            "vat_breakdown": r.rates.map { ["rate": $0.0, "amount": $0.1] }, "doc_type": r.doc,
            "merchant_tax_id": r.taxId ?? NSNull(), "merchant_tax_id_type": r.taxId == nil ? NSNull() : "vkn",
            "merchant_tax_office": r.office ?? NSNull(), "receipt_number": r.number ?? NSNull(),
            "payment_method": r.pay, "expense_category": r.cat, "edited": r.id == "r3",
        ]
        if r.status == "pending" { extraction["merchant_name"] = NSNull() }
        return [
            "id": r.id, "period": period.raw, "created_at": iso(date(day: r.day, monthOffset: r.monthOffset)),
            "image_url": "https://demo.fislik.local/img/\(r.id)", "content_type": r.pdf ? "application/pdf" : "image/jpeg",
            "processed": r.processed,
            "open_issue": r.issue.map { ["id": "i-\(r.id)", "message": $0, "author_name": "Zeynep Kaya", "created_at": iso(DemoClock.now.addingTimeInterval(-3600 * 5))] } ?? NSNull(),
            "extraction": extraction, "uploaded_by": r.byAccountant ? "acc-1" : NSNull(),
        ]
    }

    private func month(_ raw: String?) -> [R] {
        receipts.filter { current.adding($0.monthOffset).raw == raw }
    }

    private func summary(_ rs: [R]) -> [String: Any] {
        var byRate: [String: Decimal] = [:]
        var total: Decimal = 0, vat: Decimal = 0
        for r in rs {
            total += Decimal(string: r.total)!
            vat += Decimal(string: r.vat)!
            for (rate, amount) in r.rates { byRate["\(rate)", default: 0] += Decimal(string: amount)! }
        }
        return ["receipt_count": rs.count, "analyzed_count": rs.count, "total_amount": "\(total)", "vat_total": "\(vat)",
                "vat_by_rate": byRate.mapValues { "\($0)" }, "payment_method_totals": [:], "category_totals": [:]]
    }

    /// A sample paid-plan report; months further back spend a little less.
    private func report(_ raw: String) -> [String: Any] {
        let selected = Period(raw) ?? current
        func totals(_ p: Period) -> [String: Any] {
            let back = max((current.year * 12 + current.month) - (p.year * 12 + p.month), 0)
            let amount = p > current ? Decimal(0) : Decimal(18450) - Decimal(back * 2150)
            let count = p > current ? 0 : max(64 - back * 7, 0)
            return ["period": p.raw, "receipt_count": count, "analyzed_count": max(count - 2, 0),
                    "total_amount": "\(max(amount, 0))", "vat_total": "\(max(amount, 0) * Decimal(string: "0.16")!)"]
        }
        var now = totals(selected)
        let manual = expenses.filter { $0["period"] as? String == selected.raw }
        let manualAmount = manual.reduce(Decimal(0)) { $0 + (Decimal(string: $1["amount"] as? String ?? "0") ?? 0) }
        now["manual_count"] = manual.count
        now["manual_amount"] = "\(manualAmount)"
        now["total_amount"] = "\(Decimal(string: now["total_amount"] as! String)! + manualAmount)"
        let total = Decimal(string: now["total_amount"] as! String)!
        func part(_ fraction: String) -> String { "\(total * Decimal(string: fraction)!)" }
        return [
            "period": selected.raw, "scope": "company", "detailed": true,
            "totals": now.filter { $0.key != "period" },
            "category_totals": ["yakit": part("0.38"), "yemek": part("0.22"), "market": part("0.14"), "ofis": part("0.11"), "ulasim": part("0.09"), "diger": part("0.06")],
            "payment_method_totals": ["kredi_karti": part("0.71"), "nakit": part("0.24"), "bilinmiyor": part("0.05")],
            "members": [
                ["user_id": "c1", "name": "Ayşe Yıldırım", "kind": "member", "receipt_count": 28, "total_amount": part("0.46"), "vat_total": part("0.07")],
                ["user_id": "u2", "name": "Mert Kaya", "kind": "member", "receipt_count": 21, "total_amount": part("0.33"), "vat_total": part("0.05")],
                ["user_id": "u3", "name": "Deniz Yıldız", "kind": "member", "receipt_count": 12, "total_amount": part("0.17"), "vat_total": part("0.03")],
                ["user_id": "acc-1", "name": "Zeynep Kaya", "kind": "accountant", "receipt_count": 3, "total_amount": part("0.04"), "vat_total": part("0.01")],
            ],
            "merchants": [
                ["name": "Shell", "receipt_count": 14, "total_amount": part("0.27")],
                ["name": "Migros", "receipt_count": 11, "total_amount": part("0.14")],
                ["name": "Opet", "receipt_count": 6, "total_amount": part("0.11")],
                ["name": NSNull(), "receipt_count": 3, "total_amount": part("0.04")],
            ],
            "previous": totals(selected.previous),
            "trend": (0..<6).reversed().map { totals(selected.adding(-$0)) },
        ]
    }

    private var notifications: [[String: Any]] {
        let p = current.raw, prev = current.previous.raw
        let items: [(String, String, [String: Any], Date)] = [
            ("n1", "issue_opened", ["receipt_id": "r3", "period": p, "message": "Bu fatura şirket adına mı kesilmiş?"], DemoClock.now.addingTimeInterval(-3600 * 2)),
            ("n2", "receipts_processed", ["period": p, "accountant_name": "Zeynep Kaya", "processed_count": 3], DemoClock.now.addingTimeInterval(-3600 * 6)),
            ("n3", "receipts_processed", ["period": prev, "accountant_name": "Zeynep Kaya", "processed_count": 21], DemoClock.now.addingTimeInterval(-86400 * 26)),
            ("n4", "period_locked", ["period": prev, "accountant_name": "Zeynep Kaya"], DemoClock.now.addingTimeInterval(-86400 * 26 + 120)),
            ("n5", "receipts_submitted", ["client_id": "c1", "client_name": "Ayşe Yıldırım", "period": p, "receipt_count": 8], DemoClock.now.addingTimeInterval(-86400 * 3)),
            ("n6", "invite_accepted", ["name": "Zeynep Kaya", "role": "accountant"], DemoClock.now.addingTimeInterval(-86400 * 76)),
        ]
        return items.map { id, type, payload, d in
            ["id": id, "type": type, "payload": payload, "read": readIds.contains(id), "created_at": iso(d)]
        }
    }

    private func demoUser() -> [String: Any] {
        var user: [String: Any] = DemoMode.role == .accountant
            ? ["id": "acc-1", "email": "zeynep@kayamusavirlik.com", "full_name": "Zeynep Kaya", "role": "accountant", "impersonated": false]
            : ["id": "c1", "email": "ayse@yildirimticaret.com", "full_name": "Ayşe Yıldırım", "role": "client", "impersonated": false]
        user["email_verified"] = DemoMode.verified
        return user
    }

    func respond(method: String, url: URL, body: Data?) -> (Int, Data, String) {
        lock.lock()
        defer { lock.unlock() }
        if url.host == "demo.fislik.local" {
            let id = url.lastPathComponent
            let r = receipts.first { $0.id == id }
            if r?.pdf == true { return (200, DemoArt.pdf(for: r!), "application/pdf") }
            return (200, DemoArt.receiptImage(merchant: r?.merchant ?? "FİŞ", total: r?.total ?? "0", rotation: id.hashValue % 3), "image/jpeg")
        }
        let path = url.path
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let period = query.first { $0.name == "period" }?.value
        let role = DemoMode.role ?? .client
        let bodyJSON = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]

        func ok(_ obj: Any, _ status: Int = 200) -> (Int, Data, String) {
            (status, (try? JSONSerialization.data(withJSONObject: obj)) ?? Data(), "application/json")
        }
        let none: (Int, Data, String) = (204, Data(), "application/json")

        switch (method, path) {
        case ("GET", "/auth/me"):
            return ok(demoUser())
        case ("POST", "/auth/email/verify"):
            // `-demo-unverified`: 123456 is the right code.
            guard bodyJSON["code"] as? String == "123456" else { return ok(["detail": "Invalid code"], 400) }
            DemoMode.verified = true
            return ok(demoUser())
        case ("POST", "/auth/email/resend"):
            return none
        case ("GET", "/receipts"), ("GET", "/clients/c1/receipts"):
            return ok(month(period).map(json))
        case ("GET", "/receipts/summary"):
            return ok(summary(month(period)))
        case ("GET", "/reports/monthly"):
            return ok(report(period ?? current.raw))
        case ("GET", "/reports/subscriptions"):
            return ok(subscriptions)
        case ("DELETE", "/reports/subscriptions/dismissed"):
            subscriptionsDismissed = []
            return none
        case ("GET", "/statements"):
            return ok(statementGone ? [] : [statementJSON(lines: false)])
        case ("POST", "/statements"):
            return ok(["id": "st2", "file_name": "kasim.pdf", "status": "failed", "error": "Ekstrede harcama satırı bulunamadı.",
                       "created_at": iso(Date()), "line_count": 0, "missing_count": 0, "first_date": NSNull(), "last_date": NSNull()], 201)
        case ("GET", "/expenses/recurring"):
            return ok(rules)
        case ("POST", "/expenses/recurring"):
            let created = ruleFrom(bodyJSON, base: ["id": "rr\(rules.count + 10)", "active": true, "last_generated_period": NSNull()])
            rules.append(created)
            return ok(created, 201)
        case ("GET", "/expenses"):
            return ok(expenses.filter { $0["period"] as? String == period })
        case ("POST", "/expenses"):
            let created = expenseFrom(bodyJSON, id: "e\(expenses.count + 10)")
            expenses.append(created)
            return ok(created, 201)
        case ("GET", "/receipts/period-lock"):
            return ok(["locked": locked.contains(period ?? "") || period == current.adding(-2).raw, "locked_at": iso(DemoClock.now.addingTimeInterval(-86400 * 20))])
        case ("GET", "/receipts/shares"):
            return ok(shares.map { $0.filter { $0.key != "url" } })
        case ("POST", "/receipts/shares"):
            let id = "share\(shares.count + 1)"
            let days = bodyJSON["days"] as? Int ?? 30
            shares.append(["id": id, "period": bodyJSON["period"] as? String ?? "", "created_at": iso(DemoClock.now),
                           "expires_at": iso(DemoClock.now.addingTimeInterval(86400 * Double(days))),
                           "url": "https://fislik.selamet.dev/paylasim/demo-\(id)"])
            return ok(shares.last!)
        case ("GET", "/receipts/submission"):
            let sent = sentAt[period ?? ""] ?? (period == current.previous.raw ? DemoClock.now.addingTimeInterval(-86400 * 27) : nil)
            return ok(["last_sent_at": sent.map(iso) ?? NSNull(), "can_send": sent == nil, "active_receipt_count": month(period).count, "has_accountant": true])
        case ("POST", "/receipts/submit"):
            sentAt[bodyJSON["period"] as? String ?? ""] = Date()
            return ok(["last_sent_at": iso(Date()), "can_send": false, "active_receipt_count": month(bodyJSON["period"] as? String).count, "has_accountant": true])
        case ("GET", "/memberships/invites"):
            return ok(role == .accountant ? [] : [[
                "id": "inv-1", "company_id": "co-9", "company_name": "Ekin Kafe", "role": "uploader",
                "inviter_name": "Ekin Arslan", "created_at": iso(DemoClock.now.addingTimeInterval(-86400)),
            ]])
        case ("GET", "/companies"):
            return ok(role == .accountant ? [] : companies)
        case ("POST", "/companies"):
            let created: [String: Any] = ["id": "co-\(companies.count + 1)", "name": bodyJSON["name"] as? String ?? "Yeni şirket", "role": "owner", "member_count": 1]
            companies.append(created)
            return ok(created, 201)
        case ("GET", "/credits/me"):
            return ok(["limit": 10, "used": 8, "remaining": 2, "unlimited": false])
        case ("GET", "/plans"):
            return ok(Self.plans)
        case ("GET", "/billing/me"):
            // `-demoPlan pro` / `-demoPlan business` puts the demo company on a paid plan.
            let args = ProcessInfo.processInfo.arguments
            let planIndex = args.firstIndex(of: "-demoPlan").flatMap { i in
                i + 1 < args.count ? ["pro": 1, "business": 2][args[i + 1]] : nil
            } ?? 0
            // `-demoPlanEnding`: an App Store plan whose renewal was turned off.
            let subscription: Any = args.contains("-demoPlanEnding")
                ? ["plan": "pro", "channel": "app_store", "interval": "monthly", "status": "active",
                   "current_period_end": "2027-01-14T09:00:00Z", "cancel_at_period_end": true] as [String: Any]
                : NSNull()
            return ok(["plan": Self.plans[planIndex], "subscription": subscription,
                       "usage": ["limit": 10, "used": 8, "remaining": 2, "unlimited": false],
                       "custom_limit": false, "can_manage": role != .accountant,
                       "member_count": 4, "member_limit": 1])
        case ("GET", "/grants"):
            return ok(role == .accountant || DemoMode.withoutAccountant ? [] : grants)
        case ("GET", "/company"), ("GET", "/clients/c1/company"):
            return ok(["full_name": "Ayşe Yıldırım", "trade_name": "Yıldırım Ticaret Ltd. Şti.", "tax_office": "Kadıköy", "tax_number": "1234567890",
                       "national_id": NSNull(), "business_address": "Caferağa Mah. Moda Cad. No:12 Kadıköy/İstanbul", "tax_type": "Gelir Vergisi",
                       "activity_code": "47.11.01", "activity_name": "Perakende gıda satışı", "started_on": "2021-03-01", "updated_at": iso(Date())])
        case ("GET", "/notifications"):
            let items = notifications
            return ok(["unread_count": items.filter { !($0["read"] as! Bool) }.count, "items": items])
        case ("POST", "/notifications/read"):
            if let ids = bodyJSON["ids"] as? [String] { readIds.formUnion(ids) } else { readIds.formUnion(notifications.map { $0["id"] as! String }) }
            return none
        case ("GET", "/notifications/preferences"):
            return ok(["issue_opened": true, "receipts_processed": true, "period_locked": true, "grant_events": false, "month_end_reminder": true, "weekly_digest": false, "monthly_report": true])
        case ("GET", "/clients"):
            let rs = month(period)
            return ok([
                ["client_id": "c1", "full_name": "Ayşe Yıldırım", "receipt_count": rs.count, "unprocessed_count": rs.filter { !$0.processed }.count, "last_upload_at": iso(date(day: 24, monthOffset: 0))],
                ["client_id": "c2", "full_name": "Mehmet Demir", "receipt_count": 23, "unprocessed_count": 0, "last_upload_at": iso(date(day: 22, monthOffset: 0))],
                ["client_id": "c3", "full_name": "Elif Şahin", "receipt_count": 12, "unprocessed_count": 12, "last_upload_at": iso(date(day: 20, monthOffset: 0))],
                ["client_id": "c4", "full_name": "Can Öztürk", "receipt_count": 3, "unprocessed_count": 1, "last_upload_at": iso(date(day: 11, monthOffset: 0))],
                ["client_id": "c5", "full_name": "Deniz Arslan", "receipt_count": 0, "unprocessed_count": 0, "last_upload_at": NSNull()],
            ])
        default:
            break
        }

        if method == "POST", path.hasPrefix("/clients/c1/receipts/"), path.hasSuffix("/processed") {
            let id = url.deletingLastPathComponent().lastPathComponent
            if let i = receipts.firstIndex(where: { $0.id == id }) { receipts[i].processed = true }
            return none
        }
        if method == "DELETE", path.hasPrefix("/clients/c1/receipts/"), path.hasSuffix("/processed") {
            let id = url.deletingLastPathComponent().lastPathComponent
            if let i = receipts.firstIndex(where: { $0.id == id }) { receipts[i].processed = false }
            return none
        }
        if method == "POST", path == "/clients/c1/receipts/processed" {
            for i in receipts.indices where current.adding(receipts[i].monthOffset).raw == bodyJSON["period"] as? String { receipts[i].processed = true }
            return ok(["marked": 1])
        }
        if path.hasPrefix("/clients/c1/periods/") {
            let p = url.deletingLastPathComponent().lastPathComponent
            if method == "POST" { locked.insert(p) } else { locked.remove(p) }
            return method == "POST" ? ok(["locked": true, "locked_at": iso(Date())]) : none
        }
        if path.hasPrefix("/companies/"), path.hasSuffix("/members"), method == "GET" {
            return ok([
                ["id": "m1", "user_id": "c1", "full_name": "Ayşe Yıldırım", "email": "ayse@yildirimticaret.com", "role": "owner",
                 "status": "active", "is_me": true, "receipts_this_month": 6, "joined_at": iso(date(day: 1, monthOffset: -3)), "invited_at": iso(date(day: 1, monthOffset: -3))],
                ["id": "m2", "user_id": "u2", "full_name": "Selin Kaya", "email": "selin@yildirimticaret.com", "role": "admin",
                 "status": "active", "is_me": false, "receipts_this_month": 11, "joined_at": iso(date(day: 4, monthOffset: -1)), "invited_at": iso(date(day: 3, monthOffset: -1))],
                ["id": "m3", "user_id": "u3", "full_name": "Mert Kaya", "email": "mert@yildirimticaret.com", "role": "uploader",
                 "status": "active", "is_me": false, "receipts_this_month": 7, "joined_at": iso(date(day: 2, monthOffset: 0)), "invited_at": iso(date(day: 1, monthOffset: 0))],
                ["id": "m4", "user_id": NSNull(), "full_name": NSNull(), "email": "deniz@ornek.com", "role": "uploader",
                 "status": "pending", "is_me": false, "receipts_this_month": 0, "joined_at": NSNull(), "invited_at": iso(DemoClock.now.addingTimeInterval(-172800))],
            ])
        }
        if path.hasPrefix("/companies/"), path.contains("/members") {
            if method == "DELETE" || path.hasSuffix("/resend") { return none }
            return ok(["id": "m9", "user_id": NSNull(), "full_name": NSNull(), "email": bodyJSON["email"] as? String ?? "yeni@ornek.com",
                       "role": bodyJSON["role"] as? String ?? "uploader", "status": "pending", "is_me": false, "receipts_this_month": 0,
                       "joined_at": NSNull(), "invited_at": iso(Date())], 201)
        }
        if path.hasPrefix("/memberships/") {
            if path.hasSuffix("/decline") { return none }
            return ok(["id": "co-9", "name": "Ekin Kafe", "role": "uploader", "member_count": 4])
        }
        if path.hasPrefix("/reports/subscriptions/") {
            let id = url.deletingLastPathComponent().lastPathComponent
            if path.hasSuffix("/dismiss") { subscriptionsDismissed.insert(id); return none }
            subscriptionsTracked.insert(id)
            return ok(["recurring_id": "rr-\(id)"], 201)
        }
        if path.hasPrefix("/statements/st1") {
            if method == "DELETE" { statementGone = true; return none }
            let parts = url.pathComponents
            if parts.count >= 5, let i = statementLines.firstIndex(where: { $0["id"] as? String == parts[4] }) {
                if parts.last == "expense" {
                    statementLines[i]["state"] = "expensed"
                    statementLines[i]["match"] = ["kind": "expense", "id": "e99", "label": bodyJSON["description"] as? String ?? "", "date": statementLines[i]["line_date"]!]
                } else {
                    statementLines[i]["state"] = (bodyJSON["ignored"] as? Bool ?? false) ? "ignored" : "missing"
                }
            }
            return ok(statementJSON(lines: true))
        }
        if path.hasPrefix("/statements/") { return ok(["id": url.lastPathComponent, "file_name": "kasim.pdf", "status": "failed", "error": "Ekstrede harcama satırı bulunamadı.", "created_at": iso(Date()), "line_count": 0, "missing_count": 0, "first_date": NSNull(), "last_date": NSNull(), "lines": []]) }
        if path.hasPrefix("/expenses/recurring/"), let i = rules.firstIndex(where: { $0["id"] as? String == url.lastPathComponent }) {
            if method == "DELETE" { rules.remove(at: i); return none }
            rules[i] = ruleFrom(bodyJSON, base: rules[i])
            return ok(rules[i])
        }
        if path.hasPrefix("/expenses/"), let i = expenses.firstIndex(where: { $0["id"] as? String == url.lastPathComponent }) {
            if method == "DELETE" { expenses.remove(at: i); return none }
            expenses[i] = expenseFrom(bodyJSON, id: url.lastPathComponent)
            return ok(expenses[i])
        }
        if method == "DELETE", path.hasPrefix("/receipts/shares/") {
            shares.removeAll { $0["id"] as? String == path.split(separator: "/").last.map(String.init) }
            return none
        }
        if method == "DELETE", path.hasPrefix("/receipts/"), let i = receipts.firstIndex(where: { $0.id == url.lastPathComponent }) {
            deletedReceipts.append(receipts.remove(at: i))
            return none
        }
        if method == "POST", path.hasPrefix("/receipts/"), path.hasSuffix("/restore"),
           let i = deletedReceipts.firstIndex(where: { $0.id == url.deletingLastPathComponent().lastPathComponent }) {
            receipts.insert(deletedReceipts.remove(at: i), at: 0)
            return ok(json(receipts[0]))
        }
        if method == "POST", path.hasPrefix("/issues/") {
            for i in receipts.indices where "i-\(receipts[i].id)" == url.deletingLastPathComponent().lastPathComponent { receipts[i].issue = nil }
            return none
        }
        if method == "POST", path.hasSuffix("/accept") || path.hasSuffix("/decline") {
            let id = url.deletingLastPathComponent().lastPathComponent
            if let i = grants.firstIndex(where: { $0["id"] as? String == id }) {
                if path.hasSuffix("/accept") { grants[i]["status"] = "active" } else { grants.remove(at: i) }
            }
            return path.hasSuffix("/accept") ? ok(grants.first { $0["id"] as? String == id } ?? [:]) : none
        }
        return ok(["detail": "Demo modunda desteklenmiyor"], 404)
    }
}

/// Draws paper-receipt images so thumbnails and the viewer look realistic.
enum DemoArt {
    static func receiptImage(merchant: String, total: String, rotation: Int) -> Data {
        let size = CGSize(width: 900, height: 1200)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(red: 0.16, green: 0.22, blue: 0.21, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let paper = CGRect(x: 170, y: 110, width: 560, height: 980)
            ctx.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.cgContext.rotate(by: CGFloat(rotation - 1) * 0.03)
            ctx.cgContext.translateBy(x: -size.width / 2, y: -size.height / 2)
            UIColor(white: 0.97, alpha: 1).setFill()
            UIBezierPath(roundedRect: paper, cornerRadius: 6).fill()
            let center = NSMutableParagraphStyle()
            center.alignment = .center
            let title: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedSystemFont(ofSize: 44, weight: .heavy), .foregroundColor: UIColor.black, .paragraphStyle: center]
            let small: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedSystemFont(ofSize: 22, weight: .regular), .foregroundColor: UIColor.darkGray]
            let big: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedSystemFont(ofSize: 36, weight: .heavy), .foregroundColor: UIColor.black]
            (merchant.uppercased(with: TR.locale) as NSString).draw(in: CGRect(x: paper.minX, y: paper.minY + 60, width: paper.width, height: 60), withAttributes: title)
            var y = paper.minY + 180
            for (item, price) in [("ÜRÜN 1", "58,90"), ("ÜRÜN 2", "15,00"), ("ÜRÜN 3", "789,00"), ("ÜRÜN 4", "42,50")] {
                (item as NSString).draw(at: CGPoint(x: paper.minX + 50, y: y), withAttributes: small)
                (price as NSString).draw(at: CGPoint(x: paper.maxX - 150, y: y), withAttributes: small)
                y += 50
            }
            UIColor.lightGray.setFill()
            UIRectFill(CGRect(x: paper.minX + 40, y: y + 20, width: paper.width - 80, height: 2))
            ("TOPLAM" as NSString).draw(at: CGPoint(x: paper.minX + 50, y: y + 50), withAttributes: big)
            (TR.plain(Decimal(string: total) ?? 0) as NSString).draw(at: CGPoint(x: paper.maxX - 250, y: y + 50), withAttributes: big)
        }
        return img.jpegData(compressionQuality: 0.8) ?? Data()
    }

    static func pdf(for r: DemoData.R) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { ctx in
            ctx.beginPage()
            let bold: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 22)]
            let reg: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.darkGray]
            (r.merchant.uppercased(with: TR.locale) as NSString).draw(at: CGPoint(x: 48, y: 60), withAttributes: bold)
            ("e-FATURA · \(r.legal) · VKN \(r.taxId ?? "")" as NSString).draw(at: CGPoint(x: 48, y: 92), withAttributes: reg)
            ("Fatura No: \(r.number ?? "")" as NSString).draw(at: CGPoint(x: 48, y: 140), withAttributes: reg)
            ("Fiber İnternet 100 Mbps          407,50" as NSString).draw(at: CGPoint(x: 48, y: 200), withAttributes: reg)
            ("KDV %20                          81,50" as NSString).draw(at: CGPoint(x: 48, y: 224), withAttributes: reg)
            ("ÖDENECEK TUTAR   \(TR.plain(Decimal(string: r.total) ?? 0)) TL" as NSString).draw(at: CGPoint(x: 48, y: 270), withAttributes: bold)
        }
    }
}

extension DemoData {
    static let plans: [[String: Any]] = [
        ["code": "free", "name": "Ücretsiz", "monthly_receipts": 10, "currency": "TRY", "web_monthly_kurus": 0,
         "web_yearly_kurus": NSNull(), "app_store_monthly_kurus": 0, "app_store_product_id": NSNull(), "max_members": 1],
        ["code": "pro", "name": "Pro", "monthly_receipts": 200, "currency": "TRY", "web_monthly_kurus": 19900,
         "web_yearly_kurus": 218900, "app_store_monthly_kurus": 22900, "app_store_product_id": "dev.selamet.fislik.pro.monthly", "max_members": 3],
        ["code": "business", "name": "İşletme", "monthly_receipts": 1000, "currency": "TRY", "web_monthly_kurus": 69900,
         "web_yearly_kurus": 768900, "app_store_monthly_kurus": 82900, "app_store_product_id": "dev.selamet.fislik.business.monthly", "max_members": NSNull()],
    ]
}
#endif
