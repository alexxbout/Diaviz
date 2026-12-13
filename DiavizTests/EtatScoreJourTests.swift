//
//  EtatScoreJourTests.swift
//  DiavizTests
//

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
}
