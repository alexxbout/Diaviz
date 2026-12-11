//
//  SqueletteAccueil.swift
//  diaviz
//

import SwiftUI

/// Version squelette de l'accueil, affichée le temps de la première lecture
/// locale (`ChargementAccueil`). Même structure que la page réelle — titres
/// « Résumé » et « Aperçu du jour », cartes aux hauteurs proches des vraies —
/// pour que la bascule ne déplace presque rien.
///
/// Seules les cartes **toujours présentes** ont leur squelette (score,
/// activité, glucides, ratios, aperçu) : les cartes conditionnelles (lente,
/// resucrage, tendances, repas à revoir) apparaissent avec la bascule si
/// elles existent.
///
/// Légère pulsation, coupée si « Réduire les animations » est actif.
struct SqueletteAccueil: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                titre("Résumé")
                VStack(spacing: 16) {
                    carte(hauteurContenu: 72)   // score du jour
                    carte(hauteurContenu: 44)   // activité
                    carte(hauteurContenu: 40)   // glucides
                    carte(hauteurContenu: 56)   // analyse des ratios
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

    /// Carte : ligne de titre puis bloc de contenu, même marge que les vraies.
    private func carte(hauteurContenu: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            barre(largeur: 120, hauteur: 14)
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    barre(largeur: 72, hauteur: 26)
                    barre(largeur: 150, hauteur: 12)
                }
                Spacer(minLength: 0)
                barre(largeur: 64, hauteur: min(44, hauteurContenu))
            }
            .frame(height: hauteurContenu, alignment: .bottom)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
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
