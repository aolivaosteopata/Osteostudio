// OsteoStudio – pagamenti: incassi del mese e dell'anno, da saldare, da fatturare, esportazione CSV.

import SwiftUI
import SwiftData

struct PaymentsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var sessions: [TreatmentSession]
    @State private var share: ShareItem?
    @State private var groupAction: GroupAction?

    struct GroupAction {
        let patientName: String
        let list: [TreatmentSession]
        let invoice: Bool
    }

    private func total(_ l: [TreatmentSession]) -> Double { l.reduce(0) { $0 + ($1.fee ?? 0) } }

    var body: some View {
        let cal = Calendar.current
        let m = app.payMonth
        let inMonthAll = sessions.filter { cal.isDate($0.date, equalTo: m, toGranularity: .month) }
        let inMonth = inMonthAll.filter { $0.billable }.sorted { $0.date > $1.date }
        let freeMonth = inMonthAll.filter { $0.free }.count
        let paid = inMonth.filter { $0.paid }
        let unpaid = inMonth.filter { !$0.paid }
        let toInvoice = inMonth.filter { !$0.invoiced }
        let year = sessions.filter { cal.isDate($0.date, equalTo: m, toGranularity: .year) && $0.billable && $0.paid }
        let byMethod = Dictionary(grouping: paid, by: { $0.method }).mapValues { total($0) }
        let methodParts: [String] = byMethod.keys.sorted().map { k in "\(PayMethod.label(k)) \(Fmt.eur(byMethod[k]))" }
        let methodLine: String = methodParts.isEmpty ? nSed(paid.count) : methodParts.joined(separator: " · ")
        let unpaidGroups = groups(sessions.filter { $0.billable && !$0.paid })
        let invoiceGroups = groups(sessions.filter { $0.billable && !$0.invoiced })

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(m)
                HStack(spacing: 12) {
                    stat("Incassato nel mese", Fmt.eur(total(paid)), methodLine)
                    stat("Da incassare nel mese", Fmt.eur(total(unpaid)), nSed(unpaid.count), warn: !unpaid.isEmpty)
                    stat("Da fatturare nel mese", Fmt.eur(total(toInvoice)), nSed(toInvoice.count), warn: !toInvoice.isEmpty)
                    stat("Incassato nel \(cal.component(.year, from: m))", Fmt.eur(total(year)), nSed(year.count))
                }
                monthTable(inMonth)
                if freeMonth > 0 {
                    Text("Sedute gratuite (casi clinici del corso) nel mese: **\(freeMonth)**")
                        .font(.footnote).foregroundStyle(Color.osMuted)
                }

                Text("Da saldare (tutti i mesi)").font(.title3.bold()).padding(.top, 10)
                if unpaidGroups.isEmpty {
                    Text("Nessun pagamento in sospeso. 👍").foregroundStyle(Color.osMuted)
                } else {
                    groupTable(unpaidGroups, buttonTitle: "Segna tutto pagato", invoice: false)
                }

                Text("Da fatturare (tutti i mesi)").font(.title3.bold()).padding(.top, 10)
                if invoiceGroups.isEmpty {
                    Text("Nessuna fattura da emettere.").foregroundStyle(Color.osMuted)
                } else {
                    groupTable(invoiceGroups, buttonTitle: "Segna fatturate", invoice: true)
                }
            }
            .frame(maxWidth: 1000)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $share) { item in ShareSheet(items: item.urls) }
        .alert(groupAction?.invoice == true ? "Segna come fatturate" : "Segna come pagate",
               isPresented: Binding(get: { groupAction != nil }, set: { if !$0 { groupAction = nil } })) {
            Button(groupAction?.invoice == true ? "Segna fatturate" : "Segna pagate") {
                if let g = groupAction {
                    for s in g.list {
                        if g.invoice { s.invoiced = true } else { s.paid = true }
                        s.updatedAt = Date()
                    }
                    try? context.save()
                }
                groupAction = nil
            }
            Button("Annulla", role: .cancel) { groupAction = nil }
        } message: {
            if let g = groupAction {
                Text("\(nSed(g.list.count)) di \(g.patientName) per un totale di \(Fmt.eur(total(g.list))).")
            }
        }
    }

    // MARK: Parti

    private func header(_ m: Date) -> some View {
        let isCurrent = Calendar.current.isDate(m, equalTo: Date(), toGranularity: .month)
        return HStack(spacing: 10) {
            Text("Pagamenti").font(.largeTitle.bold())
            Spacer()
            Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(.bordered)
            Text(Fmt.monthYear.string(from: m).capitalized).font(.title3.bold()).frame(minWidth: 180)
            Button { shiftMonth(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(.bordered)
            if !isCurrent { Button("Oggi") { app.payMonth = Date() }.buttonStyle(.bordered) }
            Button { exportCSV() } label: { Label("CSV", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered)
        }
    }

    private func stat(_ k: String, _ v: String, _ s: String, warn: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k).font(.footnote.weight(.semibold)).foregroundStyle(Color.osMuted)
            Text(v).font(.title.bold()).foregroundStyle(warn ? Color.osWarn : Color.osText)
            Text(s).font(.caption).foregroundStyle(Color.osMuted).lineLimit(2)
        }
        .card(16)
    }

    private func monthTable(_ list: [TreatmentSession]) -> some View {
        VStack(spacing: 0) {
            if list.isEmpty {
                Text("Nessuna seduta con importo in questo mese.").foregroundStyle(Color.osMuted)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
            } else {
                HStack {
                    Text("Data").frame(width: 100, alignment: .leading)
                    Text("Paziente").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Metodo").frame(width: 120, alignment: .leading)
                    Text("Importo").frame(width: 90, alignment: .trailing)
                    Text("Pagamento").frame(width: 120, alignment: .trailing)
                    Text("Fattura").frame(width: 120, alignment: .trailing)
                }
                .font(.footnote.weight(.semibold)).foregroundStyle(Color.osMuted)
                .padding(.vertical, 8)
                Divider()
                ForEach(list) { s in
                    HStack {
                        Text(Fmt.d(s.date)).frame(width: 100, alignment: .leading)
                        Button(s.patient?.fullName ?? "—") {
                            if let id = s.patient?.id { app.openPatient(id) }
                        }
                        .buttonStyle(.borderless)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(PayMethod.label(s.method)).foregroundStyle(Color.osMuted).frame(width: 120, alignment: .leading)
                        Text(Fmt.eur(s.fee)).monospacedDigit().frame(width: 90, alignment: .trailing)
                        Button {
                            s.paid.toggle(); s.updatedAt = Date(); try? context.save()
                        } label: { Chip(s.paid ? "Pagata" : "Da saldare", s.paid ? .ok : .warn) }
                            .buttonStyle(.plain).frame(width: 120, alignment: .trailing)
                        Button {
                            s.invoiced.toggle(); s.updatedAt = Date(); try? context.save()
                        } label: { Chip(s.invoiced ? "Emessa" : "Da emettere", s.invoiced ? .ok : .warn) }
                            .buttonStyle(.plain).frame(width: 120, alignment: .trailing)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 8)
                    Divider()
                }
            }
        }
        .card(14)
    }

    private struct PatientGroup: Identifiable {
        let id: String
        let name: String
        let list: [TreatmentSession]
    }

    private func groups(_ list: [TreatmentSession]) -> [PatientGroup] {
        Dictionary(grouping: list, by: { $0.patient?.id ?? "" })
            .map { pid, ss in
                PatientGroup(id: pid, name: ss.first?.patient?.fullName ?? "—", list: ss.sorted { $0.date < $1.date })
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func groupTable(_ groups: [PatientGroup], buttonTitle: String, invoice: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(groups) { g in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Button(g.name) { app.openPatient(g.id) }.buttonStyle(.borderless)
                        Text(g.list.map { Fmt.d($0.date) }.joined(separator: ", "))
                            .font(.caption).foregroundStyle(Color.osFaint)
                    }
                    Spacer()
                    Text(Fmt.eur(total(g.list))).font(.headline).monospacedDigit()
                    Button {
                        groupAction = GroupAction(patientName: g.name, list: g.list, invoice: invoice)
                    } label: { Label(buttonTitle, systemImage: "checkmark") }
                        .buttonStyle(.bordered).controlSize(.small)
                }
                .padding(.vertical, 10)
                if g.id != groups.last?.id { Divider() }
            }
        }
        .card(14)
    }

    // MARK: Azioni

    private func shiftMonth(_ delta: Int) {
        app.payMonth = Calendar.current.date(byAdding: .month, value: delta, to: app.payMonth) ?? app.payMonth
    }

    private func exportCSV() {
        let m = app.payMonth
        let cal = Calendar.current
        var rows: [[String]] = [["Data", "Cognome", "Nome", "Codice fiscale", "Importo", "Metodo", "Pagamento", "Fattura"]]
        let list = sessions.filter { cal.isDate($0.date, equalTo: m, toGranularity: .month) && $0.billable }
            .sorted { $0.date < $1.date }
        for s in list {
            let p = s.patient
            rows.append([Fmt.d(s.date), p?.cognome ?? "", p?.nome ?? "", p?.cf ?? "", Fmt.amount(s.fee),
                         PayMethod.label(s.method), s.paid ? "Pagata" : "Da saldare", s.invoiced ? "Emessa" : "Da emettere"])
        }
        let csv = "\u{FEFF}" + rows.map { r in
            r.map { "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" }.joined(separator: ";")
        }.joined(separator: "\r\n")
        if let url = TempFiles.write(Data(csv.utf8), name: "Incassi \(Fmt.month.string(from: m)).csv") {
            share = ShareItem(urls: [url])
        }
    }
}
