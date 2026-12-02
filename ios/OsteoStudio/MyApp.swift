// OsteoStudio per iPad – punto di avvio dell'app.
// Sostituisce il file MyApp.swift creato da Swift Playgrounds.

import SwiftUI
import SwiftData

@main
struct MyApp: App {
    @State private var app = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(app)
                .environment(\.locale, Locale(identifier: "it_IT"))
                .tint(Color.osAccent)
        }
        // Database locale dell'iPad (SwiftData): pazienti, cicli, sedute, consensi.
        .modelContainer(for: [Patient.self, TreatmentCycle.self, TreatmentSession.self, ConsentRecord.self])
    }
}
