import PhotosUI
import SwiftUI

/// Photo library picker that queues every chosen photo as a receipt.
private struct ReceiptPhotosPicker: ViewModifier {
    @Binding var isPresented: Bool
    let period: Period
    let clientId: String?
    let onQueued: () -> Void
    @State private var photos: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $isPresented, selection: $photos, maxSelectionCount: 30, matching: .images, preferredItemEncoding: .compatible)
            .onChange(of: photos) { _, items in
                guard !items.isEmpty else { return }
                let period = period
                Task {
                    for (i, item) in items.enumerated() {
                        if let data = try? await item.loadTransferable(type: Data.self) {
                            let name = item.itemIdentifier.map { "IMG_\($0.prefix(4)).jpg" } ?? "IMG_\(i + 1).jpg"
                            UploadQueue.shared.enqueue(imageData: data, filename: name, period: period, clientId: clientId)
                        }
                    }
                    photos = []
                    onQueued()
                }
            }
    }
}

extension View {
    func receiptPhotosPicker(isPresented: Binding<Bool>, period: Period, clientId: String? = nil, onQueued: @escaping () -> Void = {}) -> some View {
        modifier(ReceiptPhotosPicker(isPresented: isPresented, period: period, clientId: clientId, onQueued: onQueued))
    }
}
