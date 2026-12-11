//
//  CalculPronosticsTests.swift
//  DiavizTests
//
//  Pronostic glycémique noté à la saisie d'un repas : issue réelle sur 4 h
//  (capteur + resucrages / corrections), justesse, synthèse, verrouillage.
//

import Foundation
import Testing
@testable import Diaviz

struct CalculPronosticsTests {

    private let seuils = SeuilsGlycemiques(hypoglycemie: 70, hyperglycemie: 180)

    private func reponse(
        _ paires: [(minutes: Double, valeur: Double)],
        retourCible: TimeInterval? = 0
    ) -> ReponseGlycemique {
        let points = paires.map { PointCgm(secondesDepuisRepas: $0.minutes * 60, valeur: $0.valeur) }
        let pic = points.filter { $0.secondesDepuisRepas >= 0 }.max { $0.valeur < $1.valeur }!
        return ReponseGlycemique(
            pointsCgm: points, verdict: .bon, valeurPic: pic.valeur,
            tempsPic: pic.secondesDepuisRepas, tempsRetourCible: retourCible
        )
    }

    private func issue(
        _ r: ReponseGlycemique, resucrage: Bool = false, correction: Bool = false
    ) -> IssueGlycemique {
        CalculPronostics.issue(reponse: r, seuils: seuils, resucrageDansFenetre: resucrage, correctionDansFenetre: correction)
    }

    // MARK: - Issue

    @Test("En cible tout du long : stable")
    func stable() {
        #expect(issue(reponse([(0, 110), (60, 160), (240, 120)])) == .stable)
    }

    @Test("Pic à 238 revenu en cible : stable (seuil hyper à 250)")
    func picModere() {
        #expect(issue(reponse([(0, 110), (90, 238), (240, 150)], retourCible: 3 * 3600)) == .stable)
    }

    @Test("Pic ≥ 250 : hyper")
    func picHaut() {
        #expect(issue(reponse([(0, 110), (90, 262), (240, 150)], retourCible: 3 * 3600)) == .hyper)
    }

    @Test("Sorti de cible et jamais revenu : hyper")
    func jamaisRevenu() {
        #expect(issue(reponse([(0, 150), (120, 210), (240, 200)], retourCible: nil)) == .hyper)
    }

    @Test("Passage sous 70 : hypo")
    func hypo() {
        #expect(issue(reponse([(0, 110), (150, 62), (240, 95)])) == .hypo)
    }

    @Test("Une mesure avant le repas sous 70 ne compte pas")
    func hypoAvantRepas() {
        #expect(issue(reponse([(-30, 65), (0, 90), (120, 150), (240, 120)])) == .stable)
    }

    @Test("Resucrage dans la fenêtre : hypo, même sans passage sous 70")
    func resucrage() {
        #expect(issue(reponse([(0, 110), (150, 78), (240, 120)]), resucrage: true) == .hypo)
    }

    @Test("Correction dans la fenêtre : hyper")
    func correction() {
        #expect(issue(reponse([(0, 110), (90, 220), (240, 150)]), correction: true) == .hyper)
    }

    @Test("Hypo puis pic ≥ 250 : les deux")
    func lesDeux() {
        #expect(issue(reponse([(0, 110), (60, 65), (180, 270), (240, 170)])) == .hypoEtHyper)
    }

    // MARK: - Justesse

    @Test("Justesse par direction")
    func justesse() {
        #expect(CalculPronostics.estJuste(.hypo, issue: .hypo))
        #expect(CalculPronostics.estJuste(.hypo, issue: .hypoEtHyper))
        #expect(CalculPronostics.estJuste(.hyper, issue: .hypoEtHyper))
        #expect(CalculPronostics.estJuste(.stable, issue: .stable))
        #expect(!CalculPronostics.estJuste(.stable, issue: .hypoEtHyper))
        #expect(!CalculPronostics.estJuste(.hyper, issue: .stable))
    }

    // MARK: - Synthèse

    private func entree(
        _ d: DirectionPronostic, _ i: IssueGlycemique?, heuresAvant: Double = 1
    ) -> CalculPronostics.Entree {
        .init(id: UUID(), heure: Fixtures.reference.addingTimeInterval(-heuresAvant * 3600),
              direction: d, confiance: nil, issue: i)
    }

    @Test("Synthèse : justes, en attente, détail par direction")
    func synthese() {
        let s = CalculPronostics.synthese([
            entree(.hypo, .hypo), entree(.hypo, .stable),
            entree(.stable, .stable), entree(.stable, .hypo),
            entree(.hyper, .hyper), entree(.hyper, nil),
        ])
        #expect(s.juges == 5)
        #expect(s.justes == 3)
        #expect(s.enAttente == 1)
        #expect(s.parDirection == [
            .init(direction: .hypo, justes: 1, total: 2),
            .init(direction: .stable, justes: 1, total: 2),
            .init(direction: .hyper, justes: 1, total: 1),
        ])
        #expect(!s.assezPourStats)
    }

    @Test("Hypos non vues : annoncé stable ou hyper, fini en hypo, plus récent d'abord")
    func hyposNonVues() {
        let ancienne = entree(.stable, .hypo, heuresAvant: 48)
        let recente = entree(.hyper, .hypoEtHyper, heuresAvant: 2)
        let vue = entree(.hypo, .hypo)
        let s = CalculPronostics.synthese([ancienne, vue, recente])
        #expect(s.hyposNonVues == [recente.id, ancienne.id])
    }

    @Test("Seuil d'affichage des chiffres à 30 pronostics jugés")
    func seuil() {
        let s = CalculPronostics.synthese((0..<30).map { _ in entree(.stable, .stable) })
        #expect(s.assezPourStats)
    }

    // MARK: - Verrouillage

    @Test("Modifiable jusqu'à 30 min après l'heure du repas")
    func verrouillage() {
        let t0 = Fixtures.reference
        #expect(CalculPronostics.estModifiable(heureRepas: t0, maintenant: t0.addingTimeInterval(29 * 60)))
        #expect(!CalculPronostics.estModifiable(heureRepas: t0, maintenant: t0.addingTimeInterval(31 * 60)))
    }
}
