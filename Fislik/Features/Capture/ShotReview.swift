import SwiftUI

/// Opened from the camera's thumbnail: swipe through this session's shots and
/// crop, rotate or delete them. Edits are re-uploaded when the screen closes, so
/// several taps on rotate cost a single upload.
struct ShotReviewScreen: View {
    @Binding var shots: [CapturedShot]
    let startId: UUID?
    /// Called on close with the ids of shots whose image changed.
    let onClose: (Set<UUID>) -> Void
    /// Called right away when a shot is deleted.
    let onDelete: (CapturedShot) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var currentId: UUID?
    @State private var edited: Set<UUID> = []
    @State private var cropping: CapturedShot?
    @State private var confirmDelete = false

    private var index: Int? { shots.firstIndex { $0.id == currentId } }

    var body: some View {
        ZStack {
            Color(hex: 0x0F1716).ignoresSafeArea()
            if shots.isEmpty {
                Text("Çekim kalmadı").fFont(15, .bold).foregroundStyle(.white.opacity(0.7))
            } else {
                TabView(selection: $currentId) {
                    ForEach(shots) { shot in
                        ZoomableImage(image: shot.image)
                            .padding(.vertical, 70)
                            .tag(Optional(shot.id))
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                topBar
                Spacer()
                if index != nil { actionBar }
            }
            .foregroundStyle(.white)
        }
        .preferredColorScheme(.dark)
        .onAppear { currentId = startId ?? shots.last?.id }
        .fullScreenCover(item: $cropping) { shot in
            QuadCropEditor(image: shot.original, corners: shot.corners ?? CapturedShot.fullFrame, detected: shot.detected) { corners in
                apply(to: shot.id) { $0.corners = corners }
            }
        }
        .confirmationDialog("Bu çekim silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Sil", role: .destructive) { deleteCurrent() }
        } message: {
            Text("Yüklendiyse fiş listenden de kaldırılır.")
        }
    }

    private var topBar: some View {
        HStack {
            glass(.x) { close() }.accessibilityLabel("Kapat")
            Spacer()
            if let index {
                VStack(spacing: 2) {
                    Text("\(index + 1) / \(shots.count)").fFont(14, .heavy).monospacedDigit()
                    UploadStatusLabel(shot: shots[index], edited: edited.contains(shots[index].id))
                }
            }
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .background(LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            action(.crop, "Kırp") { if let index { cropping = shots[index] } }
            action(.rotateCw, "Döndür") {
                guard let id = currentId else { return }
                apply(to: id) { $0.quarterTurns += 1 }
            }
            action(.trash, "Sil", tint: FColor.danger) { confirmDelete = true }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func apply(to id: UUID, _ change: (inout CapturedShot) -> Void) {
        guard let i = shots.firstIndex(where: { $0.id == id }) else { return }
        var shot = shots[i]
        change(&shot)
        shot.rerender()
        shots[i] = shot
        edited.insert(id)
    }

    private func deleteCurrent() {
        guard let index else { return }
        let shot = shots.remove(at: index)
        edited.remove(shot.id)
        onDelete(shot)
        if shots.isEmpty {
            close()
        } else {
            currentId = shots[min(index, shots.count - 1)].id
        }
    }

    private func close() {
        onClose(edited)
        dismiss()
    }

    private func action(_ icon: FIcon, _ title: String, tint: Color = .white, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 5) {
                Icon(icon, size: 20)
                Text(title).fFont(11.5, .bold)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func glass(_ icon: FIcon, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Icon(icon, size: 20)
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// "Yükleniyor %40" / "Yüklendi" under the counter.
private struct UploadStatusLabel: View {
    let shot: CapturedShot
    let edited: Bool

    var body: some View {
        Group {
            if edited {
                Text("Kapatınca yeniden yüklenecek")
            } else if let id = shot.uploadId, let state = UploadQueue.shared.state(of: id) {
                let item = UploadQueue.shared.items.first { $0.id == id }
                Text(item?.statusLabel ?? (state == .done ? "Yüklendi" : ""))
            } else {
                Text("Yüklenmedi")
            }
        }
        .fFont(11.5, .semibold)
        .foregroundStyle(.white.opacity(0.7))
    }
}

/// Pinch / double-tap zoom for a single image.
private struct ZoomableImage: View {
    let image: UIImage
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .scaleEffect(zoom * pinch)
            .offset(offset)
            .gesture(
                MagnifyGesture()
                    .updating($pinch) { v, s, _ in s = v.magnification }
                    .onEnded { v in
                        zoom = min(5, max(1, zoom * v.magnification))
                        if zoom == 1 { offset = .zero; lastOffset = .zero }
                    }
            )
            .simultaneousGesture(
                zoom > 1 ? DragGesture()
                    .onChanged { v in offset = CGSize(width: lastOffset.width + v.translation.width, height: lastOffset.height + v.translation.height) }
                    .onEnded { _ in lastOffset = offset } : nil
            )
            .onTapGesture(count: 2) {
                withAnimation(.spring) {
                    zoom = zoom > 1 ? 1 : 2.5
                    if zoom == 1 { offset = .zero; lastOffset = .zero }
                }
            }
            .padding(.horizontal, 12)
            .onChange(of: image) { zoom = 1; offset = .zero; lastOffset = .zero }
    }
}

/// Drag the four corners onto the receipt; the result is perspective-corrected.
struct QuadCropEditor: View {
    let image: UIImage
    @State var corners: [CGPoint]
    let detected: [CGPoint]?
    let onApply: ([CGPoint]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var dragStart: [CGPoint]?
    @State private var activeCorner: Int?

    var body: some View {
        ZStack {
            Color(hex: 0x0F1716).ignoresSafeArea()
            VStack(spacing: 14) {
                HStack {
                    Button("İptal") { dismiss() }
                    Spacer()
                    Text("Kırp").fFont(15, .heavy)
                    Spacer()
                    Button("Uygula") {
                        onApply(corners)
                        dismiss()
                    }
                    .fontWeight(.heavy)
                }
                .fFont(15, .bold)
                .padding(.horizontal, 20)
                .frame(height: 44)

                GeometryReader { geo in
                    let frame = fitRect(image.size, in: geo.size)
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: image)
                            .resizable()
                            .frame(width: frame.width, height: frame.height)
                            .offset(x: frame.minX, y: frame.minY)
                        mask(in: frame)
                        ForEach(0..<4, id: \.self) { i in
                            handle(i, in: frame)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .overlay(alignment: .topLeading) {
                        if let activeCorner { loupe(for: activeCorner, in: frame, size: geo.size) }
                    }
                }
                .padding(.horizontal, 28)

                Text("Köşeleri fişin kenarlarına sürükle")
                    .fFont(12, .semibold)
                    .foregroundStyle(.white.opacity(0.7))

                HStack(spacing: 10) {
                    if let detected {
                        chip(.scan, "Otomatik") { withAnimation(.easeOut(duration: 0.2)) { corners = detected } }
                    }
                    chip(.zoomIn, "Tamamı") { withAnimation(.easeOut(duration: 0.2)) { corners = CapturedShot.fullFrame } }
                }
                .padding(.bottom, 12)
            }
            .foregroundStyle(.white)
        }
        .preferredColorScheme(.dark)
    }

    private func point(_ i: Int, in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + corners[i].x * frame.width, y: frame.minY + corners[i].y * frame.height)
    }

    private func mask(in frame: CGRect) -> some View {
        let quad = Path { p in
            p.move(to: point(0, in: frame))
            (1..<4).forEach { p.addLine(to: point($0, in: frame)) }
            p.closeSubpath()
        }
        return ZStack {
            Path(frame).fill(Color.black.opacity(0.55))
                .mask(Rectangle().overlay(quad.blendMode(.destinationOut)).compositingGroup())
            quad.stroke(FColor.brand, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .allowsHitTesting(false)
    }

    private func handle(_ i: Int, in frame: CGRect) -> some View {
        let p = point(i, in: frame)
        return Circle()
            .fill(Color.white)
            .frame(width: 22, height: 22)
            .overlay(Circle().strokeBorder(FColor.brand, lineWidth: 3))
            .frame(width: 48, height: 48)
            .contentShape(Circle())
            .position(p)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if dragStart == nil { dragStart = corners }
                        activeCorner = i
                        guard let start = dragStart?[i] else { return }
                        let x = start.x + v.translation.width / frame.width
                        let y = start.y + v.translation.height / frame.height
                        corners[i] = CGPoint(x: min(1, max(0, x)), y: min(1, max(0, y)))
                    }
                    .onEnded { _ in
                        dragStart = nil
                        activeCorner = nil
                    }
            )
            .accessibilityLabel(["Sol üst köşe", "Sağ üst köşe", "Sağ alt köşe", "Sol alt köşe"][i])
    }

    /// Magnified view of the dragged corner, so the finger does not hide it.
    private func loupe(for i: Int, in frame: CGRect, size: CGSize) -> some View {
        let p = point(i, in: frame)
        let d: CGFloat = 96, zoom: CGFloat = 2.5
        let center = CGPoint(x: p.x < size.width / 2 ? size.width - d / 2 - 8 : d / 2 + 8, y: d / 2 + 8)
        return Image(uiImage: image)
            .resizable()
            .frame(width: frame.width * zoom, height: frame.height * zoom)
            .offset(x: d / 2 - (p.x - frame.minX) * zoom, y: d / 2 - (p.y - frame.minY) * zoom)
            .frame(width: d, height: d, alignment: .topLeading)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .overlay(Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(FColor.brand))
            .position(center)
            .allowsHitTesting(false)
    }

    private func fitRect(_ image: CGSize, in box: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0 else { return .zero }
        let scale = min(box.width / image.width, box.height / image.height)
        let w = image.width * scale, h = image.height * scale
        return CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h)
    }

    private func chip(_ icon: FIcon, _ title: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 6) {
                Icon(icon, size: 14)
                Text(title)
            }
            .fFont(12.5, .bold)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Color.white.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
