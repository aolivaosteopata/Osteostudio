// OsteoStudio – PDF: consenso informato, informativa privacy, cartella del paziente.
// Pagina A4 con intestazione dello studio (logo facoltativo), testo impaginato su più pagine e piè di pagina.

import UIKit
import CoreText

final class PDFWriter {
    static let page = CGSize(width: 595.28, height: 841.89) // A4 in punti
    let ml: CGFloat = 56
    let mt: CGFloat = 54
    let mb: CGFloat = 64
    var w: CGFloat { Self.page.width - ml * 2 }
    var bottom: CGFloat { Self.page.height - mb }
    var y: CGFloat = 0

    private let footer: String
    private let ctx: UIGraphicsPDFRendererContext
    private var pageNo = 0

    private init(ctx: UIGraphicsPDFRendererContext, footer: String) {
        self.ctx = ctx
        self.footer = footer
    }

    static func make(title: String, footer: String, _ build: (PDFWriter) -> Void) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "OsteoStudio"]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: page), format: format)
        return renderer.pdfData { ctx in
            let writer = PDFWriter(ctx: ctx, footer: footer)
            writer.newPage()
            build(writer)
        }
    }

    static func font(_ size: CGFloat, _ bold: Bool) -> UIFont {
        .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    }

    func newPage() {
        ctx.beginPage()
        pageNo += 1
        y = mt
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.font(8, false), .foregroundColor: UIColor.pdfMuted]
        let fy = Self.page.height - 38
        (footer as NSString).draw(in: CGRect(x: ml, y: fy, width: w - 60, height: 12), withAttributes: attrs)
        let pn = "pag. \(pageNo)" as NSString
        let pw = pn.size(withAttributes: attrs).width
        pn.draw(at: CGPoint(x: ml + w - pw, y: fy), withAttributes: attrs)
    }

    func space(_ h: CGFloat) { y += h }

    func ensure(_ h: CGFloat) {
        if y + h > bottom { newPage() }
    }

    /// Testo a capo automatico, diviso su più pagine se serve.
    func text(_ s: String, size: CGFloat = 10.5, bold: Bool = false, color: UIColor = .pdfText,
              indent: CGFloat = 0, bullet: Bool = false, after: CGFloat = 0, lead: CGFloat = 1.38) {
        guard !s.isEmpty else { y += after; return }
        let para = NSMutableParagraphStyle()
        para.minimumLineHeight = size * lead
        para.maximumLineHeight = size * lead
        para.lineBreakMode = .byWordWrapping
        var str = s
        if bullet {
            str = "•\t" + s
            para.tabStops = [NSTextTab(textAlignment: .left, location: indent + 12)]
            para.defaultTabInterval = 12
            para.firstLineHeadIndent = indent
            para.headIndent = indent + 12
        } else if indent > 0 {
            para.firstLineHeadIndent = indent
            para.headIndent = indent
        }
        let attr = NSAttributedString(string: str, attributes: [
            .font: Self.font(size, bold), .foregroundColor: color, .paragraphStyle: para,
        ])
        let setter = CTFramesetterCreateWithAttributedString(attr as CFAttributedString)
        let total = attr.length
        var start = 0
        var guardCount = 0
        while start < total && guardCount < 400 {
            guardCount += 1
            if bottom - y < size * lead { newPage() }
            var fit = CFRange(location: 0, length: 0)
            let sz = CTFramesetterSuggestFrameSizeWithConstraints(
                setter, CFRange(location: start, length: 0), nil, CGSize(width: w, height: bottom - y), &fit)
            if fit.length <= 0 {
                if y <= mt + 1 { break }
                newPage()
                continue
            }
            let part = attr.attributedSubstring(from: NSRange(location: start, length: fit.length))
            part.draw(with: CGRect(x: ml, y: y, width: w, height: sz.height + size), options: [.usesLineFragmentOrigin], context: nil)
            y += ceil(sz.height)
            start += fit.length
            if start < total { newPage() }
        }
        y += after
    }

    /// Testo su una riga in una posizione precisa (etichette).
    func label(_ s: String, x: CGFloat, y ly: CGFloat, width: CGFloat, size: CGFloat = 9,
               color: UIColor = .pdfMuted, align: NSTextAlignment = .left) {
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.lineBreakMode = .byTruncatingTail
        (s as NSString).draw(in: CGRect(x: x, y: ly, width: width, height: size * 1.5),
                             withAttributes: [.font: Self.font(size, false), .foregroundColor: color, .paragraphStyle: p])
    }

    func rule(_ color: UIColor = .pdfBorder, width lw: CGFloat = 0.5, before: CGFloat = 4, after: CGFloat = 8) {
        y += before
        let path = UIBezierPath()
        path.move(to: CGPoint(x: ml, y: y))
        path.addLine(to: CGPoint(x: ml + w, y: y))
        path.lineWidth = lw
        color.setStroke()
        path.stroke()
        y += after
    }

    func image(_ img: UIImage, width: CGFloat) {
        guard img.size.width > 0 else { return }
        let h = width * img.size.height / img.size.width
        ensure(h)
        img.draw(in: CGRect(x: ml, y: y, width: width, height: h))
        y += h
    }

    func strokeRect(_ r: CGRect) {
        let p = UIBezierPath(roundedRect: r, cornerRadius: 4)
        p.lineWidth = 0.8
        UIColor.pdfBorder.setStroke()
        p.stroke()
    }
}

