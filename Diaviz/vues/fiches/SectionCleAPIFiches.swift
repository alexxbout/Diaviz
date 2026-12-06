//
//  SectionCleAPIFiches.swift
//  diaviz
//

import SwiftUI

/// Réglages → Repas : clé d'API Anthropic, facultative, qui active la
/// recherche des glucides publiés par l'enseigne dans les fiches repas.
/// Rangée dans le Trousseau de cet iPhone (jamais synchronisée), jamais
/// réaffichée une fois enregistrée.
struct SectionCleAPIFiches: View {

    @State private var configuree = CleAPIAnthropic.estConfiguree
    @State private var saisie = ""
    @State private var echec = false
    @AppStorage(ModeleRecherche.cleReglage) private var modele: ModeleRecherche = ModeleRecherche.parDefaut

    var body: some View {
        Section {
            if configuree {
                LabeledContent("Clé d'API", value: "Enregistrée")
                Picker("Modèle", selection: $modele) {
                    ForEach(ModeleRecherche.allCases) { m in
                        VStack(alignment: .leading) {
                            Text(m.libelle)
                            Text(m.description)
                        }
                        .tag(m)
                    }
                }
                .pickerStyle(.navigationLink)
                Button("Retirer la clé", role: .destructive) {
                    CleAPIAnthropic.supprimer()
                    configuree = false
                }
            } else {
                SecureField("Clé d'API Anthropic", text: $saisie)
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("Enregistrer la clé") {
                    echec = !CleAPIAnthropic.enregistrer(saisie)
                    if !echec {
                        saisie = ""
                        configuree = true
                    }
                }
                .disabled(saisie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        } header: {
            Text("Valeurs publiées des fiches")
        } footer: {
            Text(echec
                 ? "La clé n'a pas pu être enregistrée dans le Trousseau."
                 : "Facultatif. Active « Chercher les valeurs publiées » dans les fiches repas. La clé reste dans le Trousseau de cet iPhone ; la recherche n'envoie que le titre et l'enseigne du plat.")
        }
    }
}
