import SwiftUI
import AVFoundation
import UIKit

// MARK: - Smorfia napoletana

let smorfia: [Int: String] = [
    1: "L'Italia", 2: "'A criatura", 3: "'A jatta", 4: "'O puorco", 5: "'A mano",
    6: "Chella ca guarda 'nterra", 7: "'O vasetto", 8: "'A Madonna", 9: "'A figliata",
    10: "'E fasule", 11: "'E suricille", 12: "'E surdate", 13: "Sant'Antonio",
    14: "'O mbriaco", 15: "'O guaglione", 16: "'O culo", 17: "'A disgrazia",
    18: "'O sanghe", 19: "'A resata", 20: "'A festa", 21: "'A femmena annura",
    22: "'O pazzo", 23: "'O scemo", 24: "'E gguardie", 25: "Natale",
    26: "Nanninella", 27: "'O cantero", 28: "'E zizze", 29: "'O pate d''e ccriature",
    30: "'E palle d''o tenente", 31: "'O padrone 'e casa", 32: "'O capitone",
    33: "L'anne 'e Cristo", 34: "'A capa", 35: "L'auciello", 36: "'E castagnelle",
    37: "'O monaco", 38: "'E mazzate", 39: "'A funa 'ncanna", 40: "'A paposcia",
    41: "'O curtiello", 42: "'O ccafè", 43: "'A femmena 'o balcone", 44: "'E ccancelle",
    45: "'O vino buono", 46: "'E denare", 47: "'O muorto", 48: "'O muorto che parla",
    49: "'O piezzo 'e carne", 50: "'O ppane", 51: "'O ciardino", 52: "'A mamma",
    53: "'O viecchio", 54: "'O cappiello", 55: "'A museca", 56: "'A caruta",
    57: "'O scartellato", 58: "'O paccotto", 59: "'E pile", 60: "'O lamiento",
    61: "'O cacciatore", 62: "'O muorto acciso", 63: "'A sposa", 64: "'A sciammeria",
    65: "'O chianto", 66: "'E ddoje zetelle", 67: "'O purpo int''a chitarra",
    68: "'A zuppa cotta", 69: "Sott' e 'ncoppa", 70: "'O palazzo",
    71: "L'ommo 'e merda", 72: "'A maraviglia", 73: "'O spitale", 74: "'A rotta",
    75: "Pulcinella", 76: "'A funtana", 77: "'E diavule", 78: "'A bella figliola",
    79: "'O mariuolo", 80: "'A vocca", 81: "'E sciure", 82: "'A tavula 'mbandita",
    83: "'O maletiempo", 84: "'A cchiesa", 85: "L'anema 'o priatorio",
    86: "'A puteca", 87: "'E perucchie", 88: "'E casecavalle", 89: "'A vecchia",
    90: "'A paura"
]

// MARK: - Partita

@MainActor
final class Partita: ObservableObject {
    @Published var estratti: [Int] = []
    @Published var numeroInRotazione: Int?
    @Published var inEstrazione = false
    @Published var automaticaAttiva = false
    var intervalloSecondi = 5
    private var compitoAutomatico: Task<Void, Never>?
    private var vocePerAutomatica = true
    private var smorfiaPerAutomatica = false

    private let synthesizer = AVSpeechSynthesizer()
    private let chiaveSalvataggio = "numeriEstratti"

    var corrente: Int? { estratti.last }
    var finita: Bool { estratti.count >= 90 }

    init() {
        if let salvati = UserDefaults.standard.string(forKey: chiaveSalvataggio) {
            estratti = salvati.split(separator: ",").compactMap { Int($0) }
        }
    }

    private func salva() {
        let testo = estratti.map(String.init).joined(separator: ",")
        UserDefaults.standard.set(testo, forKey: chiaveSalvataggio)
    }

    func estrai(voceAttiva: Bool, annunciaSmorfia: Bool) {
        guard !inEstrazione, !finita else { return }
        let rimasti = (1...90).filter { !estratti.contains($0) }
        guard let finale = rimasti.randomElement() else { return }

        inEstrazione = true
        Task {
            for _ in 0..<12 {
                numeroInRotazione = rimasti.randomElement()
                try? await Task.sleep(nanoseconds: 55_000_000)
            }
            estratti.append(finale)
            numeroInRotazione = nil
            inEstrazione = false
            salva()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if voceAttiva {
                parla(numero: finale, annunciaSmorfia: annunciaSmorfia)
            }
            if finita {
                fermaAutomatica()
            }
        }
    }

