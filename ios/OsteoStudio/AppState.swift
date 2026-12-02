// OsteoStudio – stato dell'app: impostazioni (UserDefaults), PIN, blocco, navigazione, avvisi.

import SwiftUI
import SwiftData
import Observation
import CommonCrypto

enum AppInfo {
    static let name = "OsteoStudio"
    static let version = "4.0 (iPad nativa)"
}

// MARK: - Impostazioni salvate in UserDefaults

struct StudioSettings: Codable, Equatable {
    var studioNome = ""
    var studioTitolo = "Osteopata"
    var studioPiva = ""
    var studioAlbo = ""
    var studioIndirizzo = ""
    var studioTelefono = ""
    var studioEmail = ""
    var useLogo = true
    var defaultFee = ""
    var defaultMethod = "pos"
    var consentText: String? = nil
    var privacyText: String? = nil
    var optionsText: String? = nil
    var autoLockMin = 5
    var backupDays = 7
    var lastBackup: Date? = nil
    // Archivio sull'SSD
    var archiveName = ""
    var archiveLoaded = false
    var archiveCreatedAt: Date? = nil

    init() {}

    /// Lettura tollerante: i campi mancanti o di tipo diverso (es. archivi della web app) prendono il valore predefinito.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let d = StudioSettings()
        studioNome = v(.studioNome, d.studioNome)
        studioTitolo = v(.studioTitolo, d.studioTitolo)
        studioPiva = v(.studioPiva, d.studioPiva)
        studioAlbo = v(.studioAlbo, d.studioAlbo)
        studioIndirizzo = v(.studioIndirizzo, d.studioIndirizzo)
        studioTelefono = v(.studioTelefono, d.studioTelefono)
        studioEmail = v(.studioEmail, d.studioEmail)
        useLogo = v(.useLogo, d.useLogo)
        defaultFee = v(.defaultFee, d.defaultFee)
        defaultMethod = v(.defaultMethod, d.defaultMethod)
        consentText = v(.consentText, d.consentText)
        privacyText = v(.privacyText, d.privacyText)
        optionsText = v(.optionsText, d.optionsText)
        autoLockMin = v(.autoLockMin, d.autoLockMin)
        backupDays = v(.backupDays, d.backupDays)
        lastBackup = v(.lastBackup, d.lastBackup)
        archiveName = v(.archiveName, d.archiveName)
        archiveLoaded = v(.archiveLoaded, d.archiveLoaded)
        archiveCreatedAt = v(.archiveCreatedAt, d.archiveCreatedAt)
        if PayMethod(rawValue: defaultMethod) == nil { defaultMethod = "pos" }
    }
}

/// Testi modificabili in Impostazioni.
enum DocKind: String, CaseIterable, Identifiable {
    case consent, privacy, options
    var id: String { rawValue }
    var label: String {
        switch self {
        case .consent: return "Consenso informato"
        case .privacy: return "Informativa privacy"
        case .options: return "Consensi facoltativi"
        }
    }
    var defaultText: String {
        switch self {
        case .consent: return ConsentDefaults.consent
        case .privacy: return ConsentDefaults.privacy
        case .options: return ConsentDefaults.options
        }
    }
    var keyPath: WritableKeyPath<StudioSettings, String?> {
        switch self {
        case .consent: return \.consentText
        case .privacy: return \.privacyText
        case .options: return \.optionsText
        }
    }
}

struct PinRecord: Codable {
    var salt: Data
    var iter: Int
    var hash: Data
}

enum Crypto {
    /// PBKDF2-SHA256 (come la web app).
    static func pbkdf2(_ password: String, salt: Data, iterations: Int, length: Int = 32) -> Data {
        var out = Data(count: length)
        let pwLen = password.utf8.count
        let status: Int32 = out.withUnsafeMutableBytes { outPtr in
            salt.withUnsafeBytes { saltPtr in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    password, pwLen,
                    saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    outPtr.bindMemory(to: UInt8.self).baseAddress, length
                )
            }
        }
        return status == Int32(kCCSuccess) ? out : Data()
    }
    static func randomBytes(_ n: Int) -> Data {
        Data((0..<n).map { _ in UInt8.random(in: 0...255) })
    }
}

// MARK: - Stato globale

enum AppSection: String, CaseIterable, Identifiable {
    case patients = "Pazienti", payments = "Pagamenti", settings = "Impostazioni"
    var id: String { rawValue }
}

enum DetailTab: String, CaseIterable, Identifiable {
    case sedute = "Sedute", anagrafica = "Anagrafica", anamnesi = "Anamnesi", consenso = "Consenso"
    var id: String { rawValue }
}

enum ArchiveAction { case backup, open }

enum AppSheet: Identifiable {
    case newPatient
    case chooseCycle(patientID: String)
    case cycleForm(patientID: String, cycleID: String?, thenSession: Bool)
    var id: String {
        switch self {
        case .newPatient: return "newPatient"
        case .chooseCycle(let p): return "choose-\(p)"
        case .cycleForm(let p, let c, let t): return "cycle-\(p)-\(c ?? "nuovo")-\(t)"
        }
    }
}

enum AppCover: Identifiable {
    case session(id: String, isNew: Bool)
    case consent(patientID: String)
    var id: String {
        switch self {
        case .session(let id, _): return "s-\(id)"
        case .consent(let p): return "c-\(p)"
        }
    }
}

@Observable
final class AppState {
    var settings: StudioSettings
    var proSignature: Data?
    var pin: PinRecord?

    // Blocco
    var locked = true
    var lockFails = 0
    var lockUntil = Date.distantPast
    @ObservationIgnored var lastActive = Date()

