// OsteoStudio – consenso informato e informativa privacy con firma su Apple Pencil.
// Alla firma vengono creati due PDF ("Cognome Nome - Consenso informato - data" e
// "Cognome Nome - Informativa privacy - data") da salvare sull'SSD. Nell'app resta solo il promemoria.

import SwiftUI
import SwiftData

// MARK: - Testo del consenso

enum ConsentDoc {
    struct Block: Identifiable {
        enum Kind { case h, h2, li, p }
        let id: Int
        let kind: Kind
        let text: String
    }

    static func blocks(_ text: String) -> [Block] {
        var out: [Block] = []
        for raw in text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            let l = raw.trimmed
            guard !l.isEmpty else { continue }
            let kind: Block.Kind
            let t: String
            if l.hasPrefix("## ") { kind = .h2; t = String(l.dropFirst(3)).trimmed }
            else if l.hasPrefix("# ") { kind = .h; t = String(l.dropFirst(2)).trimmed }
            else if l.hasPrefix("- ") || l.hasPrefix("• ") || l.hasPrefix("* ") { kind = .li; t = String(l.dropFirst(2)).trimmed }
            else { kind = .p; t = l }
            out.append(Block(id: out.count, kind: kind, text: t))
        }
        return out
    }

    static func options(_ text: String) -> [String] {
        text.components(separatedBy: "\n").map { $0.trimmed }.filter { !$0.isEmpty }
    }

    /// Sostituisce i segnaposto {{nome}}; quelli vuoti diventano "________".
    static func fill(_ text: String, _ vars: [String: String]) -> String {
        guard let re = try? NSRegularExpression(pattern: "\\{\\{\\s*(\\w+)\\s*\\}\\}") else { return text }
        let ns = text as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let v = vars[ns.substring(with: m.range(at: 1))] ?? ""
            out += v.isEmpty ? "________" : v
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }

    /// "Mario Rossi, nato/a a Milano il 12/05/1980, C.F. RSSMRA80E12F205X"
    static func identity(_ p: Patient) -> String {
        var bits = [p.displayName]
        if !p.luogoNascita.isEmpty || p.dataNascita != nil {
            bits.append("nato/a\(p.luogoNascita.isEmpty ? "" : " a \(p.luogoNascita)")\(p.dataNascita.map { " il \(Fmt.d($0))" } ?? "")")
        }
        if !p.cf.isEmpty { bits.append("C.F. \(CF.norm(p.cf))") }
        return bits.joined(separator: ", ")
    }

    /// Riga del paziente nell'intestazione del documento.
    static func patientLine(_ p: Patient) -> String {
        var bits = [p.displayName]
        if let d = p.dataNascita { bits.append("nato/a\(p.luogoNascita.isEmpty ? "" : " a \(p.luogoNascita)") il \(Fmt.d(d))") }
        if !p.cf.isEmpty { bits.append("C.F. \(CF.norm(p.cf))") }
        if !p.telefono.isEmpty { bits.append("tel. \(p.telefono)") }
        if !p.medico.isEmpty { bits.append("medico curante \(p.medico)") }
        return bits.joined(separator: " · ")
    }

    static func vars(_ p: Patient, signer: String, role: String, signerCf: String, st: StudioSettings) -> [String: String] {
        let ident = identity(p)
        let dichiarante: String
        if role == "paziente" || role.isEmpty {
            dichiarante = "\(ident),"
        } else {
            let cf = signerCf.isEmpty ? "" : ", C.F. \(CF.norm(signerCf))"
            dichiarante = "\(signer)\(cf), in qualità di \(role) di \(ident),"
        }
        return [
            "paziente": p.displayName, "paziente_dati": ident, "dichiarante": dichiarante,
            "professionista": st.studioNome, "titolo": st.studioTitolo, "data": Fmt.d(Date()),
            "albo": st.studioAlbo, "piva": st.studioPiva, "indirizzo_studio": st.studioIndirizzo,
            "telefono_studio": st.studioTelefono, "email_studio": st.studioEmail,
        ]
    }
}

