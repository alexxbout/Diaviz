//
//  SheetPriseFiche.swift
//  diaviz
//

import SwiftUI

/// « Cette prise » : ajoute une fiche repas au repas en cours, avec ses
/// glucides modifiables pour cette fois. **Aucun champ dose** : la dose se
/// saisit dans le repas, comme pour tout repas, et n'est jamais préremplie
/// depuis la fiche.
struct SheetPriseFiche: View {

    private let titre: String
    private let emoji: String
    private let ficheId: UUID?
    private let entreeExistante: EntreeAliment?
    private let onValider: (EntreeAliment) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var glucides: Int
    @FocusState private var champActif: Bool

    /// Nouvelle prise depuis une fiche.
    init(fiche: FicheRepas, onValider: @escaping (EntreeAliment) -> Void) {
        titre = fiche.titre
        emoji = fiche.emojiAffiche
        ficheId = fiche.id
        entreeExistante = nil
        self.onValider = onValider
        _glucides = State(initialValue: fiche.glucidesEstimes)
    }

    /// Prise déjà dans le repas en cours, rouverte pour en changer les glucides.
    init(entree: EntreeAliment, onValider: @escaping (EntreeAliment) -> Void) {
        titre = entree.nomFige ?? entree.aliment.nom
        emoji = entree.emojiFige ?? "🍽"
        ficheId = entree.idFiche
        entreeExistante = entree
        self.onValider = onValider
        _glucides = State(initialValue: Int(entree.glucides.rounded()))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Text(emoji).font(.largeTitle)
                        Text(titre).font(.headline)
                    }
                }

                Section {
                    HStack {
                        Text("Glucides")
                        Spacer()
                        TextField("0", value: $glucides, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .focused($champActif)
                            .frame(maxWidth: 80)
                        Text("g").foregroundStyle(.secondary)
                    }
                    Stepper("Ajuster de 5 g", value: $glucides, in: 0...500, step: 5)
                } header: {
                    Text("Cette prise")
                } footer: {
                    Text("Modifiable pour cette fois, sans changer la fiche. La dose se saisit dans le repas : elle n'est jamais préremplie.")
                }
            }
            .navigationTitle(entreeExistante == nil ? "Ajouter au repas" : "Modifier la prise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(entreeExistante == nil ? "Ajouter" : "OK") { valider() }
                        .disabled(ficheId == nil && entreeExistante == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func valider() {
        let valeur = max(0, glucides)
        if let entreeExistante {
            onValider(entreeExistante.avecGlucides(valeur))
        } else if let ficheId {
            onValider(EntreeAliment(fiche: ficheId, titre: titre, emoji: emoji, glucides: valeur))
        }
        dismiss()
    }
}
