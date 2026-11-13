//
//  VuesEpisodesCharge.swift
//  diaviz
//
//  Briques de liste groupée partagées par la page « Charge et glycémie » et
//  ses sous-écrans (`VuesTransitionsCharge.swift`).
//

import SwiftUI

// MARK: - Briques

struct TitreSectionEpisode: View {
    let texte: String
    /// Pastille à droite du titre (« Nouvel épisode »).
    var badge: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(texte)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let badge {
                Text(badge)
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.cyan.opacity(0.15), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
        .padding(.horizontal, 4)
    }
}

struct SousTitreSectionEpisode: View {
    let texte: String
    var body: some View {
        Text(texte)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Ligne de liste groupée : icône, titre, une ligne de valeur et une ligne
/// secondaire au plus, valeur et légende en petit à droite.
struct LigneEpisode: View {
    var icone: (nom: String, couleur: Color)? = nil
    let titre: String
    var ligneValeur: String? = nil
    var sousTitre: String? = nil
    var valeur: String? = nil
    var legende: String? = nil
    var chevron = false

    var body: some View {
        HStack(spacing: 12) {
            if let icone {
                Image(systemName: icone.nom)
                    .font(.title3)
                    .foregroundStyle(icone.couleur)
                    .frame(width: 26)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(titre)
                if let ligneValeur {
                    Text(ligneValeur)
                        .font(.subheadline)
                        .monospacedDigit()
                }
                if let sousTitre {
                    Text(sousTitre)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if valeur != nil || legende != nil {
                VStack(alignment: .trailing, spacing: 1) {
                    if let valeur {
                        Text(valeur).monospacedDigit()
                    }
                    if let legende {
                        Text(legende)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Liste groupée façon iOS : lignes séparées par un filet, dans une carte.
struct ListeEpisode<Contenu: View>: View {
    @ViewBuilder let contenu: Contenu
    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: contenu) { lignes in
                ForEach(Array(lignes.enumerated()), id: \.offset) { index, ligne in
                    if index > 0 { Divider().padding(.leading, 16) }
                    ligne
                }
            }
        }
        .surfaceCarte()
    }
}
