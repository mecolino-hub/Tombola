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
final class Partita: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var estratti: [Int] = []
    @Published var numeroInRotazione: Int?
    @Published var inEstrazione = false
    @Published var automaticaAttiva = false
    @Published var giocatori: [Giocatore] = []
    var intervalloSecondi = 5
    private var compitoAutomatico: Task<Void, Never>?
    private var vocePerAutomatica = true
    private var smorfiaPerAutomatica = false

    private let synthesizer = AVSpeechSynthesizer()
    private var codaFrasi: [String] = []
    private let chiaveSalvataggio = "numeriEstratti"

    var corrente: Int? { estratti.last }
    var finita: Bool { estratti.count >= 90 }

    override init() {
        super.init()
        synthesizer.delegate = self
        if let salvati = UserDefaults.standard.string(forKey: chiaveSalvataggio) {
            estratti = salvati.split(separator: ",").compactMap { Int($0) }
        }
        if let dati = UserDefaults.standard.data(forKey: "giocatoriSalvati"),
           let salvati = try? JSONDecoder().decode([Giocatore].self, from: dati) {
            giocatori = salvati
        } else if let dati = UserDefaults.standard.data(forKey: "cartelleSalvate"),
                  let salvate = try? JSONDecoder().decode([Cartella].self, from: dati) {
            // Vecchie cartelle singole: raggruppate per nome
            for cartella in salvate {
                if let indice = giocatori.firstIndex(where: { $0.nome == cartella.nome }) {
                    giocatori[indice].cartelle.append(cartella)
                } else {
                    giocatori.append(Giocatore(nome: cartella.nome,
                                               cartelle: [cartella]))
                }
            }
        }
    }

    private func salvaGiocatori() {
        if let dati = try? JSONEncoder().encode(giocatori) {
            UserDefaults.standard.set(dati, forKey: "giocatoriSalvati")
        }
    }

    func aggiungiGiocatore(nome: String, quanteCartelle: Int,
                           senzaDoppioni: Bool) {
        let cartelle: [Cartella]
        if senzaDoppioni {
            cartelle = Array(Cartella.serie(nome: nome)
                .prefix(max(1, quanteCartelle)))
        } else {
            cartelle = (0..<max(1, quanteCartelle)).map { _ in
                Cartella.genera(nome: nome)
            }
        }
        giocatori.append(Giocatore(nome: nome, cartelle: cartelle,
                                   senzaDoppioni: senzaDoppioni))
        salvaGiocatori()
    }

    func impostaSenzaDoppioni(id: UUID, valore: Bool) {
        guard let indice = giocatori.firstIndex(where: { $0.id == id })
        else { return }
        giocatori[indice].senzaDoppioni = valore
        salvaGiocatori()
    }

    func aggiungiCartella(a giocatoreID: UUID) {
        guard let indice = giocatori.firstIndex(where: { $0.id == giocatoreID })
        else { return }
        if giocatori[indice].senzaDoppioni ?? true {
            let giaPresenti = Set(giocatori[indice].cartelle
                .flatMap { $0.celle }.filter { $0 != 0 })
            giocatori[indice].cartelle.append(
                Cartella.genera(nome: giocatori[indice].nome,
                                evitando: giaPresenti))
        } else {
            giocatori[indice].cartelle.append(
                Cartella.genera(nome: giocatori[indice].nome))
        }
        salvaGiocatori()
    }

    func rimuoviCartella(giocatoreID: UUID, cartellaID: UUID) {
        guard let indice = giocatori.firstIndex(where: { $0.id == giocatoreID })
        else { return }
        giocatori[indice].cartelle.removeAll { $0.id == cartellaID }
        salvaGiocatori()
    }

    func eliminaGiocatore(id: UUID) {
        giocatori.removeAll { $0.id == id }
        salvaGiocatori()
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
        codaFrasi.removeAll()
        synthesizer.stopSpeaking(at: .immediate)
        parla(numero: corrente, annunciaSmorfia: annunciaSmorfia)
    }

    func fermaVoce() {
        codaFrasi.removeAll()
        synthesizer.stopSpeaking(at: .immediate)
    }

    // Le frasi vanno in fila: prima il numero, poi il premio
    func annuncia(_ testo: String) {
        codaFrasi.append(testo)
        if !synthesizer.isSpeaking {
            parlaProssima()
        }
    }

    private func parlaProssima() {
        guard !codaFrasi.isEmpty else { return }
        let testo = codaFrasi.removeFirst()
        let frase = AVSpeechUtterance(string: testo)
        frase.voice = AVSpeechSynthesisVoice(language: "it-IT")
        frase.rate = 0.48
        synthesizer.speak(frase)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didFinish utterance: AVSpeechUtterance) {
        parlaProssima()
    }

    private func parla(numero: Int, annunciaSmorfia: Bool) {
        var testo = "Numero \(numero)"
        if annunciaSmorfia, let nome = smorfia[numero] {
            testo += ". \(nome)"
        }
        annuncia(testo)
    }
}


