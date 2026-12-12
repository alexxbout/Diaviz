//
//  CalculSitesRapideTests.swift
//  DiavizTests
//
//  Sites de la rapide : comptage par case du ventre sur 7 jours, case
//  proposée, alerte de surcharge.
//

import Foundation
import Testing
@testable import Diaviz

struct CalculSitesRapideTests {

    private let t0: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 11; c.day = 16; c.hour = 12
        return Calendar.current.date(from: c)!
    }()
    private func j(_ jours: Double) -> Date { t0.addingTimeInterval(jours * 86_400) }

    private func ventre(_ jour: Double, _ cote: CoteInjection, _ c: CaseInjection?) -> UsageSiteRapide {
        UsageSiteRapide(date: j(jour), zone: .ventre, cote: cote, caseInjection: c)
    }

    private let gNombril = CaseSite(site: .ventreGauche, caseInjection: .nombril)
    private let dNombril = CaseSite(site: .ventreDroite, caseInjection: .nombril)
    private let gMilieu = CaseSite(site: .ventreGauche, caseInjection: .milieuVentre)

    @Test func lesCasesDuVentreSontDansLOrdreGaucheDroiteNombrilFlanc() {
        #expect(CalculSitesRapide.casesVentre.count == 6)
        #expect(CalculSitesRapide.casesVentre.first == gNombril)
        #expect(CalculSitesRapide.casesVentre.last == CaseSite(site: .ventreDroite, caseInjection: .flanc))
    }

    @Test func comptesNeRetiennentQueLes7DerniersJoursEtLeVentre() {
        let usages = [
            ventre(-1, .gauche, .nombril),
            ventre(-6.9, .gauche, .nombril),
            ventre(-8, .gauche, .nombril),           // hors fenêtre
            ventre(-1, .droite, nil),                 // sans case
            UsageSiteRapide(date: j(-1), zone: .bras, cote: .gauche, caseInjection: nil),
        ]
        let comptes = CalculSitesRapide.comptes(usages: usages, maintenant: t0)
        #expect(comptes[gNombril] == 2)
        #expect(comptes[dNombril] == 0)
        #expect(comptes.count == 6)
    }

    @Test func proposeLaCaseLaMoinsChargee() {
        let usages = CalculSitesRapide.casesVentre.flatMap { c -> [UsageSiteRapide] in
            let n = c == gMilieu ? 1 : 3
            return (0..<n).map { _ in ventre(-1, c.site.cote, c.caseInjection) }
        }
        #expect(CalculSitesRapide.proposer(usages: usages, evitees: [], maintenant: t0) == gMilieu)
    }

    @Test func aEgaliteProposeLaMoinsRecemmentUtilisee() {
        let usages = CalculSitesRapide.casesVentre.map { c in
            ventre(c == dNombril ? -5 : -1, c.site.cote, c.caseInjection)
        }
        #expect(CalculSitesRapide.proposer(usages: usages, evitees: [], maintenant: t0) == dNombril)
    }

    @Test func neProposeJamaisUneCaseAEviter() {
        let p = CalculSitesRapide.proposer(usages: [], evitees: [gNombril], maintenant: t0)
        #expect(p == gMilieu)
    }

    @Test func sitePreRempliPorteLaCase() {
        let site = CalculSitesRapide.sitePropose(usages: [], evitees: [], maintenant: t0)
        #expect(site == SiteInjection(zone: .ventre, cote: .gauche, caseInjection: .nombril))
        #expect(site.libelle == "Ventre gauche · près du nombril")
    }

    @Test func alerteSiUneCaseDepasseLeDoubleDeLaMoyenne() {
        var comptes = Dictionary(uniqueKeysWithValues: CalculSitesRapide.casesVentre.map { ($0, 2) })
        comptes[gNombril] = 8
        let alerte = CalculSitesRapide.caseSurchargee(comptes: comptes, evitees: [])
        #expect(alerte?.0 == gNombril)
        #expect(alerte?.1 == 8)
    }

    @Test func pasDAlerteSiLaRepartitionEstEquilibree() {
        var comptes = Dictionary(uniqueKeysWithValues: CalculSitesRapide.casesVentre.map { ($0, 3) })
        comptes[gNombril] = 5
        #expect(CalculSitesRapide.caseSurchargee(comptes: comptes, evitees: []) == nil)
    }

    @Test func pasDAlerteSousQuatreInjections() {
        var comptes = Dictionary(uniqueKeysWithValues: CalculSitesRapide.casesVentre.map { ($0, 0) })
        comptes[gNombril] = 3
        #expect(CalculSitesRapide.caseSurchargee(comptes: comptes, evitees: []) == nil)
    }
}
