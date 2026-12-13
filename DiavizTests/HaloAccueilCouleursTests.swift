//
//  HaloAccueilCouleursTests.swift
//  DiavizTests
//
//  Halo de l'accueil : couleur du texte posé sur le mesh du score, et
//  transition bleu « sans score » → teinte du score par mélange perceptuel.
//

import Foundation
import Testing
@testable import Diaviz

struct HaloAccueilCouleursTests {

    // MARK: Mélange perceptuel

    private let bleu = CouleurRVB.depuisTSL(teinte: 0.60, saturation: 0.86, luminosite: 0.85)
    private let rouge = CouleurRVB.depuisTSL(teinte: 0.0, saturation: 0.86, luminosite: 0.85)

    // MARK: Texte sur le halo

    @Test("Les extrémités du mélange sont les couleurs de départ et d'arrivée")
    func extremites() {
        let debut = MelangeCouleur.melanger(bleu, rouge, progres: 0)
        let fin = MelangeCouleur.melanger(bleu, rouge, progres: 1)
        #expect(abs(debut.r - bleu.r) < 0.002 && abs(debut.g - bleu.g) < 0.002 && abs(debut.b - bleu.b) < 0.002)
        #expect(abs(fin.r - rouge.r) < 0.002 && abs(fin.g - rouge.g) < 0.002 && abs(fin.b - rouge.b) < 0.002)
    }

    @Test("Bleu → rouge ne passe jamais par le vert (pas de fausse « bonne journée »)")
    func jamaisVert() {
        for etape in 1..<20 {
            let c = MelangeCouleur.melanger(bleu, rouge, progres: Double(etape) / 20)
            // Le vert ne domine jamais, et ne dépasse jamais celui des deux
            // extrémités : la couleur passe par le violet.
            #expect(c.g < max(c.r, c.b), "étape \(etape)")
            #expect(c.g <= max(bleu.g, rouge.g) + 0.01, "étape \(etape)")
        }
    }

    @Test("Le milieu de bleu → rouge n'est pas vert, contrairement à une interpolation de teinte")
    func milieuPasVert() {
        let milieu = MelangeCouleur.melanger(bleu, rouge, progres: 0.5)
        #expect(milieu.g < max(milieu.r, milieu.b) * 0.7)
        // Référence : interpoler la teinte (0,6 → 0) donnerait du vert à 0,3.
        let parTeinte = CouleurRVB.depuisTSL(teinte: 0.30, saturation: 0.86, luminosite: 0.85)
        #expect(parTeinte.g > parTeinte.r && parTeinte.g > parTeinte.b)
    }

    @Test("Le progrès est borné à [0, 1]")
    func progresBorne() {
        #expect(MelangeCouleur.melanger(bleu, rouge, progres: -1) == MelangeCouleur.melanger(bleu, rouge, progres: 0))
        #expect(MelangeCouleur.melanger(bleu, rouge, progres: 3) == MelangeCouleur.melanger(bleu, rouge, progres: 1))
    }
}

/// Couleur de la carte du score : bleue tant que le jour n'a pas de score
/// fiable, transition seulement si la couleur change.
struct CouleurHaloTests {

    @Test("Score du jour représentatif : c'est sa couleur")
    func scoreDuJour() {
        #expect(CouleurHalo.scoreCouleur(scoreDuJour: 72) == 72)
    }

    @Test("Matin : la couleur d'hier mémorisée glisse vers le bleu de la journée en cours")
    func matinVersBleu() {
        #expect(CouleurHalo.doitTransitionner(depuis: 84, vers: CouleurHalo.scoreCouleur(scoreDuJour: nil)))
    }

    @Test("Jour « En cours » ou aucune donnée : bleu (nil), jamais la couleur d'hier")
    func aucuneDonnee() {
        #expect(CouleurHalo.scoreCouleur(scoreDuJour: nil) == nil)
    }