// MARK: - Cartelle

struct Cartella: Identifiable, Codable {
    var id = UUID()
    var nome: String
    var celle: [Int]

    static func genera(nome: String, evitando: Set<Int> = []) -> Cartella {
        var disponibili: [[Int]] = (0..<9).map { colonna in
            let intervallo: ClosedRange<Int>
            switch colonna {
            case 0: intervallo = 1...9
            case 8: intervallo = 80...90
            default: intervallo = (colonna * 10)...(colonna * 10 + 9)
            }
            return Array(intervallo).filter { !evitando.contains($0) }
        }
        var conteggi = disponibili.map { min(1, $0.count) }
        var extra = 15 - conteggi.reduce(0, +)
        while extra > 0 {
            let candidate = (0..<9).filter {
                conteggi[$0] < min(3, disponibili[$0].count)
            }
            if candidate.isEmpty { break }
            conteggi[candidate.randomElement()!] += 1
            extra -= 1
        }
        if extra > 0 {
            // Numeri liberi insufficienti: si riparte da capo
            disponibili = (0..<9).map { colonna in
                switch colonna {
                case 0: return Array(1...9)
                case 8: return Array(80...90)
                default: return Array((colonna * 10)...(colonna * 10 + 9))
                }
            }
            conteggi = Array(repeating: 1, count: 9)
            extra = 6
            while extra > 0 {
                let colonna = Int.random(in: 0..<9)
                if conteggi[colonna] < 3 {
                    conteggi[colonna] += 1
                    extra -= 1
                }
            }
        }
        func combinazioni(_ elementi: [Int], _ k: Int) -> [[Int]] {
            if k == 0 { return [[]] }
            guard let primo = elementi.first else { return [] }
            let resto = Array(elementi.dropFirst())
            return combinazioni(resto, k - 1).map { [primo] + $0 }
                + combinazioni(resto, k)
        }
        func assegna(colonna: Int, capacita: [Int],
                     scelte: [[Int]]) -> [[Int]]? {
            if colonna == 9 {
                return capacita.allSatisfy { $0 == 0 } ? scelte : nil
            }
            let possibili = combinazioni([0, 1, 2], conteggi[colonna])
                .filter { subset in subset.allSatisfy { capacita[$0] > 0 } }
                .shuffled()
            for subset in possibili {
                var nuovaCapacita = capacita
                for riga in subset { nuovaCapacita[riga] -= 1 }
                let colonneRestanti = 9 - colonna - 1
                if nuovaCapacita.contains(where: { $0 > colonneRestanti }) {
                    continue
                }
                if let risultato = assegna(colonna: colonna + 1,
                                           capacita: nuovaCapacita,
                                           scelte: scelte + [subset]) {
                    return risultato
                }
            }
            return nil
        }
        let righe = assegna(colonna: 0, capacita: [5, 5, 5], scelte: [])
            ?? Array(repeating: [0], count: 9)
        var celle = Array(repeating: 0, count: 27)
        for colonna in 0..<9 {
            let numeri = disponibili[colonna].shuffled()
                .prefix(conteggi[colonna]).sorted()
            for (indice, riga) in righe[colonna].sorted().enumerated() {
                celle[riga * 9 + colonna] = numeri[indice]
            }
        }
        return Cartella(nome: nome, celle: celle)
    }

