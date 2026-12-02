// OsteoStudio – colori, formati, controlli comuni e piccoli componenti grafici.

import SwiftUI
import UIKit

// MARK: - Colori (chiaro/scuro automatico, come app.css)

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
    static let pdfText = UIColor(hex: 0x18241F)
    static let pdfMuted = UIColor(hex: 0x59665F)
    static let pdfAccent = UIColor(hex: 0x2C6E63)
    static let pdfRule = UIColor(hex: 0x66AB96)
    static let pdfBorder = UIColor(hex: 0xBCCAC4)
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let osBg = dyn(0xEEF2F0, 0x0E1412)
    static let osSurface = dyn(0xFBFCFB, 0x161E1B)
    static let osSurface2 = dyn(0xF3F6F5, 0x1B2421)
    static let osSurface3 = dyn(0xE4EBE8, 0x24302C)
    static let osBorder = dyn(0xD6DFDB, 0x2A3834)
    static let osText = dyn(0x18241F, 0xE2EAE7)
    static let osMuted = dyn(0x56665F, 0x9DAEA8)
    static let osFaint = dyn(0x8A9893, 0x6E7F79)
    static let osAccent = dyn(0x2C6E63, 0x63B3A2)
    static let osAccentSoft = dyn(0xDCEDE8, 0x1D3531)
    static let osOk = dyn(0x2A7549, 0x69C08B)
    static let osOkSoft = dyn(0xDFF1E5, 0x173426)
    static let osWarn = dyn(0x8F5C00, 0xE0B25A)
    static let osWarnSoft = dyn(0xF8EED4, 0x3A2D12)
    static let osDanger = dyn(0xB73A35, 0xEF7B74)
    static let osDangerSoft = dyn(0xF9E5E4, 0x3D1C1A)
    static let figFill = dyn(0xE3EAE7, 0x22302C)
    static let figStroke = dyn(0x82968E, 0x6F857D)
    static let figDetail = dyn(0xA9B9B2, 0x4B5F58)
}

// MARK: - Testo e formati

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum Fmt {
    static let locale = Locale(identifier: "it_IT")
    private static func df(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = format
        return f
    }
    static let dmy = df("dd/MM/yyyy")
    static let dm = df("dd/MM")
    static let day = df("yyyy-MM-dd")
    static let localDateTime = df("yyyy-MM-dd'T'HH:mm:ss")
    static let hm = df("HH:mm")
    static let weekday = df("EEE")
    static let long = df("d MMMM yyyy")
    static let monthYear = df("LLLL yyyy")
    static let month = df("yyyy-MM")
    static let stamp = df("yyyy-MM-dd-HHmmss")
    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    static let isoPlain = ISO8601DateFormatter()

    static func d(_ date: Date?) -> String { date.map { dmy.string(from: $0) } ?? "" }
    static func isoString(_ date: Date) -> String { iso.string(from: date) }

    static func parseISO(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        if let d = iso.date(from: s) ?? isoPlain.date(from: s) { return d }
        if s.count >= 19, let d = localDateTime.date(from: String(s.prefix(19))) { return d }
        return parseDay(s)
    }
    static func parseDay(_ s: String?) -> Date? {
        guard let s, s.count >= 10, let d = day.date(from: String(s.prefix(10))) else { return nil }
        return noon(d)
    }
    /// Le date "di giorno" (sedute, nascita) si salvano a mezzogiorno: niente sorprese con i fusi orari.
    static func noon(_ d: Date) -> Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d
    }

    static func eur(_ v: Double?) -> String {
        let v = v ?? 0
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .currency
        f.currencyCode = "EUR"
        f.minimumFractionDigits = v.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: v)) ?? "\(v) €"
    }
    /// 60 → "60", 62.5 → "62,50"
    static func amount(_ v: Double?) -> String {
        guard let v else { return "" }
        let s = v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.2f", v)
        return s.replacingOccurrences(of: ".", with: ",")
    }
    static func parseAmount(_ s: String) -> Double? {
        let t = s.trimmed.replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite, v >= 0 else { return nil }
        return (v * 100).rounded() / 100
    }
}

