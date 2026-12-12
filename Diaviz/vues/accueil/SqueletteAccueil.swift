//
//  SqueletteAccueil.swift
//  diaviz
//

import SwiftUI

/// Version squelette de l'accueil sous le halo, affichée le temps de la
/// première lecture locale (`ChargementAccueil`). Le halo, lui, reste en
/// place (bleu) pendant le chargement : il n'a pas de squelette. Même
/// structure que la page réelle — titre « Résumé » et grille de tuiles,
/// « Aperçu du jour » — pour que la bascule ne déplace presque rien.
///
/// Seules les tuiles **toujours présentes** ont leur squelette (activité,
/// glucides, ratios, aperçu) : les éléments conditionnels (lente, resucrage,
/// épisodes, « À regarder », repas à revoir) apparaissent avec la bascule
/// s'ils existent.
///
/// Légère pulsation, coupée si « Réduire les animations » est actif.
struct SqueletteAccueil: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var pulse = false
    @ScaledMetric(relativeTo: .body) private var hauteurTuile: CGFloat = 150

    /// Même grille que le Résumé réel (`AccueilVue.colonnesResume`).
    private var colonnes: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 12), GridItem(.flexible())]
    }

    var body: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                titre("Résumé")
                LazyVGrid(columns: colonnes, spacing: 12) {
                    tuile   // activité
                    tuile   // glucides
                    tuile   // ratios
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                titre("Aperçu du jour")
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { index in
                        if index > 0 { Divider().padding(.leading, 58) }
                        ligneApercu
                    }
                }
                .surfaceCarte()
            }
        }
        .opacity(pulse ? 0.55 : 1)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
            value: pulse
        )
        .onAppear { if !reduceMotion { pulse = true } }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chargement")
    }

    /// Titre de section identique à celui de la page réelle.
    private func titre(_ texte: String) -> some View {
        Text(texte)
            .font(.title2.bold())
            .foregroundStyle(.primary)
            .padding(.leading, 4)
    }

    /// Tuile : pastille et nom en haut, valeur et contexte dessous, mini
    /// graphique en bas, même marge et même hauteur minimale que les vraies
    /// (`TuileResume`).
    private var tuile: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(.tertiarySystemFill))
                    .frame(width: 26, height: 26)
                barre(largeur: 70, hauteur: 12)
            }
            barre(largeur: 64, hauteur: 28).padding(.top, 12)
            barre(largeur: 110, hauteur: 10).padding(.top, 6)
            Spacer(minLength: 10)
            barre(largeur: 46, hauteur: 20)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: hauteurTuile, alignment: .topLeading)
        .surfaceCarte()
    }

    /// Ligne de l'aperçu du jour : pastille d'icône, deux lignes de texte.
    private var ligneApercu: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(Color(.tertiarySystemFill))
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 6) {
                barre(largeur: 110, hauteur: 12)
                barre(largeur: 70, hauteur: 16)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
    }

    private func barre(largeur: CGFloat, hauteur: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(6, hauteur / 2), style: .continuous)
            .fill(Color(.tertiarySystemFill))
            .frame(width: largeur, height: hauteur)
    }
}

#if DEBUG
#Preview {
    ScrollView {
        SqueletteAccueil()
            .padding(.horizontal)
            .padding(.vertical, 16)
    }
    .background(Color(.systemGroupedBackground))
}
#endif
