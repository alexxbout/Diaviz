//
//  SectionPronosticRepas.swift
//  diaviz
//

import SwiftUI

/// Section « Votre pronostic » de `RepasSheet` : ce que l'utilisateur pense
/// que sa glycémie va faire sur les 4 h à venir (hypo, stable, hyper), avec
/// une confiance facultative. Comparé ensuite au capteur, sans jamais rien
/// suggérer sur la dose.
///
/// Deux taps au plus. La confiance n'apparaît qu'une fois la direction
/// choisie. Passé 30 min après l'heure du repas, la section se lit sans se
/// modifier, et disparaît s'il n'y a rien à lire.
struct SectionPronosticRepas: View {

    @Binding var pronostic: PronosticSaisi?
    let verrouille: Bool

    var body: some View {
        if verrouille {
            if let pronostic {
                sectionLecture(pronostic)
            }
        } else {
            sectionSaisie
        }
    }

    // MARK: - Saisie

    private var sectionSaisie: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text("Vous pensez que ça va…")
                    .font(.subheadline.weight(.semibold))
                HStack(spacing: 8) {
                    ForEach(DirectionPronostic.allCases, id: \.self) { direction in
                        boutonDirection(direction)
                    }
                }
            }
            .padding(.vertical, 4)

            if let choisi = pronostic {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Confiance")
                        .font(.subheadline.weight(.semibold))
                    HStack(spacing: 8) {
                        ForEach(ConfiancePronostic.allCases, id: \.self) { niveau in
                            boutonConfiance(niveau, couleur: choisi.direction.couleur)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            HStack {
                Text("Votre pronostic · 4 h")
                Spacer()
                if pronostic != nil {
                    Button("Effacer") { pronostic = nil }
                        .font(.footnote)
                        .textCase(nil)
                        .buttonStyle(.borderless)
                }
            }
        } footer: {
            Text("Facultatif. Comparé au capteur sur les 4 h qui suivent. Modifiable jusqu'à 30 min après l'heure du repas.")
        }
    }

    private func boutonDirection(_ direction: DirectionPronostic) -> some View {
        let choisi = pronostic?.direction == direction
        return Button {
            if choisi {
                pronostic = nil
            } else {
                pronostic = PronosticSaisi(direction: direction, confiance: pronostic?.confiance)
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: direction.symbole)
                    .font(.title3.weight(.semibold))
                Text(direction.libelle)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .foregroundStyle(choisi ? direction.couleur : Color.secondary)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(choisi ? direction.couleur.opacity(0.14) : Color(.tertiarySystemFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(choisi ? direction.couleur : .clear, lineWidth: 2)
            )
            .contentShape(Rectangle())
        }
        // Sans style « borderless », un tap dans une ligne de Form
        // déclencherait les trois boutons à la fois.
        .buttonStyle(.borderless)
        .accessibilityLabel(direction.libelle)
        .accessibilityAddTraits(choisi ? .isSelected : [])
    }

    /// Même gabarit que les boutons de direction, en moins haut : un tap,
    /// un second tap sur le niveau choisi le retire (la confiance reste
    /// facultative).
    private func boutonConfiance(_ niveau: ConfiancePronostic, couleur: Color) -> some View {
        let choisi = pronostic?.confiance == niveau
        return Button {
            guard let direction = pronostic?.direction else { return }
            pronostic = PronosticSaisi(direction: direction, confiance: choisi ? nil : niveau)
        } label: {
            Text(niveau.libelle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(choisi ? couleur : Color.secondary)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(choisi ? couleur.opacity(0.14) : Color(.tertiarySystemFill))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(choisi ? couleur : .clear, lineWidth: 2)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Confiance : \(niveau.libelle)")
        .accessibilityAddTraits(choisi ? .isSelected : [])
    }

    // MARK: - Lecture seule

    private func sectionLecture(_ p: PronosticSaisi) -> some View {
        Section {
            LabeledContent {
                Text(p.confiance.map { "\(p.direction.libelle) · \($0.libelle.lowercased())" } ?? p.direction.libelle)
                    .foregroundStyle(p.direction.couleur)
            } label: {
                Label("Pronostic", systemImage: p.direction.symbole)
            }
        } header: {
            Text("Votre pronostic · 4 h")
        } footer: {
            Text("Verrouillé 30 min après l'heure du repas.")
        }
    }
}

// MARK: - Aperçu

#if DEBUG
#Preview("Saisie") {
    @Previewable @State var pronostic: PronosticSaisi? = PronosticSaisi(direction: .hyper, confiance: .plutotSur)
    Form {
        SectionPronosticRepas(pronostic: $pronostic, verrouille: false)
    }
    .formStyle(.grouped)
}

#Preview("Verrouillé") {
    @Previewable @State var pronostic: PronosticSaisi? = PronosticSaisi(direction: .hypo, confiance: nil)
    Form {
        SectionPronosticRepas(pronostic: $pronostic, verrouille: true)
    }
    .formStyle(.grouped)
}
#endif
