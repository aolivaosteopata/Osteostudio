// OsteoStudio – mappa corporea (vista anteriore e posteriore) da disegnare con Apple Pencil (PencilKit).
// Il disegno è salvato come PKDrawing nelle coordinate della scena 760 × 1000, come nella web app.

import SwiftUI
import PencilKit
import UIKit

enum BodyScene {
    static let W: CGFloat = 760
    static let H: CGFloat = 1000
    static let top: CGFloat = 12
    static let inkAlpha: CGFloat = 0.85

    static let tools: [(label: String, color: UIColor)] = [
        ("Dolore", UIColor(hex: 0xD23C3C)),
        ("Tensione", UIColor(hex: 0xE08A1E)),
        ("Trattato", UIColor(hex: 0x2F6FD6)),
    ]

    struct Palette { var fill: Color; var stroke: Color; var detail: Color; var text: Color }
    static let screen = Palette(fill: .figFill, stroke: .figStroke, detail: .figDetail, text: .osFaint)

    struct Figure { var body: Path; var head: Path; var details: Path; var dashed: Path }

    struct SceneLabel { let text: String; let x: CGFloat; let y: CGFloat; let align: CGFloat; let size: CGFloat; let bold: Bool }
    /// Lato del paziente: nella vista anteriore la sua destra è alla nostra sinistra.
    static let labels: [SceneLabel] = [
        SceneLabel(text: "Anteriore", x: 14, y: 34, align: 0, size: 22, bold: false),
        SceneLabel(text: "Posteriore", x: 746, y: 34, align: 1, size: 22, bold: false),
        SceneLabel(text: "D", x: 22, y: 300, align: 0.5, size: 26, bold: true),
        SceneLabel(text: "S", x: 358, y: 300, align: 0.5, size: 26, bold: true),
        SceneLabel(text: "S", x: 402, y: 300, align: 0.5, size: 26, bold: true),
        SceneLabel(text: "D", x: 738, y: 300, align: 0.5, size: 26, bold: true),
    ]

    private static let half: [CGPoint] = [
        (18, 118), (22, 148), (68, 162), (104, 178), (121, 212), (127, 280), (136, 360), (150, 440),
        (164, 508), (176, 540), (172, 582), (150, 578), (144, 532), (127, 452), (110, 372), (97, 292),
        (88, 236), (84, 300), (77, 372), (87, 440), (95, 500), (88, 620), (80, 700), (78, 780),
        (70, 900), (86, 948), (82, 976), (30, 976), (34, 940), (40, 850), (38, 720), (30, 640),
        (20, 560), (6, 522),
    ].map { CGPoint(x: $0.0, y: $0.1) }

