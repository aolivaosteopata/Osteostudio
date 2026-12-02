// OsteoStudio – archivio sull'SSD (file JSON) e importazione dei dati della web app.
// Stesso formato della web app ("osteostudio-backup"): l'archivio creato dalla web app si apre qui
// e la mappa corporea vettoriale viene convertita in disegno PencilKit.

import SwiftUI
import SwiftData
import PencilKit
import CryptoKit
import UniformTypeIdentifiers

// MARK: - Formato del file

struct Lossy<T: Codable>: Codable {
    var value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    func encode(to encoder: Encoder) throws { try value?.encode(to: encoder) }
}

protocol ArchiveItem {
    var id: String? { get }
    var updatedAt: String? { get }
}

struct AnamnesiDTO: Codable {
    var remota, prossima, stileVita, interventi, traumi, terapie, redFlags: String?
}

struct PatientDTO: Codable, ArchiveItem {
    var id, createdAt, updatedAt: String?
    var nome, cognome, dataNascita, luogoNascita, sesso, cf, telefono, email: String?
    var indirizzo, professione, medico, inviatoDa, note: String?
    var anamnesi: AnamnesiDTO?
}

struct CycleDTO: Codable, ArchiveItem {
    var id, patientId, createdAt, updatedAt, motivo, sintomi, start: String?
}

/// Tratto della mappa della web app: t = 0/1/2 (colore) oppure "e" (gomma).
struct StrokeDTO: Codable {
    var t: Int?
    var b: String?
    var w: Double?
    var p: [Double]?
    enum CodingKeys: String, CodingKey { case t, b, w, p }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        t = try? c.decode(Int.self, forKey: .t)
        b = try? c.decodeIfPresent(String.self, forKey: .b)
        w = try? c.decodeIfPresent(Double.self, forKey: .w)
        p = try? c.decodeIfPresent([Double].self, forKey: .p)
    }
}

struct SessionDTO: Codable, ArchiveItem {
    var id, patientId, cycleId, createdAt, updatedAt, date, text, method: String?
    var vas: Int?
    var fee: Double?
    var paid, invoiced, free: Bool?
    var strokes: [StrokeDTO]?
    /// Mappa corporea dell'app nativa (PKDrawing in base64).
    var pk: String?
}

struct OptDTO: Codable {
    var label: String?
    var ok: Bool?
}

struct ConsentDTO: Codable, ArchiveItem {
    var id, patientId, date, createdAt, updatedAt, signer, signerCf, role, savedTo: String?
    var opts: [OptDTO]?
    var files: [String]?
}

struct ArchivePayload: Codable {
    var app: String?
    var version: String?
    var exportedAt: String?
    var settings: StudioSettings?
    var patients: [PatientDTO]?
    var cycles: [CycleDTO]?
    var sessions: [SessionDTO]?
    var consents: [ConsentDTO]?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try? c.decodeIfPresent(String.self, forKey: .app)
        version = try? c.decodeIfPresent(String.self, forKey: .version)
        exportedAt = try? c.decodeIfPresent(String.self, forKey: .exportedAt)
        settings = try? c.decodeIfPresent(StudioSettings.self, forKey: .settings)
        patients = (try? c.decodeIfPresent([Lossy<PatientDTO>].self, forKey: .patients))?.compactMap { $0.value }
        cycles = (try? c.decodeIfPresent([Lossy<CycleDTO>].self, forKey: .cycles))?.compactMap { $0.value }
        sessions = (try? c.decodeIfPresent([Lossy<SessionDTO>].self, forKey: .sessions))?.compactMap { $0.value }
        consents = (try? c.decodeIfPresent([Lossy<ConsentDTO>].self, forKey: .consents))?.compactMap { $0.value }
    }

    var summary: String {
        "\(patients?.count ?? 0) pazienti, \(sessions?.count ?? 0) sedute e \(consents?.count ?? 0) consensi"
    }
}

struct ArchiveEnvelope: Codable {
    var format: String
    var version: Int?
    var encrypted: Bool?
    var createdAt: String?
    var data: ArchivePayload?
    // Archivi cifrati delle prime versioni della web app
    var cipherText: String?
    var iter: Int?
    var salt: String?
    var iv: String?

    enum CodingKeys: String, CodingKey { case format, version, encrypted, createdAt, data, iter, salt, iv }

