// OsteoStudio – scheda della seduta a tutto schermo: data, VAS, note, pagamento, storico del ciclo, mappa corporea.

import SwiftUI
import SwiftData

struct SessionEditorView: View {
    @Bindable var session: TreatmentSession
    let isNew: Bool

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showMap = false
    @State private var feeText = ""
    @State private var confirmDelete = false
    @State private var showMove = false
    @State private var showEditCycle = false
    @State private var showNewCycle = false
    @FocusState private var notesFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            HStack(alignment: .top, spacing: 0) {
                ScrollView { leftColumn.padding(20) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                rightColumn
                    .padding(20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.osBg)
        .overlay(alignment: .bottom) { ToastView() }
        .onAppear {
            feeText = Fmt.amount(session.fee)
            if isNew { after(0.4) { notesFocused = true } }
        }
        .alert("Elimina seduta", isPresented: $confirmDelete) {
            Button("Elimina", role: .destructive) { deleteSession() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Eliminare la seduta del \(Fmt.d(session.date))? Note, VAS, mappa e pagamento andranno persi.")
        }
        .sheet(isPresented: $showMove) {
            if let p = session.patient {
                ChooseCycleSheet(patient: p, title: "Sposta la seduta", currentID: session.cycle?.id) { choice in
                    switch choice {
                    case .existing(let c):
                        if c.id != session.cycle?.id {
                            session.cycle = c
                            session.updatedAt = Date()
                            try? context.save()
                            app.toast("Seduta spostata in: \(c.motivo)")
                        }
                        showMove = false
                    case .new:
                        showMove = false
                        after(0.45) { showNewCycle = true }
                    }
                }
            }
        }
        .sheet(isPresented: $showEditCycle) {
            if let c = session.cycle {
                CycleFormSheet(cycle: c) { motivo, sintomi, start in
                    c.motivo = motivo
                    c.sintomi = sintomi
                    c.start = Fmt.noon(start)
                    c.updatedAt = Date()
                    try? context.save()
                }
            }
        }
        .sheet(isPresented: $showNewCycle) {
            CycleFormSheet(cycle: nil) { motivo, sintomi, start in
                guard let p = session.patient else { return }
                let c = app.createCycle(for: p, motivo: motivo, sintomi: sintomi, start: start, context: context)
                session.cycle = c
                session.updatedAt = Date()
                try? context.save()
                app.toast("Seduta spostata in: \(c.motivo)")
            }
        }
    }

    // MARK: Barra in alto

    private var topBar: some View {
        HStack(spacing: 14) {
            Button { close() } label: { Label("Fatto", systemImage: "chevron.left") }
                .buttonStyle(.bordered)
                .keyboardShortcut(.return, modifiers: .command)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(session.patient?.displayName ?? "") · seduta n° \(session.number)").font(.headline)
                Text(session.cycle?.motivo ?? "").font(.subheadline).foregroundStyle(Color.osMuted)
            }
            Spacer()
            Text("Salvataggio automatico · ⌘↩ chiudi").font(.caption).foregroundStyle(Color.osFaint)
            Button(role: .destructive) { confirmDelete = true } label: { Label("Elimina seduta", systemImage: "trash") }
                .buttonStyle(.bordered)
            // Esc chiude la seduta
            Button("Chiudi") { close() }
                .keyboardShortcut(.cancelAction)
                .opacity(0).frame(width: 0, height: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.osSurface)
    }

    // MARK: Colonna sinistra

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .bottom) {
                LabeledField("Data") {
                    DatePicker("Data", selection: Binding(get: { session.date },
                                                          set: { session.date = Fmt.noon($0); session.updatedAt = Date() }),
                               displayedComponents: .date)
                        .labelsHidden()
                }
                .frame(width: 200)
                Spacer()
                if let p = session.patient, !p.redFlagsTrimmed.isEmpty {
                    Chip("Red flags", .danger, icon: "exclamationmark.triangle.fill")
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("VAS (dolore 0–10)").fieldLabel()
                    if session.vas == nil { Text("non rilevato").font(.footnote).foregroundStyle(Color.osFaint) }
                }
                HStack(spacing: 6) {
                    ForEach(0...10, id: \.self) { i in vasButton(i) }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Note della seduta").fieldLabel()
                ZStack(alignment: .topLeading) {
                    TextEditor(text: session.bind(\.text))
                        .focused($notesFocused)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 280)
                    if session.text.isEmpty {
                        Text("Valutazione, test, trattamento eseguito, risposta del paziente, indicazioni…")
                            .foregroundStyle(Color.osFaint).padding(.top, 8).padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
                .padding(4)
                .background(Color.osSurface2, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.osBorder, lineWidth: 1))
            }

            payBlock
        }
    }

