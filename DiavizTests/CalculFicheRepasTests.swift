//
//  CalculFicheRepasTests.swift
//  DiavizTests
//
//  Fiches repas : lignes du tableau (avant, pic, +3 h), synthèse (médianes,
//  plage de doses), prises polluées sorties des statistiques ; regroupement
//  de « Repas à revoir » par fiche plutôt que par composition.
//

import Foundation
import Testing
@testable import Diaviz

struct CalculFicheRepasTests {

    private let t0 = Fixtures.reference

    private func points(_ paires: [(minutes: Double, valeur: Double)]) -> [PointCgm] {
        paires.map { PointCgm(secondesDepuisRepas: $0.minutes * 60, valeur: $0.valeur) }
    }

    private func prise(
        joursAvant: Double = 0, dose: Double = 6, glucides: Int = 78,
        courbe: [(minutes: Double, valeur: Double)] = [(-5, 110), (60, 190), (120, 210), (180, 150), (240, 120)],
        verdict: VerdictGlycemique? = .bon,
        raisons: Set<RaisonExclusionFenetre> = [],
        exclue: Bool = false
    ) -> PriseFiche {
        PriseFiche(
            id: UUID(), heure: t0.addingTimeInterval(-joursAvant * 86_400), glucides: glucides,
            dose: dose, points: points(courbe), verdict: verdict,
            raisonsExclusion: raisons, exclueManuellement: exclue
        )
    }

    // MARK: - Lignes

    @Test("Ligne : glycémie avant, pic sur 0–4 h, valeur à 3 h")
    func ligneValeurs() {
        let l = CalculFicheRepas.ligne(prise())
        #expect(l.glycemieAvant == 110)
        #expect(l.pic == 210)
        #expect(l.aTroisHeures == 150)
        #expect(l.courbe.count == 4)
        #expect(l.courbe.first?.minutes == 60)
    }

    @Test("Ligne : mesure avant trop ancienne ou pas de mesure vers 3 h → absentes")
    func ligneAbsences() {
        let l = CalculFicheRepas.ligne(prise(courbe: [(-40, 100), (60, 180), (120, 160)]))
        #expect(l.glycemieAvant == nil)
        #expect(l.aTroisHeures == nil)
        #expect(l.pic == 180)
    }

    @Test("Le pic ignore ce qui précède le repas")
    func picApresRepas() {
        let l = CalculFicheRepas.ligne(prise(courbe: [(-30, 300), (0, 120), (90, 170)]))
        #expect(l.pic == 170)
    }

    @Test("Hors cible = verdict mauvais")
    func horsCible() {
        #expect(CalculFicheRepas.ligne(prise(verdict: .mauvais)).horsCible)
        #expect(!CalculFicheRepas.ligne(prise(verdict: nil)).horsCible)
    }

    @Test("Lignes triées de la plus récente à la plus ancienne")
    func tri() {
        let ancienne = prise(joursAvant: 10)
        let recente = prise(joursAvant: 1)
        let lignes = CalculFicheRepas.lignes([ancienne, recente])
        #expect(lignes.map(\.id) == [recente.id, ancienne.id])
    }

    // MARK: - Synthèse

    @Test("Synthèse : plage des doses et médianes sur les prises retenues")
    func resume() {
        let prises = [
            prise(joursAvant: 1, dose: 6, courbe: [(0, 100), (60, 200), (180, 140)]),
            prise(joursAvant: 2, dose: 8, courbe: [(0, 120), (60, 220), (180, 160)]),
            prise(joursAvant: 3, dose: 7, courbe: [(0, 140), (60, 240), (180, 180)]),
        ]
        let r = CalculFicheRepas.resume(prises)
        #expect(r.nombrePrises == 3)
        #expect(r.nombreRetenues == 3)
        #expect(r.doseMin == 6)
        #expect(r.doseMax == 8)
        #expect(r.medianeAvant == 120)
        #expect(r.medianePic == 220)
        #expect(r.medianeTroisHeures == 160)
    }

    @Test("Prises polluées ou exclues : comptées dans le total, hors statistiques")
    func pollueesHorsStatistiques() {
        let prises = [
            prise(joursAvant: 1, dose: 6, courbe: [(0, 100), (60, 200)]),
            prise(joursAvant: 2, dose: 12, courbe: [(0, 300), (60, 350)], raisons: [.sport]),
            prise(joursAvant: 3, dose: 1, courbe: [(0, 50), (60, 90)], exclue: true),
        ]
        let r = CalculFicheRepas.resume(prises)
        #expect(r.nombrePrises == 3)
        #expect(r.nombreRetenues == 1)
        #expect(r.doseMin == 6)
        #expect(r.doseMax == 6)
        #expect(r.medianePic == 200)
    }

    @Test("Prise sans dose saisie : hors plage des doses")
    func sansDose() {
        let r = CalculFicheRepas.resume([prise(dose: 0), prise(joursAvant: 1, dose: 5)])
        #expect(r.doseMin == 5)
        #expect(r.doseMax == 5)
    }

