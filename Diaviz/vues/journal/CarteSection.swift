//
//  CarteSection.swift
//  diaviz
//
//  Created by Alexandre on 19/04/2026.
//

import SwiftUI

/// Carte de section compacte du Journal, sur le fond de carte standard :
///
/// - **Fond** : `surfaceCarte()`, blanc (gris foncé en mode sombre), comme
///   toutes les cartes posées sur le fond de page. Plus de teinte ni d'ombre
///   colorée : les trois couches de la même couleur (fond, ombre, titre)
///   faisaient « flash ».
/// - **Icône** : la seule touche de couleur — badge circulaire plein
///   `couleur.gradient`, SF Symbol blanc, comme les icônes de Réglages ou de
///   Santé. `couleur` est celle du domaine (`DomaineDiaviz`).
/// - **Texte** : titre en couleur de texte principale, sous-titre en
///   `.secondary`.
/// - **Chevron** : `chevron.right` gris tertiaire, comme une cellule système.
///
/// Layout **horizontal compact** : icône à gauche, titre + sous-titre au
/// centre, chevron à droite. Hauteur intrinsèque (plus de `maxHeight:
/// .infinity` qui étirait la carte et laissait un grand vide au milieu).
struct CarteSection: View {
    let icone: String
    let titre: String
    let sousTitre: String
    let couleur: Color

    /// Nombre d'éléments en attente d'import (ex. activités Apple Santé) —
    /// `nil`/0 masque la pastille. Remplace aussi le sous-titre normal par
    /// un message dédié, pour qu'il n'y ait qu'une seule information « à
    /// traiter » affichée à la fois, jamais un badge en overlay par-dessus
    /// le titre qui se chevauchaient.
    var badgeImport: Int? = nil

    private var sousTitreEffectif: String {
        guard let badgeImport, badgeImport > 0 else { return sousTitre }
        return "\(badgeImport) activité\(badgeImport > 1 ? "s" : "") à importer"
    }

    var body: some View {
        HStack(spacing: 16) {
            iconeBadge

            VStack(alignment: .leading, spacing: 3) {
                Text(titre)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(sousTitreEffectif)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.body.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 20)
        // `minHeight` fixe : le sous-titre peut faire 1 ou 2 lignes selon le
        // compteur du jour (« Aucune activité » vs « 3 médications
        // enregistrées aujourd'hui ») — sans plancher commun les trois
        // cartes n'avaient pas la même hauteur.
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .surfaceCarte()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(titre), \(sousTitreEffectif)")
        .accessibilityAddTraits(.isButton)
    }

    /// Badge circulaire plein (dégradé de la couleur du domaine) avec l'icône
    /// SF Symbol blanche. Porte la
    /// pastille « à importer » en overlay, jamais sur la carte entière : sa
    /// zone est fixe (54pt) quel que soit le nombre affiché, contrairement
    /// au titre qui peut changer de largeur.
    private var iconeBadge: some View {
        Image(systemName: icone)
            .font(.system(size: 24, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 54, height: 54)
            .background(couleur.gradient, in: Circle())
            .overlay(alignment: .topTrailing) { pastilleImport }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var pastilleImport: some View {
        if let badgeImport, badgeImport > 0 {
            Text("\(badgeImport)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .monospacedDigit()
                .frame(minWidth: 19, minHeight: 19)
                .background(Color.red, in: Circle())
                .overlay(Circle().strokeBorder(.background, lineWidth: 2))
                .offset(x: 4, y: -4)
                .transition(.scale.combined(with: .opacity))
        }
    }
}

#if DEBUG
#Preview {
    VStack(spacing: 16) {
        CarteSection(
            icone: "fork.knife",
            titre: "Repas",
            sousTitre: "3 repas enregistrés aujourd'hui",
            couleur: DomaineDiaviz.repas.couleur
        )
        CarteSection(
            icone: "figure.run",
            titre: "Activités sportives",
            sousTitre: "Aucune activité aujourd'hui",
            couleur: DomaineDiaviz.sport.couleur,
            badgeImport: 1
        )
        CarteSection(
            icone: "syringe",
            titre: "Médications",
            sousTitre: "Aucune médication aujourd'hui",
            couleur: DomaineDiaviz.medications.couleur
        )
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(.systemGroupedBackground))
}
#endif
