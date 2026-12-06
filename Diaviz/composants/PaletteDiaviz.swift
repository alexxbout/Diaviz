//
//  PaletteDiaviz.swift
//  diaviz
//

import SwiftUI

/// Les couleurs qui portent un **sens** dans l'app, et elles seules.
///
/// Deux familles, qui ne se mélangent pas :
///
/// - **Statuts** : bas, cible, haut (plus le jaune « modéré » de R1). Ils
///   servent aux données : courbes, barres, verdicts. Une couleur de statut
///   n'habille jamais une carte ni une page.
/// - **Domaines** : une couleur par grande famille de saisies. Elle sert de
///   pastille, de bandeau d'analyse et de bouton d'ajout. Une page hérite de
///   la couleur de son domaine, jamais d'une teinte qui lui serait propre.
///
/// Règle (HIG, Couleur) : une teinte ne veut dire qu'une chose. D'où le
/// violet de Médications (6 décembre 2026), loin du vert de la zone cible
/// et du bleu de Repas.
///
/// **Exception assumée : l'orange.** Il est à la fois le statut « haut »
/// (convention des capteurs, échelle vert / jaune / orange / rouge de R1) et
/// le domaine Sport. Changer l'un ou l'autre casserait une convention plus
/// forte que la collision. La règle qui tient les deux à distance : l'orange
/// Sport n'apparaît que comme identité (pastille, bandeau, icône), jamais
/// sur une courbe ou une barre de glycémie.
nonisolated enum StatutGlycemie {
    /// Sous le seuil bas — hypo.
    static let bas = Color.red
    /// Dans la cible.
    static let cible = Color.green
    /// Au-dessus du seuil haut.
    static let haut = Color.orange
}

/// Grande famille de saisies, et sa couleur.
enum DomaineDiaviz {
    case repas
    case medications
    case sport
    case resucrage
    case nuit
    case episodes
    /// Pages qui ne parlent d'aucun domaine de santé : Mes données,
    /// Bibliothèque, Profil, Rapport.
    case neutre

    var couleur: Color {
        switch self {
        case .repas:       .blue
        case .medications: .purple
        case .sport:       .orange
        // Même rouge que le statut « bas » : un resucrage répond à une hypo,
        // les deux veulent dire la même chose.
        case .resucrage:   .red
        case .nuit:        .indigo
        case .episodes:    TeinteEpisode.couleur
        case .neutre:      .gray
        }
    }
}