    /// Sagoma del corpo: curve morbide che passano per i punti medi.
    private static let bodyPath: Path = {
        let pts = half + half.reversed().map { CGPoint(x: -$0.x, y: $0.y) }
        let n = pts.count
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var p = Path()
        p.move(to: mid(pts[n - 1], pts[0]))
        for i in 0..<n { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % n]), control: pts[i]) }
        p.closeSubpath()
        return p
    }()

    static let figures: [Figure] = [makeFigure(front: true, cx: 190), makeFigure(front: false, cx: 570)]

    private static func makeFigure(front: Bool, cx: CGFloat) -> Figure {
        var details = Path()
        var dashed = Path()
        func q(_ x1: CGFloat, _ y1: CGFloat, _ c1: CGFloat, _ c2: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
            details.move(to: CGPoint(x: x1, y: y1))
            details.addQuadCurve(to: CGPoint(x: x2, y: y2), control: CGPoint(x: c1, y: c2))
        }
        let ks: [CGFloat] = [1, -1]
        if front {
            for k in ks {
                q(8 * k, 172, 40 * k, 184, 78 * k, 168)
                q(14 * k, 262, 46 * k, 288, 80 * k, 252)
                q(6 * k, 334, 40 * k, 352, 74 * k, 360)
                q(84 * k, 462, 50 * k, 488, 12 * k, 516)
                details.addEllipse(in: CGRect(x: 57 * k - 13, y: 638, width: 26, height: 34))
            }
            dashed.move(to: CGPoint(x: 0, y: 184))
            dashed.addQuadCurve(to: CGPoint(x: 0, y: 478), control: CGPoint(x: 0, y: 330))
            details.addEllipse(in: CGRect(x: -5, y: 415, width: 10, height: 10))
        } else {
            details.move(to: CGPoint(x: 0, y: 122))
            details.addLine(to: CGPoint(x: 0, y: 468))
            var yy: CGFloat = 136
            while yy <= 456 {
                details.move(to: CGPoint(x: -5, y: yy))
                details.addLine(to: CGPoint(x: 5, y: yy))
                yy += 20
            }
            for k in ks {
                details.move(to: CGPoint(x: 24 * k, y: 190))
                details.addQuadCurve(to: CGPoint(x: 80 * k, y: 196), control: CGPoint(x: 55 * k, y: 180))
                details.addQuadCurve(to: CGPoint(x: 42 * k, y: 292), control: CGPoint(x: 70 * k, y: 250))
                details.addQuadCurve(to: CGPoint(x: 24 * k, y: 190), control: CGPoint(x: 30 * k, y: 240))
                q(10 * k, 448, 50 * k, 428, 86 * k, 452)
                q(8 * k, 560, 48 * k, 578, 88 * k, 556)
                q(36 * k, 668, 56 * k, 676, 78 * k, 666)
            }
            q(-28, 96, 0, 110, 28, 96)
            details.move(to: CGPoint(x: -16, y: 462))
            details.addLine(to: CGPoint(x: 16, y: 462))
            details.addLine(to: CGPoint(x: 0, y: 502))
            details.closeSubpath()
        }
        let t = CGAffineTransform(translationX: cx, y: top)
        return Figure(body: bodyPath.applying(t),
                      head: Path(ellipseIn: CGRect(x: -40, y: 8, width: 80, height: 108)).applying(t),
                      details: details.applying(t),
                      dashed: dashed.applying(t))
    }

    /// Disegno a schermo (SwiftUI Canvas).
    static func draw(_ context: GraphicsContext, size: CGSize, palette: Palette, showLabels: Bool) {
        var ctx = context
        ctx.scaleBy(x: size.width / W, y: size.height / H)
        let outline = StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        let dash = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [5, 9])
        for f in figures {
            for s in [f.body, f.head] {
                ctx.fill(s, with: .color(palette.fill))
                ctx.stroke(s, with: .color(palette.stroke), style: outline)
            }
            ctx.stroke(f.details, with: .color(palette.detail), style: thin)
            ctx.stroke(f.dashed, with: .color(palette.detail), style: dash)
        }
        guard showLabels else { return }
        for l in labels {
            let text = Text(l.text)
                .font(.system(size: l.size, weight: l.bold ? .bold : .semibold))
                .foregroundColor(palette.text)
            ctx.draw(text, at: CGPoint(x: l.x, y: l.y - l.size * 0.82), anchor: UnitPoint(x: l.align, y: 0))
        }
    }

    /// Disegno per stampa / PDF (Core Graphics, colori fissi su fondo bianco).
    static func drawPrint(_ cg: CGContext, size: CGSize) {
        let fill = UIColor(hex: 0xEEF2F0), stroke = UIColor(hex: 0x82968E)
        let detail = UIColor(hex: 0xB3C1BB), text = UIColor(hex: 0x7D8C86)
        cg.saveGState()
        cg.scaleBy(x: size.width / W, y: size.height / H)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        for f in figures {
            for s in [f.body, f.head] {
                cg.addPath(s.cgPath); cg.setFillColor(fill.cgColor); cg.fillPath()
                cg.addPath(s.cgPath); cg.setStrokeColor(stroke.cgColor); cg.setLineWidth(2.6); cg.strokePath()
            }
            cg.addPath(f.details.cgPath); cg.setStrokeColor(detail.cgColor); cg.setLineWidth(2); cg.strokePath()
            cg.setLineDash(phase: 0, lengths: [5, 9])
            cg.addPath(f.dashed.cgPath); cg.strokePath()
            cg.setLineDash(phase: 0, lengths: [])
        }
        for l in labels {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: l.size, weight: l.bold ? .bold : .semibold),
                .foregroundColor: text,
            ]
            let s = l.text as NSString
            let w = s.size(withAttributes: attrs).width
            s.draw(at: CGPoint(x: l.x - w * l.align, y: l.y - l.size * 0.95), withAttributes: attrs)
        }
        cg.restoreGState()
    }
}

