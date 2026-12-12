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

    @Test("Chargement entre les bornes : décélération dès la fin du chargement")
    func entreLesBornes() {
        #expect(V.debutDeceleration(chargementTermine: 1.5) == 1.5)
        #expect(V.fin(chargementTermine: 1.5) == 1.5 + V.dureeDeceleration)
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
}