    func annullaUltimo() {
        guard !inEstrazione, !estratti.isEmpty else { return }
        fermaAutomatica()
        estratti.removeLast()
        salva()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func nuova() {
        guard !inEstrazione else { return }
        fermaAutomatica()
        estratti = []
        numeroInRotazione = nil
        salva()
        fermaVoce()
    }

    func aggiornaImpostazioni(voceAttiva: Bool, annunciaSmorfia: Bool) {
        vocePerAutomatica = voceAttiva
        smorfiaPerAutomatica = annunciaSmorfia
    }

    func avviaAutomatica(voceAttiva: Bool, annunciaSmorfia: Bool) {
        guard !automaticaAttiva, !finita else { return }
        aggiornaImpostazioni(voceAttiva: voceAttiva,
                             annunciaSmorfia: annunciaSmorfia)
        automaticaAttiva = true
        compitoAutomatico = Task {
            while !Task.isCancelled && !finita {
                estrai(voceAttiva: vocePerAutomatica,
                       annunciaSmorfia: smorfiaPerAutomatica)
                let attesa = UInt64(max(2, intervalloSecondi)) * 1_000_000_000
                try? await Task.sleep(nanoseconds: attesa)
            }
            automaticaAttiva = false
        }
    }

    func fermaAutomatica() {
        compitoAutomatico?.cancel()
        compitoAutomatico = nil
        automaticaAttiva = false
    }

    func ripeti(annunciaSmorfia: Bool) {
        guard let corrente else { return }
        parla(numero: corrente, annunciaSmorfia: annunciaSmorfia)
    }

    func fermaVoce() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func parla(numero: Int, annunciaSmorfia: Bool) {
        synthesizer.stopSpeaking(at: .immediate)
        var testo = "Numero \(numero)"
        if annunciaSmorfia, let nome = smorfia[numero] {
            testo += ". \(nome)"
        }
        let frase = AVSpeechUtterance(string: testo)
        frase.voice = AVSpeechSynthesisVoice(language: "it-IT")
        frase.rate = 0.48
        synthesizer.speak(frase)
    }
}


// MARK: - Temi

struct TemaTombola: Identifiable {
    let id: String
    let nome: String
    let sfondoAlto: Color
    let sfondoBasso: Color
    let accento: Color
    let accentoTesto: Color
    let evidenzia: Color
    let evidenziaTesto: Color
    let estratto: Color
    let estrattoTesto: Color
    let palla: Color
    let pallaTesto: Color
    let anello: Color
    let testo: Color
    let testoSecondario: Color
    let superficie: Color
    let cella: Color
    let cellaTesto: Color