    // Serie completa: 6 cartelle con tutti i 90 numeri, senza doppioni
    static func serie(nome: String) -> [Cartella] {
        let schemi = [
            "111110000001100111110111000",
            "010111001101100101100100111",
            "110111000100011101011001110",
            "101010110010101101011011010",
            "011011001011100011101000111",
            "010101011100011110001010111"
        ].shuffled()
        var numeriPerColonna: [[Int]] = (0..<9).map { colonna in
            switch colonna {
            case 0: return Array(1...9).shuffled()
            case 8: return Array(80...90).shuffled()
            default: return Array((colonna * 10)...(colonna * 10 + 9)).shuffled()
            }
        }
        return schemi.map { schema in
            let segni = Array(schema)
            var celle = Array(repeating: 0, count: 27)
            for colonna in 0..<9 {
                let righe = (0..<3).filter { segni[$0 * 9 + colonna] == "1" }
                let numeri = Array(numeriPerColonna[colonna].prefix(righe.count))
                    .sorted()
                numeriPerColonna[colonna].removeFirst(righe.count)
                for (indice, riga) in righe.enumerated() {
                    celle[riga * 9 + colonna] = numeri[indice]
                }
            }
            return Cartella(nome: nome, celle: celle)
        }
    }

    // Le 6 cartelle del cartellone: il tabellone classico da 1 a 90
    // diviso in 6 blocchi, ognuno di 3 righe da 5 numeri
    static func serieCartellone() -> [Cartella] {
        (0..<6).map { indice in
            let bloccoRiga = indice / 2
            let bloccoColonna = indice % 2
            var celle = Array(repeating: 0, count: 27)
            for riga in 0..<3 {
                for posizione in 0..<5 {
                    let numero = (bloccoRiga * 3 + riga) * 10
                        + bloccoColonna * 5 + posizione + 1
                    let colonna = posizione + (bloccoColonna == 0 ? 0 : 4)
                    celle[riga * 9 + colonna] = numero
                }
            }
            var cartella = Cartella(nome: "Cartellone", celle: celle)
            cartella.id = UUID(
                uuidString: "00000000-0000-0000-0000-00000000000\(indice + 1)")!
            return cartella
        }
    }

    func conteggiRighe(estratti: [Int]) -> [Int] {
        (0..<3).map { riga in
            (0..<9).filter { colonna in
                let numero = celle[riga * 9 + colonna]
                return numero != 0 && estratti.contains(numero)
            }.count
        }
    }

    func premi(estratti: [Int]) -> [String] {
        let etichette = [2: "Ambo", 3: "Terno", 4: "Quaterna", 5: "Cinquina"]
        var risultato: [String] = []
        for conteggio in conteggiRighe(estratti: estratti) {
            if let etichetta = etichette[conteggio] {
                risultato.append(etichetta)
            }
        }
        if conteggiRighe(estratti: estratti).reduce(0, +) == 15 {
            risultato.append("Tombola")
        }
        return risultato
    }
}


