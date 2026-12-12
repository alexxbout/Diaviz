//
//  SitesLente.swift
//  diaviz
//
//  Rotation fine des sites de l'insuline lente : 4 sites (cuisses et fesses,
//  droite et gauche), chacun découpé en cases repères. Voir
//  `CalculRotationLente` pour la logique de proposition.
//

import Foundation
import SwiftData

// MARK: - Sites de la lente

/// Sites découpés en cases repères. Le nom vient de la lente, premier usage :
/// la rotation lente n'utilise que `rotationLente` (cuisses et fesses, dans
/// cet ordre, qui sert de départage). Le ventre (gauche, droite) sert à la
/// rapide (`CalculSitesRapide`) et aux cases à éviter du ventre.
///
/// Ventre et bras sont exclus de la lente : le ventre est réservé à la
/// rapide (zone déjà très sollicitée), et le bras n'est plus recommandé en
/// auto-injection.
nonisolated enum SiteLente: String, CaseIterable, Identifiable, Codable, Sendable {
    case cuisseDroite
    case cuisseGauche
    case fesseDroite
    case fesseGauche
    case ventreGauche
    case ventreDroite

    /// Les 4 sites de la rotation lente, dans l'ordre de départage.
    static let rotationLente: [SiteLente] = [.cuisseDroite, .cuisseGauche, .fesseDroite, .fesseGauche]

    /// Site de la rotation lente correspondant au couple stocké, `nil` hors
    /// rotation (ventre, bras, côté « centre »).
    static func lente(zone: ZoneInjection, cote: CoteInjection) -> SiteLente? {
        guard let site = SiteLente(zone: zone, cote: cote), rotationLente.contains(site) else { return nil }
        return site
    }

    var id: String { rawValue }

    var zone: ZoneInjection {
        switch self {
        case .cuisseDroite, .cuisseGauche: .cuisse
        case .fesseDroite, .fesseGauche: .fesse
        case .ventreGauche, .ventreDroite: .ventre
        }
    }

    var cote: CoteInjection {
        switch self {
        case .cuisseDroite, .fesseDroite, .ventreDroite: .droite
        case .cuisseGauche, .fesseGauche, .ventreGauche: .gauche
        }
    }

    /// Correspondance depuis le couple stocké sur `Injection`. `nil` pour
    /// les sites sans cases (bras, côté « centre »).
    init?(zone: ZoneInjection, cote: CoteInjection) {
        switch (zone, cote) {
        case (.cuisse, .droite): self = .cuisseDroite
        case (.cuisse, .gauche): self = .cuisseGauche
        case (.fesse, .droite): self = .fesseDroite
        case (.fesse, .gauche): self = .fesseGauche
        case (.ventre, .gauche): self = .ventreGauche
        case (.ventre, .droite): self = .ventreDroite
        default: return nil
        }
    }

    /// « Cuisse D » — chips et libellés compacts.
    var libelleCourt: String {
        "\(zone.rawValue) \(cote == .droite ? "D" : "G")"
    }

    /// « Cuisse droite ».
    var libelle: String {
        SiteInjection(zone: zone, cote: cote).libelle
    }

    /// Cases repères de ce site, dans l'ordre de départage.
    var cases: [CaseInjection] { CaseInjection.cases(pour: zone) }

    /// Disposition de la grille : rangées de haut en bas, colonnes de gauche
    /// à droite **telles que l'utilisateur voit son propre corps**. Sur le
    /// côté droit, la face externe est à droite ; sur le côté gauche, elle
    /// est à gauche — la grille est donc mise en miroir.
    var grille: [[CaseInjection]] {
        let rangees: [[CaseInjection]]
        switch zone {
        case .cuisse:
            rangees = [[.hautAvant, .hautExterne], [.milieuAvant, .milieuExterne], [.basAvant, .basExterne]]
        case .fesse:
            rangees = [[.sillon, .hanche]]
        case .ventre:
            rangees = [[.nombril], [.milieuVentre], [.flanc]]
        default:
            rangees = []
        }
        return cote == .gauche ? rangees.map { $0.reversed() } : rangees
    }
}

// MARK: - Cases repères