enum PDFBuilder {
    struct Header { var nome: String; var titolo: String; var piva: String }

    struct ConsentData {
        var header: Header
        var patientText: String
        var signer: String
        var role: String
        var signerCf: String
        var date: Date
        var text: String
        var privacy: String
        var opts: [(String, Bool)]
        var sig: Data?
        var pro: Data?
    }

    enum ConsentPart { case consent, privacy, both }

    // MARK: Parti comuni

    /// Intestazione: logo dello studio (immagine "Logo" del progetto) oppure nome, titolo e P.IVA.
    static func header(_ w: PDFWriter, _ h: Header, useLogo: Bool) {
        if useLogo, let logo = UIImage(named: "Logo"), logo.size.height > 0 {
            let lh: CGFloat = 36
            let lw = lh * logo.size.width / logo.size.height
            w.ensure(lh + 24)
            logo.draw(in: CGRect(x: w.ml, y: w.y, width: lw, height: lh))
            if !h.piva.isEmpty {
                w.label("P.IVA \(h.piva)", x: w.ml, y: w.y + 2, width: w.w, size: 9.5, align: .right)
            }
            w.y += lh
            w.rule(.pdfRule, width: 1, before: 10, after: 14)
            return
        }
        w.text(h.nome, size: 15, bold: true, lead: 1.2)
        let sub = [h.titolo, h.piva.isEmpty ? "" : "P.IVA \(h.piva)"].filter { !$0.isEmpty }.joined(separator: " · ")
        if !sub.isEmpty { w.text(sub, size: 10, color: .pdfMuted) }
        w.rule(.pdfAccent, width: 1, before: 6, after: 14)
    }

    static func blocks(_ w: PDFWriter, _ text: String) {
        for b in ConsentDoc.blocks(text) {
            switch b.kind {
            case .h:
                w.space(8)
                w.text(b.text, size: 12.5, bold: true, after: 4)
            case .h2:
                w.space(5)
                w.text(b.text, size: 10.5, bold: true, color: .pdfAccent, after: 2)
            case .li:
                w.text(b.text, indent: 14, bullet: true, after: 3)
            case .p:
                w.text(b.text, after: 5)
            }
        }
    }

    static func signatureBlock(_ w: PDFWriter, _ c: ConsentData, note: String) {
        w.space(10)
        w.text("Data: \(Fmt.d(c.date))", after: 2)
        if !note.isEmpty { w.text(note, size: 9, color: .pdfMuted, after: 6) }
        let boxW = (w.w - 24) / 2
        let boxH: CGFloat = 92
        w.ensure(boxH + 34)
        var who = "Firma di \(c.signer)"
        if c.role != "paziente" {
            who += " (\(c.role)\(c.signerCf.isEmpty ? "" : ", C.F. \(c.signerCf)"))"
        }
        w.label(who, x: w.ml, y: w.y, width: boxW)
        w.label("Firma del professionista – \(c.header.nome)", x: w.ml + boxW + 24, y: w.y, width: boxW)
        let top = w.y + 16
        let slots: [(Data?, CGFloat)] = [(c.sig, w.ml), (c.pro, w.ml + boxW + 24)]
        for (data, x) in slots {
            let r = CGRect(x: x, y: top, width: boxW, height: boxH)
            w.strokeRect(r)
            if let data, let img = UIImage(data: data), img.size.width > 0, img.size.height > 0 {
                let k = min((boxW - 10) / img.size.width, (boxH - 10) / img.size.height)
                let iw = img.size.width * k, ih = img.size.height * k
                img.draw(in: CGRect(x: x + (boxW - iw) / 2, y: top + (boxH - ih) / 2, width: iw, height: ih))
            }
        }
        w.y = top + boxH + 10
    }

    // MARK: Consenso e informativa

    static func consentPDF(_ c: ConsentData, part: ConsentPart, useLogo: Bool) -> Data {
        let when = "\(Fmt.d(c.date)) alle \(Fmt.hm.string(from: c.date))"
        let footer: String
        switch part {
        case .consent: footer = "Consenso informato firmato il \(when)"
        case .privacy: footer = "Informativa privacy firmata il \(when)"
        case .both: footer = "Consenso informato e informativa privacy firmati il \(when)"
        }
        return PDFWriter.make(title: footer, footer: footer) { w in
            if part != .privacy {
                PDFBuilder.header(w, c.header, useLogo: useLogo)
                w.text("Paziente: \(c.patientText)", size: 10.5, bold: true, after: 8)
                PDFBuilder.blocks(w, c.text)
                if part == .consent {
                    PDFBuilder.signatureBlock(w, c, note: "")
                    return
                }
                w.newPage()
            }
            PDFBuilder.header(w, c.header, useLogo: useLogo)
            w.text("Interessato: \(c.patientText)", size: 10.5, bold: true, after: 8)
            PDFBuilder.blocks(w, c.privacy)
            if !c.opts.isEmpty {
                w.space(8)
                w.text("Consensi facoltativi", size: 11, bold: true, after: 3)
                for (label, ok) in c.opts {
                    let choice = ok ? "ACCONSENTO" : "NON ACCONSENTO"
                    w.text("\(choice) – \(label)", indent: 14, bullet: true, after: 3)
                }
            }
            let note = part == .privacy
                ? "La firma attesta la presa visione dell'informativa e le scelte sopra indicate."
                : "La firma vale per il consenso informato al trattamento e per la presa visione dell'informativa privacy, con le scelte sopra indicate."
            PDFBuilder.signatureBlock(w, c, note: note)
        }
    }