    static let tutti: [TemaTombola] = [
        TemaTombola(
            id: "classica", nome: "Classica",
            sfondoAlto: Color(red: 0.04, green: 0.24, blue: 0.18),
            sfondoBasso: Color(red: 0.02, green: 0.14, blue: 0.11),
            accento: Color(red: 1.0, green: 0.77, blue: 0.0),
            accentoTesto: .black,
            evidenzia: Color(red: 0.78, green: 0.12, blue: 0.12),
            evidenziaTesto: .white,
            estratto: Color(red: 1.0, green: 0.77, blue: 0.0),
            estrattoTesto: .black,
            palla: .white,
            pallaTesto: Color(red: 0.78, green: 0.12, blue: 0.12),
            anello: Color(red: 0.78, green: 0.12, blue: 0.12),
            testo: .white,
            testoSecondario: Color.white.opacity(0.75),
            superficie: Color.white.opacity(0.14),
            cella: Color.white.opacity(0.09),
            cellaTesto: Color.white.opacity(0.55)),
        TemaTombola(
            id: "notteOro", nome: "Notte Oro",
            sfondoAlto: Color(red: 0.06, green: 0.07, blue: 0.11),
            sfondoBasso: Color(red: 0.03, green: 0.03, blue: 0.06),
            accento: Color(red: 0.91, green: 0.77, blue: 0.43),
            accentoTesto: Color(red: 0.06, green: 0.07, blue: 0.11),
            evidenzia: .white,
            evidenziaTesto: Color(red: 0.06, green: 0.07, blue: 0.11),
            estratto: Color(red: 0.91, green: 0.77, blue: 0.43),
            estrattoTesto: Color(red: 0.06, green: 0.07, blue: 0.11),
            palla: Color(red: 0.09, green: 0.10, blue: 0.15),
            pallaTesto: Color(red: 0.91, green: 0.77, blue: 0.43),
            anello: Color(red: 0.91, green: 0.77, blue: 0.43),
            testo: .white,
            testoSecondario: Color.white.opacity(0.75),
            superficie: Color.white.opacity(0.12),
            cella: Color.white.opacity(0.08),
            cellaTesto: Color.white.opacity(0.55)),
        TemaTombola(
            id: "chiara", nome: "Chiara",
            sfondoAlto: Color(red: 0.98, green: 0.95, blue: 0.89),
            sfondoBasso: Color(red: 0.95, green: 0.89, blue: 0.78),
            accento: Color(red: 0.70, green: 0.13, blue: 0.13),
            accentoTesto: .white,
            evidenzia: Color(red: 0.70, green: 0.13, blue: 0.13),
            evidenziaTesto: .white,
            estratto: Color(red: 1.0, green: 0.77, blue: 0.0),
            estrattoTesto: .black,
            palla: .white,
            pallaTesto: Color(red: 0.70, green: 0.13, blue: 0.13),
            anello: Color(red: 0.70, green: 0.13, blue: 0.13),
            testo: Color(red: 0.25, green: 0.20, blue: 0.15),
            testoSecondario: Color(red: 0.45, green: 0.38, blue: 0.30),
            superficie: Color.black.opacity(0.08),
            cella: Color.black.opacity(0.06),
            cellaTesto: Color(red: 0.50, green: 0.44, blue: 0.36)),
        TemaTombola(
            id: "natale", nome: "Natale",
            sfondoAlto: Color(red: 0.45, green: 0.05, blue: 0.07),
            sfondoBasso: Color(red: 0.25, green: 0.02, blue: 0.04),
            accento: Color(red: 1.0, green: 0.84, blue: 0.35),
            accentoTesto: Color(red: 0.25, green: 0.02, blue: 0.04),
            evidenzia: Color(red: 0.10, green: 0.45, blue: 0.25),
            evidenziaTesto: .white,
            estratto: Color(red: 1.0, green: 0.84, blue: 0.35),
            estrattoTesto: .black,
            palla: .white,
            pallaTesto: Color(red: 0.70, green: 0.08, blue: 0.10),
            anello: Color(red: 1.0, green: 0.84, blue: 0.35),
            testo: .white,
            testoSecondario: Color.white.opacity(0.80),
            superficie: Color.white.opacity(0.14),
            cella: Color.white.opacity(0.10),
            cellaTesto: Color.white.opacity(0.60)),
        TemaTombola(
            id: "bluMare", nome: "Blu Mare",
            sfondoAlto: Color(red: 0.02, green: 0.20, blue: 0.38),
            sfondoBasso: Color(red: 0.01, green: 0.10, blue: 0.24),
            accento: Color(red: 0.35, green: 0.80, blue: 1.0),
            accentoTesto: Color(red: 0.01, green: 0.10, blue: 0.24),
            evidenzia: Color(red: 1.0, green: 0.55, blue: 0.15),
            evidenziaTesto: .white,
            estratto: Color(red: 0.35, green: 0.80, blue: 1.0),
            estrattoTesto: Color(red: 0.01, green: 0.10, blue: 0.24),
            palla: .white,
            pallaTesto: Color(red: 0.02, green: 0.30, blue: 0.60),
            anello: Color(red: 1.0, green: 0.55, blue: 0.15),
            testo: .white,
            testoSecondario: Color.white.opacity(0.80),
            superficie: Color.white.opacity(0.14),
            cella: Color.white.opacity(0.10),
            cellaTesto: Color.white.opacity(0.60))
    ]
}

// MARK: - Schermata

struct ContentView: View {
    @StateObject private var partita = Partita()
    @AppStorage("voceAttiva") private var voceAttiva = true
    @AppStorage("annunciaSmorfia") private var annunciaSmorfia = false
    @State private var mostraConfermaNuova = false
    @AppStorage("intervalloAutomatica") private var intervalloAutomatica = 5
    @AppStorage("temaScelto") private var temaScelto = "classica"