// MARK: - Immagini della mappa (miniature e PDF)

@MainActor
enum BodyMapRenderer {
    /// Solo l'inchiostro, nelle coordinate della scena. Colori sempre "chiari" (PencilKit li inverte in modalità scura).
    static func inkImage(_ data: Data?, scale: CGFloat) -> UIImage? {
        guard let data, let d = try? PKDrawing(data: data), !d.strokes.isEmpty else { return nil }
        var img: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            img = d.image(from: CGRect(x: 0, y: 0, width: BodyScene.W, height: BodyScene.H), scale: scale)
        }
        return img
    }

    /// Sagoma + inchiostro su fondo bianco, per il PDF della cartella.
    static func printImage(_ data: Data?, width: CGFloat = 600) -> UIImage? {
        let k = width / BodyScene.W
        let size = CGSize(width: width, height: BodyScene.H * k)
        let ink = inkImage(data, scale: k * 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            BodyScene.drawPrint(ctx.cgContext, size: size)
            ink?.draw(in: CGRect(origin: .zero, size: size), blendMode: .normal, alpha: BodyScene.inkAlpha)
        }
    }
}

struct BodyFigureView: View {
    var showLabels = true
    var body: some View {
        Canvas { ctx, size in
            BodyScene.draw(ctx, size: size, palette: BodyScene.screen, showLabels: showLabels)
        }
        .aspectRatio(BodyScene.W / BodyScene.H, contentMode: .fit)
    }
}

/// Miniatura della mappa di una seduta.
struct BodyMapThumb: View {
    let data: Data?
    let width: CGFloat
    @Environment(\.displayScale) private var displayScale
    @State private var ink: UIImage?

    var body: some View {
        ZStack {
            BodyFigureView(showLabels: width > 200)
            if let ink {
                Image(uiImage: ink).resizable().opacity(BodyScene.inkAlpha)
            }
        }
        .frame(width: width, height: width * BodyScene.H / BodyScene.W)
        .background(Color.osSurface2, in: RoundedRectangle(cornerRadius: 8))
        .task(id: data) {
            ink = BodyMapRenderer.inkImage(data, scale: max(0.1, width / BodyScene.W * displayScale))
        }
    }
}

// MARK: - Editor con Apple Pencil

/// Riferimento al canvas, per Annulla/Ripeti/Cancella.
final class CanvasRef {
    weak var view: PKCanvasView?
}

/// PKCanvasView che mostra sempre l'intera scena 760 × 1000, qualunque sia la dimensione del riquadro.
final class SceneCanvasView: PKCanvasView {
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        let s = bounds.width / BodyScene.W
        if abs(zoomScale - s) > 0.0001 || abs(minimumZoomScale - s) > 0.0001 {
            minimumZoomScale = s
            maximumZoomScale = s
            zoomScale = s
        }
        let cs = CGSize(width: BodyScene.W * s, height: BodyScene.H * s)
        if contentSize != cs { contentSize = cs }
    }
}

struct PencilCanvas: UIViewRepresentable {
    let ref: CanvasRef
    let tool: PKTool
    let initialData: Data?
    let onChange: (Data?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    func makeUIView(context: Context) -> SceneCanvasView {
        let v = SceneCanvasView()
        v.backgroundColor = .clear
        v.isOpaque = false
        v.overrideUserInterfaceStyle = .light // colori dell'inchiostro identici in chiaro e scuro
        v.drawingPolicy = .default            // con la Pencil il palmo è ignorato
        v.isScrollEnabled = false
        v.bouncesZoom = false
        v.showsVerticalScrollIndicator = false
        v.showsHorizontalScrollIndicator = false
        if let initialData, let d = try? PKDrawing(data: initialData) { v.drawing = d }
        v.tool = tool
        v.delegate = context.coordinator
        ref.view = v
        return v
    }

    func updateUIView(_ v: SceneCanvasView, context: Context) {
        v.tool = tool
        context.coordinator.onChange = onChange
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var onChange: (Data?) -> Void
        init(onChange: @escaping (Data?) -> Void) { self.onChange = onChange }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            let d = canvasView.drawing
            onChange(d.strokes.isEmpty ? nil : d.dataRepresentation())
        }
    }
}

