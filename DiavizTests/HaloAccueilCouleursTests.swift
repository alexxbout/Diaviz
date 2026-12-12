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

    // MARK: Texte sur le halo

    @Test("Sans score : halo bleu, texte blanc")
    func sansScore() {
        #expect(CouleurScore.texteSurHalo(score: nil) == .clair)
    }

    @Test("Teintes jaune-orangé (30 à 65) : texte quasi-noir, bornes incluses")
    func teintesClaires() {
        #expect(CouleurScore.texteSurHalo(score: 30) == .sombre)
        #expect(CouleurScore.texteSurHalo(score: 48) == .sombre)
        #expect(CouleurScore.texteSurHalo(score: 65) == .sombre)
    }

    @Test("Rouge (sous 30) et vert (au-dessus de 65) : texte blanc")
    func teintesFoncees() {
        #expect(CouleurScore.texteSurHalo(score: 0) == .clair)
        #expect(CouleurScore.texteSurHalo(score: 29) == .clair)
        #expect(CouleurScore.texteSurHalo(score: 66) == .clair)
        #expect(CouleurScore.texteSurHalo(score: 100) == .clair)
    }

    // MARK: Mélange perceptuel

    private let bleu = CouleurRVB.depuisTSL(teinte: 0.60, saturation: 0.86, luminosite: 0.85)
    private let rouge = CouleurRVB.depuisTSL(teinte: 0.0, saturation: 0.86, luminosite: 0.85)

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
