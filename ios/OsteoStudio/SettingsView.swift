// OsteoStudio – impostazioni: studio, sedute, testi di consenso e privacy, sicurezza, archivio su SSD.

import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var patients: [Patient]
    @Query private var sessions: [TreatmentSession]
    @Query private var consents: [ConsentRecord]

    @State private var share: ShareItem?
    @State private var askOldPin = false
    @State private var oldPin = ""
    @State private var showChangePin = false
    @State private var wipe1 = false
    @State private var wipe2 = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Impostazioni").font(.largeTitle.bold())
                StudioCard()
                sessionsCard
                DocsCard { url in share = ShareItem(urls: [url]) }
                securityCard
                archiveCard
                keyboardCard
                dangerCard
                Text("\(AppInfo.name) \(AppInfo.version) · funziona offline · nessun dato lascia l'iPad")
                    .font(.footnote).foregroundStyle(Color.osFaint)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 900)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $share) { item in ShareSheet(items: item.urls) }
        .alert("Cambia PIN", isPresented: $askOldPin) {
            SecureField("PIN attuale", text: $oldPin).keyboardType(.numberPad)
            Button("Avanti") {
                if app.checkPin(oldPin) { after(0.35) { showChangePin = true } } else { app.toast("PIN errato") }
                oldPin = ""
            }
            Button("Annulla", role: .cancel) { oldPin = "" }
        }
        .fullScreenCover(isPresented: $showChangePin) {
            LockView(mode: .change) { showChangePin = false }
        }
        .alert("Cancella tutti i dati", isPresented: $wipe1) {
            Button("Continua", role: .destructive) { after(0.35) { wipe2 = true } }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Verranno eliminati tutti i pazienti, le sedute, i consensi e le impostazioni da questo iPad.")
        }
        .alert("Ultima conferma", isPresented: $wipe2) {
            Button("Elimina tutto", role: .destructive) { app.wipeEverything(context: context) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Hai un archivio aggiornato? Dopo questa operazione i dati non saranno più recuperabili da qui.")
        }
    }

    // MARK: Sedute

    private var sessionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sedute").font(.title3.bold())
            Text("Valori proposti a ogni nuova seduta.").foregroundStyle(Color.osMuted)
            HStack(alignment: .top, spacing: 16) {
                LabeledField("Importo predefinito €") {
                    InputField(placeholder: "Es. 60", text: app.binding(\.defaultFee), keyboard: .decimalPad)
                }
                .frame(width: 200)
                LabeledField("Metodo predefinito") {
                    Picker("Metodo", selection: app.binding(\.defaultMethod)) {
                        ForEach(PayMethod.allCases) { m in Text(m.label).tag(m.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
        .card()
    }

    // MARK: Sicurezza

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sicurezza").font(.title3.bold())
            Text("Il PIN impedisce l'accesso all'app; la vera protezione dei dati è il codice/Face ID dell'iPad, che deve essere sempre attivo.")
                .foregroundStyle(Color.osMuted)
            HStack {
                Button { askOldPin = true } label: { Label("Cambia PIN", systemImage: "lock") }
                    .buttonStyle(.bordered)
                Spacer()
                Text("Blocco automatico dopo").foregroundStyle(Color.osMuted)
                Picker("Blocco automatico", selection: app.binding(\.autoLockMin)) {
                    ForEach([2, 5, 10, 15], id: \.self) { v in Text("\(v) min").tag(v) }
                }
                .pickerStyle(.segmented)
                .frame(width: 280)
            }
        }
        .card()
    }

    // MARK: Archivio

    private var archiveCard: some View {
        let st = app.settings
        return VStack(alignment: .leading, spacing: 12) {
            Text("Archivio su SSD").font(.title3.bold())
            Text("I dati restano sull'iPad finché lavori. Con **Archivia su SSD** vengono uniti all'archivio sul disco esterno e poi **cancellati dall'iPad**. Quando ti serve lo storico di un paziente usa **Apri archivio**. Il salvataggio passa da Salva in File → SSD. L'archivio non ha password propria: la protezione è la cifratura dell'SSD, che va tenuta sempre attiva.")
                .foregroundStyle(Color.osMuted)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                GridRow {
                    Text("Sull'iPad ora").foregroundStyle(Color.osMuted)
                    Text("\(patients.count) pazienti · \(sessions.count) sedute · \(consents.count) consensi")
                }
                GridRow {
                    Text("Archivio").foregroundStyle(Color.osMuted)
                    HStack {
                        if st.archiveName.isEmpty {
                            Text("nessuno ancora")
                        } else {
                            Text(st.archiveName)
                            Chip(st.archiveLoaded ? "aperto" : "chiuso", st.archiveLoaded ? .ok : .neutral)
                        }
                    }
                }
                GridRow {
                    Text("Ultima archiviazione").foregroundStyle(Color.osMuted)
                    Text(st.lastBackup.map { "\(Fmt.d($0)) alle \(Fmt.hm.string(from: $0))" } ?? "mai")
                }
            }
            .font(.subheadline)
            HStack {
                Button { app.archiveAction = .backup } label: { Label("Archivia su SSD", systemImage: "externaldrive.badge.plus") }
                    .buttonStyle(.borderedProminent)
                Button { app.archiveAction = .open } label: { Label("Apri archivio", systemImage: "externaldrive") }
                    .buttonStyle(.bordered)
                Spacer()
                Text("Promemoria ogni").foregroundStyle(Color.osMuted)
                Picker("Promemoria", selection: app.binding(\.backupDays)) {
                    ForEach([1, 3, 7, 14], id: \.self) { v in Text("\(v) gg").tag(v) }
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
            }
        }
        .card()
    }

    // MARK: Tastiera e zona pericolosa

    private static let shortcuts: [(String, String)] = [
        ("⌘K", "Cerca paziente (Invio apre il primo)"),
        ("⌥N", "Nuovo paziente"),
        ("⌥S", "Nuova seduta per il paziente aperto"),
        ("⌘↩ / Esc", "Chiudi la seduta (salva in automatico)"),
        ("⌥1 ⌥2 ⌥3", "Pazienti, Pagamenti, Impostazioni"),
        ("⌥L", "Blocca l'app"),
    ]

    private var keyboardCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tastiera").font(.title3.bold())
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                ForEach(Self.shortcuts.indices, id: \.self) { i in
                    GridRow {
                        Text(Self.shortcuts[i].0).font(.subheadline.monospaced().weight(.semibold))
                        Text(Self.shortcuts[i].1).font(.subheadline).foregroundStyle(Color.osMuted)
                    }
                }
            }
        }
        .card()
    }

    private var dangerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Zona pericolosa").font(.title3.bold())
            HStack {
                Text("Elimina tutti i dati da questo iPad. Fai prima un'archiviazione.").foregroundStyle(Color.osMuted)
                Spacer()
                Button(role: .destructive) { wipe1 = true } label: { Label("Cancella tutti i dati", systemImage: "trash") }
                    .buttonStyle(.bordered)
            }
        }
        .card()
    }
}