    @Test("Même couleur qu'au lancement précédent : aucune transition")
    func memeCouleur() {
        #expect(!CouleurHalo.doitTransitionner(depuis: 84, vers: 84))
        #expect(!CouleurHalo.doitTransitionner(depuis: nil, vers: nil))
    }

    @Test("Couleur changée, ou premier score après un hub vide : transition")
    func couleurChangee() {
        #expect(CouleurHalo.doitTransitionner(depuis: 84, vers: 61))
        #expect(CouleurHalo.doitTransitionner(depuis: nil, vers: 70))
    }

    @Test("Mémorisation : lecture de ce qui a été enregistré, effacement sans score")
    func memorisation() throws {
        let defaults = try #require(UserDefaults(suiteName: "CouleurHaloTests"))
        defaults.removePersistentDomain(forName: "CouleurHaloTests")
        #expect(CouleurHalo.lire(defaults) == nil)
        CouleurHalo.enregistrer(77, defaults)
        #expect(CouleurHalo.lire(defaults) == 77)
        CouleurHalo.enregistrer(nil, defaults)
        #expect(CouleurHalo.lire(defaults) == nil)
    }
}

/// Couleurs du mesh du halo : plus d'écart entre les zones, mais jamais la
/// teinte d'un autre palier du score.
@MainActor
struct MeshScoreHaloTests {

    /// Teinte (0…1) d'une couleur sRGB.
    private func teinte(_ c: CouleurRVB) -> Double {
        let maxi = max(c.r, c.g, c.b), mini = min(c.r, c.g, c.b), d = maxi - mini
        guard d > 0 else { return 0 }
        var h: Double
        if maxi == c.r { h = ((c.g - c.b) / d).truncatingRemainder(dividingBy: 6) }
        else if maxi == c.g { h = (c.b - c.r) / d + 2 }
        else { h = (c.r - c.g) / d + 4 }
        h /= 6
        return h < 0 ? h + 1 : h
    }

    private func ecart(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 1)
        return min(d, 1 - d)
    }

    @Test("Écart de teinte du halo borné à ± 25°")
    func borneTheorique() {
        #expect(MeshScore.ecartTeinteMax(amplitude: MeshScore.amplitudeHalo) <= 25.0 / 360)
        #expect(MeshScore.ecartTeinteMax(amplitude: MeshScore.amplitudeHalo) > MeshScore.ecartTeinteMax(amplitude: 1))
    }

    @Test("Aucun point du mesh ne s'éloigne de plus de 25° de la teinte du score", arguments: [10, 35, 62, 85, 100])
    func borneMesuree(score: Int) {
        let reference = CouleurScore.hue(pour: score)
        for phase in stride(from: 0.0, to: 40.0, by: 1.3) {
            for c in MeshScore.composantes(pour: score, phase: phase, amplitude: MeshScore.amplitudeHalo) {
                #expect(ecart(teinte(c), reference) <= 25.0 / 360 + 0.002)
            }
        }
    }
}


/// Texte du halo : blanc ou quasi-noir, choisi par contraste WCAG réel.
@MainActor
struct TexteSurHaloTests {

    @Test("Contraste WCAG : blanc sur noir = 21:1, identique = 1:1")
    func valeursConnues() {
        let blanc = CouleurRVB(r: 1, g: 1, b: 1), noir = CouleurRVB(r: 0, g: 0, b: 0)
        #expect(abs(ContrasteWCAG.rapport(blanc, noir) - 21) < 0.001)
        #expect(abs(ContrasteWCAG.rapport(noir, blanc) - 21) < 0.001)
        #expect(abs(ContrasteWCAG.rapport(blanc, blanc) - 1) < 0.001)
        // #777777 sur blanc ≈ 4,48:1 (valeur de référence courante).
        let gris = CouleurRVB(r: 0x77 / 255.0, g: 0x77 / 255.0, b: 0x77 / 255.0)
        #expect(abs(ContrasteWCAG.rapport(gris, blanc) - 4.48) < 0.01)
    }

