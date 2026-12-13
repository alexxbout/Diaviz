//
//  EtatScoreJourTests.swift
//  DiavizTests
//

import Foundation
import SwiftUI
import Testing
@testable import Diaviz

/// Score du jour en cours : rien sous 3 h, provisoire de 3 à 6 h, fiable dès 6 h.
@MainActor
struct EtatScoreJourTests {

    @Test("Bornes exactes des trois états")
    func bornes() {
        let minute = 1.0 / 60
        #expect(ScoreService.etatJour(heuresDonnees: 0) == .enCours)
        #expect(ScoreService.etatJour(heuresDonnees: 3 - minute) == .enCours)
        #expect(ScoreService.etatJour(heuresDonnees: 3) == .provisoire)
        #expect(ScoreService.etatJour(heuresDonnees: 6 - minute) == .provisoire)
        #expect(ScoreService.etatJour(heuresDonnees: 6) == .fiable)
        #expect(ScoreService.etatJour(heuresDonnees: 14) == .fiable)
    }

    @Test("Durée lisible des données")
    func duree() {
        #expect(ContenuHalo.duree(58.0 * 5 / 60) == "4 h 50")
        #expect(ContenuHalo.duree(6) == "6 h")
        #expect(ContenuHalo.duree(25.0 / 60) == "0 h 25")
        #expect(ContenuHalo.duree(3 - 1.0 / 60) == "2 h 59")
    }

    @Test("Fenêtre du jour : dernière mesure, jamais avant maintenant − 3 h")
    func fenetre() {
        let cal = Calendar.current
        let debut = cal.date(bySettingHour: 6, minute: 0, second: 0, of: .now)!
        func h(_ heure: Int, _ minute: Int = 0) -> Date { debut.addingTimeInterval(Double((heure - 6) * 3600 + minute * 60)) }
        // Matin, retard habituel : 13 h 52, dernière mesure 10 h 48.
        #expect(ScoreService.fenetreJourCourant(debut: debut, derniereMesure: h(10, 48), maintenant: h(13, 52)).upperBound == h(10, 52))
        // Capteur coupé à 14 h, il est 22 h : la fenêtre va jusqu'à 19 h.
        let coupe = ScoreService.fenetreJourCourant(debut: debut, derniereMesure: h(14), maintenant: h(22))
        #expect(coupe.upperBound == h(19))
        // 8 h de mesures sur 13 h attendues : couverture 61 %, pas 100 %.
        let couverture = 8.0 / (coupe.upperBound.timeIntervalSince(debut) / 3600)
        #expect(couverture < 0.62)
        // Aucune mesure : jusqu'à maintenant − 3 h.
        #expect(ScoreService.fenetreJourCourant(debut: debut, derniereMesure: nil, maintenant: h(12)).upperBound == h(9))
        // Tout début de journée : jamais avant le début.
        #expect(ScoreService.fenetreJourCourant(debut: debut, derniereMesure: nil, maintenant: h(7)).upperBound == debut)
    }

    @Test("Barre du jour provisoire bleue, comme la carte ; couleur du score sinon")
    func couleurBarre() {
        #expect(BarresSemaine.couleurBarre(score: 96, provisoire: true) == BarresSemaine.bleuProvisoire)
        #expect(BarresSemaine.couleurBarre(score: 96, provisoire: false) == CouleurScore.couleur(pour: 96))
        #expect(BarresSemaine.couleurBarre(score: 20, provisoire: true) == BarresSemaine.bleuProvisoire)
    }
}
