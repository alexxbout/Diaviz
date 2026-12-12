//
//  CarrouselInsights.swift
//  diaviz
//

import SwiftUI

/// Section « À regarder » de l'accueil : les tendances en carrousel
/// horizontal paginé (la carte suivante dépasse à droite), à la place de la
/// pile verticale. Même liste, même ordre (l'alerte « Temps sous 70 mg/dL »
/// toujours en premier), même suppression par appui long + confirmation
/// (portée par le parent).
///
/// Masquée entièrement quand il n'y a rien.
struct CarrouselInsights: View {

    let insights: [Insight]
    var onDemandeSuppression: ((Insight) -> Void)? = nil
    var onTap: ((Insight) -> Void)? = nil

    @ScaledMetric(relativeTo: .body) private var hauteurCarte: CGFloat = 160
    private static let largeurMax: CGFloat = 380

    @State private var positionDefilement = ScrollPosition(idType: UUID.self)

    var body: some View {
        if !insights.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("À regarder")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(insights.count > 1 ? "\(insights.count) nouvelles" : "1 nouvelle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                .padding(.leading, 4)

                if insights.count == 1, let seule = insights.first {
                    // Une seule tendance : pleine largeur, sans carrousel, à
                    // la hauteur de son contenu (une ligne pour un état).
                    carte(seule, compacte: CarteInsight.estEtatSimple(seule))
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal)
                } else if insights.allSatisfy(CarteInsight.estEtatSimple) {
                    // Que des états : des lignes empilées, pas de carrousel
                    // de grandes cartes presque vides.
                    VStack(spacing: 10) {
                        ForEach(insights) { carte($0, compacte: true) }
                    }
                    .padding(.horizontal)
                } else {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 12) {
                            ForEach(insights) { insight in
                                carteDefilante(insight)
                                    .id(insight.id)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned)
                    .contentMargins(.horizontal, 16, for: .scrollContent)
                    .scrollPosition($positionDefilement)
                    // Une nouvelle carte en tête (typiquement l'alerte) doit être
                    // celle qu'on voit.
                    .onChange(of: insights.first?.id) { _, premier in
                        guard let premier else { return }
                        positionDefilement.scrollTo(id: premier)
                    }
                }
            }
        }
    }

    /// Carte du carrousel : presque toute la largeur, la suivante dépasse à
    /// droite.
    private func carteDefilante(_ insight: Insight) -> some View {
        carte(insight)
            .containerRelativeFrame(.horizontal) { largeur, _ in
                min(Self.largeurMax, largeur - 56)
            }
            .frame(height: hauteurCarte)
    }

    private func carte(_ insight: Insight, compacte: Bool = false) -> some View {
        CarteInsight(insight: insight, opaque: true, compacte: compacte)
            .contentShape(NiveauCarte.carte.forme)
            .onTapGesture { onTap?(insight) }
            .onLongPressGesture(minimumDuration: 0.5) { onDemandeSuppression?(insight) }
            .accessibilityAddTraits(insight.destination != nil ? .isButton : [])
            .accessibilityAction(named: "Supprimer") { onDemandeSuppression?(insight) }
    }
}

#if DEBUG
#Preview("À regarder") {
    ScrollView {
        CarrouselInsights(insights: InsightsAccueilServiceMock.mockComplet())
            .padding(.vertical, 16)
    }
    .background(Color(.systemGroupedBackground))
}
#endif
