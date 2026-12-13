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

    /// Hauteur naturelle de chaque carte du carrousel : toutes prennent celle
    /// de la plus haute, sans hauteur fixe arbitraire.
    @State private var hauteurs: [UUID: CGFloat] = [:]
    /// Hauteur minimale des cartes : assez pour une courbe lisible.
    @ScaledMetric(relativeTo: .body) private var hauteurMin: CGFloat = 210
    /// Part de la carte suivante visible à droite.
    private static let apercuSuivante: CGFloat = 24
    private static let espacement: CGFloat = 12
    private static let marge: CGFloat = 16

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
                    // Un état seul reste en une ligne ; les autres cartes
                    // prennent la hauteur du carrousel.
                    let compacte = CarteInsight.estEtatSimple(seule)
                    carte(seule, compacte: compacte)
                        .frame(maxWidth: .infinity)
                        .frame(height: compacte ? nil : max(hauteurMin, hauteurs[seule.id] ?? 0))
                        .background { mesure(seule) }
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
                        LazyHStack(spacing: Self.espacement) {
                            ForEach(insights) { insight in
                                carteDefilante(insight)
                                    .id(insight.id)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned)
                    .contentMargins(.horizontal, Self.marge, for: .scrollContent)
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

    /// Carte du carrousel : largeur de l'écran moins les marges, la suivante
    /// dépasse de 24 pt à droite. Hauteur commune : celle de la carte la plus
    /// haute, mesurée sur une copie invisible à sa taille naturelle.
    private func carteDefilante(_ insight: Insight) -> some View {
        let hauteurCommune = max(hauteurMin, insights.compactMap { hauteurs[$0.id] }.max() ?? 0)
        return carte(insight)
            .containerRelativeFrame(.horizontal) { largeur, _ in
                largeur - Self.marge - Self.espacement - Self.apercuSuivante
            }
            .frame(height: hauteurCommune)
            .background { mesure(insight) }
    }

    /// Copie invisible à la taille naturelle de la carte, pour la hauteur
    /// commune (une carte plus haute que le minimum l'impose à toutes).
    private func mesure(_ insight: Insight) -> some View {
        CarteInsight(insight: insight, opaque: true)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { hauteurs[insight.id] = $0 }
            .accessibilityHidden(true)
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
