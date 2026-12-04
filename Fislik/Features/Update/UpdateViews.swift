import SwiftUI

/// Slim top row while a newer App Store version exists ("Yeni sürüm hazır").
struct UpdateBanner: View {
    let checker: UpdateChecker

    var body: some View {
        HStack(spacing: 10) {
            Button { checker.openStore() } label: {
                HStack(spacing: 10) {
                    Icon(.download, size: 16).foregroundStyle(FColor.brand)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Yeni sürüm hazır: \(checker.available?.version ?? "")").fFont(13, .heavy).foregroundStyle(FColor.ink)
                        Text("En iyi deneyim için App Store'dan güncelle").fFont(11.5, .medium).foregroundStyle(FColor.muted)
                    }
                    Spacer(minLength: 0)
                    Text("Güncelle").fFont(12.5, .bold).foregroundStyle(FColor.brand)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("App Store'da Fişlik sayfasını açar")
            Button { checker.snooze() } label: {
                Icon(.x, size: 14)
                    .foregroundStyle(FColor.muted)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Daha sonra hatırlat")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(FColor.brand.opacity(0.08).ignoresSafeArea(edges: .top))
        .background(FColor.bg.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(FColor.brand.opacity(0.2)).frame(height: 1) }
    }
}

/// Shown once per new version: what's new plus Güncelle / Daha sonra.
struct UpdateSheet: View {
    let checker: UpdateChecker

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                FislikMark(height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fişlik güncellendi").fFont(19, .heavy).foregroundStyle(FColor.ink)
                    Text("Sürüm \(checker.available?.version ?? "") App Store'da · sende \(checker.current)")
                        .fFont(12.5, .medium).foregroundStyle(FColor.muted)
                }
            }
            if let notes = checker.available?.notes, !notes.isEmpty {
                Text(notes)
                    .fFont(13.5, .medium)
                    .foregroundStyle(FColor.ink)
                    .lineLimit(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                .background(FColor.brand.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Text("Yeni özellikleri ve düzeltmeleri almak için uygulamayı güncelle.")
                .fFont(13, .medium).foregroundStyle(FColor.muted)
            VStack(spacing: 10) {
                Button("App Store'da güncelle") {
                    checker.showSheet = false
                    checker.openStore()
                }
                .buttonStyle(.fPrimary)
                Button("Daha sonra") { checker.snooze() }
                    .buttonStyle(.fSecondary)
            }
        }
        .padding(22)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