// MARK: - Dati dello studio (sola lettura finché non si preme "Modifica")

struct StudioCard: View {
    @Environment(AppState.self) private var app
    @State private var editing = false
    @State private var draft = StudioSettings()
    @State private var signing = false
    @State private var removeSignature = false

    private struct F { let label: String; let kp: WritableKeyPath<StudioSettings, String>; let span: Int; let placeholder: String }
    private let rows: [[F]] = [
        [F(label: "Nome e cognome", kp: \.studioNome, span: 1, placeholder: ""),
         F(label: "Titolo", kp: \.studioTitolo, span: 1, placeholder: ""),
         F(label: "P.IVA", kp: \.studioPiva, span: 1, placeholder: "")],
        [F(label: "Iscrizione all'albo", kp: \.studioAlbo, span: 2, placeholder: "Es. Albo dei Fisioterapisti di Milano n. 1234"),
         F(label: "Telefono", kp: \.studioTelefono, span: 1, placeholder: "")],
        [F(label: "Indirizzo dello studio", kp: \.studioIndirizzo, span: 2, placeholder: "Via, CAP, città"),
         F(label: "Email", kp: \.studioEmail, span: 1, placeholder: "")],
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Studio").font(.title3.bold())
            Text("Nome, titolo e P.IVA compaiono nell'intestazione dei PDF; albo, indirizzo, telefono ed email nel testo del consenso e dell'informativa.")
                .foregroundStyle(Color.osMuted)
            if editing {
                AlertBox(kind: .warn, text: "Stai modificando i dati dello studio. Premi Salva per confermare oppure Annulla.")
            }
            Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 12) {
                ForEach(rows.indices, id: \.self) { r in
                    GridRow {
                        ForEach(rows[r].indices, id: \.self) { i in
                            let f = rows[r][i]
                            LabeledField(f.label) {
                                if editing {
                                    InputField(placeholder: f.placeholder, text: $draft[dynamicMember: f.kp],
                                               keyboard: f.kp == \StudioSettings.studioEmail ? .emailAddress : .default,
                                               caps: f.kp == \StudioSettings.studioEmail ? .never : .sentences)
                                } else {
                                    let v = app.settings[keyPath: f.kp]
                                    Text(v.isEmpty ? "—" : v)
                                        .foregroundStyle(v.isEmpty ? Color.osFaint : Color.osText)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 9)
                                }
                            }
                            .gridCellColumns(f.span)
                        }
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Firma del professionista").font(.headline)
                    Text("Aggiunta a ogni consenso.").font(.footnote).foregroundStyle(Color.osMuted)
                }
                Spacer()
                if let d = app.proSignature, let img = UIImage(data: d) {
                    Image(uiImage: img).resizable().scaledToFit().frame(height: 50)
                        .padding(4).background(Color.white, in: RoundedRectangle(cornerRadius: 8))
                } else {
                    Text("non impostata").font(.footnote).foregroundStyle(Color.osFaint)
                }
                if editing {
                    Button(app.proSignature == nil ? "Disegna firma" : "Rifai") { signing = true }
                        .buttonStyle(.bordered).controlSize(.small)
                    if app.proSignature != nil {
                        Button("Togli", role: .destructive) { removeSignature = true }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Logo nell'intestazione dei PDF").font(.headline)
                    Text(UIImage(named: "Logo") == nil
                         ? "Aggiungi al progetto un'immagine chiamata «Logo» per usarlo."
                         : "Se disattivato, l'intestazione riporta nome, titolo e P.IVA in testo.")
                        .font(.footnote).foregroundStyle(Color.osMuted)
                }
                Spacer()
                if editing {
                    Toggle("Usa il logo", isOn: $draft.useLogo).fixedSize()
                } else if app.settings.useLogo, let logo = UIImage(named: "Logo") {
                    Image(uiImage: logo).resizable().scaledToFit().frame(height: 34)
                        .padding(4).background(Color.white, in: RoundedRectangle(cornerRadius: 6))
                } else {
                    Text("disattivato").font(.footnote).foregroundStyle(Color.osFaint)
                }
            }

            HStack {
                Spacer()
                if editing {
                    Button("Annulla") { editing = false }.buttonStyle(.bordered)
                    Button { save() } label: { Label("Salva", systemImage: "checkmark") }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button { draft = app.settings; editing = true } label: { Label("Modifica dati", systemImage: "pencil") }
                        .buttonStyle(.bordered)
                }
            }
        }
        .card()
        .fullScreenCover(isPresented: $signing) {
            SignaturePadView(title: "Firma del professionista", subtitle: "Verrà applicata a ogni nuovo consenso") { data in
                if let data { app.setProSignature(data); app.toast("Firma salvata") }
                signing = false
            }
        }
        .alert("Togli la firma", isPresented: $removeSignature) {
            Button("Togli firma", role: .destructive) { app.setProSignature(nil) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Togliere la tua firma? Non verrà più aggiunta ai nuovi consensi.")
        }
    }

