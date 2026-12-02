// OsteoStudio – PIN di 6 cifre: creazione, sblocco, cambio. Funziona anche con la tastiera.

import SwiftUI
import SwiftData

struct LockView: View {
    enum Mode { case unlock, setup, change }
    let mode: Mode
    var onClose: (() -> Void)? = nil

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var step = 0
    @State private var first = ""
    @State private var entry = ""
    @State private var message = ""
    @State private var isError = false
    @State private var forgot1 = false
    @State private var forgot2 = false
    @FocusState private var focused: Bool
    private let len = 6

    private var titles: (String, String) {
        if step == 1 { return ("Conferma il PIN", "Inseriscilo di nuovo.") }
        switch mode {
        case .unlock: return ("Inserisci il PIN", "OsteoStudio è bloccato")
        case .setup: return ("Crea un PIN di 6 cifre", "Ti verrà chiesto a ogni apertura e dopo un periodo di inattività.")
        case .change: return ("Nuovo PIN di 6 cifre", "Scegli il nuovo PIN.")
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            BrandMark(size: 34)
            Text(titles.0).font(.title2.bold())
            Text(titles.1).font(.subheadline).foregroundStyle(Color.osMuted).multilineTextAlignment(.center)
            HStack(spacing: 14) {
                ForEach(0..<len, id: \.self) { i in
                    Circle()
                        .fill(i < entry.count ? (isError ? Color.osDanger : Color.osAccent) : Color.clear)
                        .overlay(Circle().stroke(isError ? Color.osDanger : Color.osBorder, lineWidth: 2))
                        .frame(width: 16, height: 16)
                }
            }
            .padding(.top, 6)
            Text(message).font(.subheadline).foregroundStyle(Color.osDanger).frame(height: 20)
            keypad
        }
        .frame(maxWidth: 340)
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.osBg.ignoresSafeArea())
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { k in handleKey(k) }
        .onAppear { focused = true }
        .alert("PIN dimenticato", isPresented: $forgot1) {
            Button("Cancella tutti i dati", role: .destructive) { after(0.35) { forgot2 = true } }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Il PIN non si può recuperare. L'unica strada è cancellare tutti i dati da questo iPad e poi riaprirli dall'archivio sull'SSD.")
        }
        .alert("Ultima conferma", isPresented: $forgot2) {
            Button("Elimina tutto", role: .destructive) { app.wipeEverything(context: context) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Pazienti, sedute, consensi e pagamenti presenti su questo iPad verranno eliminati.")
        }
    }

    private var keypad: some View {
        let cols = Array(repeating: GridItem(.fixed(84), spacing: 16), count: 3)
        return LazyVGrid(columns: cols, spacing: 14) {
            ForEach(1...9, id: \.self) { d in digit("\(d)") }
            switch mode {
            case .unlock: textKey("PIN dimenticato") { forgot1 = true }
            case .change: textKey("Annulla") { onClose?() }
            case .setup: Color.clear.frame(height: 72)
            }
            digit("0")
            textKey("Cancella") { backspace() }
        }
    }

    private func digit(_ d: String) -> some View {
        Button { press(d) } label: {
            Text(d).font(.system(size: 28, weight: .medium))
                .frame(width: 72, height: 72)
                .background(Color.osSurface, in: Circle())
                .overlay(Circle().stroke(Color.osBorder, lineWidth: 1))
                .foregroundStyle(Color.osText)
        }
        .buttonStyle(.plain)
    }

    private func textKey(_ t: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
                .frame(width: 80, height: 72)
                .foregroundStyle(Color.osAccent)
        }
        .buttonStyle(.plain)
    }

    private func handleKey(_ k: KeyPress) -> KeyPress.Result {
        if k.key == .delete { backspace(); return .handled }
        if k.key == .escape, mode == .change { onClose?(); return .handled }
        let ch = k.characters
        if ch.count == 1, let c = ch.first, c.isASCII, c.isNumber { press(String(c)); return .handled }
        return .ignored
    }

    private func backspace() {
        if !entry.isEmpty { entry.removeLast() }
        message = ""
        isError = false
    }

    private func press(_ d: String) {
        guard entry.count < len else { return }
        entry += d
        message = ""
        isError = false
        if entry.count == len { after(0.12) { complete() } }
    }

    private func fail(_ msg: String) {
        message = msg
        isError = true
    }

    private func complete() {
        if mode == .unlock {
            if Date() < app.lockUntil {
                entry = ""
                fail("Troppi tentativi. Riprova tra \(Int(ceil(app.lockUntil.timeIntervalSinceNow))) secondi.")
                return
            }
            if app.checkPin(entry) {
                app.lockFails = 0
                entry = ""
                app.unlock()
                return
            }
            app.lockFails += 1
            if app.lockFails >= 5 {
                app.lockUntil = Date().addingTimeInterval(30 * pow(2, Double(app.lockFails - 5)))
            }
            entry = ""
            fail("PIN errato")
            return
        }
        if step == 0 {
            first = entry
            entry = ""
            step = 1
            return
        }
        if entry != first {
            entry = ""
            first = ""
            step = 0
            fail("I due PIN non coincidono, riprova.")
            return
        }
        app.setPin(entry)
        if mode == .change {
            app.toast("PIN aggiornato")
            onClose?()
        } else {
            app.unlock()
        }
    }
}