    @Test("Le texte retenu garde au moins 3:1 sur tout le halo", arguments: Array(stride(from: 0, through: 100, by: 10)))
    func lisible(score: Int) {
        let choix = MeshScore.texteSurHalo(score: score)
        #expect(MeshScore.contrasteMinimal(choix, score: score) >= 3)
    }

    @Test("Vert lumineux (62) : texte sombre, le blanc y serait illisible")
    func score62() {
        #expect(MeshScore.texteSurHalo(score: 62) == .sombre)
    }

    @Test("Le blanc est retenu dès qu'il fait au moins 90 % du contraste du noir", arguments: Array(stride(from: 0, through: 100, by: 5)))
    func preferenceBlanc(score: Int) {
        let clair = MeshScore.contrasteBrut(.clair, score: score)
        let sombre = MeshScore.contrasteBrut(.sombre, score: score)
        #expect(MeshScore.texteSurHalo(score: score) == (clair * 1.1 >= sombre ? .clair : .sombre))
    }

    @Test("Hystérésis : un score voisin de la frontière ne fait pas basculer le texte")
    func hysteresis() {
        for score in 0...100 {
            let neuf = MeshScore.texteSurHalo(score: score)
            // Repartir du choix du score lui-même ne le change jamais.
            #expect(MeshScore.texteSurHalo(score: score, precedent: neuf) == neuf)
        }
    }
}

/// Cartes « Maintenant » en verre sur le halo : texte courant lisible.
@MainActor
struct VerreSurHaloTests {

    @Test("Texte principal et secondaire ≥ 4,5:1 sur le verre, quel que soit le score", arguments: Array(stride(from: 0, through: 100, by: 5)))
    func lisible(score: Int) {
        let texte = MeshScore.texteSurHalo(score: score)
        let voile = MeshScore.voileVerre(texte, score: score)
        #expect(MeshScore.contrasteSurVerre(texte, secondaire: false, score: score, voile: voile) >= 4.5)
        #expect(MeshScore.contrasteSurVerre(texte, secondaire: true, score: score, voile: voile) >= 4.5)
    }

    @Test("Halo bleu sans score : même garantie")
    func sansScore() {
        let texte = MeshScore.texteSurHalo(score: nil)
        let voile = MeshScore.voileVerre(texte, score: nil)
        #expect(MeshScore.contrasteSurVerre(texte, secondaire: true, score: nil, voile: voile) >= 4.5)
    }

    @Test("Voile jamais sous le minimum (plus couvrant que les pastilles)", arguments: [nil, 10, 40, 62, 90] as [Int?])
    func voileMinimal(score: Int?) {
        let texte = MeshScore.texteSurHalo(score: score)
        #expect(MeshScore.voileVerre(texte, score: score) >= MeshScore.voileVerreMinimal)
    }

    @Test("Relevé des contrastes (rapport)")
    func releve() {
        for score in [nil, 15, 40, 62, 85] as [Int?] {
            let texte = MeshScore.texteSurHalo(score: score)
            let voile = MeshScore.voileVerre(texte, score: score)
            let p = MeshScore.contrasteSurVerre(texte, secondaire: false, score: score, voile: voile)
            let s = MeshScore.contrasteSurVerre(texte, secondaire: true, score: score, voile: voile)
            print("RELEVE score=\(score.map(String.init) ?? "-") texte=\(texte) voile=\(String(format: "%.2f", voile)) principal=\(String(format: "%.1f", p)) secondaire=\(String(format: "%.1f", s))")
        }
    }
}

/// Dégradé animé de la carte du score : points continus et amples, couleurs bornées.
@MainActor
struct BlobsScoreTests {