    private func save() {
        for row in rows {
            for f in row { app.settings[keyPath: f.kp] = draft[keyPath: f.kp].trimmed }
        }
        app.settings.useLogo = draft.useLogo
        app.saveSettings()
        editing = false
        app.toast("Dati dello studio salvati")
    }
}

// MARK: - Testi di consenso, privacy e consensi facoltativi

struct DocsCard: View {
    let onShare: (URL) -> Void
    @Environment(AppState.self) private var app
    @State private var kind: DocKind = .consent
    @State private var editing = false
    @State private var confirmReset = false

    private var textBinding: Binding<String> {
        Binding(get: { app.docText(kind) }, set: { v in
            let t = v.trimmed
            app.settings[keyPath: kind.keyPath] = (t.isEmpty || t == kind.defaultText.trimmed) ? nil : v
            app.saveSettings()
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Consenso e privacy").font(.title3.bold())
            Text("Testi adattati dai tuoi moduli: **falli verificare** da un consulente o dalla tua associazione. Righe che iniziano con `# ` = titolo, `## ` = sottotitolo, `- ` = elenco. Segnaposto: `{{dichiarante}}` `{{paziente}}` `{{professionista}}` `{{titolo}}` `{{albo}}` `{{piva}}` `{{indirizzo_studio}}` `{{telefono_studio}}` `{{email_studio}}` `{{data}}`. Consensi facoltativi: uno per riga. I documenti già firmati non cambiano.")
                .font(.subheadline).foregroundStyle(Color.osMuted)
            Picker("Testo", selection: $kind) {
                ForEach(DocKind.allCases) { k in Text(k.label).tag(k) }
            }
            .pickerStyle(.segmented)
            .onChange(of: kind) { _, _ in editing = false }

            Group {
                if editing {
                    TextEditor(text: textBinding)
                        .font(.system(.callout, design: .monospaced))
                        .scrollContentBackground(.hidden)
                } else {
                    ScrollView {
                        Text(app.docText(kind))
                            .font(.system(.callout, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(height: 360)
            .padding(8)
            .background(editing ? Color.osSurface2 : Color.osSurface3.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.osBorder, lineWidth: 1))

            HStack {
                Text(app.settings[keyPath: kind.keyPath] == nil ? "Testo predefinito" : "Testo personalizzato · salvato")
                    .font(.footnote).foregroundStyle(Color.osFaint)
                Spacer()
                Button("Anteprima PDF") { preview() }.buttonStyle(.bordered).controlSize(.small)
                if editing {
                    Button("Ripristina predefinito") { confirmReset = true }.buttonStyle(.bordered).controlSize(.small)
                    Button { editing = false; app.toast("Testo salvato") } label: { Label("Fatto", systemImage: "checkmark") }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                } else {
                    Button { editing = true } label: { Label("Modifica testo", systemImage: "pencil") }
                        .buttonStyle(.bordered).controlSize(.small)
                }
            }
        }
        .card()
        .alert("Ripristina testo", isPresented: $confirmReset) {
            Button("Ripristina") {
                app.settings[keyPath: kind.keyPath] = nil
                app.saveSettings()
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Il testo «\(kind.label)» tornerà quello predefinito. I documenti già firmati non cambiano.")
        }
    }

    /// Anteprima con un paziente di esempio (non salvato).
    private func preview() {
        let st = app.settings
        let demo = Patient(id: "anteprima")
        demo.nome = "Mario"
        demo.cognome = "Rossi"
        demo.dataNascita = Fmt.parseDay("1980-05-12")
        demo.luogoNascita = "Milano (MI)"
        demo.cf = "RSSMRA80E12F205L"
        let v = ConsentDoc.vars(demo, signer: "Mario Rossi", role: "paziente", signerCf: "", st: st)
        let labels = ConsentDoc.options(app.docText(.options))
        let data = PDFBuilder.ConsentData(
            header: .init(nome: st.studioNome.isEmpty ? "Nome dello studio" : st.studioNome, titolo: st.studioTitolo, piva: st.studioPiva),
            patientText: ConsentDoc.patientLine(demo) + " (esempio)",
            signer: "Mario Rossi", role: "paziente", signerCf: "", date: Date(),
            text: ConsentDoc.fill(app.docText(.consent), v),
            privacy: ConsentDoc.fill(app.docText(.privacy), v),
            opts: labels.enumerated().map { ($0.element, $0.offset != 1) },
            sig: nil, pro: app.proSignature
        )
        let pdf = PDFBuilder.consentPDF(data, part: .both, useLogo: st.useLogo)
        if let url = TempFiles.write(pdf, name: "Anteprima consenso.pdf") { onShare(url) }
    }
}