    private var tema: TemaTombola {
        TemaTombola.tutti.first { $0.id == temaScelto } ?? TemaTombola.tutti[0]
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [tema.sfondoAlto, tema.sfondoBasso],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 10) {
                intestazione
                palla
                didascalia
                pulsanteEstrai
                pulsantiSecondari
                rigaAutomatica
                interruttori
                ultimiEstratti
                tabellone
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            partita.intervalloSecondi = intervalloAutomatica
            partita.aggiornaImpostazioni(voceAttiva: voceAttiva,
                                         annunciaSmorfia: annunciaSmorfia)
        }
        .onChange(of: intervalloAutomatica) { nuovo in
            partita.intervalloSecondi = nuovo
        }
        .onChange(of: annunciaSmorfia) { _ in
            partita.aggiornaImpostazioni(voceAttiva: voceAttiva,
                                         annunciaSmorfia: annunciaSmorfia)
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: voceAttiva) { attiva in
            if !attiva { partita.fermaVoce() }
            partita.aggiornaImpostazioni(voceAttiva: voceAttiva,
                                         annunciaSmorfia: annunciaSmorfia)
        }
        .alert("Nuova partita?", isPresented: $mostraConfermaNuova) {
            Button("Annulla", role: .cancel) { }
            Button("Ricomincia", role: .destructive) { partita.nuova() }
        } message: {
            Text("Tutti i numeri estratti verranno cancellati.")
        }
    }