struct ConsentTextView: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(ConsentDoc.blocks(text)) { b in
                switch b.kind {
                case .h:
                    Text(b.text).font(.title3.bold()).padding(.top, 8)
                case .h2:
                    Text(b.text).font(.headline).foregroundStyle(Color.osAccent).padding(.top, 6)
                case .li:
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•")
                        Text(b.text).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, 12)
                case .p:
                    Text(b.text).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Schermata di firma

struct ConsentView: View {
    let patient: Patient

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var role = "paziente"
    @State private var signer = ""
    @State private var signerCf = ""
    @State private var labels: [String] = []
    @State private var choices: [Bool?] = []
    @State private var sig: Data?
    @State private var pro: Data?
    @State private var signing: Slot?
    @State private var export: ShareItem?
    @State private var pending: ConsentRecordDraft?
    @State private var notSaved = false
    @State private var ready = false

    enum Slot: String, Identifiable { case patient, pro; var id: String { rawValue } }

    struct ConsentRecordDraft {
        let date: Date
        let signer: String
        let signerCf: String
        let role: String
        let labels: [String]
        let values: [Bool]
        let files: [String]
        let urls: [URL]
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            ScrollView {
                if ready { document.padding(24) }
            }
        }
        .background(Color.osBg)
        .overlay(alignment: .bottom) { ToastView() }
        .onAppear(perform: setup)
        .onChange(of: role) { _, r in
            if r == "paziente" {
                signer = patient.displayName
                signerCf = ""
            } else if signer == patient.displayName {
                signer = ""
            }
        }
        .fullScreenCover(item: $signing) { slot in
            SignaturePadView(
                title: slot == .patient ? "Firma di \(signer)" : "Firma del professionista – \(app.settings.studioNome)",
                subtitle: "Consenso informato e informativa privacy"
            ) { data in
                if let data {
                    if slot == .patient { sig = data } else { pro = data }
                }
                signing = nil
            }
        }
        .sheet(item: $export) { item in
            DocumentExporter(urls: item.urls) { saved in
                export = nil
                if saved { finishSaved() } else { after(0.5) { notSaved = true } }
            }
        }
        .alert("PDF non salvati", isPresented: $notSaved) {
            Button("Riprova") {
                if let p = pending { after(0.35) { export = ShareItem(urls: p.urls) } }
            }
            Button("Esci senza salvare", role: .destructive) {
                pending = nil
                TempFiles.clear()
                dismiss()
            }
        } message: {
            Text("I documenti firmati non sono stati salvati sull'SSD. Se esci ora andranno persi e il consenso andrà firmato di nuovo.")
        }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: { Label("Annulla", systemImage: "chevron.left") }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)
            VStack(alignment: .leading, spacing: 2) {
                Text("Consenso e privacy · \(patient.displayName)").font(.headline)
                Text("Fai leggere i testi al paziente, scegliere i consensi facoltativi e firmare in fondo")
                    .font(.subheadline).foregroundStyle(Color.osMuted)
            }
            Spacer()
            Button { signAndSave() } label: { Label("Firma e salva", systemImage: "checkmark") }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(Color.osSurface)
    }

    private var document: some View {
        let st = app.settings
        let v = ConsentDoc.vars(patient, signer: signer, role: role, signerCf: signerCf, st: st)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(st.studioNome).font(.title3.bold())
                Text("\(st.studioTitolo)\(st.studioPiva.isEmpty ? "" : " · P.IVA \(st.studioPiva)")")
                    .foregroundStyle(Color.osMuted)
            }
            Text("Paziente: \(ConsentDoc.patientLine(patient))")

            Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    LabeledField("Chi firma") {
                        Picker("Chi firma", selection: $role) {
                            Text("Paziente").tag("paziente")
                            Text("Genitore").tag("genitore")
                            Text("Tutore").tag("tutore")
                        }
                        .pickerStyle(.segmented)
                    }
                    LabeledField("Nome e cognome di chi firma") {
                        InputField(placeholder: "", text: $signer, caps: .words)
                            .disabled(role == "paziente")
                    }
                }
                if role != "paziente" {
                    GridRow {
                        LabeledField("Codice fiscale di chi firma") {
                            InputField(placeholder: "", text: $signerCf, caps: .characters)
                                .autocorrectionDisabled()
                        }
                        .gridCellColumns(2)
                    }
                }
            }

            ConsentTextView(text: ConsentDoc.fill(app.docText(.consent), v))
            Divider().padding(.vertical, 10)
            ConsentTextView(text: ConsentDoc.fill(app.docText(.privacy), v))

            if !labels.isEmpty {
                Text("Consensi facoltativi").font(.headline).padding(.top, 8)
                ForEach(labels.indices, id: \.self) { i in
                    HStack(alignment: .center, spacing: 14) {
                        Text(labels[i]).frame(maxWidth: .infinity, alignment: .leading)
                        choiceButton(i, true, "Acconsento")
                        choiceButton(i, false, "Non acconsento")
                    }
                    .padding(12)
                    .background(Color.osSurface2, in: RoundedRectangle(cornerRadius: 12))
                }
            }

            Text("Data: **\(Fmt.d(Date()))**").padding(.top, 10)
            Text("La firma vale per il consenso informato al trattamento e per la presa visione dell'informativa privacy, con le scelte indicate sopra.")
                .font(.footnote).foregroundStyle(Color.osMuted)

            HStack(alignment: .top, spacing: 24) {
                SignatureSlot(title: "Firma di \(signer.isEmpty ? "chi firma" : signer)", image: sig) {
                    if signer.trimmed.isEmpty { app.toast("Prima indica il nome di chi firma"); return }
                    signing = .patient
                }
                SignatureSlot(title: "Firma del professionista", image: pro) { signing = .pro }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: 860, alignment: .leading)
        .card(28)
        .frame(maxWidth: .infinity)
    }

    private func choiceButton(_ i: Int, _ value: Bool, _ title: String) -> some View {
        let on = choices.indices.contains(i) && choices[i] == value
        return Button { choices[i] = value } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundStyle(on ? Color.white : Color.osText)
                .background(on ? (value ? Color.osOk : Color.osDanger) : Color.osSurface3, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func setup() {
        guard !ready else { return }
        let minor = (patient.age ?? 99) < 18
        role = minor ? "genitore" : "paziente"
        signer = minor ? "" : patient.displayName
        labels = ConsentDoc.options(app.docText(.options))
        choices = labels.map { _ in nil }
        pro = app.proSignature
        ready = true
    }

    private func signAndSave() {
        let name = signer.trimmed
        if name.isEmpty { app.toast("Indica il nome di chi firma"); return }
        if role != "paziente" && !CF.isValid(signerCf) { app.toast("Indica un codice fiscale valido per chi firma", seconds: 3); return }
        if choices.contains(where: { $0 == nil }) {
            app.toast("Indica Acconsento o Non acconsento per ogni consenso facoltativo", seconds: 3)
            return
        }
        guard sig != nil else { app.toast("Manca la firma del paziente"); return }

        let st = app.settings
        let now = Date()
        let cf = role == "paziente" ? "" : CF.norm(signerCf)
        let v = ConsentDoc.vars(patient, signer: name, role: role, signerCf: cf, st: st)
        let values = choices.map { $0 ?? false }
        let data = PDFBuilder.ConsentData(
            header: .init(nome: st.studioNome, titolo: st.studioTitolo, piva: st.studioPiva),
            patientText: ConsentDoc.patientLine(patient),
            signer: name, role: role, signerCf: cf, date: now,
            text: ConsentDoc.fill(app.docText(.consent), v),
            privacy: ConsentDoc.fill(app.docText(.privacy), v),
            opts: Array(zip(labels, values)),
            sig: sig, pro: pro
        )
        // "Cognome Nome - Consenso informato - data.pdf": nella cartella i file si ordinano per paziente
        let who = TempFiles.safeName(patient.fullName)
        let day = Fmt.day.string(from: now)
        let names = ["\(who) - Consenso informato - \(day).pdf", "\(who) - Informativa privacy - \(day).pdf"]
        guard let u1 = TempFiles.write(PDFBuilder.consentPDF(data, part: .consent, useLogo: st.useLogo), name: names[0]),
              let u2 = TempFiles.write(PDFBuilder.consentPDF(data, part: .privacy, useLogo: st.useLogo), name: names[1]) else {
            app.toast("Impossibile creare i PDF")
            return
        }
        pending = ConsentRecordDraft(date: now, signer: name, signerCf: cf, role: role,
                                     labels: labels, values: values, files: names, urls: [u1, u2])
        export = ShareItem(urls: [u1, u2])
    }

    private func finishSaved() {
        guard let p = pending else { return }
        let c = ConsentRecord()
        c.date = p.date
        c.signer = p.signer
        c.signerCf = p.signerCf
        c.role = p.role
        c.optLabels = p.labels
        c.optValues = p.values
        c.files = p.files
        context.insert(c)
        c.patient = patient
        try? context.save()
        pending = nil
        TempFiles.clear()
        dismiss()
        app.toast("Consenso firmato e salvato sull'SSD")
    }
}
