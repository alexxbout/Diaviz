//
//  VitesseOuvertureHalo.swift
//  Diaviz
//
//  Ouverture du halo de l'accueil par la vitesse : au premier affichage de
//  la session, le mesh tourne vite pendant le chargement puis ralentit en
//  douceur jusqu'à sa vitesse habituelle. La couleur, elle, ne bouge pas
//  (sauf si le score a changé, pendant la décélération).
//

import Foundation

/// Profil de vitesse du mesh à l'ouverture, en multiples de la vitesse de
/// base, et sa phase intégrée.
///
/// La phase est l'**intégrale** de la vitesse, calculée analytiquement :
/// changer simplement le diviseur de la phase ferait sauter le motif au
/// moment du changement de vitesse. Ici, accélération et décélération sont
/// continues, sans aucun état mutable dans le rendu.
nonisolated enum VitesseOuvertureHalo {

    /// Vitesse pendant le chargement (× la vitesse de base).
    /// 2,5 depuis les taches lentes (13 déc. 2026) : ouverture plus modérée.
    static let vitesseRapide: Double = 2.5
    /// Durée minimale de la phase rapide : pas un simple flash si le
    /// chargement est instantané.
    static let dureeRapideMin: TimeInterval = 0.8
    /// Plafond : passé ce délai, la décélération commence même si le
    /// chargement n'est pas fini.
    static let dureeRapideMax: TimeInterval = 3
    /// La phase rapide continue encore ce temps après la fin du chargement.
    /// Pendant le chargement, le fil principal est très occupé et l'écran
    /// rafraîchit peu : sans ce prolongement, le mouvement rapide passait
    /// presque inaperçu (retour du 12 décembre 2026).
    static let prolongationApresChargement: TimeInterval = 0.5
    /// Durée de la décélération (ease-out cubique).
    static let dureeDeceleration: TimeInterval = 1.2

    /// Instant (depuis l'ouverture) où la décélération commence.
    /// - Parameter chargementTermine: délai entre l'ouverture et la fin du
    ///   chargement, `nil` s'il n'est pas encore fini.
    static func debutDeceleration(chargementTermine: TimeInterval?) -> TimeInterval {
        min(max((chargementTermine ?? .infinity) + prolongationApresChargement, dureeRapideMin), dureeRapideMax)
    }

    /// Instant (depuis l'ouverture) où la vitesse de base est retrouvée.
    static func fin(chargementTermine: TimeInterval?) -> TimeInterval {
        debutDeceleration(chargementTermine: chargementTermine) + dureeDeceleration
    }

    /// Vitesse à l'instant `t` (depuis l'ouverture), en multiples de la base.
    static func vitesse(a t: TimeInterval, chargementTermine: TimeInterval?) -> Double {
        let debut = debutDeceleration(chargementTermine: chargementTermine)
        guard t > debut else { return vitesseRapide }
        let u = (t - debut) / dureeDeceleration
        guard u < 1 else { return 1 }
        // Ease-out cubique : il reste (1 − u)³ de l'excédent de vitesse.
        let reste = (1 - u) * (1 - u) * (1 - u)
        return 1 + (vitesseRapide - 1) * reste
    }

    /// Temps « parcouru » par le mesh entre l'ouverture et `t` : intégrale
    /// de la vitesse, en secondes de vitesse de base.
    static func tempsParcouru(a t: TimeInterval, chargementTermine: TimeInterval?) -> TimeInterval {
        guard t > 0 else { return 0 }
        let debut = debutDeceleration(chargementTermine: chargementTermine)
        guard t > debut else { return vitesseRapide * t }
        let d = dureeDeceleration
        let u = min(1, (t - debut) / d)
        // ∫₀ᵘ [1 + (r − 1)(1 − v)³] d·dv = d·[u + (r − 1)(1 − (1 − u)⁴) / 4]
        let pendant = d * (u + (vitesseRapide - 1) * (1 - pow(1 - u, 4)) / 4)
        let apres = max(0, t - debut - d)
        return vitesseRapide * debut + pendant + apres
    }

    /// Agitation du mesh (amplitude du glissement des couleurs) : 2,5 pendant
    /// la phase rapide, revenant à 1 avec la vitesse, sur la même courbe.
    static func agitation(a t: TimeInterval, chargementTermine: TimeInterval?) -> Double {
        1 + 1.5 * (vitesse(a: t, chargementTermine: chargementTermine) - 1) / (vitesseRapide - 1)
    }
}