    // Navigazione
    var section: AppSection = .patients
    var selectedPatientID: String?
    var detailTab: DetailTab = .sedute
    var query = ""
    var sortRecent = false
    var payMonth = Date()
    var sheet: AppSheet?
    var cover: AppCover?
    var pendingCover: AppCover?
    var searchFocusTick = 0
    var archiveAction: ArchiveAction?
    var askArchiveBeforeNewPatient = false

    // Avvisi
    var toastText: String?
    @ObservationIgnored private var toastToken = 0

    private let settingsKey = "osteostudio.settings"
    private let pinKey = "osteostudio.pin"
    private let signatureKey = "osteostudio.proSignature"

    init() {
        let d = UserDefaults.standard
        settings = d.data(forKey: "osteostudio.settings").flatMap { try? JSONDecoder().decode(StudioSettings.self, from: $0) } ?? StudioSettings()
        pin = d.data(forKey: "osteostudio.pin").flatMap { try? JSONDecoder().decode(PinRecord.self, from: $0) }
        proSignature = d.data(forKey: "osteostudio.proSignature")
    }

    // MARK: Impostazioni

    func saveSettings() {
        UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: settingsKey)
    }
    func setProSignature(_ data: Data?) {
        proSignature = data
        UserDefaults.standard.set(data, forKey: signatureKey)
    }
    func binding<T>(_ kp: WritableKeyPath<StudioSettings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: kp] }, set: { self.settings[keyPath: kp] = $0; self.saveSettings() })
    }
    func docText(_ k: DocKind) -> String {
        let custom = settings[keyPath: k.keyPath] ?? ""
        return custom.trimmed.isEmpty ? k.defaultText : custom
    }

    // MARK: PIN e blocco

    func setPin(_ code: String) {
        let salt = Crypto.randomBytes(16)
        let rec = PinRecord(salt: salt, iter: 150_000, hash: Crypto.pbkdf2(code, salt: salt, iterations: 150_000))
        pin = rec
        UserDefaults.standard.set(try? JSONEncoder().encode(rec), forKey: pinKey)
    }
    func checkPin(_ code: String) -> Bool {
        guard let r = pin else { return false }
        return Crypto.pbkdf2(code, salt: r.salt, iterations: r.iter) == r.hash
    }
    func touch() { lastActive = Date() }
    var inactivityExpired: Bool {
        Date().timeIntervalSince(lastActive) > Double(max(1, settings.autoLockMin)) * 60
    }
    func lock() {
        guard !locked else { return }
        sheet = nil
        cover = nil
        pendingCover = nil
        askArchiveBeforeNewPatient = false
        locked = true
    }
    func unlock() {
        locked = false
        touch()
    }

    // MARK: Avvisi

    func toast(_ msg: String, seconds: Double = 2.4) {
        toastText = msg
        toastToken += 1
        let token = toastToken
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.toastToken == token else { return }
            self.toastText = nil
        }
    }

    // MARK: Archivio

    var archiveClosed: Bool { !settings.archiveName.isEmpty && !settings.archiveLoaded }

    func backupDueMessage(hasLocalData: Bool) -> String? {
        guard hasLocalData else { return nil }
        guard let last = settings.lastBackup else { return "I dati sono solo su questo iPad: archiviali sull'SSD." }
        let days = Int(Date().timeIntervalSince(last) / 86_400)
        return days >= settings.backupDays
            ? "Dati sull'iPad non archiviati da \(days) giorni (ultimo archivio \(Fmt.d(last)))."
            : nil
    }

    // MARK: Azioni

    func requestNewPatient() {
        if archiveClosed { askArchiveBeforeNewPatient = true } else { sheet = .newPatient }
    }

    /// Nuova seduta: si sceglie il ciclo (o se ne apre uno nuovo) e poi si apre la scheda.
    func startNewSession(patientID: String, context: ModelContext) {
        guard let p = context.patient(patientID) else { return }
        sheet = p.cycles.isEmpty
            ? .cycleForm(patientID: patientID, cycleID: nil, thenSession: true)
            : .chooseCycle(patientID: patientID)
    }

    @discardableResult
    func createCycle(for p: Patient, motivo: String, sintomi: String, start: Date, context: ModelContext) -> TreatmentCycle {
        let c = TreatmentCycle()
        c.motivo = motivo
        c.sintomi = sintomi
        c.start = Fmt.noon(start)
        context.insert(c)
        c.patient = p
        try? context.save()
        return c
    }

    @discardableResult
    func createSession(in cycle: TreatmentCycle, context: ModelContext) -> TreatmentSession {
        let s = TreatmentSession()
        s.date = Fmt.noon(Date())
        s.fee = Fmt.parseAmount(settings.defaultFee)
        s.method = PayMethod(rawValue: settings.defaultMethod) != nil ? settings.defaultMethod : "pos"
        context.insert(s)
        s.cycle = cycle
        try? context.save()
        detailTab = .sedute
        return s
    }

    func openPatient(_ id: String) {
        section = .patients
        selectedPatientID = id
        detailTab = .sedute
    }

    /// PIN dimenticato / zona pericolosa: cancella tutto da questo iPad.
    func wipeEverything(context: ModelContext) {
        selectedPatientID = nil
        ArchiveIO.wipeClinicalData(context)
        settings = StudioSettings()
        proSignature = nil
        pin = nil
        for k in [settingsKey, pinKey, signatureKey] { UserDefaults.standard.removeObject(forKey: k) }
        section = .patients
        locked = true
    }
}
