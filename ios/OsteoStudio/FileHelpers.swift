// OsteoStudio – file temporanei, "Salva in File" (SSD), condivisione e rilevamento dell'attività.

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

struct ShareItem: Identifiable {
    let id = UUID()
    let urls: [URL]
}

enum TempFiles {
    private static var dir: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("OsteoStudio", isDirectory: true)
    }
    static func safeName(_ s: String) -> String {
        s.components(separatedBy: CharacterSet(charactersIn: "\\/:*?\"<>|")).joined().trimmed
    }
    /// Scrive un file temporaneo (protetto finché l'iPad è bloccato) e ne restituisce l'indirizzo.
    static func write(_ data: Data, name: String) -> URL? {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(safeName(name))
        try? FileManager.default.removeItem(at: url)
        do {
            try data.write(to: url, options: .completeFileProtection)
            return url
        } catch {
            return nil
        }
    }
    /// Legge un file scelto dall'utente (anche su SSD esterno).
    static func read(_ url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }
    /// I PDF e gli archivi temporanei non restano sull'iPad.
    static func clear() {
        try? FileManager.default.removeItem(at: dir)
    }
}

/// "Salva in File": l'utente sceglie la cartella (es. l'SSD). onFinish(true) se salvato.
struct DocumentExporter: UIViewControllerRepresentable {
    let urls: [URL]
    let onFinish: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onFinish: (Bool) -> Void
        private var done = false
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(true) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(false) }
        private func finish(_ saved: Bool) {
            guard !done else { return }
            done = true
            onFinish(saved)
        }
    }
}

/// Foglio di condivisione di iPad (Salva in File, AirDrop, Stampa…).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Attività dell'utente (per il blocco automatico)

final class TouchSpy: UIGestureRecognizer {
    var onTouch: () -> Void = {}
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch()
        state = .failed
    }
}

/// Registra ogni tocco sulla finestra (anche nelle schermate a tutto schermo) senza interferire.
struct ActivityTracker: UIViewRepresentable {
    let onActivity: () -> Void

    func makeUIView(context: Context) -> TrackerView {
        let v = TrackerView()
        v.isUserInteractionEnabled = false
        v.onActivity = onActivity
        return v
    }
    func updateUIView(_ v: TrackerView, context: Context) { v.onActivity = onActivity }

    final class TrackerView: UIView {
        var onActivity: () -> Void = {}
        private var spy: TouchSpy?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, spy == nil else { return }
            let s = TouchSpy(target: nil, action: nil)
            s.cancelsTouchesInView = false
            s.delaysTouchesBegan = false
            s.delaysTouchesEnded = false
            s.onTouch = { [weak self] in self?.onActivity() }
            window.addGestureRecognizer(s)
            spy = s
        }
    }
}