    // MARK: Cartella del paziente

    @MainActor
    static func patientPDF(_ p: Patient, settings st: StudioSettings) -> Data {
        let footer = "Cartella di \(p.displayName) · esportata il \(Fmt.d(Date()))"
        // Le immagini delle mappe si preparano prima di impaginare
        var maps: [String: UIImage] = [:]
        for s in p.allSessions where s.drawingData != nil {
            if let img = BodyMapRenderer.printImage(s.drawingData, width: 600) { maps[s.id] = img }
        }
        let consents = p.sortedConsents
        let cycles = Array(p.sortedCycles.reversed())

        return PDFWriter.make(title: "Cartella \(p.fullName)", footer: footer) { w in
            func section(_ t: String) {
                w.space(10)
                w.text(t.uppercased(), size: 9.5, bold: true, color: .pdfAccent, after: 2)
                w.rule(before: 2, after: 6)
            }
            func kv(_ k: String, _ v: String) {
                let t = v.trimmed
                guard !t.isEmpty else { return }
                w.text(k, size: 9, color: .pdfMuted, lead: 1.3)
                w.text(t, after: 4)
            }

            PDFBuilder.header(w, Header(nome: st.studioNome.isEmpty ? "OsteoStudio" : st.studioNome,
                                        titolo: st.studioTitolo, piva: st.studioPiva), useLogo: st.useLogo)
            w.text(p.displayName, size: 18, bold: true, after: 4, lead: 1.3)

            section("Anagrafica")
            var nascita = ""
            if let d = p.dataNascita {
                nascita = Fmt.d(d)
                if let a = p.age { nascita += " (\(a) anni)" }
            }
            kv("Data e luogo di nascita", [nascita, p.luogoNascita].filter { !$0.isEmpty }.joined(separator: " – "))
            let fields: [(String, String)] = [
                ("Sesso", p.sesso), ("Codice fiscale", p.cf), ("Telefono", p.telefono), ("Email", p.email),
                ("Indirizzo", p.indirizzo), ("Professione", p.professione), ("Medico curante", p.medico),
                ("Inviato da", p.inviatoDa), ("Note", p.note),
            ]
            for (k, v) in fields { kv(k, v) }

            if AnamnesiSpec.items.contains(where: { !p[keyPath: $0.key].trimmed.isEmpty }) {
                section("Anamnesi")
                for item in AnamnesiSpec.items { kv(item.label, p[keyPath: item.key]) }
            }

            section("Consenso informato")
            if consents.isEmpty {
                w.text("Nessun consenso firmato registrato.", after: 4)
            } else {
                let lines = consents.map { c -> String in
                    let role = c.role != "paziente" ? " (\(c.role))" : ""
                    let opts = zip(c.optLabels, c.optValues).map { "\(shortOpt($0.0)) \($0.1 ? "sì" : "no")" }
                    let optsText = opts.isEmpty ? "" : " – facoltativi: " + opts.joined(separator: ", ")
                    return "Firmato il \(Fmt.d(c.date)) da \(c.signer)\(role)\(optsText)"
                }
                w.text(lines.joined(separator: "\n"), after: 4)
            }

            for c in cycles {
                section("Ciclo dal \(Fmt.d(c.start))")
                kv("Motivo della consulenza", c.motivo)
                kv("Sintomi", c.sintomi)
                let ss = Array(c.sortedSessions.reversed())
                for (i, s) in ss.enumerated() {
                    w.space(6)
                    let map = maps[s.id]
                    let mapH: CGFloat = map != nil ? 220 * BodyScene.H / BodyScene.W + 16 : 0
                    w.ensure(min(60 + mapH, PDFWriter.page.height - w.mt - w.mb))
                    let vasText = s.vas.map { "   ·   VAS \($0)/10" } ?? ""
                    w.text("Seduta n° \(i + 1) – \(Fmt.long.string(from: s.date))\(vasText)", size: 11, bold: true, after: 2)
                    if !s.text.isEmpty { w.text(s.text, after: 4) }
                    if let map {
                        w.space(4)
                        w.image(map, width: 220)
                        w.text("Rosso: dolore · Arancio: tensione · Blu: zona trattata", size: 8, color: .pdfMuted, after: 4)
                    }
                }
            }
        }
    }
}
