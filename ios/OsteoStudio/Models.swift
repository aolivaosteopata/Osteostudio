// OsteoStudio – modelli dei dati salvati con SwiftData.
// Paziente → cicli di trattamento → sedute; paziente → consensi firmati.

import Foundation
import SwiftData
import SwiftUI

// MARK: - Identificativi compatibili con la web app

enum UID {
    static func make() -> String {
        let ms = Int(Date().timeIntervalSince1970 * 1000)
        let chars = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let rnd = String((0..<6).map { _ in chars.randomElement()! })
        return String(ms, radix: 36) + rnd
    }
}

/// Ogni modifica aggiorna `updatedAt`: serve per unire correttamente iPad e archivio sull'SSD.
protocol Stamped: AnyObject {
    var updatedAt: Date { get set }
}

extension Stamped {
    func bind<T>(_ kp: ReferenceWritableKeyPath<Self, T>) -> Binding<T> {
        Binding(
            get: { self[keyPath: kp] },
            set: { self[keyPath: kp] = $0; self.updatedAt = Date() }
        )
    }
}

// MARK: - Paziente

@Model
final class Patient: Stamped {
    @Attribute(.unique) var id: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var nome: String = ""
    var cognome: String = ""
    var dataNascita: Date? = nil
    var luogoNascita: String = ""
    var sesso: String = ""
    var cf: String = ""
    var telefono: String = ""
    var email: String = ""
    var indirizzo: String = ""
    var professione: String = ""
    var medico: String = ""
    var inviatoDa: String = ""
    var note: String = ""

    // Anamnesi
    var anRemota: String = ""
    var anProssima: String = ""
    var anStileVita: String = ""
    var anInterventi: String = ""
    var anTraumi: String = ""
    var anTerapie: String = ""
    var anRedFlags: String = ""

    @Relationship(deleteRule: .cascade, inverse: \TreatmentCycle.patient)
    var cycles: [TreatmentCycle] = []

    @Relationship(deleteRule: .cascade, inverse: \ConsentRecord.patient)
    var consents: [ConsentRecord] = []

    init(id: String = UID.make()) {
        self.id = id
    }
}

// MARK: - Ciclo di trattamento

@Model
final class TreatmentCycle: Stamped {
    @Attribute(.unique) var id: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var motivo: String = ""
    var sintomi: String = ""
    var start: Date = Date()
    var patient: Patient?

    @Relationship(deleteRule: .cascade, inverse: \TreatmentSession.cycle)
    var sessions: [TreatmentSession] = []

    init(id: String = UID.make()) {
        self.id = id
    }
}

// MARK: - Seduta

@Model
final class TreatmentSession: Stamped {
    @Attribute(.unique) var id: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var date: Date = Date()
    var vas: Int? = nil
    var text: String = ""
    /// Mappa corporea disegnata con Apple Pencil (PKDrawing). nil = nessun disegno.
    @Attribute(.externalStorage) var drawingData: Data? = nil
    var fee: Double? = nil
    var method: String = "pos"
    var paid: Bool = false
    var invoiced: Bool = false
    var free: Bool = false
    var cycle: TreatmentCycle?

    init(id: String = UID.make()) {
        self.id = id
    }
}

// MARK: - Consenso firmato (solo il promemoria: i PDF stanno sull'SSD)

@Model
final class ConsentRecord: Stamped {
    @Attribute(.unique) var id: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var date: Date = Date()
    var signer: String = ""
    var signerCf: String = ""
    var role: String = "paziente"
    var optLabels: [String] = []
    var optValues: [Bool] = []
    var files: [String] = []
    var patient: Patient?

    init(id: String = UID.make()) {
        self.id = id
    }
}

// MARK: - Metodi di pagamento

enum PayMethod: String, CaseIterable, Identifiable {
    case pos, bonifico, altro
    var id: String { rawValue }
    var label: String {
        switch self {
        case .pos: return "POS / carta"
        case .bonifico: return "Bonifico"
        case .altro: return "Altro"
        }
    }
    var short: String {
        switch self {
        case .pos: return "POS"
        case .bonifico: return "Bonifico"
        case .altro: return "Altro"
        }
    }
    static func label(_ raw: String) -> String {
        PayMethod(rawValue: raw)?.label ?? (raw == "contanti" ? "Contanti" : "—")
    }
}

// MARK: - Logica del paziente

