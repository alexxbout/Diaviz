//
//  CartePronosticRepas.swift
//  diaviz
//

import SwiftUI

/// Carte « Votre pronostic » du détail d'un repas : ce que l'utilisateur
/// avait annoncé à la saisie, face à ce qui s'est passé sur 4 h. Absente
/// quand le repas n'a pas de pronostic.
struct CartePronosticRepas: View {

    let direction: DirectionPronostic
    let confiance: ConfiancePronostic?
    let datePronostic: Date?
    /// `nil` tant que la fenêtre de 4 h n'est pas connue.
    let issue: IssueGlycemique?
    /// Pas de courbe exploitable (capteur absent, repas sans insuline) :
    /// le pronostic ne sera jamais jugé.
    var indisponible: Bool = false

    var body: some View {
        CarteRegroupee {
            VStack(alignment: .leading, spacing: 14) {
                Text("Votre pronostic")
                    .font(.headline)
                HStack(alignment: .top, spacing: 12) {
                    colonne(
                        titre: datePronostic.map { "Annoncé à \($0.formatted(date: .omitted, time: .shortened))" } ?? "Annoncé",
                        symbole: direction.symbole,
                        valeur: direction.libelle,
                        couleur: direction.couleur,
                        detail: confiance?.libelle
                    )
                    if let issue {
                        colonne(
                            titre: "Réel sur 4 h",
                            symbole: issue.symbole,
                            valeur: issue.libelle,
                            couleur: issue.couleur,
                            detail: nil
                        )
                    } else {
                        colonne(
                            titre: "Réel sur 4 h",
                            symbole: indisponible ? "minus" : "clock",
                            valeur: indisponible ? "Pas de données" : "En attente",
                            couleur: .secondary,
                            detail: nil
                        )
                    }
                }
                if let issue {
                    bandeau(juste: CalculPronostics.estJuste(direction, issue: issue))
                }
            }
            .padding(16)
        }
        .accessibilityElement(children: .combine)
    }

    private func colonne(titre: String, symbole: String, valeur: String, couleur: Color, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titre)
                .font(.caption)
                .foregroundStyle(.secondary)
            Label(valeur, systemImage: symbole)
                .font(.body.weight(.bold))
                .foregroundStyle(couleur)
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bandeau(juste: Bool) -> some View {
        Label(juste ? "Vu juste" : "Raté", systemImage: juste ? "checkmark" : "xmark")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(juste ? Color.green : Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(juste ? Color.green.opacity(0.12) : Color(.tertiarySystemFill))
            )
    }
}

#if DEBUG
#Preview {
    VStack(spacing: 16) {
        CartePronosticRepas(direction: .hyper, confiance: .plutotSur, datePronostic: .now, issue: .hyper)
        CartePronosticRepas(direction: .stable, confiance: nil, datePronostic: .now, issue: .hypo)
        CartePronosticRepas(direction: .hypo, confiance: .sur, datePronostic: .now, issue: nil)
    }
    .padding()
    .background(Color(.systemGroupedBackground))
}
#endif