    private func vasButton(_ i: Int) -> some View {
        let on = session.vas == i
        return Button {
            session.vas = on ? nil : i
            session.updatedAt = Date()
        } label: {
            Text("\(i)")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? Color.white : vasColor(i))
                .background(on ? vasColor(i) : Color.osSurface3, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    /// Prezzo applicato a questo paziente nella seduta precedente (i prezzi variano da paziente a paziente).
    private var lastFee: Double? {
        guard let p = session.patient else { return nil }
        let prev = p.allSessions.filter { $0.id != session.id && $0.billable }
        let before = prev.filter { $0.date <= session.date }
        return (before.first ?? prev.first)?.fee
    }

    private var freeBinding: Binding<Bool> {
        Binding(get: { session.free }, set: { v in
            session.free = v
            if v {
                session.fee = nil
                session.paid = false
                session.invoiced = false
            } else {
                session.fee = lastFee ?? Fmt.parseAmount(app.settings.defaultFee)
            }
            feeText = Fmt.amount(session.fee)
            session.updatedAt = Date()
        })
    }

    private var payBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            if session.free {
                HStack {
                    Chip("Seduta gratuita · caso clinico del corso", .accent)
                    Spacer()
                    Toggle("Gratuita", isOn: freeBinding).fixedSize()
                }
                let dc = session.patient?.didacticConsent
                if dc == true {
                    Text("Consenso all'uso anonimo per la didattica: **presente**.")
                        .font(.footnote).foregroundStyle(Color.osMuted)
                } else {
                    AlertBox(kind: .warn, text: (dc == false
                        ? "Il paziente non ha acconsentito all'uso anonimo dei dati per la didattica."
                        : "Manca il consenso firmato all'uso anonimo dei dati per la didattica.")
                        + " Raccoglilo dalla scheda Consenso prima di presentare il caso al corso.")
                }
            } else {
                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("Importo €").fieldLabel()
                            if let l = lastFee {
                                Button(Fmt.amount(l)) {
                                    session.fee = l
                                    feeText = Fmt.amount(l)
                                    session.updatedAt = Date()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .help("Prezzo dell'ultima seduta: tocca per usarlo")
                            }
                        }
                        TextField("0", text: $feeText)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.plain)
                            .inputBox()
                            .frame(width: 130)
                            .onChange(of: feeText) { _, v in
                                let n = Fmt.parseAmount(v)
                                if n != session.fee { session.fee = n; session.updatedAt = Date() }
                            }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Metodo").fieldLabel()
                        Picker("Metodo", selection: session.bind(\.method)) {
                            ForEach(PayMethod.allCases) { m in Text(m.short).tag(m.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 260)
                    }
                    Spacer()
                    Toggle("Pagata", isOn: session.bind(\.paid)).fixedSize()
                }
                HStack {
                    Toggle("Fattura emessa", isOn: session.bind(\.invoiced)).fixedSize()
                    Spacer()
                    Toggle("Gratuita · caso clinico", isOn: freeBinding).fixedSize()
                }
            }
        }
        .card(16)
    }

    // MARK: Colonna destra

    private var rightColumn: some View {
        VStack(spacing: 12) {
            Picker("Riquadro", selection: $showMap) {
                Text("Storico del ciclo").tag(false)
                Text(session.drawingData == nil ? "Mappa corporea" : "Mappa corporea •").tag(true)
            }
            .pickerStyle(.segmented)
            if showMap {
                BodyMapEditor(session: session)
            } else {
                ScrollView {
                    HistoryPane(session: session,
                                onMove: { showMove = true },
                                onEditCycle: { showEditCycle = true })
                }
            }
        }
    }

    // MARK: Azioni

    private func close() {
        try? context.save()
        let empty = session.text.isEmpty && session.vas == nil && session.drawingData == nil
        dismiss()
        if isNew && empty { app.toast("Seduta salvata (vuota)") }
    }

    private func deleteSession() {
        let s = session
        dismiss()
        after(0.45) {
            context.delete(s)
            try? context.save()
            app.toast("Seduta eliminata")
        }
    }
}

