//
//  DetailsSection.swift
//  diaviz
//
//  Created by Alexandre on 29/04/2026.
//

import SwiftUI

/// Row "Site d'injection" de la `RepasSheet`. Visible uniquement quand une
/// dose est saisie — sans injection, le site n'a pas de sens. Tap ouvre la
/// sheet de sélection (présentée par le parent pour éviter l'auto-dismiss
/// au 1er tap, cf. RepasSheet).
struct DetailsSection: View {

    @Binding var siteInjection: SiteInjection
    /// Demande au parent (RepasSheet) de présenter la sheet de sélection de
    /// site. La sheet vit à la racine du body parent — sinon SwiftUI démonte
    /// sa présentation au premier rebuild du Form (auto-dismiss au 1er tap).
    let onOuvrirSitePicker: () -> Void

    var body: some View {
        Section {
            Button {
                onOuvrirSitePicker()
            } label: {
                HStack(spacing: 8) {
                    Text("Site d'injection")
                        .font(.body)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(siteInjection.libelle)
                        .font(.body)
                        .foregroundStyle(.tint)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Site d'injection : \(siteInjection.libelle)")
            .accessibilityHint("Touchez deux fois pour changer de site")
        }
    }

}

// MARK: - Aperçu

#if DEBUG
#Preview("Site standard") {
    @Previewable @State var site = SiteInjection.parDefaut
    Form {
        DetailsSection(
            siteInjection: $site,
            onOuvrirSitePicker: {}
        )
    }
    .formStyle(.grouped)
}

#Preview("Avertissement même zone") {
    @Previewable @State var site = SiteInjection(zone: .ventre, cote: .gauche)
    Form {
        DetailsSection(
            siteInjection: $site,
            onOuvrirSitePicker: {}
        )
    }
    .formStyle(.grouped)
}
#endif
