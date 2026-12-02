# OsteoStudio per iPad (SwiftUI)

Versione nativa della web app OsteoStudio, da creare con **Swift Playgrounds** sull'iPad.

- Richiede **iPadOS 18 o successivo** e **Swift Playgrounds 4.6 o successivo**.
- Usa solo librerie di sistema: SwiftUI, SwiftData, PencilKit, Charts e CryptoKit. Non serve nessun pacchetto esterno.

## 1. Crea il progetto

1. Apri Swift Playgrounds e tocca **+ → App**.
2. Rinomina il progetto in **OsteoStudio**.
3. Il progetto contiene già due file, `MyApp.swift` e `ContentView.swift`. **Sostituisci tutto il loro contenuto** con quello dei file omonimi di questa cartella.
4. Per ogni altro file `.swift` di questa cartella:
   - tocca **+ → Nuovo file**;
   - dagli **esattamente** lo stesso nome;
   - incolla il contenuto.

| File | Cosa contiene |
|---|---|
| `MyApp.swift` | Avvio dell'app e database SwiftData |
| `ContentView.swift` | PIN all'apertura, barra in alto, sezioni, scorciatoie da tastiera |
| `Models.swift` | Dati: Paziente, Ciclo, Seduta, Consenso (SwiftData) |
| `AppState.swift` | Impostazioni (UserDefaults), PIN, blocco automatico, navigazione |
| `Utilities.swift` | Colori chiaro/scuro, formati di data ed euro, codice fiscale, componenti grafici |
| `FileHelpers.swift` | Salva in File (SSD), condivisione, rilevamento dell'inattività |
| `Sheets.swift` | Finestre per nuovo paziente, scelta del ciclo e ciclo di trattamento |
| `LockView.swift` | Tastierino del PIN |
| `PatientsView.swift` | Elenco pazienti, scheda paziente, sedute, anagrafica, anamnesi, consensi |
| `SessionEditorView.swift` | Seduta a tutto schermo con VAS, note, pagamento e storico |
| `BodyMap.swift` | Mappa corporea con Apple Pencil (PencilKit) |
| `SignaturePad.swift` | Firma con Apple Pencil |
| `ConsentView.swift` | Consenso informato e privacy con firma |
| `ConsentTexts.swift` | Testi predefiniti di consenso, privacy e consensi facoltativi |
| `PDFBuilder.swift` | PDF di consenso, informativa e cartella paziente |
| `PaymentsView.swift` | Pagamenti ed esportazione CSV |
| `SettingsView.swift` | Impostazioni |
| `Archive.swift` | Archivio su SSD e importazione dei dati della web app |

## 2. Aggiungi le immagini (facoltativo ma consigliato)

Le immagini sono nella cartella `Immagini`.

- `Logo.jpg` è il logo per l'intestazione dei PDF. Aggiungilo al progetto e chiamalo **Logo**.
- `LogoMark.png` è il simbolo nella barra in alto. Chiamalo **LogoMark**.
- `IconaApp.png` è l'icona dell'app: impostala da **Impostazioni app → Icona**.

Se mancano, l'app funziona lo stesso: nei PDF l'intestazione diventa testo (nome, titolo, P.IVA) e nella barra compare un simbolo di sistema.

## 3. Avvia e installa

- Tocca **▶︎ Esegui** per provarla.
- Per averla sulla schermata Home come app vera e propria, pubblicala con **App Store Connect → TestFlight** dal menu del progetto. Serve un account Apple Developer.

## 4. Portare i dati dalla web app

1. Nella web app vai in **Impostazioni → Archivia su SSD** e salva il file `OsteoStudio-archivio-….json`.
2. Nell'app iPad tocca **Impostazioni → Apri archivio** e scegli quel file.

Vengono importati pazienti, cicli, sedute, pagamenti e consensi. Le mappe corporee vengono convertite in disegni PencilKit.

Alcune cose non passano:
- i tratti di **gomma** delle vecchie mappe;
- il **PIN**: va creato di nuovo al primo avvio;
- la **firma del professionista**: va ridisegnata in Impostazioni → Studio.

Si aprono anche gli archivi cifrati delle prime versioni: l'app chiede la password.

## Dove sono salvati i dati

- **Pazienti, cicli, sedute, consensi**: database SwiftData nell'app, solo su questo iPad.
- **Impostazioni, testi, PIN** (solo l'impronta PBKDF2, non il PIN in chiaro) e **firma del professionista**: UserDefaults.
- **PDF e archivi**: generati in una cartella temporanea, salvati sull'SSD con *Salva in File* e poi cancellati dall'iPad.

L'archivio creato dall'app iPad ha lo stesso formato di quello della web app. La web app lo apre, ma le mappe corporee disegnate sull'iPad restano visibili solo nell'app iPad.

## Corrispondenza con la web app

| Web app | App iPad |
|---|---|
| IndexedDB | SwiftData |
| `localStorage` / kv | UserDefaults |
| Canvas mappa corporea | PencilKit (Penna, Aerografo, Gomma, Annulla/Ripeti) |
| Firma su canvas | PencilKit (Sfera = penna, Stilografica = pennino) |
| Generatore PDF interno | UIGraphicsPDFRenderer |
| Grafico VAS in SVG | Swift Charts |
| Condivisione / download | Salva in File (scelta della cartella sull'SSD) e foglio di condivisione |