enum AnamnesiSpec {
    struct Item {
        let key: ReferenceWritableKeyPath<Patient, String>
        let label: String
        let placeholder: String
    }
    static let items: [Item] = [
        Item(key: \.anRedFlags, label: "Controindicazioni e red flags", placeholder: "Sempre in evidenza nella scheda e nella seduta"),
        Item(key: \.anProssima, label: "Anamnesi prossima", placeholder: ""),
        Item(key: \.anRemota, label: "Anamnesi remota", placeholder: ""),
        Item(key: \.anInterventi, label: "Interventi chirurgici", placeholder: ""),
        Item(key: \.anTraumi, label: "Traumi e incidenti", placeholder: ""),
        Item(key: \.anTerapie, label: "Terapie in corso", placeholder: ""),
        Item(key: \.anStileVita, label: "Stile di vita", placeholder: "Lavoro, sport, sonno, alimentazione…"),
    ]
}

extension Patient {
    var fullName: String {
        let s = "\(cognome) \(nome)".trimmed
        return s.isEmpty ? "Senza nome" : s
    }
    var displayName: String {
        let s = "\(nome) \(cognome)".trimmed
        return s.isEmpty ? "Senza nome" : s
    }
    var initials: String {
        let a = cognome.first.map { String($0) } ?? "?"
        let b = nome.first.map { String($0) } ?? ""
        return (a + b).uppercased()
    }
    var age: Int? { ageOf(dataNascita) }
    var redFlagsTrimmed: String { anRedFlags.trimmed }

    /// Tutte le sedute del paziente, dalla più recente.
    var allSessions: [TreatmentSession] {
        cycles.flatMap { $0.sessions }.sorted(by: TreatmentSession.newestFirst)
    }
    /// Cicli dal più recente (in base all'ultima seduta): in cima quello su cui si sta lavorando.
    var sortedCycles: [TreatmentCycle] {
        cycles.sorted { a, b in
            let la = a.lastDate, lb = b.lastDate
            return la != lb ? la > lb : a.createdAt > b.createdAt
        }
    }
    var sortedConsents: [ConsentRecord] { consents.sorted { $0.date > $1.date } }
    var unpaid: [TreatmentSession] { allSessions.filter { $0.billable && !$0.paid } }
    var uninvoiced: [TreatmentSession] { allSessions.filter { $0.billable && !$0.invoiced } }
    var lastSessionDate: Date? { allSessions.first?.date }

    /// Consenso all'uso anonimo dei dati per la didattica nell'ultimo consenso firmato (nil = nessun consenso).
    var didacticConsent: Bool? {
        guard let c = sortedConsents.first else { return nil }
        for (label, ok) in zip(c.optLabels, c.optValues)
        where label.range(of: "didattic|anonim", options: [.regularExpression, .caseInsensitive]) != nil {
            return ok
        }
        return nil
    }
}

extension TreatmentCycle {
    var sortedSessions: [TreatmentSession] { sessions.sorted(by: TreatmentSession.newestFirst) }
    var lastDate: Date { sessions.map(\.date).max().map { max($0, start) } ?? start }
}

extension TreatmentSession {
    static func newestFirst(_ a: TreatmentSession, _ b: TreatmentSession) -> Bool {
        let da = Calendar.current.startOfDay(for: a.date), db = Calendar.current.startOfDay(for: b.date)
        return da != db ? da > db : a.createdAt > b.createdAt
    }
    /// Seduta con compenso (non gratuita e con importo): conta per incassi e fatture.
    var billable: Bool { !free && (fee ?? 0) > 0 }
    var patient: Patient? { cycle?.patient }
    /// Numero progressivo della seduta nel suo ciclo.
    var number: Int {
        guard let c = cycle else { return 1 }
        let list = Array(c.sortedSessions.reversed())
        return (list.firstIndex { $0.id == id } ?? 0) + 1
    }
}

// MARK: - Ricerche per id

extension ModelContext {
    func patient(_ id: String) -> Patient? {
        try? fetch(FetchDescriptor<Patient>(predicate: #Predicate<Patient> { $0.id == id })).first
    }
    func cycle(_ id: String) -> TreatmentCycle? {
        try? fetch(FetchDescriptor<TreatmentCycle>(predicate: #Predicate<TreatmentCycle> { $0.id == id })).first
    }
    func session(_ id: String) -> TreatmentSession? {
        try? fetch(FetchDescriptor<TreatmentSession>(predicate: #Predicate<TreatmentSession> { $0.id == id })).first
    }
    func all<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? fetch(FetchDescriptor<T>())) ?? []
    }
    func count<T: PersistentModel>(_ type: T.Type) -> Int {
        (try? fetchCount(FetchDescriptor<T>())) ?? 0
    }
}