// MARK: - Storico del ciclo

struct HistoryPane: View {
    let session: TreatmentSession
    let onMove: () -> Void
    let onEditCycle: () -> Void

    var body: some View {
        let cycle = session.cycle
        let patient = session.patient
        let all = cycle?.sortedSessions ?? []
        let prev = all.filter { $0.id != session.id }
        let trend = Array(all.filter { $0.vas != nil }.reversed())
        let others = (patient?.sortedCycles ?? []).filter { $0.id != cycle?.id }

        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("MOTIVO DELLA CONSULENZA").font(.caption.weight(.bold)).foregroundStyle(Color.osMuted)
                    Spacer()
                    Button("Cambia ciclo", action: onMove).buttonStyle(.borderless).controlSize(.small)
                    Button("Modifica", action: onEditCycle).buttonStyle(.borderless).controlSize(.small)
                }
                Text((cycle?.motivo).flatMap { $0.isEmpty ? nil : $0 } ?? "—").font(.headline)
                if let s = cycle?.sintomi, !s.isEmpty {
                    Text("SINTOMI").font(.caption.weight(.bold)).foregroundStyle(Color.osMuted).padding(.top, 6)
                    Text(s).font(.subheadline)
                }
                if trend.count > 1 {
                    Text("VAS NEL CICLO").font(.caption.weight(.bold)).foregroundStyle(Color.osMuted).padding(.top, 6)
                    HStack(spacing: 6) {
                        ForEach(trend.indices, id: \.self) { i in
                            if i > 0 { Text("→").foregroundStyle(Color.osFaint) }
                            VASBadge(value: trend[i].vas, size: 26)
                        }
                    }
                }
            }
            .card(14)

            if let p = patient, !p.redFlagsTrimmed.isEmpty {
                AlertBox(kind: .danger, text: "Red flags: \(p.redFlagsTrimmed)")
            }
            if let p = patient, !p.anTerapie.trimmed.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TERAPIE IN CORSO").font(.caption.weight(.bold)).foregroundStyle(Color.osMuted)
                    Text(p.anTerapie).font(.subheadline)
                }
                .card(14)
            }

            if prev.isEmpty {
                Text("Prima seduta di questo ciclo.").font(.subheadline).foregroundStyle(Color.osMuted).padding(4)
            } else {
                ForEach(prev) { x in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(Fmt.d(x.date)) · n° \(x.number)").font(.subheadline.bold())
                            Spacer()
                            VASBadge(value: x.vas, size: 26)
                        }
                        Text(x.text.isEmpty ? "Nessuna nota" : x.text)
                            .font(.subheadline).foregroundStyle(Color.osMuted)
                        if x.drawingData != nil {
                            BodyMapThumb(data: x.drawingData, width: 220)
                        }
                    }
                    .card(14)
                }
            }

            if !others.isEmpty {
                Text("CICLI PRECEDENTI").font(.caption.weight(.bold)).foregroundStyle(Color.osMuted).padding(.top, 6)
                ForEach(others) { o in
                    Text("**\(Fmt.d(o.start))** · \(o.motivo) (\(nSed(o.sessions.count)))")
                        .font(.subheadline)
                        .card(12)
                }
            }
        }
    }
}