    private var intestazione: some View {
        HStack {
            Text("TOMBOLA")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .tracking(4)
                .foregroundColor(tema.accento)
            Spacer()
            Menu {
                ForEach(TemaTombola.tutti) { t in
                    Button {
                        temaScelto = t.id
                    } label: {
                        if t.id == temaScelto {
                            Label(t.nome, systemImage: "checkmark")
                        } else {
                            Text(t.nome)
                        }
                    }
                }
            } label: {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 17))
                    .foregroundColor(tema.testo)
                    .frame(width: 38, height: 32)
                    .background(tema.superficie)
                    .clipShape(Capsule())
            }
            Text("\(partita.estratti.count) / 90")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(tema.testo)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(tema.superficie)
                .clipShape(Capsule())
        }
    }

    private var palla: some View {
        let mostrato = partita.numeroInRotazione ?? partita.corrente
        return ZStack {
            Circle()
                .fill(tema.palla)
                .overlay(Circle().stroke(tema.anello, lineWidth: 6))
                .shadow(color: .black.opacity(0.35), radius: 10, y: 5)
            Text(mostrato.map(String.init) ?? "?")
                .font(.system(size: 62, weight: .heavy, design: .rounded))
                .foregroundColor(tema.pallaTesto)
        }
        .frame(width: 148, height: 148)
        .scaleEffect(partita.inEstrazione ? 1.05 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.6),
                   value: partita.inEstrazione)
    }

    private var didascalia: some View {
        Group {
            if partita.inEstrazione {
                Text("…")
            } else if let corrente = partita.corrente {
                Text("\(corrente) · \(smorfia[corrente] ?? "")")
            } else {
                Text("Premi ESTRAI NUMERO")
            }
        }
        .font(.system(size: 19, weight: .semibold, design: .rounded))
        .italic()
        .foregroundColor(tema.accento)
        .frame(height: 24)
    }

    private var pulsanteEstrai: some View {
        Button {
            partita.estrai(voceAttiva: voceAttiva,
                           annunciaSmorfia: annunciaSmorfia)
        } label: {
            Text(partita.finita ? "PARTITA FINITA" : "ESTRAI NUMERO")
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .foregroundColor(tema.accentoTesto)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(tema.accento)
                .cornerRadius(14)
        }
        .disabled(partita.inEstrazione || partita.finita || partita.automaticaAttiva)
        .opacity(partita.inEstrazione || partita.finita || partita.automaticaAttiva ? 0.55 : 1.0)
    }

    private var pulsantiSecondari: some View {
        HStack(spacing: 8) {
            pulsanteSecondario(titolo: "Ripeti", icona: "speaker.wave.2.fill",
                               disabilitato: partita.corrente == nil) {
                partita.ripeti(annunciaSmorfia: annunciaSmorfia)
            }
            pulsanteSecondario(titolo: "Annulla", icona: "arrow.uturn.backward",
                               disabilitato: partita.estratti.isEmpty || partita.inEstrazione) {
                partita.annullaUltimo()
            }
            pulsanteSecondario(titolo: "Nuova", icona: "arrow.counterclockwise",
                               disabilitato: partita.estratti.isEmpty || partita.inEstrazione) {
                mostraConfermaNuova = true
            }
        }
    }

    private func pulsanteSecondario(titolo: String, icona: String,
                                    disabilitato: Bool,
                                    azione: @escaping () -> Void) -> some View {
        Button(action: azione) {
            HStack(spacing: 5) {
                Image(systemName: icona)
                Text(titolo)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(tema.testo)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(tema.superficie)
            .cornerRadius(12)
        }
        .disabled(disabilitato)
        .opacity(disabilitato ? 0.35 : 1.0)
    }

    private var rigaAutomatica: some View {
        HStack(spacing: 8) {
            Button {
                if partita.automaticaAttiva {
                    partita.fermaAutomatica()
                } else {
                    partita.intervalloSecondi = intervalloAutomatica
                    partita.avviaAutomatica(voceAttiva: voceAttiva,
                                            annunciaSmorfia: annunciaSmorfia)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: partita.automaticaAttiva
                          ? "pause.fill" : "play.fill")
                    Text(partita.automaticaAttiva
                         ? "Ferma automatica" : "Estrazione automatica")
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(partita.automaticaAttiva
                                 ? tema.evidenziaTesto : tema.accentoTesto)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(partita.automaticaAttiva ? tema.evidenzia : tema.accento)
                .cornerRadius(12)
            }
            .disabled(partita.finita)
            .opacity(partita.finita ? 0.4 : 1.0)

            HStack(spacing: 2) {
                Button {
                    intervalloAutomatica = max(2, intervalloAutomatica - 1)
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 34, height: 42)
                }
                Text("\(intervalloAutomatica)s")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .frame(width: 42)
                Button {
                    intervalloAutomatica = min(30, intervalloAutomatica + 1)
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 34, height: 42)
                }
            }
            .foregroundColor(tema.testo)
            .background(tema.superficie)
            .cornerRadius(12)
        }
    }

    private var interruttori: some View {
        HStack(spacing: 20) {
            Toggle("Voce", isOn: $voceAttiva)
            Toggle("Smorfia", isOn: $annunciaSmorfia)
        }
        .font(.system(size: 16, weight: .medium))
        .foregroundColor(tema.testo)
        .tint(tema.accento)
    }

    private var ultimiEstratti: some View {
        HStack(spacing: 8) {
            Text("Ultimi:")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(tema.testoSecondario)
            if partita.estratti.isEmpty {
                Text("nessun numero estratto")
                    .font(.system(size: 14))
                    .foregroundColor(tema.cellaTesto)
                Spacer()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(partita.estratti.suffix(12).reversed()),
                                id: \.self) { numero in
                            Text("\(numero)")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(numero == partita.corrente ? tema.evidenziaTesto : tema.estrattoTesto)
                                .frame(width: 34, height: 26)
                                .background(numero == partita.corrente ? tema.evidenzia : tema.estratto)
                                .cornerRadius(8)
                        }
                    }
                }
            }
        }
        .frame(height: 28)
    }

    private var tabellone: some View {
        GeometryReader { geo in
            let spaziatura: CGFloat = 4
            let altezzaCella = (geo.size.height - spaziatura * 8) / 9
            let colonne = Array(repeating: GridItem(.flexible(), spacing: spaziatura),
                                count: 10)
            LazyVGrid(columns: colonne, spacing: spaziatura) {
                ForEach(1...90, id: \.self) { numero in
                    cella(numero: numero, altezza: altezzaCella)
                }
            }
        }
    }

    private func cella(numero: Int, altezza: CGFloat) -> some View {
        let estratto = partita.estratti.contains(numero)
        let ultimo = numero == partita.corrente
        return Text("\(numero)")
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundColor(ultimo ? tema.evidenziaTesto : (estratto ? tema.estrattoTesto : tema.cellaTesto))
            .frame(maxWidth: .infinity)
            .frame(height: altezza)
            .background(ultimo ? tema.evidenzia : (estratto ? tema.estratto : tema.cella))
            .cornerRadius(7)
    }
}