func ageOf(_ d: Date?) -> Int? {
    guard let d else { return nil }
    let a = Calendar.current.dateComponents([.year], from: d, to: Date()).year ?? -1
    return (0..<130).contains(a) ? a : nil
}

func nSed(_ n: Int) -> String { "\(n) \(n == 1 ? "seduta" : "sedute")" }

/// Verde → rosso in base al VAS (stessa scala della web app).
func vasColor(_ v: Int?) -> Color {
    guard let v else { return .osFaint }
    let hue = (130 - Double(v) / 10 * 125) / 360
    return Color(hue: hue, saturation: 0.734, brightness: 0.664)
}

func after(_ seconds: Double, _ f: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: f)
}

/// Etichetta breve di un consenso facoltativo.
func shortOpt(_ label: String) -> String {
    let l = label.lowercased()
    if l.contains("promemoria") { return "Promemoria" }
    if l.contains("familiari") || l.contains("medico") { return "Comunicazione a terzi" }
    if l.contains("anonim") || l.contains("ricerca") || l.contains("didattica") { return "Uso anonimo/didattica" }
    return label.split(separator: " ").prefix(3).joined(separator: " ")
}

// MARK: - Codice fiscale

enum CF {
    static func norm(_ s: String) -> String {
        s.uppercased().replacingOccurrences(of: " ", with: "")
    }
    /// Codice fiscale di persona fisica (anche omocodico) oppure numerico a 11 cifre.
    static func isValid(_ raw: String) -> Bool {
        let cf = norm(raw)
        if cf.count == 11, cf.allSatisfy({ $0.isASCII && $0.isNumber }) { return true }
        let pattern = "^[A-Z]{6}[0-9LMNPQRSTUV]{2}[A-EHLMPRST][0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{3}[A-Z]$"
        guard cf.range(of: pattern, options: .regularExpression) != nil else { return false }
        let odd = [1, 0, 5, 7, 9, 13, 15, 17, 19, 21, 2, 4, 18, 20, 11, 3, 6, 8, 12, 14, 16, 10, 22, 25, 24, 23]
        let chars = Array(cf.unicodeScalars)
        func val(_ c: Unicode.Scalar) -> Int {
            c.value >= 48 && c.value <= 57 ? Int(c.value) - 48 : Int(c.value) - 65
        }
        var sum = 0
        for i in 0..<15 {
            let v = val(chars[i])
            sum += i % 2 == 0 ? odd[v] : v
        }
        return Int(chars[15].value) == 65 + sum % 26
    }
}

// MARK: - Componenti grafici

struct Chip: View {
    enum Kind { case neutral, ok, warn, danger, accent }
    let text: String
    var kind: Kind = .neutral
    var icon: String? = nil

    init(_ text: String, _ kind: Kind = .neutral, icon: String? = nil) {
        self.text = text
        self.kind = kind
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.caption2.weight(.bold)) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .foregroundStyle(fg)
        .background(bg, in: Capsule())
    }
    private var fg: Color {
        switch kind {
        case .neutral: return .osMuted
        case .ok: return .osOk
        case .warn: return .osWarn
        case .danger: return .osDanger
        case .accent: return .osAccent
        }
    }
    private var bg: Color {
        switch kind {
        case .neutral: return .osSurface3
        case .ok: return .osOkSoft
        case .warn: return .osWarnSoft
        case .danger: return .osDangerSoft
        case .accent: return .osAccentSoft
        }
    }
}

