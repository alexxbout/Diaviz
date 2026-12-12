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

/// Couleur du halo d'un lancement à l'autre : jamais de bleu tant qu'un
/// score existe, transition seulement si la couleur change.
struct CouleurHaloTests {

    @Test("Score du jour représentatif : c'est sa couleur")
    func scoreDuJour() {
        #expect(CouleurHalo.scoreCouleur(scoreDuJour: 72, dernierScoreConnu: 84) == 72)
    }

    @Test("Jour pas encore représentatif mais historique : couleur du dernier score, pas le bleu")
    func dernierScoreConnu() {
        #expect(CouleurHalo.scoreCouleur(scoreDuJour: nil, dernierScoreConnu: 84) == 84)
    }

    @Test("Aucune donnée : bleu (nil)")
    func aucuneDonnee() {
        #expect(CouleurHalo.scoreCouleur(scoreDuJour: nil, dernierScoreConnu: nil) == nil)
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

    @Test("Halo plus profond : texte blanc sur les verts (≥ 70) et les rouges (≤ 30), au moins 3:1", arguments: [0, 10, 20, 30, 70, 80, 90, 100])
    func blancSurVertsEtRouges(score: Int) {
        #expect(MeshScore.texteSurHalo(score: score) == .clair)
        #expect(MeshScore.contrasteMinimal(.clair, score: score) >= 3)
    }

    @Test("Jaunes (50–65) : le texte retenu garde au moins 3:1", arguments: [50, 55, 60, 62, 65])
    func lisibleSurJaunes(score: Int) {
        let choix = MeshScore.texteSurHalo(score: score)
        #expect(MeshScore.contrasteMinimal(choix, score: score) >= 3)
    }

    @Test("Le choix retenu a toujours le meilleur contraste, à l'hystérésis près", arguments: Array(stride(from: 0, through: 100, by: 5)))
    func meilleurContraste(score: Int) {
        let choix = MeshScore.texteSurHalo(score: score)
        let autre: TexteSurHalo = choix == .clair ? .sombre : .clair
        #expect(MeshScore.contrasteMinimal(choix, score: score) >= MeshScore.contrasteMinimal(autre, score: score))
    }

    @Test("Hystérésis : le choix précédent tient tant que l'autre ne fait pas nettement mieux")
    func hysteresis() {
        for score in 0...100 {
            let clair = MeshScore.contrasteMinimal(.clair, score: score)
            let sombre = MeshScore.contrasteMinimal(.sombre, score: score)
            let ecart = max(clair, sombre) / min(clair, sombre)
            if ecart <= 1.15 {
                #expect(MeshScore.texteSurHalo(score: score, precedent: .clair) == .clair)
                #expect(MeshScore.texteSurHalo(score: score, precedent: .sombre) == .sombre)
            }
        }
    }
}
