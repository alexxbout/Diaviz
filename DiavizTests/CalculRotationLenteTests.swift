//
//  CalculRotationLenteTests.swift
//  DiavizTests
//
//  Rotation des sites de lente : ordre des sites, choix de la case, cases à
//  éviter, sauts (pause d'une case, tour consommé), grille en miroir.
//

import Foundation
import Testing
@testable import Diaviz

struct CalculRotationLenteTests {

    private let t0: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 11; c.day = 16; c.hour = 22
        return Calendar.current.date(from: c)!
    }()
    private func j(_ jours: Double) -> Date { t0.addingTimeInterval(jours * 86_400) }

    private func usage(_ jour: Double, _ site: SiteLente, _ c: CaseInjection? = nil) -> UsageSiteLente {
        UsageSiteLente(date: j(jour), site: site, caseInjection: c)
    }

    // MARK: Sites

    @Test func sansHistoriqueProposeCuisseDroiteHautAvant() {
        let p = CalculRotationLente.proposer(usages: [], sauts: [], evitees: [])
        #expect(p == PropositionSiteLente(site: .cuisseDroite, caseInjection: .hautAvant))
    }

    @Test func proposeLeSiteLeMoinsRecemmentUtilise() {
        // Cycle de l'utilisateur : CD, CG, FD, FG… dernier passage sur FG.
        let usages = [
            usage(0, .cuisseDroite), usage(1, .cuisseGauche),
            usage(2, .fesseDroite), usage(3, .fesseGauche),
        ]
        let p = CalculRotationLente.proposer(usages: usages, sauts: [], evitees: [])
        #expect(p.site == .cuisseDroite)
    }

    @Test func unSiteJamaisUtilisePasseDevant() {
        let usages = [usage(0, .cuisseDroite), usage(1, .cuisseGauche), usage(2, .fesseGauche)]
        let ordre = CalculRotationLente.ordreSites(usages: usages, sauts: [], evitees: [])
        #expect(ordre == [.fesseDroite, .cuisseDroite, .cuisseGauche, .fesseGauche])
    }

    @Test func unSautCompteCommeUnTourConsomme() {
        // CD passée hier soir : elle ne doit pas revenir dès ce soir.
        let usages = [usage(0, .cuisseGauche), usage(1, .fesseDroite), usage(2, .fesseGauche), usage(3, .fesseDroite)]
        let sauts = [SautSiteLente(date: j(3), site: .cuisseDroite, caseInjection: .hautAvant)]
        let p = CalculRotationLente.proposer(usages: usages, sauts: sauts, evitees: [])
        #expect(p.site == .cuisseGauche)
    }

    @Test func unSiteEntierementAEviterEstEcarte() {
        let evitees = Set(SiteLente.cuisseDroite.cases.map { CaseSite(site: .cuisseDroite, caseInjection: $0) })
        let p = CalculRotationLente.proposer(usages: [], sauts: [], evitees: evitees)
        #expect(p.site == .cuisseGauche)
    }

    // MARK: Cases

    @Test func proposeLaCaseLaMoinsRecemmentUtilisee() {
        let usages = [
            usage(0, .cuisseDroite, .hautAvant), usage(4, .cuisseDroite, .hautExterne),
            usage(8, .cuisseDroite, .milieuAvant), usage(12, .cuisseDroite, .milieuExterne),
            usage(16, .cuisseDroite, .basAvant), usage(20, .cuisseDroite, .basExterne),
        ]
        let p = CalculRotationLente.proposition(pour: .cuisseDroite, usages: usages, sauts: [], evitees: [])
        #expect(p.caseInjection == .hautAvant)
    }

    @Test func uneCaseJamaisUtiliseePasseDevant() {
        let usages = [usage(0, .cuisseDroite, .hautAvant), usage(4, .cuisseDroite, .hautExterne)]
        let p = CalculRotationLente.proposition(pour: .cuisseDroite, usages: usages, sauts: [], evitees: [])
        #expect(p.caseInjection == .milieuAvant)
    }

    @Test func lesCasesAEviterNeSontJamaisProposees() {
        let evitees: Set<CaseSite> = [
            CaseSite(site: .cuisseDroite, caseInjection: .hautAvant),
            CaseSite(site: .cuisseDroite, caseInjection: .hautExterne),
        ]
        let p = CalculRotationLente.proposition(pour: .cuisseDroite, usages: [], sauts: [], evitees: evitees)
        #expect(p.caseInjection == .milieuAvant)
    }

    @Test func toutesLesCasesAEviterDonneUneCaseNil() {
        let evitees = Set(SiteLente.fesseGauche.cases.map { CaseSite(site: .fesseGauche, caseInjection: $0) })
        let p = CalculRotationLente.proposition(pour: .fesseGauche, usages: [], sauts: [], evitees: evitees)
        #expect(p.caseInjection == nil)
    }

    @Test func lesInjectionsSansCaseComptentPourLeSitePasPourLesCases() {
        let usages = [usage(0, .cuisseDroite)]
        let etats = CalculRotationLente.etatsCases(site: .cuisseDroite, usages: usages, sauts: [], evitees: [])
        #expect(etats.allSatisfy { $0.derniereUtilisation == nil })
        let ordre = CalculRotationLente.ordreSites(usages: usages, sauts: [], evitees: [])
        #expect(ordre.last == .cuisseDroite)
    }

    // MARK: Pause après un saut

    @Test func uneCasePasseeEstEnPauseJusquAuProchainPassageSurLeSite() {
        let sauts = [SautSiteLente(date: j(0), site: .cuisseDroite, caseInjection: .hautAvant)]
        let avant = CalculRotationLente.proposition(pour: .cuisseDroite, usages: [], sauts: sauts, evitees: [])
        #expect(avant.caseInjection == .hautExterne)

        // Passage suivant sur CD (autre case) : la pause est levée.
        let usages = [usage(4, .cuisseDroite, .hautExterne)]
        let apres = CalculRotationLente.etatsCases(site: .cuisseDroite, usages: usages, sauts: sauts, evitees: [])
        #expect(apres.first { $0.caseInjection == .hautAvant }?.enPause == false)
        let p = CalculRotationLente.proposition(pour: .cuisseDroite, usages: usages, sauts: sauts, evitees: [])
        #expect(p.caseInjection == .hautAvant)
    }

    @Test func uneCaseEnPauseResteProposableEnDernierRecours() {
        let evitees: Set<CaseSite> = [CaseSite(site: .fesseDroite, caseInjection: .sillon)]
        let sauts = [SautSiteLente(date: j(0), site: .fesseDroite, caseInjection: .hanche)]
        let p = CalculRotationLente.proposition(pour: .fesseDroite, usages: [], sauts: sauts, evitees: evitees)
        #expect(p.caseInjection == .hanche)
    }

    // MARK: Secours

    @Test func lesSecoursExcluentLeSitePasse() {
        let usages = [usage(0, .cuisseGauche), usage(1, .fesseDroite), usage(2, .fesseGauche)]
        let secours = CalculRotationLente.secours(enPassant: .cuisseDroite, usages: usages, sauts: [], evitees: [])
        #expect(secours.map(\.site) == [.cuisseGauche, .fesseDroite])
    }

    // MARK: Modèle

    @Test func usagesNeRetiennentQueLesLentesDeLaRotation() {
        let injections = [
            Injection(type: .lente, dose: 20, heure: j(0), zoneInjection: .cuisse, coteInjection: .droite, caseInjection: .basAvant),
            Injection(type: .lente, dose: 20, heure: j(1), zoneInjection: .ventre, coteInjection: .gauche),
            Injection(type: .rapideRepas, dose: 4, heure: j(1), zoneInjection: .cuisse, coteInjection: .gauche),
            Injection(type: .lente, dose: 20, heure: j(2), zoneInjection: .fesse, coteInjection: .centre),
        ]
        let usages = CalculRotationLente.usages(depuis: injections)
        #expect(usages == [UsageSiteLente(date: j(0), site: .cuisseDroite, caseInjection: .basAvant)])
    }

    @Test func laGrilleEstEnMiroirCoteGauche() {
        #expect(SiteLente.cuisseDroite.grille.first == [.hautAvant, .hautExterne])
        #expect(SiteLente.cuisseGauche.grille.first == [.hautExterne, .hautAvant])
        #expect(SiteLente.fesseDroite.grille == [[.sillon, .hanche]])
        #expect(SiteLente.fesseGauche.grille == [[.hanche, .sillon]])
    }

    @Test func laFesseNeProposeQueLeHautCoteSillonOuHanche() {
        #expect(SiteLente.fesseDroite.cases == [.sillon, .hanche])
        #expect(CaseInjection.sillon.libelle == "côté sillon")
        // Anciennes cases de fesse : ignorées par la rotation.
        let usages = [usage(0, .fesseDroite, .basInterne)]
        let etats = CalculRotationLente.etatsCases(site: .fesseDroite, usages: usages, sauts: [], evitees: [])
        #expect(etats.allSatisfy { $0.derniereUtilisation == nil })
    }

    @Test func joursDepuisCompteLesJoursCalendaires() {
        // t0 = 22 h. La veille à 23 h → « hier », même si moins de 24 h.
        let veille23h = j(-1).addingTimeInterval(3600)
        #expect(CalculRotationLente.joursDepuis(veille23h, maintenant: t0) == 1)
        #expect(CalculRotationLente.joursDepuis(t0, maintenant: t0.addingTimeInterval(3600)) == 0)
        #expect(CalculRotationLente.joursDepuis(j(-4), maintenant: t0) == 4)
    }
}