struct VASBadge: View {
    let value: Int?
    var size: CGFloat = 30
    var body: some View {
        Text(value.map { String($0) } ?? "—")
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(value == nil ? Color.osFaint : Color.white)
            .frame(width: size, height: size)
            .background(value == nil ? Color.osSurface3 : vasColor(value), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct AlertBox: View {
    enum Kind { case warn, danger, info }
    let kind: Kind
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: kind == .info ? "info.circle" : "exclamationmark.triangle.fill")
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .foregroundStyle(kind == .danger ? Color.osDanger : kind == .warn ? Color.osWarn : Color.osAccent)
        .padding(12)
        .background(kind == .danger ? Color.osDangerSoft : kind == .warn ? Color.osWarnSoft : Color.osAccentSoft,
                    in: RoundedRectangle(cornerRadius: 12))
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let text: LocalizedStringKey
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 34)).foregroundStyle(Color.osAccent)
                .frame(width: 72, height: 72).background(Color.osAccentSoft, in: Circle())
            Text(title).font(.title3.bold())
            Text(text).foregroundStyle(Color.osMuted).multilineTextAlignment(.center).frame(maxWidth: 380)
        }
        .padding(40)
    }
}

extension Text {
    func fieldLabel() -> some View {
        self.font(.footnote.weight(.semibold)).foregroundStyle(Color.osMuted)
    }
}

struct LabeledField<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content
    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).fieldLabel()
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Riquadro di un campo di testo.
    func inputBox(danger: Bool = false) -> some View {
        self.padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(Color.osSurface2, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(danger ? Color.osDanger.opacity(0.5) : Color.osBorder, lineWidth: 1))
    }
    /// Scheda bianca con bordo.
    func card(_ padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.osSurface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.osBorder, lineWidth: 1))
    }
}

/// Campo di testo semplice con lo stile dell'app.
struct InputField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var caps: TextInputAutocapitalization = .sentences
    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .keyboardType(keyboard)
            .textInputAutocapitalization(caps)
            .inputBox()
    }
}

/// Area di testo multilinea con segnaposto.
struct NoteEditor: View {
    @Binding var text: String
    var placeholder = ""
    var minHeight: CGFloat = 100
    var danger = false
    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .frame(minHeight: minHeight)
            if text.isEmpty && !placeholder.isEmpty {
                Text(placeholder).foregroundStyle(Color.osFaint)
                    .padding(.top, 8).padding(.leading, 5)
                    .allowsHitTesting(false)
            }
        }
        .padding(4)
        .background(Color.osSurface2, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(danger ? Color.osDanger.opacity(0.5) : Color.osBorder, lineWidth: 1))
    }
}

/// Data facoltativa (es. data di nascita).
struct OptionalDateField: View {
    @Binding var date: Date?
    var body: some View {
        HStack(spacing: 8) {
            if let d = date {
                DatePicker("Data", selection: Binding(get: { d }, set: { date = Fmt.noon($0) }), displayedComponents: .date)
                    .labelsHidden()
                Button { date = nil } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.osFaint)
                }
                .buttonStyle(.plain)
            } else {
                Button("Imposta data") {
                    date = Fmt.noon(Calendar.current.date(byAdding: .year, value: -40, to: Date()) ?? Date())
                }
                .buttonStyle(.bordered)
            }
            Spacer(minLength: 0)
        }
    }
}

struct BrandMark: View {
    var size: CGFloat = 28
    var body: some View {
        HStack(spacing: 8) {
            if let img = UIImage(named: "LogoMark") {
                Image(uiImage: img).resizable().scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
            } else {
                Image(systemName: "figure.stand").font(.system(size: size * 0.7, weight: .semibold))
                    .foregroundStyle(Color.osAccent)
            }
            Text("OsteoStudio").font(.system(size: size * 0.68, weight: .bold))
        }
    }
}

struct ToastView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        VStack {
            if let t = app.toastText {
                Text(t)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Color.black.opacity(0.85), in: Capsule())
                    .padding(.bottom, 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: app.toastText)
        .allowsHitTesting(false)
    }
}