struct BodyMapEditor: View {
    @Bindable var session: TreatmentSession
    @State private var ref = CanvasRef()
    @State private var colorIndex = 0
    @State private var brush: Brush = .pen
    @State private var size: CGFloat = 9
    @State private var confirmClear = false
    @State private var initialData: Data?
    @State private var loaded = false

    enum Brush: String, CaseIterable, Identifiable {
        case pen = "Penna", air = "Aerografo", erase = "Gomma"
        var id: String { rawValue }
    }

    private var tool: PKTool {
        let color = BodyScene.tools[colorIndex].color
        switch brush {
        case .erase: return PKEraserTool(.bitmap)
        case .pen: return PKInkingTool(.pen, color: color, width: size)
        case .air: return PKInkingTool(.watercolor, color: color, width: size * 2.2)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Picker("Pennello", selection: $brush) {
                    ForEach(Brush.allCases) { b in Text(b.rawValue).tag(b) }
                }
                .pickerStyle(.segmented)
                .frame(width: 300)
                Spacer()
                Button { ref.view?.undoManager?.undo() } label: { Label("Annulla", systemImage: "arrow.uturn.backward") }
                    .buttonStyle(.bordered).controlSize(.small)
                Button { ref.view?.undoManager?.redo() } label: { Label("Ripeti", systemImage: "arrow.uturn.forward") }
                    .buttonStyle(.bordered).controlSize(.small)
            }
            HStack(spacing: 8) {
                ForEach(BodyScene.tools.indices, id: \.self) { i in
                    Button {
                        colorIndex = i
                        if brush == .erase { brush = .pen } // scegliere un colore riporta al pennello
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(Color(uiColor: BodyScene.tools[i].color)).frame(width: 14, height: 14)
                            Text(BodyScene.tools[i].label).font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(i == colorIndex && brush != .erase ? Color.osAccentSoft : Color.osSurface3, in: Capsule())
                        .overlay(Capsule().stroke(i == colorIndex && brush != .erase ? Color.osAccent : Color.clear, lineWidth: 1.5))
                        .foregroundStyle(Color.osText)
                    }
                    .buttonStyle(.plain)
                    .opacity(brush == .erase ? 0.45 : 1)
                }
                Picker("Spessore", selection: $size) {
                    Text("Fine").tag(CGFloat(5))
                    Text("Medio").tag(CGFloat(9))
                    Text("Largo").tag(CGFloat(16))
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
                Spacer()
                Button(role: .destructive) { confirmClear = true } label: { Image(systemName: "trash") }
                    .buttonStyle(.bordered).controlSize(.small)
                    .disabled(session.drawingData == nil)
            }
            if loaded {
                ZStack {
                    BodyFigureView()
                    PencilCanvas(ref: ref, tool: tool, initialData: initialData) { data in
                        session.drawingData = data
                        session.updatedAt = Date()
                    }
                }
                .aspectRatio(BodyScene.W / BodyScene.H, contentMode: .fit)
                .background(Color.osSurface, in: RoundedRectangle(cornerRadius: 12))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }
        }
        .onAppear {
            initialData = session.drawingData
            loaded = true
        }
        .alert("Cancella la mappa", isPresented: $confirmClear) {
            Button("Cancella tutto", role: .destructive) {
                ref.view?.drawing = PKDrawing()
                session.drawingData = nil
                session.updatedAt = Date()
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Cancellare tutti i tratti della mappa di questa seduta?")
        }
    }
}