    init(payload: ArchivePayload) {
        format = "osteostudio-backup"
        version = 5
        encrypted = false
        createdAt = Fmt.isoString(Date())
        data = payload
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(String.self, forKey: .format)
        version = try? c.decodeIfPresent(Int.self, forKey: .version)
        encrypted = try? c.decodeIfPresent(Bool.self, forKey: .encrypted)
        createdAt = try? c.decodeIfPresent(String.self, forKey: .createdAt)
        iter = try? c.decodeIfPresent(Int.self, forKey: .iter)
        salt = try? c.decodeIfPresent(String.self, forKey: .salt)
        iv = try? c.decodeIfPresent(String.self, forKey: .iv)
        if let p = try? c.decodeIfPresent(ArchivePayload.self, forKey: .data) {
            data = p
        } else {
            cipherText = try? c.decodeIfPresent(String.self, forKey: .data)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encodeIfPresent(encrypted, forKey: .encrypted)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(data, forKey: .data)
    }

    var isEncrypted: Bool { data == nil && cipherText != nil }
}

enum ArchiveError: LocalizedError {
    case invalid, notOsteoStudio, wrongPassword
    var errorDescription: String? {
        switch self {
        case .invalid: return "File non valido"
        case .notOsteoStudio: return "Questo file non è un archivio di OsteoStudio"
        case .wrongPassword: return "Password errata o file danneggiato"
        }
    }
}

// MARK: - Conversioni modello ↔ file

extension PatientDTO {
    init(_ p: Patient) {
        id = p.id
        createdAt = Fmt.isoString(p.createdAt)
        updatedAt = Fmt.isoString(p.updatedAt)
        nome = p.nome; cognome = p.cognome
        dataNascita = p.dataNascita.map { Fmt.day.string(from: $0) } ?? ""
        luogoNascita = p.luogoNascita; sesso = p.sesso; cf = p.cf
        telefono = p.telefono; email = p.email; indirizzo = p.indirizzo
        professione = p.professione; medico = p.medico; inviatoDa = p.inviatoDa; note = p.note
        anamnesi = AnamnesiDTO(remota: p.anRemota, prossima: p.anProssima, stileVita: p.anStileVita,
                               interventi: p.anInterventi, traumi: p.anTraumi, terapie: p.anTerapie, redFlags: p.anRedFlags)
    }
    func apply(to p: Patient) {
        p.nome = nome ?? ""; p.cognome = cognome ?? ""
        p.dataNascita = Fmt.parseDay(dataNascita)
        p.luogoNascita = luogoNascita ?? ""; p.sesso = sesso ?? ""; p.cf = cf ?? ""
        p.telefono = telefono ?? ""; p.email = email ?? ""; p.indirizzo = indirizzo ?? ""
        p.professione = professione ?? ""; p.medico = medico ?? ""; p.inviatoDa = inviatoDa ?? ""; p.note = note ?? ""
        p.anRemota = anamnesi?.remota ?? ""; p.anProssima = anamnesi?.prossima ?? ""
        p.anStileVita = anamnesi?.stileVita ?? ""; p.anInterventi = anamnesi?.interventi ?? ""
        p.anTraumi = anamnesi?.traumi ?? ""; p.anTerapie = anamnesi?.terapie ?? ""; p.anRedFlags = anamnesi?.redFlags ?? ""
        p.createdAt = Fmt.parseISO(createdAt) ?? p.createdAt
        p.updatedAt = Fmt.parseISO(updatedAt) ?? Fmt.parseISO(createdAt) ?? Date()
    }
}

extension CycleDTO {
    init(_ c: TreatmentCycle) {
        id = c.id; patientId = c.patient?.id
        createdAt = Fmt.isoString(c.createdAt); updatedAt = Fmt.isoString(c.updatedAt)
        motivo = c.motivo; sintomi = c.sintomi; start = Fmt.day.string(from: c.start)
    }
    func apply(to c: TreatmentCycle) {
        c.motivo = motivo ?? ""; c.sintomi = sintomi ?? ""
        c.start = Fmt.parseDay(start) ?? Fmt.parseISO(createdAt) ?? Date()
        c.createdAt = Fmt.parseISO(createdAt) ?? c.createdAt
        c.updatedAt = Fmt.parseISO(updatedAt) ?? Fmt.parseISO(createdAt) ?? Date()
    }
}

extension SessionDTO {
    init(_ s: TreatmentSession) {
        id = s.id; patientId = s.patient?.id; cycleId = s.cycle?.id
        createdAt = Fmt.isoString(s.createdAt); updatedAt = Fmt.isoString(s.updatedAt)
        date = Fmt.day.string(from: s.date); text = s.text; method = s.method
        vas = s.vas; fee = s.fee; paid = s.paid; invoiced = s.invoiced; free = s.free
        pk = s.drawingData?.base64EncodedString()
    }
    func apply(to s: TreatmentSession) {
        s.date = Fmt.parseDay(date) ?? Fmt.parseISO(createdAt) ?? Date()
        s.text = text ?? ""; s.method = method ?? "pos"
        s.vas = vas.map { min(10, max(0, $0)) }
        s.fee = fee; s.paid = paid ?? false; s.invoiced = invoiced ?? false; s.free = free ?? false
        if let pk, let d = Data(base64Encoded: pk) {
            s.drawingData = d
        } else if let strokes, !strokes.isEmpty {
            s.drawingData = WebStrokes.drawingData(strokes)
        } else {
            s.drawingData = nil
        }
        s.createdAt = Fmt.parseISO(createdAt) ?? s.createdAt
        s.updatedAt = Fmt.parseISO(updatedAt) ?? Fmt.parseISO(createdAt) ?? Date()
    }
}

extension ConsentDTO {
    init(_ c: ConsentRecord) {
        id = c.id; patientId = c.patient?.id
        date = Fmt.localDateTime.string(from: c.date)
        createdAt = Fmt.isoString(c.createdAt); updatedAt = Fmt.isoString(c.updatedAt)
        signer = c.signer; signerCf = c.signerCf; role = c.role; savedTo = "ssd"
        opts = zip(c.optLabels, c.optValues).map { OptDTO(label: $0.0, ok: $0.1) }
        files = c.files
    }
    func apply(to c: ConsentRecord) {
        c.date = Fmt.parseISO(date) ?? Fmt.parseISO(createdAt) ?? Date()
        c.signer = signer ?? ""; c.signerCf = signerCf ?? ""; c.role = role ?? "paziente"
        c.optLabels = (opts ?? []).map { $0.label ?? "" }
        c.optValues = (opts ?? []).map { $0.ok ?? false }
        c.files = files ?? []
        c.createdAt = Fmt.parseISO(createdAt) ?? c.createdAt
        c.updatedAt = Fmt.parseISO(updatedAt) ?? Fmt.parseISO(createdAt) ?? Date()
    }
}

/// Mappa corporea della web app (vettori 760 × 1000) → disegno PencilKit.
enum WebStrokes {
    static func drawingData(_ strokes: [StrokeDTO]) -> Data? {
        var out: [PKStroke] = []
        for s in strokes {
            guard let t = s.t, let pts = s.p, pts.count >= 2 else { continue } // i tratti di gomma ("e") si saltano
            let color = BodyScene.tools[min(max(t, 0), BodyScene.tools.count - 1)].color
            let air = s.b == "air"
            let w = CGFloat(s.w ?? 9)
            var points: [PKStrokePoint] = []
            var i = 0
            var time: TimeInterval = 0
            while i + 1 < pts.count {
                let pr = CGFloat(i + 2 < pts.count ? pts[i + 2] : 0.5)
                let size = air ? w * 4.4 : w * (0.55 + 0.9 * pr)
                points.append(PKStrokePoint(location: CGPoint(x: pts[i], y: pts[i + 1]), timeOffset: time,
                                            size: CGSize(width: size, height: size), opacity: 1,
                                            force: pr, azimuth: 0, altitude: .pi / 2))
                time += 0.01
                i += 3
            }
            if points.count == 1 { // un solo punto: lo si raddoppia perché resti visibile
                let p = points[0]
                points.append(PKStrokePoint(location: CGPoint(x: p.location.x + 0.5, y: p.location.y), timeOffset: 0.01,
                                            size: p.size, opacity: 1, force: p.force, azimuth: 0, altitude: .pi / 2))
            }
            let ink = PKInk(air ? .watercolor : .pen, color: color)
            out.append(PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: Date())))
        }
        return out.isEmpty ? nil : PKDrawing(strokes: out).dataRepresentation()
    }
}