    @Test("Aucune prise → synthèse vide")
    func vide() {
        let r = CalculFicheRepas.resume([])
        #expect(r.nombrePrises == 0)
        #expect(r.doseMin == nil)
        #expect(r.medianePic == nil)
    }

    @Test("Médiane d'un nombre pair de valeurs")
    func medianePaire() {
        #expect(CalculFicheRepas.mediane([100, 200, 140, 160]) == 150)
        #expect(CalculFicheRepas.mediane([]) == nil)
    }

    // MARK: - Regroupement de « Repas à revoir » par fiche

    @Test("Un repas rattaché à une fiche se groupe par la fiche, pas par sa composition")
    func cleGroupeFiche() {
        let idFiche = UUID()
        let a = Repas(heure: t0, aliments: [Aliment(emoji: "🍔", nom: "Menu Big", quantite: 0, glucides: 78, insuline: 0)])
        a.idFiche = idFiche
        let b = Repas(heure: t0, aliments: [Aliment(emoji: "🍔", nom: "Autre nom", quantite: 0, glucides: 95, insuline: 0)])
        b.idFiche = idFiche
        let c = Repas(heure: t0, aliments: [Aliment(emoji: "🍔", nom: "Menu Big", quantite: 0, glucides: 78, insuline: 0)])
        #expect(CalculRepasARevoir.cleGroupe(a) == CalculRepasARevoir.cleGroupe(b))
        #expect(CalculRepasARevoir.cleGroupe(a) == .fiche(idFiche))
        #expect(CalculRepasARevoir.cleGroupe(c) == .signature(["menu big"]))
        #expect(CalculRepasARevoir.cleGroupe(a) != CalculRepasARevoir.cleGroupe(c))
    }

    @Test("Repas à revoir : prises d'une même fiche groupées malgré noms et glucides différents")
    func groupementParFiche() {
        let maintenant = t0.addingTimeInterval(86_400 * 2)
        let idFiche = UUID()
        func repas(_ nom: String, glucides: Int, joursAvant: Double, verdict: VerdictGlycemique) -> Repas {
            let r = Repas(
                heure: maintenant.addingTimeInterval(-joursAvant * 86_400),
                aliments: [Aliment(emoji: "🍔", nom: nom, quantite: 0, glucides: glucides, insuline: 0)],
                etatAnalyse: .disponible(ReponseGlycemique(
                    pointsCgm: points([(0, 120), (60, 250)]), verdict: verdict,
                    valeurPic: 250, tempsPic: 3_600, tempsRetourCible: nil
                ))
            )
            r.idFiche = idFiche
            return r
        }
        let cartes = CalculRepasARevoir.analyser(
            repas: [
                repas("Menu Big", glucides: 70, joursAvant: 10, verdict: .bon),
                repas("Menu Big Tasty", glucides: 110, joursAvant: 1, verdict: .mauvais),
            ],
            horairesRepas: .defaut(),
            occurrencesMinimales: 2,
            idsMasques: [],
            maintenant: maintenant
        )
        #expect(cartes.count == 1)
        #expect(cartes.first?.nombreOccurrences == 2)
    }
}

/// Prise de fiche dans la saisie : une seule entrée, glucides exacts, aucune
/// dose, quantité enregistrée nulle.
@MainActor
struct EntreeFicheTests {

    @Test("Entrée de fiche : glucides exacts, aucune dose, id de fiche retrouvé")
    func entreeFiche() {
        let id = UUID()
        let entree = EntreeAliment(fiche: id, titre: "Menu Big Tasty", emoji: "🍔", glucides: 78)
        #expect(entree.glucides == 78)
        #expect(entree.doseInsuline == nil)
        #expect(entree.idFiche == id)

        // Glucides changés pour cette fois (page d'aliment) : même entrée.
        var modifiee = entree
        modifiee.quantiteGrammes = 95 * 100 / entree.aliment.glucides
        #expect(modifiee.id == entree.id)
        #expect(modifiee.glucides == 95)

        let aliment = Aliment(depuis: modifiee)
        #expect(aliment.quantite == 0)
        #expect(aliment.glucides == 95)
        #expect(aliment.insuline == 0)
        #expect(aliment.nom == "Menu Big Tasty")
    }

    @Test("Un aliment ordinaire n'a pas d'id de fiche")
    func alimentOrdinaire() {
        let entree = EntreeAliment(
            aliment: .ciqual(AlimentCiqual(id: 1, nom: "Pomme", calories: 52, glucides: 14, sucres: 10, proteines: 0, lipides: 0, fibres: 2, emoji: "🍎")),
            quantiteGrammes: 150, quantiteApproximative: false, doseInsuline: nil, note: ""
        )
        #expect(entree.idFiche == nil)
    }
}