struct Giocatore: Identifiable, Codable {
    var id = UUID()
    var nome: String
    var cartelle: [Cartella]
    var senzaDoppioni: Bool?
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
    @AppStorage("fineConTombolino") private var fineConTombolino = false
    @AppStorage("cartelloneInGioco") private var cartelloneInGioco = false
    @AppStorage("assegnaAmbo") private var assegnaAmbo = true
    @AppStorage("assegnaQuaterna") private var assegnaQuaterna = true
    @State private var mostraCartelle = false
    @State private var premiAnnunciati: Set<String> = []
    @State private var cartelleTombola: Set<UUID> = []
    @State private var partitaTerminata = false
    @State private var storico: [VoceStorico] = []
    @State private var mostraStorico = false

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
                rigaFinePartita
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
            premiAnnunciati = livelliGiaFatti()
            cartelleTombola = Set(cartelleComplete().map { $0.id })
            aggiornaStatoFine()
        }
        .onChange(of: fineConTombolino) { _ in
            let eraTerminata = partitaTerminata
            aggiornaStatoFine()
            if partitaTerminata && !eraTerminata && voceAttiva {
                partita.annuncia(
                    "La partita è terminata. Iniziate un'altra partita.")
            }
            if !partitaTerminata && eraTerminata && voceAttiva
                && !cartelleComplete().isEmpty {
                partita.annuncia(
                    "La tombola è stata fatta. Si prosegue per il tombolino.")
            }
            if partitaTerminata {
                partita.fermaAutomatica()
            }
        }
        .onChange(of: partita.estratti) { _ in
            controllaPremi()
        }
        .onChange(of: cartelloneInGioco) { _ in
            premiAnnunciati.formUnion(livelliGiaFatti())
            cartelleTombola.formUnion(cartelleComplete().map { $0.id })
            aggiornaStatoFine()
        }
        .onChange(of: assegnaAmbo) { _ in
            premiAnnunciati.formUnion(livelliGiaFatti())
        }
        .onChange(of: assegnaQuaterna) { _ in
            premiAnnunciati.formUnion(livelliGiaFatti())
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
        .sheet(isPresented: $mostraStorico) {
            StoricoView(storico: storico, tema: tema)
        }
        .sheet(isPresented: $mostraCartelle) {
            VistaCartelle(partita: partita, tema: tema,
                          cartelloneInGioco: cartelloneInGioco) {
                premiAnnunciati.formUnion(livelliGiaFatti())
                cartelleTombola.formUnion(cartelleComplete().map { $0.id })
                aggiornaStatoFine()
            }
        }
        .alert("Nuova partita?", isPresented: $mostraConfermaNuova) {
            Button("Annulla", role: .cancel) { }
            Button("Ricomincia", role: .destructive) { partita.nuova() }
        } message: {
            Text("Tutti i numeri estratti verranno cancellati.")
        }
    }

    private let ordinePremi = ["Ambo", "Terno", "Quaterna",
                               "Cinquina", "Tombola"]

    private var giocatoriEffettivi: [Giocatore] {
        var elenco = partita.giocatori
        if cartelloneInGioco {
            elenco.append(Giocatore(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000099")!,
                nome: "Cartellone",
                cartelle: Cartella.serieCartellone(),
                senzaDoppioni: true))
        }
        return elenco
    }

    private func premiAttuali() -> [String: String] {
        var risultato: [String: String] = [:]
        for giocatore in giocatoriEffettivi {
            for cartella in giocatore.cartelle {
                for premio in cartella.premi(estratti: partita.estratti) {
                    risultato["\(giocatore.id)-\(premio)"] =
                        "\(premio)! \(giocatore.nome)"
                }
            }
        }
        return risultato
    }

    // Livelli già raggiunti, compresi quelli più bassi:
    // fatto il terno, l'ambo non si annuncia più per nessuno
    private func livelliGiaFatti() -> Set<String> {
        var livelli: Set<String> = []
        for chiave in premiAttuali().keys {
            guard let premio = chiave.split(separator: "-").last,
                  let indice = ordinePremi.firstIndex(of: String(premio))
            else { continue }
            livelli.formUnion(ordinePremi[...indice])
        }
        return livelli
    }

    private func cartelleComplete() -> [(id: UUID, nome: String)] {
        var risultato: [(id: UUID, nome: String)] = []
        for giocatore in giocatoriEffettivi {
            for cartella in giocatore.cartelle {
                let numeri = cartella.celle.filter { $0 != 0 }
                if numeri.allSatisfy({ partita.estratti.contains($0) }) {
                    risultato.append((id: cartella.id, nome: giocatore.nome))
                }
            }
        }
        return risultato
    }

    private func aggiornaStatoFine() {
        let soglia = fineConTombolino ? 2 : 1
        partitaTerminata = partita.estratti.count >= 90
            || cartelleComplete().count >= soglia
    }

    private func premioAssegnato(_ premio: String) -> Bool {
        switch premio {
        case "Ambo": return assegnaAmbo
        case "Quaterna": return assegnaQuaterna
        default: return true
        }
    }

    private func fraseProseguimento(dopo premio: String) -> String? {
        guard let indice = ordinePremi.firstIndex(of: premio) else {
            return nil
        }
        guard let prossimo = ordinePremi[(indice + 1)...]
            .first(where: { premioAssegnato($0) }) else { return nil }
        let articoli = ["Ambo": "L'ambo", "Terno": "Il terno",
                        "Quaterna": "La quaterna",
                        "Cinquina": "La cinquina",
                        "Tombola": "La tombola"]
        let fatto = (premio == "Quaterna" || premio == "Cinquina"
                     || premio == "Tombola") ? "è stata fatta"
            : "è stato fatto"
        return "\(articoli[premio] ?? premio) \(fatto). "
            + "Si prosegue per \(articoli[prossimo]?.lowercased() ?? prossimo.lowercased())."
    }

    private func controllaPremi() {
        if partita.estratti.isEmpty {
            premiAnnunciati.removeAll()
            cartelleTombola.removeAll()
            partitaTerminata = false
            storico.removeAll()
            return
        }
        let attuali = premiAttuali()
        var nuovi = attuali.filter { chiave, _ in
            guard let premio = chiave.split(separator: "-").last
            else { return false }
            return !premiAnnunciati.contains(String(premio))
        }
        // Segna come fatti questi livelli e tutti quelli più bassi
        for chiave in nuovi.keys {
            guard let premio = chiave.split(separator: "-").last,
                  let indice = ordinePremi.firstIndex(of: String(premio))
            else { continue }
            premiAnnunciati.formUnion(ordinePremi[...indice])
        }
        // Se è tombola, la cinquina dello stesso giocatore non si dice
        nuovi = nuovi.filter { chiave, _ in
            guard chiave.hasSuffix("-Cinquina") else { return true }
            let chiaveTombola = String(chiave.dropLast("Cinquina".count))
                + "Tombola"
            return nuovi[chiaveTombola] == nil
        }
        // Tombola e tombolino: prima e seconda cartella completata
        let complete = cartelleComplete()
        let nuoveComplete = complete.filter {
            !cartelleTombola.contains($0.id)
        }
        let giaComplete = cartelleTombola.count
        cartelleTombola.formUnion(complete.map { $0.id })
        nuovi = nuovi.filter { !$0.key.hasSuffix("-Tombola") }
        nuovi = nuovi.filter { chiave, _ in
            guard let premio = chiave.split(separator: "-").last
            else { return false }
            return premioAssegnato(String(premio))
        }
        var testiPremi: [String] = []
        for (indice, completata) in nuoveComplete.enumerated() {
            let posizione = giaComplete + indice
            let etichetta = posizione == 0 ? "Tombola" : "Tombolino"
            testiPremi.append("\(etichetta)! \(completata.nome)")
        }
        let eraTerminata = partitaTerminata
        aggiornaStatoFine()
        if partitaTerminata {
            partita.fermaAutomatica()
        }
        var testi = nuovi.sorted { a, b in
            let livelloA = ordinePremi.firstIndex {
                a.key.hasSuffix("-\($0)")
            } ?? 0
            let livelloB = ordinePremi.firstIndex {
                b.key.hasSuffix("-\($0)")
            } ?? 0
            return livelloA < livelloB
        }.map { $0.value }
        testi.append(contentsOf: testiPremi)
        let livelliNuovi = nuovi.keys.compactMap {
            $0.split(separator: "-").last.map(String.init)
        }
        if nuoveComplete.isEmpty,
           let piuAlto = livelliNuovi.max(by: {
               (ordinePremi.firstIndex(of: $0) ?? 0)
                   < (ordinePremi.firstIndex(of: $1) ?? 0)
           }),
           let frase = fraseProseguimento(dopo: piuAlto) {
            testi.append(frase)
        }
        if fineConTombolino && !partitaTerminata
            && giaComplete == 0 && !nuoveComplete.isEmpty {
            testi.append(
                "La tombola è stata fatta. Si prosegue per il tombolino.")
        }
        if partitaTerminata && !eraTerminata {
            testi.append(
                "La partita è terminata. Iniziate un'altra partita.")
        }
        let numeroCorrente = partita.corrente ?? 0
        for (chiave, testo) in nuovi.sorted(by: { a, b in
            let livelloA = ordinePremi.firstIndex {
                a.key.hasSuffix("-\($0)")
            } ?? 0
            let livelloB = ordinePremi.firstIndex {
                b.key.hasSuffix("-\($0)")
            } ?? 0
            return livelloA < livelloB
        }) {
            let premio = chiave.split(separator: "-").last.map(String.init)
                ?? ""
            let nome = testo.components(separatedBy: "! ")
                .dropFirst().joined(separator: "! ")
            storico.append(VoceStorico(premio: premio, nome: nome,
                                       numero: numeroCorrente))
        }
        for (indice, completata) in nuoveComplete.enumerated() {
            let posizione = giaComplete + indice
            storico.append(VoceStorico(
                premio: posizione == 0 ? "Tombola" : "Tombolino",
                nome: completata.nome, numero: numeroCorrente))
        }
        guard voceAttiva, !testi.isEmpty else { return }
        // Un attimo dopo, così il numero viene detto per primo
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            partita.annuncia(testi.joined(separator: ". "))
        }
    }

    private var intestazione: some View {
        HStack {
            Text("TOMBOLA")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .tracking(2)
                .foregroundColor(tema.accento)
            Spacer()
            Button {
                mostraStorico = true
            } label: {
                Image(systemName: "list.bullet.rectangle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(tema.testo)
                    .frame(width: 38, height: 32)
                    .background(tema.superficie)
                    .clipShape(Capsule())
            }
            Button {
                mostraCartelle = true
            } label: {
                Image(systemName: "rectangle.grid.3x2.fill")
                    .font(.system(size: 16))
                    .foregroundColor(tema.testo)
                    .frame(width: 38, height: 32)
                    .background(tema.superficie)
                    .clipShape(Capsule())
            }
            Menu {
                Toggle("Assegna ambo", isOn: $assegnaAmbo)
                Toggle("Assegna quaterna", isOn: $assegnaQuaterna)
            } label: {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 16))
                    .foregroundColor(tema.testo)
                    .frame(width: 38, height: 32)
                    .background(tema.superficie)
                    .clipShape(Capsule())
            }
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
            if partitaTerminata {
                Text("Partita terminata")
            } else if partita.inEstrazione {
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
            Text(partitaTerminata || partita.finita ? "PARTITA FINITA" : "ESTRAI NUMERO")
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .foregroundColor(tema.accentoTesto)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(tema.accento)
                .cornerRadius(14)
        }
        .disabled(partita.inEstrazione || partitaTerminata || partita.finita || partita.automaticaAttiva)
        .opacity(partita.inEstrazione || partitaTerminata || partita.finita || partita.automaticaAttiva ? 0.55 : 1.0)
    }

    private var pulsantiSecondari: some View {
        HStack(spacing: 8) {
            pulsanteSecondario(titolo: "Ripeti", icona: "speaker.wave.2.fill",
                               disabilitato: partita.corrente == nil) {
                partita.ripeti(annunciaSmorfia: annunciaSmorfia)
            }
            pulsanteSecondario(titolo: "Annulla", icona: "arrow.uturn.backward",
                               disabilitato: partita.estratti.isEmpty || partita.inEstrazione || partitaTerminata) {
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
            .disabled(partitaTerminata || partita.finita)
            .opacity(partitaTerminata || partita.finita ? 0.4 : 1.0)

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
        HStack(spacing: 14) {
            Toggle("Voce", isOn: $voceAttiva)
            Toggle("Smorfia", isOn: $annunciaSmorfia)
            Toggle("Cartellone", isOn: $cartelloneInGioco)
        }
        .font(.system(size: 15, weight: .medium))
        .foregroundColor(tema.testo)
        .tint(tema.accento)
    }

    private var rigaFinePartita: some View {
        HStack(spacing: 10) {
            Text("Fine partita:")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(tema.testo)
            Picker("Fine partita", selection: $fineConTombolino) {
                Text("Tombola").tag(false)
                Text("Tombolino").tag(true)
            }
            .pickerStyle(.segmented)
        }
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
        Group {
            if cartelloneInGioco {
                tabelloneDiviso
            } else {
                tabelloneClassico
            }
        }
    }

    // Tabellone diviso nelle 6 cartelle del cartellone, bordi spessi
    private var tabelloneDiviso: some View {
        GeometryReader { geo in
            let cartelle = Cartella.serieCartellone()
            let altezzaBlocco = (geo.size.height - 12) / 3
            VStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { rigaBlocco in
                    HStack(spacing: 6) {
                        ForEach(0..<2, id: \.self) { colonnaBlocco in
                            bloccoCartella(
                                cartelle[rigaBlocco * 2 + colonnaBlocco],
                                altezza: altezzaBlocco)
                        }
                    }
                }
            }
        }
    }

    private func bloccoCartella(_ cartella: Cartella,
                                altezza: CGFloat) -> some View {
        let premi = cartella.premi(estratti: partita.estratti)
        let completa = premi.contains("Tombola")
        let altezzaCella = (altezza - 8 - 4) / 3
        let righeNumeri = (0..<3).map { riga in
            cartella.celle[(riga * 9)..<(riga * 9 + 9)].filter { $0 != 0 }
        }
        return VStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { riga in
                HStack(spacing: 2) {
                    ForEach(righeNumeri[riga], id: \.self) { numero in
                        cellaCartellone(numero: numero,
                                        altezza: altezzaCella)
                    }
                }
            }
        }
        .padding(4)
        .frame(maxWidth: .infinity)
        .frame(height: altezza)
        .background(completa ? tema.accento.opacity(0.35)
                    : tema.superficie.opacity(0.5))
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(completa ? tema.accento
                    : (premi.isEmpty ? tema.testo.opacity(0.55)
                       : tema.evidenzia),
                    lineWidth: completa ? 5 : 3))
    }

    private func cellaCartellone(numero: Int, altezza: CGFloat) -> some View {
        let estratto = numero != 0 && partita.estratti.contains(numero)
        let ultimo = numero != 0 && numero == partita.corrente
        return Text(numero == 0 ? "" : "\(numero)")
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundColor(ultimo ? tema.evidenziaTesto
                             : (estratto ? tema.estrattoTesto
                                : tema.cellaTesto))
            .frame(maxWidth: .infinity)
            .frame(height: altezza)
            .background(numero == 0 ? tema.cella.opacity(0.35)
                        : (ultimo ? tema.evidenzia
                           : (estratto ? tema.estratto : tema.cella)))
            .cornerRadius(4)
    }

    private var tabelloneClassico: some View {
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


// MARK: - Schermata cartelle

struct VoceStorico: Identifiable {
    let id = UUID()
    let premio: String
    let nome: String
    let numero: Int
}

struct StoricoView: View {
    let storico: [VoceStorico]
    let tema: TemaTombola
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationView {
            Group {
                if storico.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "trophy")
                            .font(.system(size: 44))
                        Text("Nessuna vincita")
                            .font(.headline)
                        Text("Le vincite della partita compariranno qui.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                } else {
                    List(storico) { voce in
                        HStack(spacing: 12) {
                            Text(voce.premio)
                                .font(.subheadline.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(tema.accento)
                                .foregroundColor(tema.accentoTesto)
                                .clipShape(Capsule())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(voce.nome)
                                    .font(.headline)
                                Text("con il numero \(voce.numero)")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Storico vincite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") { chiudi() }
                }
            }
        }
    }
}

struct ElementoCondivisione: Identifiable {
    let id = UUID()
    let testo: String
}

struct CondivisioneView: UIViewControllerRepresentable {
    let testo: String
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [testo],
                                 applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController,
                                context: Context) { }
}

struct VistaCartelle: View {
    @ObservedObject var partita: Partita
    let tema: TemaTombola
    let cartelloneInGioco: Bool
    var onAggiungi: () -> Void

    @Environment(\.dismiss) private var chiudi
    @State private var mostraAggiungi = false
    @State private var nomeNuovo = ""
    @State private var quanteNuove = 1
    @State private var senzaDoppioniNuovo = true
    @State private var daCondividere: ElementoCondivisione?

    private var totaleCartelle: Int {
        partita.giocatori.reduce(0) { $0 + $1.cartelle.count }
    }

    var body: some View {
        NavigationView {
            Group {
                if partita.giocatori.isEmpty && !cartelloneInGioco {
                    VStack(spacing: 12) {
                        Image(systemName: "person.2")
                            .font(.system(size: 44))
                        Text("Nessun giocatore")
                            .font(.headline)
                        Text("Tocca + per aggiungere il primo giocatore.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                } else {
                    List {
                        if cartelloneInGioco {
                            Section {
                                ForEach(Array(Cartella.serieCartellone()
                                    .enumerated()),
                                        id: \.element.id) { indice, cartella in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text("Cartella \(indice + 1)")
                                                .font(.subheadline.bold())
                                            Spacer()
                                            ForEach(cartella.premi(
                                                estratti: partita.estratti),
                                                    id: \.self) { premio in
                                                Text(premio)
                                                    .font(.caption.bold())
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 3)
                                                    .background(tema.accento)
                                                    .foregroundColor(tema.accentoTesto)
                                                    .clipShape(Capsule())
                                            }
                                        }
                                        griglia(cartella)
                                    }
                                    .padding(.vertical, 4)
                                }
                            } header: {
                                Text("Cartellone · 6 cartelle")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                    .textCase(nil)
                            }
                        }
                        ForEach(partita.giocatori) { giocatore in
                            Section {
                                Toggle("Senza doppioni", isOn: Binding(
                                    get: { giocatore.senzaDoppioni ?? true },
                                    set: { partita.impostaSenzaDoppioni(
                                        id: giocatore.id, valore: $0) }))
                                    .font(.subheadline)
                                ForEach(Array(giocatore.cartelle.enumerated()),
                                        id: \.element.id) { indice, cartella in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text("Cartella \(indice + 1)")
                                                .font(.subheadline.bold())
                                            Spacer()
                                            ForEach(cartella.premi(
                                                estratti: partita.estratti),
                                                    id: \.self) { premio in
                                                Text(premio)
                                                    .font(.caption.bold())
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 3)
                                                    .background(tema.accento)
                                                    .foregroundColor(tema.accentoTesto)
                                                    .clipShape(Capsule())
                                            }
                                            Button(role: .destructive) {
                                                partita.rimuoviCartella(
                                                    giocatoreID: giocatore.id,
                                                    cartellaID: cartella.id)
                                            } label: {
                                                Image(systemName: "trash")
                                            }
                                            .buttonStyle(.borderless)
                                        }
                                        griglia(cartella)
                                    }
                                    .padding(.vertical, 4)
                                }
                            } header: {
                                HStack {
                                    Text("\(giocatore.nome) · \(giocatore.cartelle.count) \(giocatore.cartelle.count == 1 ? "cartella" : "cartelle")")
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                        .textCase(nil)
                                    Spacer()
                                    Button {
                                        partita.aggiungiCartella(a: giocatore.id)
                                        onAggiungi()
                                    } label: {
                                        Image(systemName: "plus.circle.fill")
                                            .font(.system(size: 20))
                                    }
                                    Button {
                                        daCondividere = ElementoCondivisione(
                                            testo: testoCondivisione(giocatore))
                                    } label: {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.system(size: 18))
                                    }
                                    Button(role: .destructive) {
                                        partita.eliminaGiocatore(id: giocatore.id)
                                    } label: {
                                        Image(systemName: "person.crop.circle.badge.minus")
                                            .font(.system(size: 18))
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Giocatori (\(partita.giocatori.count))")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { chiudi() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        nomeNuovo = ""
                        quanteNuove = 1
                        senzaDoppioniNuovo = true
                        mostraAggiungi = true
                    } label: {
                        Image(systemName: "person.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $mostraAggiungi) {
                NavigationView {
                    Form {
                        TextField("Nome del giocatore", text: $nomeNuovo)
                        Stepper(value: $quanteNuove, in: 1...6) {
                            Text("Cartelle: \(quanteNuove)")
                        }
                        Toggle("Senza doppioni tra le sue cartelle",
                               isOn: $senzaDoppioniNuovo)
                    }
                    .navigationTitle("Nuovo giocatore")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Annulla") { mostraAggiungi = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Crea") {
                                let nome = nomeNuovo.trimmingCharacters(
                                    in: .whitespaces)
                                partita.aggiungiGiocatore(
                                    nome: nome.isEmpty
                                        ? "Giocatore \(partita.giocatori.count + 1)"
                                        : nome,
                                    quanteCartelle: quanteNuove,
                                    senzaDoppioni: senzaDoppioniNuovo)
                                onAggiungi()
                                mostraAggiungi = false
                            }
                        }
                    }
                }
            }
            .sheet(item: $daCondividere) { elemento in
                CondivisioneView(testo: elemento.testo)
            }
        }
    }

    private func griglia(_ cartella: Cartella) -> some View {
        VStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { riga in
                HStack(spacing: 3) {
                    ForEach(0..<9, id: \.self) { colonna in
                        cella(cartella.celle[riga * 9 + colonna])
                    }
                }
            }
        }
    }

    private func cella(_ numero: Int) -> some View {
        let segnato = numero != 0 && partita.estratti.contains(numero)
        let ultimo = numero != 0 && numero == partita.corrente
        // Colori fissi: la lista è bianca, quelli del tema non si vedrebbero
        return Text(numero == 0 ? "" : "\(numero)")
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundColor(ultimo ? .white
                             : (segnato ? .black : .primary))
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(ultimo ? Color(red: 0.78, green: 0.12, blue: 0.12)
                        : (segnato ? Color(red: 1.0, green: 0.77, blue: 0.0)
                           : Color(.systemGray6)))
            .cornerRadius(6)
            .overlay(RoundedRectangle(cornerRadius: 6)
                .stroke(Color.gray.opacity(0.25), lineWidth: 1))
    }

    private func testoCondivisione(_ giocatore: Giocatore) -> String {
        let numeri = giocatore.cartelle
            .map { $0.celle.map(String.init).joined(separator: ",") }
            .joined(separator: ";")
        let consentiti = CharacterSet.alphanumerics
            .union(CharacterSet(charactersIn: "-_."))
        let nome = giocatore.nome.addingPercentEncoding(
            withAllowedCharacters: consentiti) ?? "Giocatore"
        let link = "https://mecolino-hub.github.io/Tombola/"
            + "?c=\(numeri)&n=\(nome)"
        let quante = giocatore.cartelle.count
        let intro = quante == 1
            ? "La tua cartella della Tombola, \(giocatore.nome):"
            : "Le tue \(quante) cartelle della Tombola, \(giocatore.nome):"
        return "\(intro)\n\(link)\nTocca i numeri quando escono."
    }
}
