//
//  CalculJourneeTests.swift
//  DiavizTests
//
//  Assemblage d'une journée minuit → minuit pour l'écran Journée : bornes du
//  jour, dédoublonnage, trous capteur, bolus portés par leur repas, épisodes,
//  libellés de réglages partagés avec le rapport médecin.
//

import Foundation
import Testing
@testable import Diaviz

struct CalculJourneeTests {

    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }()

    private var minuit: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 1))! }
    private func a(_ h: Double) -> Date { minuit.addingTimeInterval(h * 3600) }
    private var apres: Date { a(48) }

    private func construire(_ s: CalculJournee.Sources, maintenant: Date? = nil) -> Journee {
        CalculJournee.construire(jour: a(12), sources: s, maintenant: maintenant ?? apres, calendrier: cal)
    }

    @Test("Seules les glycémies du jour calendaire sont gardées, une par minute")
    func bornesEtDoublons() {
        var s = CalculJournee.Sources()
        s.lectures = [(a(-0.1), 100), (a(1), 110), (a(1).addingTimeInterval(20), 111), (a(23.9), 120), (a(24.1), 130)]
        let j = construire(s)
        #expect(j.glycemies.map(\.valeur) == [110, 120])
        #expect(j.debut == minuit)
    }

    @Test("Trou capteur au-delà de 20 min")
    func trous() {
        var s = CalculJournee.Sources()
        s.lectures = [(a(1), 100), (a(1.25), 100), (a(2), 100)]
        let j = construire(s)
        #expect(j.trous.count == 1)
        #expect(j.trous.first?.start == a(1.25))
    }

    @Test("Bolus rattaché porté par le repas, pas en double dans les événements")
    func bolusRattache() {
        let repasId = UUID()
        var s = CalculJournee.Sources()
        s.repas = [.init(id: repasId, date: a(12), libelle: "Déjeuner", glucides: 60, insulineSaisie: 0)]
        s.injections = [
            .init(id: UUID(), date: a(12), type: .rapideRepas, dose: 5, repasId: repasId),
            .init(id: UUID(), date: a(14), type: .rapideCorrection, dose: 1.5, repasId: nil),
            .init(id: UUID(), date: a(22), type: .lente, dose: 16, repasId: nil),
        ]
        let j = construire(s)
        #expect(j.repas.first?.bolus == 5)
        #expect(j.evenements.count == 3)
        #expect(j.rapideTotale == 6.5)
        #expect(j.lenteTotale == 16)
    }

    @Test("IOB nul avant la première injection, positif juste après")
    func iob() {
        var s = CalculJournee.Sources()
        s.injections = [.init(id: UUID(), date: a(8), type: .rapideCorrection, dose: 4, repasId: nil)]
        let j = construire(s)
        #expect(j.iob(a: a(7)) == 0)
        #expect((j.iob(a: a(8.5)) ?? 0) > 0)
        #expect(j.iob.count == 97) // 00:00 → 24:00 au quart d'heure
    }

    @Test("Jour en cours : IOB et fin arrêtés à maintenant")
    func jourEnCours() {
        let j = construire(CalculJournee.Sources(), maintenant: a(10))
        #expect(j.fin == a(10))
        #expect(j.iob.last?.date == a(10))
    }

    @Test("Épisode qui recoupe le jour, numéro de jour et durée prévue")
    func episode() {
        var s = CalculJournee.Sources()
        s.episodes = [
            .init(id: UUID(), titre: "Corticoïdes", categorie: .medicament, debut: a(-46), fin: nil, finPrevue: a(-46 + 5 * 24)),
            .init(id: UUID(), titre: "Ancien", categorie: .maladie, debut: a(-200), fin: a(-100), finPrevue: nil),
        ]
        let j = construire(s)
        #expect(j.episodes.count == 1)
        #expect(j.episodes.first?.jourLibelle == "Jour 3 sur 5")
    }

    @Test("Réglage : libellés identiques à ceux du rapport médecin")
    func reglage() {
        var s = CalculJournee.Sources()
        s.changements = [.init(id: UUID(), date: a(19), parametre: .ratioDiner, typeSport: nil, avant: 10, apres: 8)]
        let j = construire(s)
        #expect(j.reglages.first?.libelle == "Ratio dîner")
        #expect(j.reglages.first?.avant == "1 U / 10 g")
        #expect(j.reglages.first?.apres == "1 U / 8 g")
    }

    @Test("Glycémie interpolée entre deux points proches, absente dans un trou")
    func interpolation() {
        var s = CalculJournee.Sources()
        s.lectures = [(a(1), 100), (a(1).addingTimeInterval(600), 120), (a(3), 150)]
        let j = construire(s)
        #expect(j.glycemie(a: a(1).addingTimeInterval(300)) == 110)
        #expect(j.glycemie(a: a(2)) == nil)
    }
}
