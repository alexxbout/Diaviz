//
//  CalculEpisodesDeclaresTests.swift
//  DiavizTests
//
//  Épisodes déclarés : comparaison à l'habituel, fenêtres, seuils « trop
//  court », réglages, exclusion des analyses, rappels.
//

import Foundation
import Testing
@testable import Diaviz

struct CalculEpisodesDeclaresTests {

    /// Un lundi à 08 h, heure locale : les jours métaboliques (06 h) tombent
    /// à des heures rondes.
    private let t0: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 11; c.day = 2; c.hour = 8
        return Calendar.current.date(from: c)!
    }()
    private func h(_ heures: Double) -> Date { t0.addingTimeInterval(heures * 3600) }
    private func j(_ jours: Double) -> Date { t0.addingTimeInterval(jours * 86_400) }

    /// Une glycémie toutes les 5 min sur [debut, fin[, valeur fixe ou calculée.
    private func cgm(_ debut: Date, _ fin: Date, valeur: (Date) -> Int) -> [MesureGlycemie] {
        stride(from: debut.timeIntervalSince1970, to: fin.timeIntervalSince1970, by: 300).map {
            let d = Date(timeIntervalSince1970: $0)
            return MesureGlycemie(date: d, valeur: valeur(d))
        }
    }

    private func episode(
        _ debut: Date, _ fin: Date?, prevue: Date? = nil, exclure: Bool = true, id: UUID = UUID()
    ) -> BornesEpisode {
        BornesEpisode(id: id, debut: debut, fin: fin, finPrevue: prevue, titre: "Test", exclureDesAnalyses: exclure)
    }

    // MARK: Fenêtres

    @Test func habituelEstLes14JoursAvant() {
        let e = episode(j(0), j(3))
        let habituel = CalculEpisodesDeclares.intervallesHabituels(e, autres: [], maintenant: j(10))
        #expect(habituel == [DateInterval(start: j(-14), end: j(0))])
    }

    @Test func habituelExclutLesAutresEpisodesEtLeurs48hApres() {
        let e = episode(j(0), j(3))
        let autre = episode(j(-10), j(-8))
        let habituel = CalculEpisodesDeclares.intervallesHabituels(e, autres: [e, autre], maintenant: j(10))
        #expect(habituel == [DateInterval(start: j(-14), end: j(-10)), DateInterval(start: j(-6), end: j(0))])
    }

    @Test func soustraireRetireLesMorceauxVides() {
        let base = [DateInterval(start: j(0), end: j(2))]
        #expect(CalculEpisodesDeclares.soustraire([DateInterval(start: j(-1), end: j(3))], de: base).isEmpty)
        #expect(CalculEpisodesDeclares.soustraire([DateInterval(start: j(5), end: j(6))], de: base) == base)
    }

    @Test func apresSeulementUneFoisTermine() {
        #expect(CalculEpisodesDeclares.intervalleApres(episode(j(0), nil), maintenant: j(5)) == nil)
        #expect(CalculEpisodesDeclares.intervalleApres(episode(j(0), j(3)), maintenant: j(10))
                == DateInterval(start: j(3), end: j(5)))
        // Bornées à maintenant.
        #expect(CalculEpisodesDeclares.intervalleApres(episode(j(0), j(3)), maintenant: j(4))
                == DateInterval(start: j(3), end: j(4)))
    }

    // MARK: Mesures

    @Test func mesuresDUnePeriode() {
        // Moitié du temps à 120, moitié à 220.
        let glycemies = cgm(j(0), j(4)) { Calendar.current.component(.hour, from: $0) < 12 ? 120 : 220 }
        let faits = FaitsEpisodes(
            glycemies: glycemies,
            injections: [
                InjectionEpisode(heure: h(1), dose: 6, estLente: false, estCorrection: false),
                InjectionEpisode(heure: h(30), dose: 2, estLente: false, estCorrection: true),
                InjectionEpisode(heure: h(40), dose: 20, estLente: true, estCorrection: false),
            ],
            resucrages: [h(50), h(60)],
            repas: [RepasEpisode(id: UUID(), heure: h(1), libelle: "Petit-déjeuner", glucides: 40)]
        )
        let m = CalculEpisodesDeclares.mesurer(faits, sur: [DateInterval(start: j(0), end: j(4))])
        #expect(abs(m.dureeJours - 4) < 0.001)
        #expect(m.couverture > 0.99)
        #expect(abs((m.tir ?? 0) - 50) < 1)
        #expect(abs((m.dessus180 ?? 0) - 50) < 1)
        #expect(m.sous70 == 0)
        #expect(m.moyenne == 170)
        #expect(m.rapideParJour == 2) // (6 + 2) / 4 j, la lente n'entre pas
        #expect(m.correctionsParJour == 0.25)
        #expect(m.resucragesParJour == 0.5)
        #expect(m.repas == 1)
        #expect(m.scoreMoyen != nil)
    }

    @Test func periodeSansDureeEstVide() {
        #expect(CalculEpisodesDeclares.mesurer(FaitsEpisodes(), sur: []) == .vide)
    }

    // MARK: Seuils « trop court »

    @Test func moinsDe48hEstTropCourt() {
        let faits = FaitsEpisodes(glycemies: cgm(j(-14), j(2)) { _ in 130 })
        let court = CalculEpisodesDeclares.comparer(episode(j(0), h(40)), autres: [], faits: faits, maintenant: j(5))
        #expect(court.tropCourt)
        #expect(!court.comparable)
        let assez = CalculEpisodesDeclares.comparer(episode(j(0), h(49)), autres: [], faits: faits, maintenant: j(5))
        #expect(!assez.tropCourt)
        #expect(assez.comparable)
    }

    @Test func couvertureSous70EstTropCourt() {
        // Une mesure sur deux pendant l'épisode (50 %), complet avant.
        let avant = cgm(j(-14), j(0)) { _ in 130 }
        let pendant = cgm(j(0), j(3)) { _ in 130 }.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        let c = CalculEpisodesDeclares.comparer(
            episode(j(0), j(3)), autres: [], faits: FaitsEpisodes(glycemies: avant + pendant), maintenant: j(5)
        )
        #expect(c.tropCourt)
        #expect(c.habituelDisponible)
    }

    @Test func habituelIndisponibleSansDonneesAvant() {
        let c = CalculEpisodesDeclares.comparer(
            episode(j(0), j(3)), autres: [], faits: FaitsEpisodes(glycemies: cgm(j(0), j(3)) { _ in 130 }), maintenant: j(5)
        )
        #expect(!c.tropCourt)
        #expect(!c.habituelDisponible)
        #expect(!c.comparable)
    }

    @Test func comparaisonFaceAHabituel() {
        let glycemies = cgm(j(-14), j(5)) { $0 < j(0) ? 130 : ($0 < j(3) ? 210 : 140) }
        let c = CalculEpisodesDeclares.comparer(episode(j(0), j(3)), autres: [], faits: FaitsEpisodes(glycemies: glycemies), maintenant: j(10))
        #expect(c.comparable)
        #expect(c.episode.moyenne == 210)
        #expect(c.habituel.moyenne == 130)
        #expect(c.episode.tir == 0)
        #expect(c.habituel.tir == 100)
        #expect(c.apres?.moyenne == 140)
    }

    // MARK: Avancement

    @Test func jourNSurM() {
        let e = episode(j(0), nil, prevue: j(5))
        let a = CalculEpisodesDeclares.avancement(e, maintenant: j(2).addingTimeInterval(3600))
        #expect(a.jour == 3)
        #expect(a.sur == 5)
        #expect(!a.depasse)
        #expect(abs((a.progression ?? 0) - (2 * 24 + 1) / (5.0 * 24)) < 0.001)
        let depasse = CalculEpisodesDeclares.avancement(e, maintenant: j(6))
        #expect(depasse.depasse)
        #expect(depasse.progression == 1)
    }

    @Test func dureeIndetermineeSansProgression() {
        let a = CalculEpisodesDeclares.avancement(episode(j(0), nil), maintenant: j(9))
        #expect(a.jour == 10)
        #expect(a.sur == nil)
        #expect(a.progression == nil)
    }

    // MARK: Jour par jour

    @Test func joursAvantEpisodeApres() {
        let faits = FaitsEpisodes(glycemies: cgm(j(-3), j(8)) { _ in 130 })
        let jours = CalculEpisodesDeclares.joursParJour(faits, episode: episode(j(0), j(3)), maintenant: j(10))
        #expect(jours.filter { $0.phase == .avant }.count == 2)
        #expect(jours.filter { $0.phase == .episode }.count == 4) // du lundi au jeudi (fin jeudi 08 h)
        #expect(jours.filter { $0.phase == .apres }.count == 2)
        #expect(jours.allSatisfy { $0.score == 100 })
    }

    @Test func joursSansCapteurSansScore() {
        let jours = CalculEpisodesDeclares.joursParJour(FaitsEpisodes(), episode: episode(j(0), j(1)), maintenant: j(2))
        #expect(!jours.isEmpty)
        #expect(jours.allSatisfy { $0.score == nil })
    }

    // MARK: Journée type

    @Test func plageLaPlusToucheeSurTroisHeures() {
        var episodeMed = Array<Int?>(repeating: 130, count: 24)
        let habituel = Array<Int?>(repeating: 130, count: 24)
        episodeMed[14] = 200; episodeMed[15] = 210; episodeMed[16] = 190
        let p = CalculEpisodesDeclares.plageLaPlusTouchee(episode: episodeMed, habituel: habituel)
        #expect(p == PlageHoraireTouchee(heureDebut: 14, ecart: 70))
        #expect(CalculEpisodesDeclares.plageLaPlusTouchee(episode: habituel, habituel: habituel) == nil)
    }

    @Test func medianeHoraire() {
        let g = [MesureGlycemie(date: h(0), valeur: 100), MesureGlycemie(date: h(0.1), valeur: 200),
                 MesureGlycemie(date: h(0.2), valeur: 120)]
        let jt = CalculEpisodesDeclares.journeeType(g, sur: [DateInterval(start: h(-1), end: h(1))])
        #expect(jt[8] == 120)
        #expect(jt[9] == nil)
    }

    // MARK: Réglages

    private let ratioDiner = CleParametre(parametre: .ratioDiner)

    @Test func reglageRevenuALaValeurDAvant() {
        let faits = FaitsEpisodes(changements: [
            ChangementReglageEpisode(date: h(30), cle: ratioDiner, ancienne: 10, nouvelle: 8),
            ChangementReglageEpisode(date: j(4), cle: ratioDiner, ancienne: 8, nouvelle: 10),
        ])
        let lignes = CalculEpisodesDeclares.reglages(
            faits, episode: episode(j(0), j(3)), actuelles: [.parametre(ratioDiner): 10], maintenant: j(10)
        )
        let l = lignes.first { $0.reglage == .parametre(ratioDiner) }
        #expect(l?.avant == 10)
        #expect(l?.apres == 10)
        #expect(l?.jourEpisode == 2)
        #expect(l?.etat == .revenu)
    }

    @Test func reglageToujoursEnPlaceApresLaFin() {
        let faits = FaitsEpisodes(changements: [
            ChangementReglageEpisode(date: h(30), cle: ratioDiner, ancienne: 10, nouvelle: 8),
        ])
        let lignes = CalculEpisodesDeclares.reglages(
            faits, episode: episode(j(0), j(3)), actuelles: [.parametre(ratioDiner): 8], maintenant: j(10)
        )
        #expect(lignes.first?.etat == .toujoursEnPlace(jours: 7))
        let enCours = CalculEpisodesDeclares.reglages(
            faits, episode: episode(j(0), nil), actuelles: [.parametre(ratioDiner): 8], maintenant: j(2)
        )
        #expect(enCours.first?.etat == .pendantEpisode)
    }

    @Test func changementHorsFenetreIgnoreEtReglagesInchanges() {
        let faits = FaitsEpisodes(changements: [
            ChangementReglageEpisode(date: j(-5), cle: ratioDiner, ancienne: 12, nouvelle: 10),
            ChangementReglageEpisode(date: j(6), cle: ratioDiner, ancienne: 10, nouvelle: 9),
        ])
        let isf = CleParametre(parametre: .facteurCorrection)
        let lignes = CalculEpisodesDeclares.reglages(
            faits, episode: episode(j(0), j(3)),
            actuelles: [.parametre(ratioDiner): 9, .parametre(isf): 40], maintenant: j(10)
        )
        #expect(lignes.count == 2)
        #expect(lignes.allSatisfy { $0.etat == .inchange })
    }

    @Test func doseDeLenteReconstitueeDepuisLesInjections() {
        let lentes = [j(-3), j(-2), j(-1), j(1), j(2), j(5.5)].enumerated().map { i, d in
            InjectionEpisode(heure: d, dose: i < 3 ? 20 : (i < 5 ? 24 : 20), estLente: true, estCorrection: false)
        }
        let lignes = CalculEpisodesDeclares.reglages(
            FaitsEpisodes(injections: lentes), episode: episode(j(0), j(3)), actuelles: [:], maintenant: j(10)
        )
        let l = lignes.first { $0.reglage == .lente }
        #expect(l?.avant == 20)
        #expect(l?.apres == 24) // le retour à 20 tombe après les 48 h
        #expect(l?.actuelle == 20)
        #expect(l?.etat == .revenu)
    }

    // MARK: Repas et chevauchements

    @Test func troisRepasAuxPicsLesPlusHauts() {
        let repas = (0..<4).map { RepasEpisode(id: UUID(), heure: h(Double($0) * 6), libelle: "R\($0)", glucides: 50) }
        let pics = [180, 250, 140, 300]
        let glycemies = repas.enumerated().map { i, r in MesureGlycemie(date: r.heure.addingTimeInterval(3600), valeur: pics[i]) }
        let touches = CalculEpisodesDeclares.repasPlusTouches(
            FaitsEpisodes(glycemies: glycemies, repas: repas), dans: DateInterval(start: j(0), end: j(2))
        )
        #expect(touches.map(\.pic) == [300, 250, 180])
    }

    @Test func chevauchementsSignales() {
        let e = episode(j(0), j(5))
        let autres = [episode(j(3), j(8)), episode(j(-5), j(-1)), episode(j(4), nil)]
        let c = CalculEpisodesDeclares.chevauchements(e, autres: autres + [e], maintenant: j(10))
        #expect(c.count == 2)
    }

    // MARK: Exclusion des analyses

    @Test func seulsLesEpisodesExclusSAjoutentAuxPauses() {
        let p = PeriodesExclues.fusionner(
            pauses: [(debut: j(-30), fin: j(-25))],
            episodes: [(debut: j(0), fin: j(3), exclure: true),
                       (debut: j(5), fin: nil, exclure: true),
                       (debut: j(1), fin: j(2), exclure: false)],
            depuis: j(-20)
        )
        #expect(p.count == 2) // la pause est trop ancienne, l'épisode non exclu ignoré
        #expect(PeriodesExclues.contient(p, j(1)))
        #expect(PeriodesExclues.contient(p, j(50)))
        #expect(!PeriodesExclues.contient(p, j(4)))
    }

    @Test func repasPendantUnEpisodeExcluEcarteDuMining() {
        var faits = FaitsFenetreRepas()
        faits.periodesExclues = [.init(debut: j(0), fin: j(3))]
        let repas = RepasAJuger(id: UUID(), heure: j(1), doseCorrection: nil, exclureDesAnalyses: false,
                                aUnEvenement: false, ajuste: false)
        let e = CalculEligibiliteRepas.evaluer(repas, faits: faits, seancesRatioSport: [], fenetreEffetSport: 3 * 3600)
        #expect(e.raisons == [.periodeExclue])
        let apres = RepasAJuger(id: UUID(), heure: j(4), doseCorrection: nil, exclureDesAnalyses: false,
                                aUnEvenement: false, ajuste: false)
        #expect(CalculEligibiliteRepas.evaluer(apres, faits: faits, seancesRatioSport: [], fenetreEffetSport: 3 * 3600).estEligible)
    }

    // MARK: Rappels

    @Test func rappelLeJourPrevu() {
        let r = RappelsEpisodes.planifier(episode(j(0), nil, prevue: j(5)), maintenant: j(1))
        #expect(r.count == 1)
        #expect(r.first?.date == j(5))
        #expect(RappelsEpisodes.planifier(episode(j(0), nil, prevue: j(5)), maintenant: j(6)).isEmpty)
    }

    @Test func rappelHebdomadaireSansDuree() {
        let r = RappelsEpisodes.planifier(episode(j(0), nil), maintenant: j(10))
        #expect(r.count == 8)
        #expect(r.first?.date == j(14))
        #expect(r.first?.titre == "Toujours en cours ?")
    }

    @Test func aucunRappelUneFoisTermine() {
        #expect(RappelsEpisodes.planifier(episode(j(0), j(2), prevue: j(5)), maintenant: j(1)).isEmpty)
    }
}
