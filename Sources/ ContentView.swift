import SwiftUI
import AVFoundation

private let smorfia: [Int: String] = [
    1: "L'Italia", 2: "'A piccerella", 3: "'A jatta", 4: "'O puorco",
    5: "'A mano", 6: "Chella ca guarda 'nterra", 7: "'O vaso",
    8: "'A Madonna", 9: "'A figliata", 10: "'E fasule",
    11: "'E surice", 12: "'E surdate", 13: "Sant'Antonio",
    14: "'O 'mbriaco", 15: "'O guaglione", 16: "'O culo",
    17: "'A disgrazia", 18: "'O sanghe", 19: "'A resata",
    20: "'A festa", 21: "'A femmena annura", 22: "'O pazzo",
    23: "'O scemo", 24: "'E gguardie", 25: "Natale",
    26: "Nanninella", 27: "'O cantero", 28: "'E zizze",
    29: "'O pate d'e ccriature", 30: "'E palle d'o tenente",
    31: "'O padrone 'e casa", 32: "'O capitone",
    33: "L'anne 'e Cristo", 34: "'A capa", 35: "L'auciello",
    36: "'E castagnelle", 37: "'O monaco", 38: "'E mazzate",
    39: "'A funa 'ncanna", 40: "'A paposcia", 41: "'O curtiello",
    42: "'O cafè", 43: "'A femmena 'o balcone", 44: "'E ccancelle",
    45: "'O vino buono", 46: "'E denare", 47: "'O muorto",
    48: "'O muorto che parla", 49: "'O piezzo 'e carne",
    50: "'O ppane", 51: "'O ciardino", 52: "'A mamma",
    53: "'O viecchio", 54: "'O cappiello", 55: "'A museca",
    56: "'A caruta", 57: "'O scartellato", 58: "'O paccotto",
    59: "'E pile", 60: "Se lamenta", 61: "'O cacciatore",
    62: "'O muorto acciso", 63: "'A sposa", 64: "'A sciammeria",
    65: "'O chianto", 66: "'E ddoje zetelle",
    67: "'O totano int' 'a chitarra", 68: "'A zuppa cotta",
    69: "Sott' e 'ncoppa", 70: "'O palazzo",
    71: "L'ommo 'e niente", 72: "'A maraviglia", 73: "'O spitale",
    74: "'A rotta", 75: "Pulcinella", 76: "'A funtana",
    77: "'E diavule", 78: "'A bella figliola", 79: "'O mariuolo",
    80: "'A vocca", 81: "'E sciure", 82: "'A tavula 'mbandita",
    83: "'O maletiempo", 84: "'A cchiesa",
    85: "L'anema 'o priatorio", 86: "'A puteca",
    87: "'E perucchie", 88: "'E casecavalle", 89: "'A vecchia",
    90: "'A paura"
]

final class Voce: ObservableObject {
    private let sintetizzatore = AVSpeechSynthesizer()

    func parla(_ testo: String) {
        sintetizzatore.stopSpeaking(at: .immediate)

        let frase = AVSpeechUtterance(string: testo)
        frase.voice = AVSpeechSynthesisVoice(language: "it-IT")
        frase.rate = 0.45
        frase.pitchMultiplier = 1.0
        sintetizzatore.speak(frase)
    }
}

struct ContentView: View {
    @StateObject private var voce = Voce()

    @State private var sacchetto: [Int] = []
    @State private var estratti: [Int] = []
    @State private var ultimo: Int?
    @State private var numeroMostrato = "?"
    @State private var inAnimazione = false
    @State private var partitaIniziata = false
    @State private var voceAttiva = true
    @State private var smorfiaAttiva = false
    @State private var mostraConfermaReset = false

    private let colonne = Array(
        repeating: GridItem(.flexible(), spacing: 4),
        count: 10
    )

    private let verde = Color(red: 0.06, green: 0.24, blue: 0.18)
    private let oro = Color(red: 0.98, green: 0.80, blue: 0.08)
    private let rosso = Color(red: 0.73, green: 0.11, blue: 0.11)

    var body: some View {
        ZStack {
            verde.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    Text("T O M B O L A")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(oro)

                    Text("Estrazione dei numeri da 1 a 90 con voce italiana")
                        .font(.subheadline)
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)

                    palla

                    Text(testoSottoPalla)
                        .font(.title3.italic())
                        .foregroundColor(oro)
                        .multilineTextAlignment(.center)
                        .frame(height: 44)

                    Button(action: estrai) {
                        Text(testoPulsanteEstrai)
                            .font(.title3.bold())
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(oro)
                            .cornerRadius(14)
                    }
                    .disabled(inAnimazione || (partitaIniziata && sacchetto.isEmpty))
                    .opacity(inAnimazione ? 0.65 : 1)

                    HStack(spacing: 12) {
                        Button(action: ripeti) {
                            Text("Ripeti voce")
                                .font(.body.bold())
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.16))
                                .cornerRadius(12)
                        }

