// OsteoStudio – schermata principale: blocco con PIN, barra in alto, sezioni, scorciatoie da tastiera.

import SwiftUI
import SwiftData
import Combine

struct ContentView: View {
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    private let ticker = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.osBg.ignoresSafeArea()
            if app.locked {
                LockView(mode: app.pin == nil ? .setup : .unlock)
            } else {
                MainShell()
            }
            // In App Switcher il contenuto resta coperto
            if phase != .active {
                ZStack { Color.osBg; BrandMark(size: 44) }.ignoresSafeArea()
            }
        }
        .overlay(alignment: .bottom) { ToastView() }
        .background(ActivityTracker { app.touch() })
        .onReceive(ticker) { _ in
            if !app.locked && app.inactivityExpired { lockNow() }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase != .active { try? context.save() }
            if newPhase == .active && !app.locked && app.inactivityExpired { lockNow() }
        }
        .onAppear { TempFiles.clear() }
    }

    private func lockNow() {
        try? context.save()
        app.lock()
    }
}

// MARK: - Guscio con barra e sezioni

struct MainShell: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var patients: [Patient]
    @Query private var sessions: [TreatmentSession]
    @Query private var consents: [ConsentRecord]

    var body: some View {
        @Bindable var app = app
        VStack(spacing: 0) {
            topBar
            banner
            Group {
                switch app.section {
                case .patients: PatientsView()
                case .payments: PaymentsView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.osBg)
        .background(shortcuts)
        .sheet(item: $app.sheet, onDismiss: {
            if let c = app.pendingCover { app.pendingCover = nil; app.cover = c }
        }) { sheet in
            SheetRouter(sheet: sheet)
        }
        .fullScreenCover(item: $app.cover) { cover in
            CoverRouter(cover: cover)
        }
        .alert("Nuovo paziente", isPresented: $app.askArchiveBeforeNewPatient) {
            Button("Apri archivio") { app.archiveAction = .open }
            Button("È un paziente nuovo") { after(0.35) { app.sheet = .newPatient } }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("L'archivio sull'SSD non è aperto. Se il paziente è già stato in studio, apri prima l'archivio per ritrovare il suo storico ed evitare doppioni.")
        }
        .modifier(ArchiveFlowHost())
    }

    private var hasLocalData: Bool { !patients.isEmpty || !sessions.isEmpty || !consents.isEmpty }

    private var topBar: some View {
        @Bindable var app = app
        return HStack(spacing: 16) {
            BrandMark()
            Picker("Sezione", selection: $app.section) {
                ForEach(AppSection.allCases) { s in Text(s.rawValue).tag(s) }
            }
            .pickerStyle(.segmented)
            .frame(width: 400)
            Spacer()
            Text("⌘K cerca · ⌥N paziente · ⌥S seduta")
                .font(.caption).foregroundStyle(Color.osFaint)
            Button {
                try? context.save()
                app.lock()
            } label: {
                Image(systemName: "lock.fill").frame(width: 30, height: 30)
            }
            .buttonStyle(.bordered)
            .help("Blocca (⌥L)")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color.osSurface)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder private var banner: some View {
        if let msg = app.backupDueMessage(hasLocalData: hasLocalData) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(msg).frame(maxWidth: .infinity, alignment: .leading)
                Button("Archivia su SSD") { app.archiveAction = .backup }
                    .buttonStyle(.bordered).controlSize(.small)
            }
            .font(.subheadline)
            .foregroundStyle(Color.osWarn)
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(Color.osWarnSoft)
        } else if app.archiveClosed {
            HStack(spacing: 10) {
                Image(systemName: "externaldrive")
                Text("Archivio sull'SSD non aperto: i pazienti archiviati non sono visibili.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Apri archivio") { app.archiveAction = .open }
                    .buttonStyle(.bordered).controlSize(.small)
            }
            .font(.subheadline)
            .foregroundStyle(Color.osAccent)
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(Color.osAccentSoft)
        }
    }

    /// Scorciatoie da tastiera (Magic Keyboard), come nella web app.
    private var shortcuts: some View {
        let free = app.sheet == nil && app.cover == nil
        return VStack {
            Button("Cerca paziente") { app.section = .patients; app.searchFocusTick += 1 }
                .keyboardShortcut("k", modifiers: .command)
            Button("Nuovo paziente") { if free { app.requestNewPatient() } }
                .keyboardShortcut("n", modifiers: .option)
            Button("Nuova seduta") {
                if free, app.section == .patients, let id = app.selectedPatientID {
                    app.startNewSession(patientID: id, context: context)
                }
            }
            .keyboardShortcut("s", modifiers: .option)
            Button("Pazienti") { app.section = .patients }.keyboardShortcut("1", modifiers: .option)
            Button("Pagamenti") { app.section = .payments }.keyboardShortcut("2", modifiers: .option)
            Button("Impostazioni") { app.section = .settings }.keyboardShortcut("3", modifiers: .option)
            Button("Blocca") { try? context.save(); app.lock() }.keyboardShortcut("l", modifiers: .option)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

// MARK: - Finestre e schermate a tutto schermo

struct SheetRouter: View {
    let sheet: AppSheet
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context

    var body: some View {
        switch sheet {
        case .newPatient:
            NewPatientSheet()

        case .chooseCycle(let pid):
            if let p = context.patient(pid) {
                ChooseCycleSheet(patient: p, title: "Nuova seduta", currentID: nil) { choice in
                    switch choice {
                    case .existing(let c):
                        let s = app.createSession(in: c, context: context)
                        app.pendingCover = .session(id: s.id, isNew: true)
                        app.sheet = nil
                    case .new:
                        app.sheet = .cycleForm(patientID: pid, cycleID: nil, thenSession: true)
                    }
                }
            }

        case .cycleForm(let pid, let cid, let thenSession):
            if let p = context.patient(pid) {
                CycleFormSheet(cycle: cid.flatMap { context.cycle($0) }) { motivo, sintomi, start in
                    if let cid, let c = context.cycle(cid) {
                        c.motivo = motivo
                        c.sintomi = sintomi
                        c.start = Fmt.noon(start)
                        c.updatedAt = Date()
                        try? context.save()
                    } else {
                        let c = app.createCycle(for: p, motivo: motivo, sintomi: sintomi, start: start, context: context)
                        if thenSession {
                            let s = app.createSession(in: c, context: context)
                            app.pendingCover = .session(id: s.id, isNew: true)
                        }
                    }
                }
            }
        }
    }
}

struct CoverRouter: View {
    let cover: AppCover
    @Environment(\.modelContext) private var context

    var body: some View {
        switch cover {
        case .session(let id, let isNew):
            if let s = context.session(id) {
                SessionEditorView(session: s, isNew: isNew)
            } else {
                Color.osBg
            }
        case .consent(let pid):
            if let p = context.patient(pid) {
                ConsentView(patient: p)
            } else {
                Color.osBg
            }
        }
    }
}
