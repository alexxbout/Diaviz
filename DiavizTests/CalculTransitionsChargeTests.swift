//
//  CalculTransitionsChargeTests.swift
//  DiavizTests
//
//  Transitions de charge : détection sur l'activité seule (4 jours face aux
//  3 semaines d'avant pour une hausse, 7 jours pour une baisse), jours de
//  repos sans effet, fin quand l'activité redevient habituelle, historique
//  des réglages.
//

import Foundation
import Testing
@testable import Diaviz

@MainActor
struct CalculTransitionsChargeTests {

    private typealias C = CalculTransitionsCharge

    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return c
    }()

    /// Vendredi 13 novembre 2026, 20 h.
    private var maintenant: Date { cal.date(from: DateComponents(year: 2026, month: 11, day: 13, hour: 20)) ?? Date() }
    private var aujourdhui: Date { cal.startOfDay(for: maintenant) }

    /// Séance d'une heure à 18 h, `n` jours avant aujourd'hui.
    private func seance(_ n: Int) -> SeancePourCharge {
        let jour = cal.date(byAdding: .day, value: -n, to: aujourdhui) ?? aujourdhui
        return SeancePourCharge(
            debut: cal.date(byAdding: .hour, value: 18, to: jour) ?? jour,
            dureeMin: 60, intensite: .moderee, fcMoyenne: nil, typeActiviteHK: nil
        )
    }

    /// Une séance tous les `pas` jours, de `depuis` à `jusqua` jours avant
    /// aujourd'hui (inclus).
    private func reguliere(depuis: Int, jusqua: Int, pas: Int) -> [SeancePourCharge] {
        stride(from: depuis, through: jusqua, by: -pas).map(seance)
    }

    private func analyser(_ seances: [SeancePourCharge], historique: HistoriqueReglages = .vide) -> SyntheseTransitions {
        let premiere = seances.map(\.debut).min()
        let contexte = CalculChargeActive.contexte(
            seances: seances, bouts: nil, debutHistorique: premiere, fcMax: .theorique,
            maintenant: maintenant, calendrier: cal
        )
        return C.analyser(
            charge: contexte, historique: historique, seances: [], resucrages: [], hypos: [], glycemies: [],
            maintenant: maintenant
        )
    }

    private func jour(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: aujourdhui) ?? aujourdhui }

    // MARK: - Hausse

    @Test func repriseDetecteeAuPremierJourDeSeance() {
        // Une séance par semaine pendant 4 mois, puis trois soirs de suite.
        let seances = reguliere(depuis: 120, jusqua: 7, pas: 7) + [seance(2), seance(1), seance(0)]
        let t = analyser(seances)
        #expect(t.enCours?.sens == .hausse)
        #expect(t.enCours?.debut == jour(2))
        #expect((t.comparaison?.ecart ?? 0) >= C.seuilHausse - 1)
        #expect(t.comparaison?.historiqueCourt == false)
    }

    @Test func unJourDeReposNeBloquePasLaReprise() {
        // Une séance tous les deux jours : l'ancien calcul (3 jours d'affilée
        // au-dessus du seuil) ne basculait jamais.
        let seances = reguliere(depuis: 120, jusqua: 9, pas: 7) + [seance(4), seance(2), seance(0)]
        #expect(analyser(seances).enCours?.sens == .hausse)
    }

    @Test func repriseApresUneBaisseGardeSaPremiereSeance() {
        // Trois séances par semaine, puis une par semaine pendant 5 semaines
        // (la baisse s'ouvre puis se referme), puis deux soirs de suite : la
        // reprise date du premier des deux, même si la baisse s'est refermée
        // entre-temps.
        let seances = (44...120).filter { [0, 2, 4].contains($0 % 7) }.map(seance)
            + [37, 30, 23, 16, 9].map(seance) + [seance(2), seance(1)]
        let t = analyser(seances)
        #expect(t.enCours?.sens == .hausse)
        #expect(t.enCours?.debut == jour(2), "début \(String(describing: t.enCours?.debut)) · frise \(t.frise.map { "\($0.nature)@\($0.debut)" })")
        #expect(t.enCours?.pendant.seances == 2)
    }

    @Test func uneSeuleSeanceNOuvreRien() {
        let seances = reguliere(depuis: 120, jusqua: 8, pas: 7) + [seance(0)]
        #expect(analyser(seances).enCours == nil)
    }

    @Test func activiteReguliereResteStable() {
        // Trois séances par semaine depuis 4 mois.
        let seances = (0...120).filter { [0, 2, 4].contains($0 % 7) }.map(seance)
        let t = analyser(seances)
        #expect(t.enCours == nil)
        #expect(t.comparaison != nil)
        #expect(abs(t.comparaison?.ecart ?? 1) < C.seuilRetour)
    }

    // MARK: - Baisse et fin

    @Test func arretDetecteCommeBaisse() {
        let seances = (10...120).filter { [0, 2, 4].contains($0 % 7) }.map(seance)
        let t = analyser(seances)
        #expect(t.enCours?.sens == .baisse)
    }

    @Test func repriseDevenueHabituelleSeTermine() {
        // Une séance par semaine, puis quatre par semaine depuis 6 semaines :
        // la hausse s'est ouverte puis refermée.
        let avant = reguliere(depuis: 120, jusqua: 46, pas: 7)
        let apres = (0...42).filter { [0, 1, 3, 5].contains($0 % 7) }.map(seance)
        let t = analyser(avant + apres)
        #expect(t.enCours == nil)
        #expect(t.passees.contains { $0.sens == .hausse })
        let hausse = t.passees.first { $0.sens == .hausse }
        #expect((hausse?.pendant.jours ?? 0) >= C.dureeMinimumJours)
    }

    @Test func hausseSeTermineQuandLesSeancesSArretent() {
        // Exemple : activité régulière puis arrêt, deux séances,
        // trois soirs de reprise, puis plus rien depuis 7 jours. La hausse ne
        // doit plus être en cours : elle s'arrête au lendemain de la dernière
        // séance, même si l'arrêt n'est pas assez net pour une baisse.
        let seances = (50...120).filter { [0, 2, 4].contains($0 % 7) }.map(seance)
            + [seance(13), seance(12), seance(9), seance(8), seance(7)]
        let t = analyser(seances)
        #expect(t.enCours?.sens != .hausse, "frise \(t.frise.map { "\($0.nature)@\($0.debut)" })")
        let hausse = t.passees.first { $0.sens == .hausse }
        #expect(hausse?.fin == jour(6), "fin \(String(describing: hausse?.fin))")
    }

    @Test func uneSeanceTousLesTroisJoursGardeLaHausse() {
        let seances = reguliere(depuis: 120, jusqua: 14, pas: 7) + [seance(10), seance(7), seance(4), seance(1)]
        let t = analyser(seances)
        #expect(t.enCours?.sens == .hausse, "frise \(t.frise.map { "\($0.nature)@\($0.debut)" })")
    }

    // MARK: - Frise

    @Test func friseCouvreLesTrenteEtUnDerniersJours() {
        let seances = reguliere(depuis: 120, jusqua: 7, pas: 7) + [seance(2), seance(1), seance(0)]
        let t = analyser(seances)
        #expect(t.debutFrise == jour(C.joursFrise - 1))
        #expect(t.frise.first?.debut == t.debutFrise)
        #expect(t.frise.last?.nature == .hausse)
        #expect(t.joursSeancesFrise.contains(jour(0)))
        // Les jours plus anciens restent consultables ; la frise en est la fin.
        #expect(t.joursHorizon.count > t.joursFrise.count)
        #expect(Array(t.joursHorizon.suffix(t.joursFrise.count)) == t.joursFrise)
    }

    // MARK: - Réglages

    @Test func changementDeLenteDate() {
        let historique = HistoriqueReglages(entrees: [
            .lente: [
                .init(date: jour(5), valeur: 16),
                .init(date: jour(4), valeur: 16),
                .init(date: jour(1), valeur: 14)
            ]
        ])
        #expect(historique.changements.count == 1)
        #expect(historique.changements.first?.ancienne == 16)
        #expect(historique.changements.first?.nouvelle == 14)
        #expect(historique.valeur(.lente, a: jour(2)) == 16)
        #expect(historique.valeur(.lente, a: jour(0)) == 14)

        let seances = reguliere(depuis: 120, jusqua: 7, pas: 7) + [seance(2), seance(1), seance(0)]
        let t = analyser(seances, historique: historique)
        #expect(t.enCours?.changements.count == 1)
        #expect(t.changementsFrise.count == 1)
        #expect(t.comparaison?.lenteAvant == 16)
        #expect(t.comparaison?.lenteActuelle == 14)
    }

    @Test func unChangementDeReglageNOuvreJamaisDeTransition() {
        let historique = HistoriqueReglages(entrees: [
            .lente: [.init(date: jour(30), valeur: 16), .init(date: jour(2), valeur: 12)]
        ])
        let seances = reguliere(depuis: 120, jusqua: 0, pas: 7)
        #expect(analyser(seances, historique: historique).enCours == nil)
    }

    // MARK: - Badges

    @Test func lesBadgesLisentLesTransitions() {
        // Même scénario que la reprise : le niveau affiché ailleurs (repas,
        // nuit, soirs) dit « en hausse » depuis le début de la reprise.
        let seances = reguliere(depuis: 120, jusqua: 7, pas: 7) + [seance(2), seance(1), seance(0)]
        let contexte = CalculChargeActive.contexte(
            seances: seances, bouts: nil, debutHistorique: seances.map(\.debut).min(), fcMax: .theorique,
            maintenant: maintenant, calendrier: cal
        )
        #expect(contexte.niveau(le: maintenant) == .haute)
        #expect(contexte.niveau(le: jour(5)) == .normale)
        #expect(contexte.niveauxParJour[jour(1)] == .haute)
        guard case let .disponible(_, niveau, depuisJours) = contexte.synthese(a: maintenant).etat else {
            Issue.record("synthèse indisponible")
            return
        }
        #expect(niveau == .haute)
        #expect(depuisJours == 3)
    }

    // MARK: - Suivi

    @Test func resumeDesNuitsApresUnChangementDeDose() {
        let nuits = [
            NuitLente(date: jour(3), dose: 16, nature: .hypo, ecart: -60, plusBas: 62, hypo: nil),
            NuitLente(date: jour(2), dose: 16, nature: .pic, ecart: -48, plusBas: 81, hypo: nil),
            NuitLente(date: jour(1), dose: 14, nature: .observation, ecart: -12, plusBas: 104, hypo: nil)
        ]
        #expect(CalculSuiviReglages.resumeNuits(nuits, doseActuelle: 14) == "1re nuit à 14 U sans hypo")
        #expect(CalculSuiviReglages.resumeNuits(nuits, doseActuelle: 16) == "2 nuits à 16 U, 1 hypo")
        #expect(CalculSuiviReglages.resumeRepas([.enCible, .hypo, .enCible]) == "3 repas : 1 hypo")
        #expect(CalculSuiviReglages.resumeRepas([.enCible, .pic, .ecarte]) == "2 repas : 1 pic, 1 écarté")
        #expect(CalculSuiviReglages.resumeRepas([.enCible, .enCible]) == "2 repas en cible")
    }
}
