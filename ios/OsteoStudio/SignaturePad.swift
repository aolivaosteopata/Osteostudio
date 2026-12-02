// OsteoStudio – raccolta della firma a tutto schermo con Apple Pencil.
// Penna "Sfera" (spessore da pressione) o "Stilografica" (spessore dalla direzione del pennino).
// Restituisce un PNG ritagliato attorno alla firma, su fondo bianco.

import SwiftUI
import PencilKit
import UIKit

struct SignaturePadView: View {
    let title: String
    let subtitle: String
    /// nil = annullato
    let onDone: (Data?) -> Void

    @AppStorage("osteostudio.signpen") private var pen = "ballpoint"
    @AppStorage("osteostudio.signsize") private var sizeKey = "medium"
    @State private var ref = CanvasRef()
    @State private var hasInk = false

    private var tool: PKInkingTool {
        let base: CGFloat = ["fine": 2.0, "medium": 2.8, "bold": 3.8][sizeKey] ?? 2.8
        return PKInkingTool(pen == "fountain" ? .fountainPen : .pen,
                            color: UIColor(hex: 0x13233F),
                            width: base * 1.7)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button("Annulla") { onDone(nil) }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(Color.osMuted)
                }
                Spacer()
                Button { ref.view?.undoManager?.undo() } label: { Label("Annulla tratto", systemImage: "arrow.uturn.backward") }
                    .buttonStyle(.bordered).disabled(!hasInk)
                Button(role: .destructive) {
                    ref.view?.drawing = PKDrawing()
                    hasInk = false
                } label: { Text("Cancella") }
                    .buttonStyle(.bordered).disabled(!hasInk)
                Button { confirm() } label: { Label("Conferma firma", systemImage: "checkmark") }
                    .buttonStyle(.borderedProminent).disabled(!hasInk)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(Color.osSurface)

            HStack(spacing: 12) {
                Text("Penna").font(.subheadline).foregroundStyle(Color.osMuted)
                Picker("Penna", selection: $pen) {
                    Text("Sfera").tag("ballpoint")
                    Text("Stilografica").tag("fountain")
                }
                .pickerStyle(.segmented).frame(width: 240)
                Text("Tratto").font(.subheadline).foregroundStyle(Color.osMuted).padding(.leading, 10)
                Picker("Tratto", selection: $sizeKey) {
                    Text("Fine").tag("fine")
                    Text("Media").tag("medium")
                    Text("Spessa").tag("bold")
                }
                .pickerStyle(.segmented).frame(width: 240)
                Spacer()
            }
            .padding(.horizontal, 20).padding(.vertical, 8)

            ZStack(alignment: .bottomLeading) {
                Color.white
                // Linea della firma
                HStack(alignment: .bottom, spacing: 8) {
                    Text("✕").font(.title3).foregroundStyle(Color(hex: 0x9AA7A2))
                    Rectangle().fill(Color(hex: 0xC9D2CE)).frame(height: 1.5)
                }
                .padding(.horizontal, 60)
                .padding(.bottom, 110)
                if !hasInk {
                    Text("Firma sopra la linea")
                        .foregroundStyle(Color(hex: 0x9AA7A2))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                SignatureCanvas(ref: ref, tool: tool) { hasInk = $0 }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .padding(20)
        }
        .background(Color.osBg)
    }

    private func confirm() {
        guard let d = ref.view?.drawing, !d.strokes.isEmpty else { return }
        let r = d.bounds.insetBy(dx: -14, dy: -14)
        var ink: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            ink = d.image(from: r, scale: 3)
        }
        guard let ink else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = ink.scale
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: ink.size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: ink.size))
            ink.draw(at: .zero)
        }
        onDone(img.pngData())
    }
}

struct SignatureCanvas: UIViewRepresentable {
    let ref: CanvasRef
    let tool: PKTool
    let onInk: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onInk: onInk) }

    func makeUIView(context: Context) -> PKCanvasView {
        let v = PKCanvasView()
        v.backgroundColor = .clear
        v.isOpaque = false
        v.overrideUserInterfaceStyle = .light
        v.drawingPolicy = .default
        v.isScrollEnabled = false
        v.tool = tool
        v.delegate = context.coordinator
        ref.view = v
        return v
    }

    func updateUIView(_ v: PKCanvasView, context: Context) {
        v.tool = tool
        context.coordinator.onInk = onInk
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var onInk: (Bool) -> Void
        init(onInk: @escaping (Bool) -> Void) { self.onInk = onInk }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            onInk(!canvasView.drawing.strokes.isEmpty)
        }
    }
}

/// Riquadro della firma nel consenso e nelle impostazioni.
struct SignatureSlot: View {
    let title: String
    let image: Data?
    let onTap: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(Color.osMuted)
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.white)
                RoundedRectangle(cornerRadius: 12).stroke(Color.osBorder, lineWidth: 1)
                if let image, let ui = UIImage(data: image) {
                    Image(uiImage: ui).resizable().scaledToFit().padding(10)
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button("Rifai", action: onTap).buttonStyle(.bordered).controlSize(.small).padding(8)
                        }
                    }
                } else {
                    Button(action: onTap) {
                        Label("Tocca per firmare", systemImage: "signature")
                            .font(.headline)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.osAccent)
                }
            }
            .frame(height: 130)
        }
    }
}
