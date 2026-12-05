//
//  EpisodeDeclare.swift
//  diaviz
//

import Foundation
import SwiftData

/// Nature d'un épisode déclaré. Stockée par `rawValue` : renommer un cas
/// casserait la lecture des épisodes déjà enregistrés.
///
/// Aucun libellé ne nomme un médicament : la catégorie reste générique, le
/// titre est celui que l'utilisateur choisit.
nonisolated enum CategorieEpisode: String, Codable, Sendable, CaseIterable, Identifiable {
    case medicament
    case maladie
    case voyage
    case cycle
    case autre

    var id: String { rawValue }

    var libelle: String {
        switch self {
        case .medicament: "Médicament"
        case .maladie:    "Maladie"
        case .voyage:     "Voyage"
        case .cycle:      "Cycle"
        case .autre:      "Autre"
        }
    }

    var icone: String {
        switch self {
        case .medicament: "pills.fill"
        case .maladie:    "thermometer.medium"
        case .voyage:     "airplane"
        case .cycle:      "arrow.clockwise.circle.fill"
        case .autre:      "tag.fill"
        }
    }

    /// Titre proposé quand l'utilisateur n'en saisit pas : l'accueil ne doit
    /// jamais afficher « Épisode sans nom » pendant des jours.
    var titreParDefaut: String {
        switch self {
        case .medicament: "Traitement"
        case .maladie:    "Maladie"
        case .voyage:     "Voyage"
        case .cycle:      "Cycle"
        case .autre:      "Épisode"
        }
    }

    /// « Exclure des analyses » activé par défaut : un traitement ou une
    /// maladie dérègle la glycémie, les ratios et la basale ne doivent pas en
    /// apprendre. Décision du cadrage (2026-12-05).
    var exclutParDefaut: Bool {
        self == .medicament || self == .maladie
    }
}

/// Période particulière bornée à la main (traitement, maladie, voyage…),
/// consultée ensuite face à l'habituel. Doc : `docs/Épisodes déclarés —
/// Cadrage.md`.
///
/// Nom choisi pour ne pas confondre avec `EpisodeCharge` (C1). Distinct de
/// `PeriodePause`, qui reste sans écran : un épisode porte un titre, une
/// durée prévue, un bilan, et peut ne **pas** être exclu des analyses.
///
/// Vit dans le hub, pas en `UserDefaults` : il dure des jours et doit se
/// synchroniser. Contraintes CloudKit : aucun `@Attribute(.unique)`, toute
/// propriété stockée optionnelle ou pourvue d'une valeur par défaut.
@Model
nonisolated final class EpisodeDeclare {
    var id: UUID = UUID()
    var debut: Date = Date.distantPast
    /// `nil` = épisode en cours. Rien ne s'arrête automatiquement.
    var fin: Date?
    /// `nil` = durée indéterminée.
    var finPrevue: Date?
    var categorie: CategorieEpisode = CategorieEpisode.autre
    /// Peut être vide : `titreAffiche` retombe alors sur la catégorie.
    var titre: String = ""
    var note: String?
    /// Une phrase libre, saisie à la fin.
    var bilan: String?
    var exclureDesAnalyses: Bool = true
    var inclureAuRapport: Bool = true

    init(
        id: UUID = UUID(),
        debut: Date,
        fin: Date? = nil,
        finPrevue: Date? = nil,
        categorie: CategorieEpisode,
        titre: String = "",
        note: String? = nil,
        bilan: String? = nil,
        exclureDesAnalyses: Bool? = nil,
        inclureAuRapport: Bool = true
    ) {
        self.id = id
        self.debut = debut
        self.fin = fin
        self.finPrevue = finPrevue
        self.categorie = categorie
        self.titre = titre
        self.note = note
        self.bilan = bilan
        self.exclureDesAnalyses = exclureDesAnalyses ?? categorie.exclutParDefaut
        self.inclureAuRapport = inclureAuRapport
    }
}

extension EpisodeDeclare {
    var estEnCours: Bool { fin == nil }

    var titreAffiche: String {
        let propre = titre.trimmingCharacters(in: .whitespacesAndNewlines)
        return propre.isEmpty ? categorie.titreParDefaut : propre
    }

    /// Bornes en value type, pour les calculs hors SwiftData.
    var bornes: BornesEpisode {
        BornesEpisode(id: id, debut: debut, fin: fin, finPrevue: finPrevue, titre: titreAffiche,
                      exclureDesAnalyses: exclureDesAnalyses)
    }
}