                        Button(action: richiediNuovaPartita) {
                            Text("Nuova partita")
                                .font(.body.bold())
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.16))
                                .cornerRadius(12)
                        }
                    }

                    VStack(spacing: 10) {
                        Toggle("Voce attiva", isOn: $voceAttiva)
                        Toggle(
                            "Annuncia anche la Smorfia napoletana",
                            isOn: $smorfiaAttiva
                        )
                    }
                    .foregroundColor(.white)
                    .tint(oro)

                    HStack {
                        Text("Estratti: \(estratti.count) / 90")
                        Spacer()
                        Text("Rimanenti: \(90 - estratti.count)")
                    }
                    .font(.headline)
                    .foregroundColor(.white)

                    Text(testoCronologia)
                        .font(.body)
                        .foregroundColor(
                            Color(red: 0.82, green: 0.98, blue: 0.89)
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 8) {
                        Text("TABELLONE")
                            .font(.headline)
                            .foregroundColor(.white)

                        LazyVGrid(columns: colonne, spacing: 4) {
                            ForEach(1...90, id: \.self) { numero in
                                cella(numero)
                            }
                        }
                        .padding(8)
                        .background(Color.white)
                        .cornerRadius(14)
                    }
                }
                .padding()
            }
        }
        .onAppear {
            if !partitaIniziata {
                nuovaPartita()
            }
        }
        .alert("Nuova partita", isPresented: $mostraConfermaReset) {
            Button("Annulla", role: .cancel) { }
            Button("Ricomincia", role: .destructive) {
                nuovaPartita()
            }
        } message: {
            Text("Vuoi davvero ricominciare da capo?")
        }
    }

    private var palla: some View {
        ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: 190, height: 190)
                .overlay(
                    Circle().stroke(rosso, lineWidth: 6)
                )

            Text(numeroMostrato)
                .font(.system(size: 72, weight: .bold))
                .foregroundColor(rosso)
        }
        .accessibilityLabel(
            ultimo.map { "Ultimo numero estratto: \($0)" }
                ?? "Nessun numero estratto"
        )
    }

    private var testoSottoPalla: String {
        if let ultimo, smorfiaAttiva {
            return smorfia[ultimo] ?? ""
        }
        if ultimo == nil {
            return "Premi ESTRAI NUMERO"
        }
        return ""
    }

    private var testoPulsanteEstrai: String {
        if partitaIniziata && sacchetto.isEmpty && !inAnimazione {
            return "NUMERI FINITI"
        }
        return "ESTRAI NUMERO"
    }

    private var testoCronologia: String {
        if estratti.isEmpty {
            return "Nessun numero ancora estratto."
        }

        let ultimi = estratti.suffix(15)
        let prefisso = estratti.count > 15 ? "... " : ""
        return "Ultimi estratti: " + prefisso
            + ultimi.map(String.init).joined(separator: ", ")
    }

    private func cella(_ numero: Int) -> some View {
        Text("\(numero)")
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(coloreTestoCella(numero))
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .background(coloreCella(numero))
            .cornerRadius(6)
    }

    private func coloreCella(_ numero: Int) -> Color {
        if numero == ultimo {
            return oro
        }
        if estratti.contains(numero) {
            return rosso
        }
        return Color(red: 0.90, green: 0.91, blue: 0.92)
    }

    private func coloreTestoCella(_ numero: Int) -> Color {
        if numero == ultimo {
            return .black
        }
        if estratti.contains(numero) {
            return .white
        }
        return Color(red: 0.29, green: 0.33, blue: 0.39)
    }

    private func nuovaPartita() {
        sacchetto = Array(1...90).shuffled()
        estratti = []
        ultimo = nil
        numeroMostrato = "?"
        inAnimazione = false
        partitaIniziata = true
    }

    private func richiediNuovaPartita() {
        if estratti.isEmpty {
            nuovaPartita()
        } else {
            mostraConfermaReset = true
        }
    }

    private func estrai() {
        guard !inAnimazione, let numero = sacchetto.last else {
            return
        }

        sacchetto.removeLast()
        inAnimazione = true
        rullo(passo: 0, numero: numero)
    }

    private func rullo(passo: Int, numero: Int) {
        if passo < 12 {
            numeroMostrato = String(Int.random(in: 1...90))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                rullo(passo: passo + 1, numero: numero)
            }
        } else {
            finalizzaEstrazione(numero)
        }
    }

    private func finalizzaEstrazione(_ numero: Int) {
        inAnimazione = false
        ultimo = numero
        estratti.append(numero)
        numeroMostrato = String(numero)
        parlaNumero()
    }

    private func ripeti() {
        if ultimo != nil && !inAnimazione {
            parlaNumero()
        }
    }

    private func parlaNumero() {
        guard voceAttiva, let ultimo else {
            return
        }

        var testo = "Numero \(ultimo)"
        if smorfiaAttiva, let nome = smorfia[ultimo] {
            testo += ". \(nome)"
        }
        voce.parla(testo)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
