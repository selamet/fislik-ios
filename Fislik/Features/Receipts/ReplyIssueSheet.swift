import SwiftUI

/// Written answer to the accountant's question; sending it closes the question.
struct ReplyIssueSheet: View {
    let receipt: Receipt
    let issue: ReceiptIssue
    let store: ReceiptStore
    @Environment(\.dismiss) private var dismiss
    @State private var reply = ""
    @State private var sending = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Soruyu yanıtla").fFont(20, .heavy, tracking: -0.4)
                    Text(issue.message).fFont(13, .semibold).foregroundStyle(FColor.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button { dismiss() } label: {
                    Icon(.x, size: 16).foregroundStyle(FColor.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Kapat")
            }
            TextField("Yanıtını yaz", text: $reply, axis: .vertical)
                .lineLimit(3...8)
                .focused($focused)
                .fFont(14, .semibold)
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .frame(minHeight: 88, alignment: .topLeading)
                .background(FColor.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(focused ? FColor.brand : FColor.fieldBorder))
                .onChange(of: reply) { _, v in if v.count > 1000 { reply = String(v.prefix(1000)) } }
                .accessibilityIdentifier("issue-reply")
            Text("\(issue.authorName ?? "Muhasebecin") bildirim alır, soru kapanır.")
                .fFont(12, .semibold).foregroundStyle(FColor.muted)
            if let error { Text(error).fFont(12, .semibold).foregroundStyle(FColor.danger) }
            Button(action: send) { FButtonLabel(title: "Yanıtı gönder", icon: .send, loading: sending) }
                .buttonStyle(.fPrimary)
                .disabled(reply.nilIfBlank == nil || sending)
        }
        .padding(.horizontal, 16)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .background(FColor.bg.ignoresSafeArea())
        .fSelfSizingSheet()
        .onAppear { focused = true }
    }

    private func send() {
        sending = true
        error = nil
        Task {
            defer { sending = false }
            do {
                try await store.resolveIssue(receipt, reply: reply.trimmingCharacters(in: .whitespacesAndNewlines))
                dismiss()
            } catch let e as APIError { error = e.message } catch {}
        }
    }
}
