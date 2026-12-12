//
//  ChargementAccueil.swift
//  diaviz
//

import Observation
import SwiftUI

/// Signal « première lecture locale prête » de l'écran d'accueil.
///
/// Au lancement, l'accueil s'affichait avec des services encore vides puis se
/// remplissait en plusieurs vagues (score gris, cartes en attente, ratio
/// « Aucune donnée »…). Tant que ce signal est faux, l'accueil montre une
/// version squelette de la page ; il bascule **une seule fois** vers le
/// contenu réel quand :
/// - la lecture locale du hub est faite (repas, ratio, glucides — passage
///   initial de `AppTabVues`), **et**
/// - le premier score du jour est calculé (`ScoreService.demarrerEnFond`).
///
/// Un délai de sécurité force la bascule : la page ne reste jamais bloquée en
/// squelettes, même si une lecture traîne (iCloud, gros historique).
///
/// Une instance unique, créée et injectée par `AppTabVues`.
@MainActor
@Observable
final class ChargementAccueil {

    /// Au-delà, la page bascule même si une lecture n'a pas fini.
    static let delaiSecurite: Duration = .milliseconds(1500)

    /// `true` dès la bascule ; ne revient jamais à `false`.
    private(set) var pret: Bool

    private var lectureLocalePrete = false
    private var scorePret = false
    private var delaiLance = false

    /// - Parameter pret: `true` pour les aperçus et tout contexte sans
    ///   séquence de démarrage.
    init(pret: Bool = false) {
        self.pret = pret
    }

    /// Repas, ratio et glucides lus depuis le hub local.
    func signalerLectureLocale() {
        lectureLocalePrete = true
        evaluer()
    }

    /// Premier score du jour calculé.
    func signalerScore() {
        scorePret = true
        evaluer()
    }

    /// Démarre le délai de sécurité. Idempotent.
    func lancerDelaiSecurite() {
        guard !delaiLance, !pret else { return }
        delaiLance = true
        Task { [weak self] in
            try? await Task.sleep(for: Self.delaiSecurite)
            self?.basculer()
        }
    }

    /// Temps laissé au halo après la bascule : prolongation de la phase
    /// rapide, décélération, et une marge (`VitesseOuvertureHalo`).
    static let dureeOuvertureHalo: Duration = .milliseconds(2000)

    /// Rend la main une fois la page affichée **et** l'ouverture du halo
    /// finie. Les calculs qui ne servent pas au premier affichage de l'accueil
    /// (analyses du coucher, corrélation de charge…) l'attendent : tant
    /// qu'ils occupaient le fil principal, l'animation d'ouverture restait
    /// figée (mesuré sur iPhone le 12 décembre 2026 : ~320 ms et plusieurs
    /// blocs de 120 ms pendant l'ouverture).
    func attendreFinOuverture() async {
        while !pret {
            try? await Task.sleep(for: .milliseconds(50))
        }
        if !ouvertureFinie {
            try? await Task.sleep(for: Self.dureeOuvertureHalo)
            ouvertureFinie = true
        }
    }

    private var ouvertureFinie = false

    private func evaluer() {
        if lectureLocalePrete && scorePret { basculer() }
    }

    private func basculer() {
        guard !pret else { return }
        pret = true
    }
}
