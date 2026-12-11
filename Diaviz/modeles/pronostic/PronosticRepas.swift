//
//  PronosticRepas.swift
//  diaviz
//

import SwiftUI

/// Ce que l'utilisateur pense que sa glycémie va faire dans les 4 h qui
/// suivent un repas — sa propre prédiction, notée à la saisie. **Jamais une
/// prédiction de l'app** : Diaviz se contente de la comparer ensuite au
/// capteur (`IssueGlycemique`).
///
/// Une direction plutôt qu'un « bon / mauvais » : hypo et hyper sont aux
/// deux bouts d'un même axe, pas dans la même case.
nonisolated enum DirectionPronostic: String, Codable, CaseIterable, Sendable, Hashable {
    case hypo
    case stable
    case hyper

    var libelle: String {
        switch self {
        case .hypo: "Hypo"
        case .stable: "Stable"
        case .hyper: "Hyper"
        }
    }

    var symbole: String {
        switch self {
        case .hypo: "arrow.down"
        case .stable: "equal"
        case .hyper: "arrow.up"
        }
    }

    /// Mêmes conventions que les verdicts : rouge en bas, orange en haut.
    var couleur: Color {
        switch self {
        case .hypo: .red
        case .stable: .green
        case .hyper: .orange
        }
    }
}

/// Assurance déclarée avec le pronostic. Facultative : un pronostic sans
/// confiance compte quand même.
nonisolated enum ConfiancePronostic: String, Codable, CaseIterable, Sendable, Hashable {
    case doute
    case plutotSur
    case sur

    var libelle: String {
        switch self {
        case .doute: "Doute"
        case .plutotSur: "Plutôt sûr"
        case .sur: "Sûr"
        }
    }
}

/// Ce qui s'est réellement passé sur les 4 h après le repas, lu sur le
/// capteur et sur les resucrages / corrections saisis. Persisté sur le repas
/// une fois connu, comme `verdictPersiste`, pour que les stats ne dépendent
/// pas du CGM gardé en mémoire.
nonisolated enum IssueGlycemique: String, Codable, Sendable, Hashable {
    case hypo
    case stable
    case hyper
    /// Hypo puis hyper (ou l'inverse) dans la même fenêtre — repas gras,
    /// resucrage qui fait remonter trop haut.
    case hypoEtHyper

    var libelle: String {
        switch self {
        case .hypo: "Hypo"
        case .stable: "Stable"
        case .hyper: "Hyper"
        case .hypoEtHyper: "Hypo et hyper"
        }
    }

    var couleur: Color {
        switch self {
        case .hypo, .hypoEtHyper: .red
        case .stable: .green
        case .hyper: .orange
        }
    }

    var symbole: String {
        switch self {
        case .hypo: "arrow.down"
        case .stable: "equal"
        case .hyper: "arrow.up"
        case .hypoEtHyper: "arrow.up.arrow.down"
        }
    }

    var aEuHypo: Bool { self == .hypo || self == .hypoEtHyper }
    var aEuHyper: Bool { self == .hyper || self == .hypoEtHyper }
}

/// Pronostic tel que saisi dans la sheet, avant d'être posé sur le repas.
nonisolated struct PronosticSaisi: Equatable, Sendable {
    var direction: DirectionPronostic
    var confiance: ConfiancePronostic?
}