/// Case repère au sein d'un site. Découpage volontairement grossier (repères
/// retrouvables à la main sur le corps) plutôt qu'un point libre sur un
/// dessin, dont la précision affichée dépasserait la précision réelle.
///
/// Cuisse : 3 rangées (haut / milieu / bas) × 2 faces (avant / externe) —
/// l'intérieur de la cuisse est exclu. Fesse : on ne pique que dans le haut
/// de la fesse, découpé en 2 cases, côté sillon et côté hanche.
///
/// `hautInterne` et `basInterne` (et l'usage de `hautExterne`/`basExterne`
/// sur la fesse) datent du premier découpage 2 × 2 de la fesse : conservés
/// pour décoder les saisies existantes, plus jamais proposés.
nonisolated enum CaseInjection: String, CaseIterable, Identifiable, Codable, Sendable {
    case hautAvant
    case hautExterne
    case milieuAvant
    case milieuExterne
    case basAvant
    case basExterne
    case sillon
    case hanche
    /// Ventre (rapide) : du nombril vers le flanc. « Près du nombril »
    /// commence à 5 cm minimum du nombril.
    case nombril
    case milieuVentre
    case flanc
    case hautInterne
    case basInterne

    var id: String { rawValue }

    static func cases(pour zone: ZoneInjection) -> [CaseInjection] {
        switch zone {
        case .cuisse: [.hautAvant, .hautExterne, .milieuAvant, .milieuExterne, .basAvant, .basExterne]
        case .fesse: [.sillon, .hanche]
        case .ventre: [.nombril, .milieuVentre, .flanc]
        default: []
        }
    }

    var rangee: String {
        switch self {
        case .hautAvant, .hautExterne, .hautInterne: "Haut"
        case .milieuAvant, .milieuExterne: "Milieu"
        case .basAvant, .basExterne, .basInterne: "Bas"
        case .sillon, .hanche: "Côté"
        case .nombril, .milieuVentre, .flanc: ""
        }
    }

    var face: String {
        switch self {
        case .hautAvant, .milieuAvant, .basAvant: "avant"
        case .hautExterne, .milieuExterne, .basExterne: "externe"
        case .hautInterne, .basInterne: "interne"
        case .sillon: "sillon"
        case .hanche: "hanche"
        case .nombril: "près du nombril"
        case .milieuVentre: "milieu"
        case .flanc: "flanc"
        }
    }

    /// « haut-externe », « côté sillon ».
    var libelle: String {
        switch self {
        case .sillon, .hanche: "côté \(face)"
        case .nombril, .milieuVentre, .flanc: face
        default: "\(rangee.lowercased())-\(face)"
        }
    }

    /// « Haut · externe », « Côté sillon » — titre de case dans la grille.
    var libelleCase: String {
        switch self {
        case .sillon, .hanche: "Côté \(face)"
        case .nombril, .milieuVentre, .flanc: face.prefix(1).uppercased() + face.dropFirst()
        default: "\(rangee) · \(face)"
        }
    }
}

/// Une case précise d'un site précis.
nonisolated struct CaseSite: Hashable, Sendable {
    var site: SiteLente
    var caseInjection: CaseInjection
}

// MARK: - Marques persistées

/// Nature d'une marque posée sur un site de lente.
nonisolated enum NatureMarqueSite: String, Codable, Sendable {
    /// Case que l'utilisateur a marquée à éviter (plaque, bosse sentie).
    /// État durable : supprimer la marque réactive la case.
    case aEviter
    /// Site proposé que l'utilisateur a passé à la saisie. Événement daté :
    /// met la case en pause jusqu'au prochain passage sur ce site.
    case saut
}

/// Raison (facultative) d'un saut de site.
nonisolated enum MotifSautSite: String, Codable, CaseIterable, Identifiable, Sendable {
    case plaque
    case accesDifficile
    case pasEnvie

    var id: String { rawValue }

    var libelle: String {
        switch self {
        case .plaque: "Plaque ou bosse sentie ici"
        case .accesDifficile: "Accès difficile"
        case .pasEnvie: "Pas envie aujourd'hui"
        }
    }

    var symbole: String {
        switch self {
        case .plaque: "hand.raised.fill"
        case .accesDifficile: "arrow.uturn.right"
        case .pasEnvie: "moon.zzz.fill"
        }
    }
}

/// Marque posée sur un site de la rotation lente : case à éviter, ou saut
/// à la saisie. Entité du hub, donc synchronisée par CloudKit — une zone
/// marquée à éviter sur un appareil l'est partout et survit à une
/// réinstallation.
///
/// Valeurs par défaut : filet schema-only exigé par CloudKit (voir
/// `Injection`), jamais exercé par le flux normal.
@Model
nonisolated final class MarqueSiteInjection {
    var id: UUID = UUID()
    var nature: NatureMarqueSite = NatureMarqueSite.aEviter
    var date: Date = Date.distantPast
    var site: SiteLente = SiteLente.cuisseDroite
    /// Case visée. `nil` possible pour un saut de site sans case précise.
    var caseInjection: CaseInjection?
    /// Renseigné pour un saut seulement, et seulement si l'utilisateur l'a donné.
    var motifSaut: MotifSautSite?

    init(
        id: UUID = UUID(),
        nature: NatureMarqueSite,
        date: Date,
        site: SiteLente,
        caseInjection: CaseInjection?,
        motifSaut: MotifSautSite? = nil
    ) {
        self.id = id
        self.nature = nature
        self.date = date
        self.site = site
        self.caseInjection = caseInjection
        self.motifSaut = motifSaut
    }
}
