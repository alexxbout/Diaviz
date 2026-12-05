//
//  SectionInsights.swift
//  diaviz
//
//  Created by Alexandre on 15/05/2026.
//

import SwiftUI

/// Section « observations » de l'accueil — titre + pile verticale
/// des cartes d'insights produits par la couche ML. La carte active
/// est en bas (interactive, swipe vertical), les cartes suivantes
/// pointent au-dessus.
///
/// Masquée entièrement (ni titre, ni carte) quand le tableau est vide —
/// pas de placeholder promettant un contenu qui n'existe pas encore.
///
/// Position sur l'accueil : en tête de page, au-dessus de la section
/// « Aujourd'hui » (carte score + rappel lente).
struct SectionInsights: View {

    let insights: [Insight]

    /// Appelé quand l'utilisateur demande la suppression d'un insight (swipe
    /// gauche ou appui long sur la carte active) — le parent affiche la
    /// confirmation, cette vue ne supprime jamais directement.
    var onDemandeSuppression: ((Insight) -> Void)? = nil

    /// Appelé sur tap simple de la carte active — thread vers `PileVerticaleInsights`.
    var onTap: ((Insight) -> Void)? = nil

    /// Index de la carte actuellement au sommet de la pile. Bindé sur
    /// `PileVerticaleInsights` qui l'incrémente à chaque swipe validé.
    @State private var pageActive: Int = 0

    var body: some View {
        if insights.isEmpty {
            EmptyView()
        } else {
            // Spacing 18 entre le titre et la pile pour aérer sous
            // l'en-tête. Le `.padding(.bottom, -14)` resserre ensuite la
            // section sur la suivante (« Aujourd'hui ») en annulant une
            // partie du spacing 28 du VStack parent dans `AccueilVue`,
            // sans toucher aux autres inter-sections. Géré ici (et pas
            // sur l'appel dans `AccueilVue`) pour disparaître avec la
            // section quand elle est masquée (tableau vide).
            VStack(alignment: .leading, spacing: 18) {

                titre

                // MARK: Pile
                PileVerticaleInsights(
                    insights: insights,
                    indexActif: $pageActive,
                    onDemandeSuppression: onDemandeSuppression,
                    onTap: onTap
                )
                    .frame(maxWidth: .infinity)
            }
            // Resserrement réservé à la pile : avec une seule carte, la pile
            // ne réserve plus de hauteur pour les cartes empilées, et ces
            // -14 pt colleraient la carte au titre « Résumé ».
            .padding(.bottom, insights.count > 1 ? -14 : 0)
            // Une nouvelle carte en tête (typiquement l'alerte) doit être
            // celle qu'on voit : sans ça, un index resté sur la 2ᵉ carte la
            // laisserait cachée derrière.
            .onChange(of: insights.first?.id) { _, _ in
                pageActive = 0
            }
        }
    }

    /// Titre de section — style aligné sur « Aperçu du jour » dans
    /// `AccueilVue` (title2.bold, .primary) pour homogénéiser les en-têtes de
    /// section sur l'accueil.
    private var titre: some View {
        Text(libelleTendances)
            .font(.title2.bold())
            .foregroundStyle(.primary)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }

    /// Libellé du titre — accord singulier/pluriel français.
    /// Format : « Nouvelles tendances (4) », « Nouvelle tendance (1) », ou
    /// « Nouvelles tendances » sans compteur quand il n'y a rien à compter.
    private var libelleTendances: String {
        guard !insights.isEmpty else { return "Nouvelles tendances" }
        let pluriel = insights.count > 1 ? "s" : ""
        return "Nouvelle\(pluriel) tendance\(pluriel) (\(insights.count))"
    }
}

// MARK: - Aperçus

#if DEBUG
#Preview("Insights - 4 observations") {
    ScrollView {
        SectionInsights(insights: InsightsAccueilServiceMock.mockComplet())
            .padding(.vertical, 16)
    }
    .background(Color(.systemGroupedBackground))
}

#Preview("Insights - 1 observation") {
    ScrollView {
        SectionInsights(insights: [.mockImpactSport])
            .padding(.vertical, 16)
    }
    .background(Color(.systemGroupedBackground))
}

#Preview("Insights - Aucun (masquée)") {
    ScrollView {
        SectionInsights(insights: [])
            .padding(16)
        Text("La section au-dessus est vide (EmptyView) — rien ne s'affiche.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(16)
    }
    .background(Color(.systemGroupedBackground))
}

#Preview("Insights - Sombre") {
    ScrollView {
        SectionInsights(insights: InsightsAccueilServiceMock.mockComplet())
            .padding(.vertical, 16)
    }
    .background(Color(.systemGroupedBackground))
    .preferredColorScheme(.dark)
}
#endif
