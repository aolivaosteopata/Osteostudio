// OsteoStudio – elenco pazienti e scheda del paziente (sedute, anagrafica, anamnesi, consenso).

import SwiftUI
import SwiftData
import Charts

struct PatientsView: View {
    @Environment(AppState.self) private var app
    @Query(sort: \Patient.cognome) private var patients: [Patient]
    @Query private var sessions: [TreatmentSession]
    @FocusState private var searchFocused: Bool

    private struct LetterGroup { let letter: String; let items: [Patient] }

    var body: some View {
        @Bindable var app = app
        let last = lastDates()
        let list = filtered(last)
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    HStack {
                        Text("Pazienti").font(.title3.bold())
                        Text("\(patients.count)").font(.footnote).foregroundStyle(Color.osFaint)
                        Spacer()
                        Button { app.requestNewPatient() } label: { Label("Nuovo", systemImage: "plus") }
                            .buttonStyle(.borderedProminent)
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.osFaint)
                        TextField("Cerca nome, telefono, CF", text: $app.query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($searchFocused)
                            .onSubmit {
                                if let f = list.first { app.selectedPatientID = f.id; searchFocused = false }
                            }
                        if !app.query.isEmpty {
                            Button { app.query = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(Color.osFaint)
                            }
                            .buttonStyle(.plain)
                        }
                        Text("⌘K").font(.caption2.monospaced()).foregroundStyle(Color.osFaint)
                    }
                    .inputBox()
                    Picker("Ordine", selection: $app.sortRecent) {
                        Text("A–Z").tag(false)
                        Text("Recenti").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(16)
                Divider()
                List(selection: $app.selectedPatientID) {
                    if patients.isEmpty {
                        Text("Nessun paziente.\nPremi **Nuovo** per iniziare.")
                            .foregroundStyle(Color.osMuted).frame(maxWidth: .infinity).padding(.top, 30)
                            .listRowSeparator(.hidden)
                    } else if list.isEmpty {
                        Text("Nessun risultato.").foregroundStyle(Color.osMuted).listRowSeparator(.hidden)
                    } else if !app.sortRecent && app.query.trimmed.isEmpty {
                        ForEach(groups(list), id: \.letter) { g in
                            Section(g.letter) {
                                ForEach(g.items) { p in PatientRow(patient: p, last: last[p.id]).tag(p.id) }
                            }
                        }
                    } else {
                        ForEach(list) { p in PatientRow(patient: p, last: last[p.id]).tag(p.id) }
                    }
                }
                .listStyle(.plain)
            }
            .frame(width: 340)
            .background(Color.osSurface)

            Divider()

            Group {
                if let id = app.selectedPatientID, let p = patients.first(where: { $0.id == id }) {
                    PatientDetailView(patient: p).id(p.id)
                } else {
                    VStack {
                        EmptyState(icon: "person", title: "Seleziona un paziente",
                                   text: "Scegli un paziente dall'elenco oppure creane uno nuovo.")
                        Button { app.requestNewPatient() } label: { Label("Nuovo paziente", systemImage: "plus") }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: app.searchFocusTick) { _, _ in searchFocused = true }
    }

    private func lastDates() -> [String: Date] {
        var out: [String: Date] = [:]
        for s in sessions {
            guard let pid = s.patient?.id else { continue }
            if let d = out[pid], d >= s.date { continue }
            out[pid] = s.date
        }
        return out
    }

    private func filtered(_ last: [String: Date]) -> [Patient] {
        let q = app.query.trimmed.lowercased()
        var list = patients
        if !q.isEmpty {
            let words = q.split(separator: " ").map { String($0) }
            list = list.filter { p in
                let hay = "\(p.nome) \(p.cognome) \(p.telefono) \(p.cf) \(p.email)".lowercased()
                return words.allSatisfy { hay.contains($0) }
            }
        }
        if app.sortRecent {
            list.sort { (last[$0.id] ?? $0.createdAt) > (last[$1.id] ?? $1.createdAt) }
        } else {
            list.sort { $0.fullName.localizedCaseInsensitiveCompare($1.fullName) == .orderedAscending }
        }
        return list
    }

    private func groups(_ list: [Patient]) -> [LetterGroup] {
        var out: [LetterGroup] = []
        for p in list {
            let l = String((p.cognome.first ?? p.nome.first ?? "#")).uppercased()
            if out.last?.letter == l {
                out[out.count - 1] = LetterGroup(letter: l, items: out[out.count - 1].items + [p])
            } else {
                out.append(LetterGroup(letter: l, items: [p]))
            }
        }
        return out
    }
}

struct PatientRow: View {
    let patient: Patient
    let last: Date?
    var body: some View {
        let age = patient.age
        let sub = [age.map { "\($0) anni" }, last.map { "ultima \(Fmt.d($0))" } ?? "nessuna seduta"]
            .compactMap { $0 }.joined(separator: " · ")
        HStack(spacing: 12) {
            Text(patient.initials)
                .font(.subheadline.bold()).foregroundStyle(Color.osAccent)
                .frame(width: 38, height: 38)
                .background(Color.osAccentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(patient.fullName).font(.body.weight(.semibold)).lineLimit(1)
                Text(sub).font(.footnote).foregroundStyle(Color.osMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
            if !patient.unpaid.isEmpty { Chip("€", .warn) }
            if !patient.redFlagsTrimmed.isEmpty {
                Circle().fill(Color.osDanger).frame(width: 9, height: 9)
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - Scheda del paziente

struct PatientDetailView: View {
    @Bindable var patient: Patient
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var confirmDelete = false
    @State private var share: ShareItem?
    @State private var noStudioAlert = false
    @State private var incompleteAlert = false
    @State private var missingText = ""
    @State private var showConsentData = false

    var body: some View {
        @Bindable var app = app
        VStack(alignment: .leading, spacing: 0) {
            header
            if !patient.redFlagsTrimmed.isEmpty {
                AlertBox(kind: .danger, text: "Controindicazioni / red flags: \(patient.redFlagsTrimmed)")
                    .padding(.horizontal, 24).padding(.bottom, 10)
            }
            Picker("Scheda", selection: $app.detailTab) {
                ForEach(DetailTab.allCases) { t in Text(tabLabel(t)).tag(t) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch app.detailTab {
                    case .sedute: SessionsTab(patient: patient)
                    case .anagrafica: AnagraficaTab(patient: patient) { confirmDelete = true }
                    case .anamnesi: AnamnesiTab(patient: patient)
                    case .consenso: ConsentTab(patient: patient) { startConsent() }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 30)
            }
        }
        .background(Color.osBg)
        .alert("Elimina paziente", isPresented: $confirmDelete) {
            Button("Elimina definitivamente", role: .destructive) { deletePatient() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
        .alert("Mancano i dati dello studio", isPresented: $noStudioAlert) {
            Button("Vai alle Impostazioni") { app.section = .settings }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Per il consenso servono almeno il tuo nome e il titolo. Li inserisci ora nelle Impostazioni?")
        }
        .alert("Dati dello studio incompleti", isPresented: $incompleteAlert) {
            Button("Continua comunque") { proceedConsent() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Nel testo resteranno degli spazi vuoti perché mancano: \(missingText). Puoi completarli in Impostazioni → Studio.")
        }
        .sheet(isPresented: $showConsentData, onDismiss: {
            if let c = app.pendingCover { app.pendingCover = nil; app.cover = c }
        }) {
            ConsentPatientDataSheet(patient: patient) { app.pendingCover = .consent(patientID: patient.id) }
        }
        .sheet(item: $share) { item in ShareSheet(items: item.urls) }
    }

    private func tabLabel(_ t: DetailTab) -> String {
        switch t {
        case .sedute: let n = patient.allSessions.count; return n > 0 ? "Sedute (\(n))" : "Sedute"
        case .consenso: let n = patient.consents.count; return n > 0 ? "Consenso (\(n))" : "Consenso"
        default: return t.rawValue
        }
    }

    private var header: some View {
        let due = patient.unpaid
        let cons = patient.sortedConsents.first
        return HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(patient.displayName).font(.largeTitle.bold())
                HStack(spacing: 12) {
                    if let a = patient.age {
                        Text("\(a) anni\(patient.dataNascita.map { " · \(Fmt.d($0))" } ?? "")")
                    }
                    if !patient.telefono.isEmpty {
                        if let url = URL(string: "tel:\(patient.telefono.filter { !$0.isWhitespace })") {
                            Link(patient.telefono, destination: url)
                        } else {
                            Text(patient.telefono)
                        }
                    }
                    if !patient.professione.isEmpty { Text(patient.professione) }
                    if let cons {
                        Chip("Consenso \(Fmt.d(cons.date))", .ok, icon: "checkmark")
                    } else {
                        Button { startConsent() } label: { Chip("Consenso da firmare", .warn) }.buttonStyle(.plain)
                    }
                    if !due.isEmpty {
                        Chip("Da saldare \(Fmt.eur(due.reduce(0) { $0 + ($1.fee ?? 0) }))", .warn)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Color.osMuted)
            }
            Spacer()
            HStack(spacing: 10) {
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                    .buttonStyle(.bordered)
                    .help("Elimina paziente")
                Button { exportPDF() } label: { Label("PDF", systemImage: "doc.text") }
                    .buttonStyle(.bordered)
                Button { app.startNewSession(patientID: patient.id, context: context) } label: {
                    Label("Nuova seduta", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    private var deleteMessage: String {
        let n = patient.allSessions.count
        var msg = "Eliminare \(patient.displayName) con \(nSed(n)), cicli, consensi e pagamenti? L'operazione non si può annullare."
        if app.settings.archiveLoaded {
            msg += "\n\nVerrà tolto anche dall'archivio sull'SSD alla prossima archiviazione."
        } else if !app.settings.archiveName.isEmpty {
            msg += "\n\nL'archivio sull'SSD non è aperto: se il paziente è anche lì, apri prima l'archivio, altrimenti ricomparirà alla prossima apertura."
        }
        msg += "\n\nI PDF dei consensi già salvati sull'SSD non vengono toccati."
        return msg
    }

    private func deletePatient() {
        let p = patient
        app.selectedPatientID = nil
        after(0.3) {
            context.delete(p)
            try? context.save()
            app.toast("Paziente eliminato")
        }
    }

    private func exportPDF() {
        try? context.save()
        let data = PDFBuilder.patientPDF(patient, settings: app.settings)
        if let url = TempFiles.write(data, name: "Cartella \(patient.fullName) \(Fmt.day.string(from: Date())).pdf") {
            share = ShareItem(urls: [url])
        }
    }

    // Consenso: controlli prima di aprire la schermata di firma
    private func startConsent() {
        let st = app.settings
        if st.studioNome.trimmed.isEmpty { noStudioAlert = true; return }
        let missing = [(st.studioAlbo, "iscrizione all'albo"), (st.studioIndirizzo, "indirizzo dello studio"),
                       (st.studioTelefono, "telefono"), (st.studioEmail, "email")]
            .filter { $0.0.trimmed.isEmpty }.map { $0.1 }
        if !missing.isEmpty {
            missingText = missing.joined(separator: ", ")
            incompleteAlert = true
            return
        }
        proceedConsent()
    }

    private func proceedConsent() {
        if patient.dataNascita == nil || patient.luogoNascita.trimmed.isEmpty || !CF.isValid(patient.cf) {
            after(0.3) { showConsentData = true }
        } else {
            app.cover = .consent(patientID: patient.id)
        }
    }
}

/// Dati del paziente necessari per il consenso (salvati anche in anagrafica).
struct ConsentPatientDataSheet: View {
    @Bindable var patient: Patient
    let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var nascita: Date
    @State private var luogo: String
    @State private var cf: String
    @State private var error = ""

    init(patient: Patient, onDone: @escaping () -> Void) {
        self.patient = patient
        self.onDone = onDone
        _nascita = State(initialValue: patient.dataNascita ?? Fmt.noon(Calendar.current.date(byAdding: .year, value: -40, to: Date()) ?? Date()))
        _luogo = State(initialValue: patient.luogoNascita)
        _cf = State(initialValue: patient.cf)
    }

    var body: some View {
        NavigationStack {
            Form {
                Text("Il consenso e l'informativa riportano data e luogo di nascita e codice fiscale del paziente. Completa i dati mancanti: verranno salvati anche nell'anagrafica.")
                    .font(.footnote).foregroundStyle(Color.osMuted)
                DatePicker("Data di nascita *", selection: $nascita, displayedComponents: .date)
                TextField("Luogo di nascita * – Comune (provincia) o Stato estero", text: $luogo)
                TextField("Codice fiscale *", text: $cf)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                if !error.isEmpty { Text(error).foregroundStyle(Color.osDanger) }
            }
            .navigationTitle("Dati del paziente per il consenso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continua") {
                        guard !luogo.trimmed.isEmpty else { error = "Compila: Luogo di nascita"; return }
                        guard CF.isValid(cf) else { error = "Codice fiscale non valido: controlla le 16 lettere e cifre."; return }
                        patient.dataNascita = Fmt.noon(nascita)
                        patient.luogoNascita = luogo.trimmed
                        patient.cf = CF.norm(cf)
                        patient.updatedAt = Date()
                        onDone()
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }
}

// MARK: - Scheda Sedute

struct SessionsTab: View {
    let patient: Patient
    @Environment(AppState.self) private var app

    var body: some View {
        let cycles = patient.sortedCycles
        if cycles.isEmpty {
            EmptyState(icon: "pencil.line", title: "Nessuna seduta",
                       text: "Premi **Nuova seduta**: ti chiederò il motivo della consulenza e aprirò la scheda.")
                .frame(maxWidth: .infinity)
        } else {
            VASChart(sessions: patient.allSessions)
            ForEach(cycles) { c in CycleCard(cycle: c) }
            Button {
                app.sheet = .cycleForm(patientID: patient.id, cycleID: nil, thenSession: false)
            } label: {
                Label("Nuovo ciclo di trattamento", systemImage: "plus")
            }
            .buttonStyle(.borderless)
        }
    }
}

struct VASChart: View {
    let sessions: [TreatmentSession] // dalla più recente

    var body: some View {
        let pts = Array(sessions.filter { $0.vas != nil }.reversed())
        if pts.count >= 2 {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Andamento VAS").font(.headline)
                    Spacer()
                    Text("\(pts.count) rilevazioni").font(.footnote).foregroundStyle(Color.osMuted)
                }
                Chart {
                    ForEach(pts.indices, id: \.self) { i in
                        LineMark(x: .value("Seduta", i), y: .value("VAS", pts[i].vas ?? 0))
                            .foregroundStyle(Color.osAccent)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                        PointMark(x: .value("Seduta", i), y: .value("VAS", pts[i].vas ?? 0))
                            .foregroundStyle(vasColor(pts[i].vas))
                            .symbolSize(70)
                    }
                }
                .chartYScale(domain: 0...10)
                .chartXScale(domain: 0...max(1, pts.count - 1))
                .chartYAxis { AxisMarks(values: [0, 5, 10]) }
                .chartXAxis {
                    AxisMarks(values: Array(pts.indices)) { value in
                        AxisValueLabel { Text(xLabel(value.as(Int.self), pts)) }
                    }
                }
                .frame(height: 150)
            }
            .card()
        }
    }

    private func xLabel(_ i: Int?, _ pts: [TreatmentSession]) -> String {
        guard let i, i < pts.count else { return "" }
        let every = Int(ceil(Double(pts.count) / 8))
        return (i % every == 0 || i == pts.count - 1) ? Fmt.dm.string(from: pts[i].date) : ""
    }
}

struct CycleCard: View {
    let cycle: TreatmentCycle
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var confirmDelete = false

    var body: some View {
        let ss = cycle.sortedSessions
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(headerLine(ss)).font(.caption.weight(.semibold)).foregroundStyle(Color.osMuted)
                    Text(cycle.motivo.isEmpty ? "Motivo non indicato" : cycle.motivo).font(.headline)
                    if !cycle.sintomi.isEmpty {
                        Text(cycle.sintomi).font(.subheadline).foregroundStyle(Color.osMuted)
                    }
                }
                Spacer()
                Button("Modifica") {
                    if let pid = cycle.patient?.id {
                        app.sheet = .cycleForm(patientID: pid, cycleID: cycle.id, thenSession: false)
                    }
                }
                .buttonStyle(.bordered).controlSize(.small)
                Button(role: .destructive) { confirmDelete = true } label: { Label("Elimina", systemImage: "trash") }
                    .buttonStyle(.bordered).controlSize(.small)
            }
            .padding(16)
            Divider()
            if ss.isEmpty {
                Text("Nessuna seduta in questo ciclo.").font(.subheadline).foregroundStyle(Color.osMuted).padding(16)
            } else {
                ForEach(ss) { s in
                    Button { app.cover = .session(id: s.id, isNew: false) } label: { SessionRow(session: s) }
                        .buttonStyle(.plain)
                    if s.id != ss.last?.id { Divider().padding(.leading, 12) }
                }
            }
        }
        .background(Color.osSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.osBorder, lineWidth: 1))
        .alert("Elimina ciclo", isPresented: $confirmDelete) {
            Button("Elimina", role: .destructive) {
                context.delete(cycle)
                try? context.save()
                app.toast("Ciclo eliminato")
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Eliminare il ciclo «\(cycle.motivo)» del \(Fmt.d(cycle.start))\(ss.isEmpty ? "" : " insieme a \(nSed(ss.count)) (note, VAS, mappe e pagamenti)")? L'operazione non si può annullare.")
        }
    }

    private func headerLine(_ ss: [TreatmentSession]) -> String {
        var parts = ["Ciclo dal \(Fmt.d(cycle.start))", nSed(ss.count)]
        if let f = ss.first { parts.append("ultima \(Fmt.d(f.date))") }
        let trend = ss.compactMap { $0.vas }.reversed().map { String($0) }
        if trend.count > 1 { parts.append("VAS " + trend.joined(separator: " → ")) }
        return parts.joined(separator: " · ")
    }
}

struct SessionRow: View {
    let session: TreatmentSession
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.d(session.date)).font(.subheadline.bold())
                Text("\(Fmt.weekday.string(from: session.date)) · n° \(session.number)")
                    .font(.caption).foregroundStyle(Color.osMuted)
            }
            .frame(width: 100, alignment: .leading)
            VASBadge(value: session.vas)
            Group {
                if session.text.isEmpty {
                    Text("Nessuna nota").italic().foregroundStyle(Color.osFaint)
                } else {
                    Text(session.text).foregroundStyle(Color.osText)
                }
            }
            .font(.subheadline)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            if session.drawingData != nil {
                BodyMapThumb(data: session.drawingData, width: 64)
            }
            PayChips(session: session)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
    }
}

struct PayChips: View {
    let session: TreatmentSession
    var body: some View {
        HStack(spacing: 6) {
            if session.free {
                Chip("Gratuita · caso clinico", .accent)
            } else if (session.fee ?? 0) > 0 {
                if session.paid {
                    Chip(Fmt.eur(session.fee), .ok)
                } else {
                    Chip("\(Fmt.eur(session.fee)) da saldare", .warn)
                }
                if !session.invoiced { Chip("da fatturare", .warn) }
            }
        }
    }
}

// MARK: - Scheda Anagrafica

struct AnagraficaTab: View {
    @Bindable var patient: Patient
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    field("Nome", \.nome)
                    field("Cognome", \.cognome)
                    LabeledField("Data di nascita") { OptionalDateField(date: patient.bind(\.dataNascita)) }
                }
                GridRow {
                    field("Luogo di nascita", \.luogoNascita)
                    LabeledField("Sesso") {
                        Picker("Sesso", selection: patient.bind(\.sesso)) {
                            Text("—").tag("")
                            Text("F").tag("F")
                            Text("M").tag("M")
                            Text("Altro").tag("Altro")
                        }
                        .pickerStyle(.segmented)
                    }
                    LabeledField("Codice fiscale") {
                        TextField("", text: Binding(get: { patient.cf },
                                                    set: { patient.cf = $0.uppercased(); patient.updatedAt = Date() }))
                            .textFieldStyle(.plain)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .inputBox(danger: !patient.cf.isEmpty && !CF.isValid(patient.cf))
                    }
                }
                GridRow {
                    field("Telefono", \.telefono, keyboard: .phonePad)
                    field("Email", \.email, keyboard: .emailAddress, caps: .never)
                    field("Professione", \.professione)
                }
                GridRow {
                    field("Indirizzo", \.indirizzo).gridCellColumns(2)
                    field("Medico curante", \.medico)
                }
                GridRow {
                    field("Inviato da", \.inviatoDa)
                    Color.clear.gridCellColumns(2)
                }
                GridRow {
                    LabeledField("Note") { NoteEditor(text: patient.bind(\.note), minHeight: 90) }
                        .gridCellColumns(3)
                }
            }
            .card()
            HStack {
                Text("Le modifiche si salvano da sole. Creato il \(Fmt.d(patient.createdAt)).")
                    .font(.footnote).foregroundStyle(Color.osFaint)
                Spacer()
                Button(role: .destructive, action: onDelete) { Label("Elimina paziente", systemImage: "trash") }
                    .buttonStyle(.bordered).controlSize(.small)
            }
        }
    }

    private func field(_ label: String, _ kp: ReferenceWritableKeyPath<Patient, String>,
                       keyboard: UIKeyboardType = .default, caps: TextInputAutocapitalization = .words) -> some View {
        LabeledField(label) {
            InputField(placeholder: "", text: patient.bind(kp), keyboard: keyboard, caps: caps)
        }
    }
}

// MARK: - Scheda Anamnesi

struct AnamnesiTab: View {
    @Bindable var patient: Patient
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(AnamnesiSpec.items, id: \.label) { item in
                LabeledField(item.label) {
                    NoteEditor(text: patient.bind(item.key), placeholder: item.placeholder,
                               minHeight: 80, danger: item.key == \Patient.anRedFlags)
                }
            }
        }
        .card()
        Text("Le modifiche si salvano da sole.").font(.footnote).foregroundStyle(Color.osFaint)
    }
}

// MARK: - Scheda Consenso

struct ConsentTab: View {
    let patient: Patient
    let onCollect: () -> Void
    @Environment(\.modelContext) private var context
    @State private var toDelete: ConsentRecord?

    var body: some View {
        HStack(alignment: .top) {
            Text("Il paziente legge consenso e informativa e firma con Apple Pencil: i due PDF si salvano sull'SSD con il suo nome. Qui resta solo la data e le scelte facoltative.")
                .foregroundStyle(Color.osMuted)
            Spacer()
            Button(action: onCollect) { Label("Raccogli consenso", systemImage: "signature") }
                .buttonStyle(.borderedProminent)
        }
        let list = patient.sortedConsents
        if list.isEmpty {
            AlertBox(kind: .warn, text: "Nessun consenso firmato per questo paziente.")
        } else {
            VStack(spacing: 0) {
                ForEach(list) { c in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Fmt.d(c.date)).font(.subheadline.bold())
                            Text(Fmt.hm.string(from: c.date)).font(.caption).foregroundStyle(Color.osFaint)
                        }
                        .frame(width: 100, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.signer).font(.subheadline)
                            if c.role != "paziente" {
                                Text("(\(c.role))").font(.caption).foregroundStyle(Color.osFaint)
                            }
                        }
                        .frame(width: 180, alignment: .leading)
                        FlowChips(items: zip(c.optLabels, c.optValues).map { ("\(shortOpt($0.0)): \($0.1 ? "sì" : "no")", $0.1) })
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Chip("PDF su SSD")
                        Button(role: .destructive) { toDelete = c } label: { Image(systemName: "trash") }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                    .padding(.vertical, 10)
                    Divider()
                }
            }
            .card(14)
            .alert("Elimina consenso", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
                Button("Elimina", role: .destructive) {
                    if let c = toDelete { context.delete(c); try? context.save() }
                    toDelete = nil
                }
                Button("Annulla", role: .cancel) { toDelete = nil }
            } message: {
                Text("Eliminare la registrazione del consenso firmato il \(Fmt.d(toDelete?.date))? I PDF sull'SSD non vengono toccati.")
            }
        }
    }
}

/// Chip disposte su più righe.
struct FlowChips: View {
    let items: [(String, Bool)]
    var body: some View {
        if items.isEmpty {
            Text("—").foregroundStyle(Color.osFaint)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(items.indices, id: \.self) { i in
                    Chip(items[i].0, items[i].1 ? .ok : .danger)
                }
            }
        }
    }
}
