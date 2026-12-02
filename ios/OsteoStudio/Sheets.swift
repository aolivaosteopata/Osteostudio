// OsteoStudio – finestre: nuovo paziente, scelta del ciclo, ciclo di trattamento.

import SwiftUI
import SwiftData

struct NewPatientSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var nome = ""
    @State private var cognome = ""
    @State private var nascita: Date? = nil
    @State private var telefono = ""
    @State private var error = ""
    @FocusState private var focusNome: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome *", text: $nome).focused($focusNome)
                    TextField("Cognome *", text: $cognome)
                    LabeledContent("Data di nascita") { OptionalDateField(date: $nascita) }
                    TextField("Telefono", text: $telefono).keyboardType(.phonePad)
                }
                if !error.isEmpty {
                    Text(error).foregroundStyle(Color.osDanger)
                }
            }
            .navigationTitle("Nuovo paziente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Crea") { create() }.keyboardShortcut(.defaultAction)
                }
            }
            .onAppear { after(0.3) { focusNome = true } }
        }
    }

    private func create() {
        let n = nome.trimmed, c = cognome.trimmed
        guard !n.isEmpty else { error = "Compila: Nome"; return }
        guard !c.isEmpty else { error = "Compila: Cognome"; return }
        let p = Patient()
        p.nome = n
        p.cognome = c
        p.dataNascita = nascita
        p.telefono = telefono.trimmed
        context.insert(p)
        try? context.save()
        app.query = ""
        app.openPatient(p.id)
        dismiss()
        app.toast("Paziente creato")
    }
}

/// A quale ciclo appartiene la seduta? Il più recente è già evidenziato (Invio), oppure se ne apre uno nuovo.
struct ChooseCycleSheet: View {
    enum Choice {
        case existing(TreatmentCycle)
        case new
    }
    let patient: Patient
    let title: String
    let currentID: String?
    let onPick: (Choice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let cycles = patient.sortedCycles
        let defaultID = currentID ?? cycles.first?.id
        NavigationStack {
            List {
                Section {
                    ForEach(cycles) { c in
                        let n = c.sessions.count
                        Button {
                            onPick(.existing(c))
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(c.motivo.isEmpty ? "Motivo non indicato" : c.motivo)
                                        .font(.headline).foregroundStyle(Color.osText)
                                    Text("dal \(Fmt.d(c.start)) · \(nSed(n))\(n > 0 ? " · ultima \(Fmt.d(c.lastDate))" : "")")
                                        .font(.footnote).foregroundStyle(Color.osMuted)
                                }
                                Spacer()
                                if c.id == currentID {
                                    Chip("attuale")
                                } else if currentID == nil && c.id == cycles.first?.id {
                                    Chip("più recente", .accent)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .keyboardShortcut(c.id == defaultID ? .defaultAction : nil)
                    }
                    Button {
                        onPick(.new)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Nuovo ciclo").font(.headline)
                                Text("Nuovo motivo di consulenza").font(.footnote).foregroundStyle(Color.osMuted)
                            }
                        } icon: {
                            Image(systemName: "plus.circle.fill")
                        }
                    }
                } header: {
                    Text("A quale ciclo di trattamento appartiene la seduta?")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
            }
        }
    }
}

/// Nuovo ciclo o modifica: motivo della consulenza, sintomi, data di inizio.
struct CycleFormSheet: View {
    let cycle: TreatmentCycle?
    let onSave: (String, String, Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var motivo: String
    @State private var sintomi: String
    @State private var start: Date
    @State private var error = ""
    @FocusState private var focusMotivo: Bool

    init(cycle: TreatmentCycle?, onSave: @escaping (String, String, Date) -> Void) {
        self.cycle = cycle
        self.onSave = onSave
        _motivo = State(initialValue: cycle?.motivo ?? "")
        _sintomi = State(initialValue: cycle?.sintomi ?? "")
        _start = State(initialValue: cycle?.start ?? Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                if cycle == nil {
                    Text("Motivo e sintomi restano visibili in ogni seduta del ciclo.")
                        .font(.footnote).foregroundStyle(Color.osMuted)
                }
                Section("Motivo della consulenza *") {
                    TextField("Es. lombalgia dopo sforzo", text: $motivo).focused($focusMotivo)
                }
                Section("Sintomi") {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $sintomi).frame(minHeight: 130)
                        if sintomi.isEmpty {
                            Text("Sede, caratteristiche, insorgenza, fattori che peggiorano o alleviano…")
                                .foregroundStyle(Color.osFaint).padding(.top, 8).padding(.leading, 4)
                                .allowsHitTesting(false)
                        }
                    }
                }
                Section {
                    DatePicker("Inizio", selection: $start, displayedComponents: .date)
                }
                if !error.isEmpty {
                    Text(error).foregroundStyle(Color.osDanger)
                }
            }
            .navigationTitle(cycle == nil ? "Nuovo ciclo di trattamento" : "Modifica ciclo di trattamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        guard !motivo.trimmed.isEmpty else { error = "Compila: Motivo della consulenza"; return }
                        onSave(motivo.trimmed, sintomi.trimmed, start)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear { after(0.3) { focusMotivo = true } }
        }
    }
}
