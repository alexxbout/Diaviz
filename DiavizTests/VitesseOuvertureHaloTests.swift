//
//  VitesseOuvertureHaloTests.swift
//  DiavizTests
//
//  Ouverture du halo par la vitesse : profil continu, durées bornées.
//

import Foundation
import Testing
@testable import Diaviz

struct VitesseOuvertureHaloTests {

    typealias V = VitesseOuvertureHalo

    @Test("Chargement instantané : phase rapide tenue au moins 0,8 s")
    func dureeMinimale() {
        #expect(V.debutDeceleration(chargementTermine: 0.1) == V.dureeRapideMin)
        #expect(V.vitesse(a: 0.7, chargementTermine: 0.1) == V.vitesseRapide)
    }

    @Test("Chargement long ou inachevé : décélération au plus tard à 3 s")
    func dureeMaximale() {
        #expect(V.debutDeceleration(chargementTermine: 10) == V.dureeRapideMax)
        #expect(V.debutDeceleration(chargementTermine: nil) == V.dureeRapideMax)
        #expect(V.vitesse(a: 5, chargementTermine: nil) == 1)
    }

    @Test("Chargement entre les bornes : décélération peu après la fin du chargement")
    func entreLesBornes() {
        #expect(V.debutDeceleration(chargementTermine: 1.5) == 1.5 + V.prolongationApresChargement)
        #expect(V.fin(chargementTermine: 1.5) == 1.5 + V.prolongationApresChargement + V.dureeDeceleration)
    }

    @Test("Vitesse continue et décroissante, de 4× à la vitesse de base", arguments: [nil, 0.2, 1.5, 9] as [TimeInterval?])
    func continuite(chargement: TimeInterval?) {
        var precedente = V.vitesse(a: 0, chargementTermine: chargement)
        #expect(precedente == V.vitesseRapide)
        for i in 1...600 {
            let v = V.vitesse(a: Double(i) / 100, chargementTermine: chargement)
            #expect(v <= precedente + 1e-9)
            // Pente maximale de l'ease-out : 3 × (4 − 1) / 1,2 s = 7,5 par seconde.
            #expect(abs(v - precedente) < 0.08, "saut à \(Double(i) / 100) s")
            precedente = v
        }
        #expect(precedente == 1)
    }

    @Test("Phase = intégrale de la vitesse : continue, sans saut", arguments: [nil, 0.2, 1.5] as [TimeInterval?])
    func phaseIntegree(chargement: TimeInterval?) {
        let dt = 0.001
        var somme = 0.0
        for i in 0..<6000 {
            let t = Double(i) * dt
            somme += V.vitesse(a: t + dt / 2, chargementTermine: chargement) * dt
            let analytique = V.tempsParcouru(a: t + dt, chargementTermine: chargement)
            #expect(abs(analytique - somme) < 0.002, "écart à \(t) s")
        }
    }

    @Test("Après l'ouverture, le mesh avance à la vitesse de base")
    func apres() {
        let a = V.tempsParcouru(a: 10, chargementTermine: 1)
        let b = V.tempsParcouru(a: 11, chargementTermine: 1)
        #expect(abs(b - a - 1) < 1e-9)
    }

    @Test("Agitation : 2,5 pendant la phase rapide, 1 une fois l'ouverture finie")
    func agitation() {
        #expect(abs(V.agitation(a: 0.2, chargementTermine: nil) - 2.5) < 1e-9)
        #expect(abs(V.agitation(a: 5, chargementTermine: 0.5) - 1) < 1e-9)
    }

    @Test("Glissement d'ouverture : coins fixes, bords sur leur bord, ordre des points conservé", arguments: stride(from: 0.0, to: 30.0, by: 0.37).map { $0 })
    @MainActor
    func sansPli(phase: Double) {
        let p = MeshScore.points(phase: phase, debutVisible: 0.35, agitation: 2.5)
        #expect(p[0] == SIMD2(0, 0) && p[3] == SIMD2(1, 0) && p[12] == SIMD2(0, 1) && p[15] == SIMD2(1, 1))
        for ligne in 0..<4 {
            for colonne in 0..<3 {
                #expect(p[ligne * 4 + colonne].x < p[ligne * 4 + colonne + 1].x)
            }
        }
        for colonne in 0..<4 {
            for ligne in 0..<3 {
                #expect(p[ligne * 4 + colonne].y < p[(ligne + 1) * 4 + colonne].y)
            }
        }
        for i in [4, 8] { #expect(p[i].x == 0) }
        for i in [7, 11] { #expect(p[i].x == 1) }
        for i in [1, 2] { #expect(p[i].y == 0) }
        for i in [13, 14] { #expect(p[i].y == 1) }
    }
}

/// Les calculs différés attendent la page **et** la fin de l'ouverture du halo.
@MainActor
struct AttenteOuvertureHaloTests {

    @Test("Ne rend pas la main avant la bascule de la page")
    func attendLaBascule() async {
        let chargement = ChargementAccueil()
        var fini = false
        let tache = Task { await chargement.attendreFinOuverture(); fini = true }
        try? await Task.sleep(for: .milliseconds(200))
        #expect(!fini)
        chargement.signalerLectureLocale()
        chargement.signalerScore()
        await tache.value
        #expect(fini)
    }

    @Test("Après l'ouverture, les appels suivants rendent la main tout de suite")
    func appelsSuivantsImmediats() async {
        let chargement = ChargementAccueil(pret: true)
        await chargement.attendreFinOuverture()
        let debut = ContinuousClock.now
        await chargement.attendreFinOuverture()
        #expect(ContinuousClock.now - debut < .milliseconds(100))
    }
}