    @Test("Points continus, y compris avec un temps de l'ordre de 10⁹ s")
    func continuite() {
        let base = Date.now.timeIntervalSinceReferenceDate
        for k in 0..<2000 {
            let s = base + Double(k) * 0.37
            let a = BlobsScore.points(temps: s), b = BlobsScore.points(temps: s + 1.0 / 120)
            for (p, q) in zip(a, b) { #expect(max(abs(p.x - q.x), abs(p.y - q.y)) < 0.01) }
        }
    }

    @Test("Le point central parcourt la carte, sans jamais croiser un bord")
    func amplitudeSansPli() {
        var xs: [Float] = [], ys: [Float] = []
        for k in 0..<20000 {
            let p = BlobsScore.points(temps: Double(k) * 0.173, agitation: k % 3 == 0 ? 2.5 : 1)
            xs.append(p[4].x); ys.append(p[4].y)
            #expect(p[4].x > 0.15 && p[4].x < 0.85 && p[4].y > 0.15 && p[4].y < 0.85)
            for i in [1, 7] { #expect(p[i].x > 0.15 && p[i].x < 0.85) }
            for i in [3, 5] { #expect(p[i].y > 0.15 && p[i].y < 0.85) }
        }
        #expect(xs.min()! < 0.3 && xs.max()! > 0.7 && ys.min()! < 0.3 && ys.max()! > 0.7)
    }

    @Test("Couleurs affichées : teinte dans ± 24,5° du score", arguments: [15, 40, 62, 85])
    func couleursBornees(score: Int) {
        let reference = CouleurScore.hue(pour: score)
        for k in 0..<500 {
            for c in BlobsScore.couleursBrutes(pour: score, temps: Double(k) * 1.37) {
                #expect(abs(ecartTeinte(c, reference)) <= 25.0 / 360 + 0.002)
            }
        }
    }

    @Test("Le temps parcouru à l'ouverture est continu (changements de vitesse compris)")
    func ouvertureContinue() {
        for chargement in [nil, 0.1, 0.5, 1.4, 5] as [TimeInterval?] {
            var precedent = VitesseOuvertureHalo.tempsParcouru(a: 0, chargementTermine: chargement)
            for k in 1...6000 {
                let t = Double(k) * 0.001
                let v = VitesseOuvertureHalo.tempsParcouru(a: t, chargementTermine: chargement)
                #expect(v - precedent >= 0 && v - precedent <= VitesseOuvertureHalo.vitesseRapide * 0.001 + 1e-6)
                precedent = v
            }
        }
    }

    @Test("Extrêmes : teintes dans ± 24,5°, moyenne sur la teinte du score", arguments: [15, 40, 62, 85])
    func teintesBornees(score: Int) {
        let reference = CouleurScore.hue(pour: score)
        let ecarts = BlobsScore.paletteBrute(pour: score).map { ecartTeinte($0, reference) }
        for d in ecarts { #expect(abs(d) <= 25.0 / 360 + 0.002) }
        #expect(abs(ecarts.reduce(0, +) / Double(ecarts.count)) < 0.01)
    }

    @Test("RELEVE contraste du texte sur les taches")
    func releve() {
        for score in [nil, 0, 10, 15, 25, 40, 55, 62, 70, 85, 100] as [Int?] {
            let t = MeshScore.texteSurHalo(score: score)
            print("RELEVE3 \(score.map(String.init) ?? "-") \(t) min=\(MeshScore.contrasteMinimal(t, score: score)) voile=\(BlobsScore.voile(BlobsScore.paletteBrute(pour: score), texte: t))")
        }
    }

    private func ecartTeinte(_ c: CouleurRVB, _ reference: Double) -> Double {
        let maxi = max(c.r, c.g, c.b), mini = min(c.r, c.g, c.b), delta = maxi - mini
        var h: Double
        if maxi == c.r { h = ((c.g - c.b) / delta).truncatingRemainder(dividingBy: 6) }
        else if maxi == c.g { h = (c.b - c.r) / delta + 2 }
        else { h = (c.r - c.g) / delta + 4 }
        h /= 6
        var d = h - reference
        d -= d.rounded()
        return d
    }
}