// MARK: - Lettura, unione, scrittura

enum ArchiveIO {
    static func decode(_ data: Data) throws -> ArchiveEnvelope {
        guard let env = try? JSONDecoder().decode(ArchiveEnvelope.self, from: data) else { throw ArchiveError.invalid }
        guard env.format == "osteostudio-backup" else { throw ArchiveError.notOsteoStudio }
        return env
    }

    /// Archivi cifrati (AES-256-GCM, PBKDF2-SHA256) creati dalle prime versioni della web app.
    static func decrypt(_ env: ArchiveEnvelope, password: String) throws -> ArchivePayload {
        guard let ct = env.cipherText.flatMap({ Data(base64Encoded: $0) }),
              let salt = env.salt.flatMap({ Data(base64Encoded: $0) }),
              let iv = env.iv.flatMap({ Data(base64Encoded: $0) }),
              ct.count > 16 else { throw ArchiveError.invalid }
        let key = Crypto.pbkdf2(password, salt: salt, iterations: env.iter ?? 310_000)
        do {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: ct.dropLast(16), tag: ct.suffix(16))
            let plain = try AES.GCM.open(box, using: SymmetricKey(data: key))
            return try JSONDecoder().decode(ArchivePayload.self, from: plain)
        } catch {
            throw ArchiveError.wrongPassword
        }
    }

    static func exportLocal(_ context: ModelContext) -> ArchivePayload {
        var p = ArchivePayload()
        p.patients = context.all(Patient.self).map { PatientDTO($0) }
        p.cycles = context.all(TreatmentCycle.self).map { CycleDTO($0) }
        p.sessions = context.all(TreatmentSession.self).map { SessionDTO($0) }
        p.consents = context.all(ConsentRecord.self).map { ConsentDTO($0) }
        return p
    }

    /// Per ogni elemento vince la versione modificata più di recente (a parità, `extra`).
    static func mergeList<T: ArchiveItem>(_ base: [T]?, _ extra: [T]?) -> [T] {
        var order: [String] = []
        var map: [String: T] = [:]
        for o in base ?? [] {
            guard let id = o.id else { continue }
            if map[id] == nil { order.append(id) }
            map[id] = o
        }
        for o in extra ?? [] {
            guard let id = o.id else { continue }
            if let b = map[id] {
                if (o.updatedAt ?? "") >= (b.updatedAt ?? "") { map[id] = o }
            } else {
                order.append(id)
                map[id] = o
            }
        }
        return order.compactMap { map[$0] }
    }

    static func merge(base: ArchivePayload, extra: ArchivePayload) -> ArchivePayload {
        var out = ArchivePayload()
        out.patients = mergeList(base.patients, extra.patients)
        out.cycles = mergeList(base.cycles, extra.cycles)
        out.sessions = mergeList(base.sessions, extra.sessions)
        out.consents = mergeList(base.consents, extra.consents)
        return out
    }

    /// Porta i dati dell'archivio nel database dell'iPad. I dati dell'iPad più recenti (o uguali) restano.
    static func importPayload(_ payload: ArchivePayload, into context: ModelContext) {
        func newer(_ s: String?, than d: Date) -> Bool {
            guard let x = Fmt.parseISO(s) else { return false }
            return x > d
        }
        var pmap = Dictionary(context.all(Patient.self).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var cmap = Dictionary(context.all(TreatmentCycle.self).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let smap = Dictionary(context.all(TreatmentSession.self).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let kmap = Dictionary(context.all(ConsentRecord.self).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        for dto in payload.patients ?? [] {
            guard let id = dto.id else { continue }
            if let p = pmap[id] {
                if newer(dto.updatedAt, than: p.updatedAt) { dto.apply(to: p) }
            } else {
                let p = Patient(id: id)
                dto.apply(to: p)
                context.insert(p)
                pmap[id] = p
            }
        }
        for dto in payload.cycles ?? [] {
            guard let id = dto.id, let pid = dto.patientId, let p = pmap[pid] else { continue }
            if let c = cmap[id] {
                if newer(dto.updatedAt, than: c.updatedAt) { dto.apply(to: c); c.patient = p }
            } else {
                let c = TreatmentCycle(id: id)
                dto.apply(to: c)
                context.insert(c)
                c.patient = p
                cmap[id] = c
            }
        }
        for dto in payload.sessions ?? [] {
            guard let id = dto.id, let cid = dto.cycleId, let c = cmap[cid] else { continue }
            if let s = smap[id] {
                if newer(dto.updatedAt, than: s.updatedAt) { dto.apply(to: s); s.cycle = c }
            } else {
                let s = TreatmentSession(id: id)
                dto.apply(to: s)
                context.insert(s)
                s.cycle = c
            }
        }
        for dto in payload.consents ?? [] {
            guard let id = dto.id, let pid = dto.patientId, let p = pmap[pid] else { continue }
            if let k = kmap[id] {
                if newer(dto.updatedAt, than: k.updatedAt) { dto.apply(to: k); k.patient = p }
            } else {
                let k = ConsentRecord(id: id)
                dto.apply(to: k)
                context.insert(k)
                k.patient = p
            }
        }
        try? context.save()
    }

    /// Cancella pazienti, cicli, sedute e consensi (impostazioni, testi e PIN restano).
    static func wipeClinicalData(_ context: ModelContext) {
        for s in context.all(TreatmentSession.self) { context.delete(s) }
        for c in context.all(ConsentRecord.self) { context.delete(c) }
        for c in context.all(TreatmentCycle.self) { context.delete(c) }
        for p in context.all(Patient.self) { context.delete(p) }
        try? context.save()
    }
}

// MARK: - Flussi "Archivia su SSD" e "Apri archivio"

struct ArchiveFlowHost: ViewModifier {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context

    private enum Purpose { case open, backupBase, verify }
    private struct Exported { let name: String; let data: Data; let url: URL; let summary: String }

    @State private var purpose: Purpose = .open
    @State private var showPicker = false
    @State private var askExisting = false
    @State private var export: ShareItem?
    @State private var exported: Exported?
    @State private var confirmWipe = false
    @State private var askPassword = false
    @State private var password = ""
    @State private var pendingEnv: ArchiveEnvelope?
    @State private var pendingName = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: app.archiveAction) { _, action in
                guard let action else { return }
                app.archiveAction = nil
                start(action)
            }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.json]) { result in
                picked(result)
            }
            .alert("Archivia su SSD", isPresented: $askExisting) {
                Button("Ho già un archivio") { pick(.backupBase) }
                Button("Crea il primo archivio") { buildAndExport(base: nil) }
                Button("Annulla", role: .cancel) {}
            } message: {
                Text("Hai già un archivio di OsteoStudio sull'SSD? Sceglilo e i dati dell'iPad verranno aggiunti. Altrimenti crea il primo archivio.")
            }
            .sheet(item: $export) { item in
                DocumentExporter(urls: item.urls) { saved in
                    export = nil
                    if saved {
                        after(0.5) { confirmWipe = true }
                    } else {
                        app.toast("Archiviazione annullata: i dati restano sull'iPad", seconds: 3)
                    }
                }
            }
            .alert("Archivio salvato?", isPresented: $confirmWipe) {
                Button("Sì, salvato: svuota l'iPad", role: .destructive) { wipeAfterBackup() }
                Button("Verifica il file") { pick(.verify) }
                Button("Tieni i dati sull'iPad", role: .cancel) {
                    TempFiles.clear()
                    app.toast("I dati restano sull'iPad")
                }
            } message: {
                Text("L'archivio contiene \(exported?.summary ?? ""). Controlla che sull'SSD ci sia «\(exported?.name ?? "")». Confermando, pazienti, sedute e consensi verranno cancellati dall'iPad.")
            }
            .alert("Archivio con password", isPresented: $askPassword) {
                SecureField("Password", text: $password)
                Button("Apri") { tryPassword() }
                Button("Annulla", role: .cancel) { password = ""; pendingEnv = nil }
            } message: {
                Text("Questo archivio è stato creato con una versione precedente ed è protetto da password.")
            }
    }

    private var hasLocalData: Bool {
        context.count(Patient.self) + context.count(TreatmentSession.self) + context.count(ConsentRecord.self) > 0
    }

    private func start(_ action: ArchiveAction) {
        try? context.save()
        switch action {
        case .open:
            pick(.open)
        case .backup:
            let st = app.settings
            if !hasLocalData && !st.archiveLoaded {
                app.toast("Sull'iPad non ci sono dati da archiviare")
            } else if st.archiveLoaded {
                buildAndExport(base: nil)                 // archivio aperto: l'iPad contiene già tutto
            } else if !st.archiveName.isEmpty {
                pick(.backupBase)                         // archivio chiuso: si aggiungono i dati a quello sull'SSD
            } else {
                askExisting = true                        // mai archiviato da questo iPad
            }
        }
    }

    private func pick(_ p: Purpose) {
        purpose = p
        after(0.4) { showPicker = true }
    }

    private func picked(_ result: Result<URL, Error>) {
        guard case .success(let url) = result, let data = TempFiles.read(url) else {
            if purpose == .verify { after(0.4) { confirmWipe = true } }
            return
        }
        if purpose == .verify {
            if data == exported?.data {
                app.toast("File verificato")
            } else {
                app.toast("Il file scelto non corrisponde all'archivio appena creato.", seconds: 3.6)
            }
            after(0.6) { confirmWipe = true }
            return
        }
        do {
            let env = try ArchiveIO.decode(data)
            pendingName = url.lastPathComponent
            if env.isEncrypted {
                pendingEnv = env
                after(0.4) { askPassword = true }
            } else {
                proceed(env, payload: env.data ?? ArchivePayload())
            }
        } catch {
            app.toast(error.localizedDescription, seconds: 3)
        }
    }

    private func tryPassword() {
        guard let env = pendingEnv else { return }
        let pw = password
        password = ""
        do {
            let payload = try ArchiveIO.decrypt(env, password: pw)
            pendingEnv = nil
            proceed(env, payload: payload)
        } catch {
            app.toast(error.localizedDescription, seconds: 3)
            after(0.5) { askPassword = true }
        }
    }

    private func proceed(_ env: ArchiveEnvelope, payload: ArchivePayload) {
        switch purpose {
        case .open: openArchive(env, payload)
        case .backupBase: buildAndExport(base: payload)
        case .verify: break
        }
    }

    private func openArchive(_ env: ArchiveEnvelope, _ payload: ArchivePayload) {
        ArchiveIO.importPayload(payload, into: context)
        // Impostazioni: si tengono quelle dell'iPad; se l'iPad è nuovo si prendono dall'archivio
        if app.settings.studioNome.trimmed.isEmpty, var s = payload.settings {
            s.lastBackup = app.settings.lastBackup
            s.autoLockMin = app.settings.autoLockMin
            app.settings = s
        }
        app.settings.archiveLoaded = true
        app.settings.archiveName = pendingName
        app.settings.archiveCreatedAt = Fmt.parseISO(env.createdAt)
        app.saveSettings()
        app.section = .patients
        app.toast("Archivio aperto: \(context.count(Patient.self)) pazienti")
    }

    private func buildAndExport(base: ArchivePayload?) {
        let local = ArchiveIO.exportLocal(context)
        var payload = base.map { ArchiveIO.merge(base: $0, extra: local) } ?? local
        var s = app.settings
        s.lastBackup = nil
        s.archiveName = ""
        s.archiveLoaded = false
        s.archiveCreatedAt = nil
        payload.app = AppInfo.name
        payload.version = AppInfo.version
        payload.exportedAt = Fmt.isoString(Date())
        payload.settings = s
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ArchiveEnvelope(payload: payload)) else {
            app.toast("Impossibile creare l'archivio")
            return
        }
        let name = "OsteoStudio-archivio-\(Fmt.stamp.string(from: Date())).json"
        guard let url = TempFiles.write(data, name: name) else {
            app.toast("Impossibile creare l'archivio")
            return
        }
        exported = Exported(name: name, data: data, url: url, summary: payload.summary)
        after(0.3) { export = ShareItem(urls: [url]) }
    }

    private func wipeAfterBackup() {
        guard let e = exported else { return }
        app.selectedPatientID = nil
        app.cover = nil
        after(0.3) {
            ArchiveIO.wipeClinicalData(context)
            app.settings.lastBackup = Date()
            app.settings.archiveLoaded = false
            app.settings.archiveName = e.name
            app.settings.archiveCreatedAt = Date()
            app.saveSettings()
            TempFiles.clear()
            exported = nil
            app.toast("Archiviato sull'SSD: iPad svuotato", seconds: 3)
        }
    }
}
