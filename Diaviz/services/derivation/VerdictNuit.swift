//
//  VerdictNuit.swift
//  diaviz
//

import Foundation

/// Verdict hypo d'une nuit, **commun** aux soirs sans correction (B2) et avec
/// correction (B3). Porte sur la nuit entière telle que le détail d'une soirée
/// la montre (lente → 07h) : une carte ne peut pas dire « stable » quand la
/// courbe qu'elle ouvre passe sous le seuil à 5 h du matin.
nonisolated struct VerdictNuit: Sendable, Equatable {

    /// Minutes entre la lente et la première hypo **nouvelle** de la nuit.
    /// `nil` si aucune.
    let delaiHypoMinutes: Int?
    /// `true` si la glycémie est passée sous le seuil dans la soirée, avant la
    /// lente (ou l'était encore à la lente). N'est pas un effet de la lente :
    /// hors du compteur, mais pas « stable » pour autant.
    let hypoAvantLente: Bool

    /// Fenêtre d'une nuit : 21h → 07h, la grille des courbes de B1.
    static func fenetre(dateNuit: Date, cal: Calendar = .current) -> ClosedRange<Date> {
        let jour = cal.startOfDay(for: dateNuit)
        let debut = cal.date(bySettingHour: 21, minute: 0, second: 0, of: jour) ?? jour
        return debut...debut.addingTimeInterval(10 * 3600)
    }

    /// `nil` tant que la nuit n'est pas tranchée : aucune hypo vue, mais des
    /// mesures qui s'arrêtent avant le matin (nuit en cours, retard CGM). Une
    /// hypo, elle, est rendue dès qu'elle est connue.
    ///
    /// Deux signes d'hypo après la lente, le creux CGM primant : une mesure
    /// sous le seuil, ou un resucrage **correctif** sans creux visible
    /// (l'utilisateur a confirmé l'hypo, le capteur l'a manquée). Si la
    /// glycémie est déjà basse à la lente, cet épisode est ignoré jusqu'au
    /// retour au-dessus du seuil.
    static func calculer(
        nuit: AncrageNuit,
        lectures: [(date: Date, valeur: Int, tendance: TendanceGlycemie?)],
        resucrages: [(heure: Date, glucides: Int, intention: IntentionResucrage)],
        seuilHypo: Int
    ) -> VerdictNuit? {
        let lente = nuit.basaleTime
        let fenetre = Self.fenetre(dateNuit: nuit.dateNuit)
        let points = lectures
            .filter { $0.date >= min(fenetre.lowerBound, lente) && $0.date <= fenetre.upperBound }
            .sorted { $0.date < $1.date }
        let avant = points.filter { $0.date <= lente }

        // Glycémie à la lente : dernière mesure si elle est récente, sinon
        // celle retenue par B1 (la plus proche).
        let mesureALaLente = avant.last.flatMap {
            lente.timeIntervalSince($0.date) <= 30 * 60 ? $0.valeur : nil
        } ?? nuit.glycemieCoucher
        let dejaBas = mesureALaLente < seuilHypo

        var episodeAnterieur = dejaBas
        var debutGuet: Date? = dejaBas ? nil : lente
        var hypo: Date?
        for point in points where point.date > lente {
            if point.valeur < seuilHypo {
                if !episodeAnterieur { hypo = point.date; break }
            } else if episodeAnterieur {
                episodeAnterieur = false
                debutGuet = point.date
            }
        }
        if hypo == nil, let debutGuet {
            hypo = resucrages
                .filter {
                    $0.intention == .correctifHypo
                        && $0.heure >= debutGuet && $0.heure <= fenetre.upperBound
                }
                .map(\.heure).min()
        }

        if hypo == nil {
            let finCouverte = fenetre.upperBound.addingTimeInterval(-15 * 60)
            guard lectures.contains(where: { $0.date >= finCouverte }) else { return nil }
        }
        return VerdictNuit(
            delaiHypoMinutes: hypo.map { Int($0.timeIntervalSince(lente) / 60) },
            hypoAvantLente: dejaBas || avant.contains { $0.valeur < seuilHypo }
        )
    }
}
