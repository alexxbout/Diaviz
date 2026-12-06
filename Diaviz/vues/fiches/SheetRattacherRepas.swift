//
//  SheetRattacherRepas.swift
//  diaviz
//

import SwiftUI
import SwiftData

/// Après la création d'une fiche depuis un repas : propose d'y rattacher les
/// repas passés de même composition (même lecture que « Repas à revoir »),
/// pour que la fiche démarre avec son historique. Tout est coché par défaut,
/// rien n'est rattaché sans « Rattacher ».
struct SheetRattacherRepas: View {

    let fiche: FicheRepas
    let repas: [Repas]

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<UUID>

    init(fiche: FicheRepas, repas: [Repas]) {
        self.fiche = fiche
        self.repas = repas
        _selection = State(initialValue: Set(repas.map(\.id)))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(repas) { r in
                        Button {
                            if selection.contains(r.id) { selection.remove(r.id) } else { selection.insert(r.id) }
                        } label: {
                            HStack {
                                Image(systemName: selection.contains(r.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selection.contains(r.id) ? Color.accentColor : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(FormatFiche.dateCourte(r.heure))
                                        .foregroundStyle(.primary)
                                    Text("\(FormatFiche.heure(r.heure)) · \(r.totalGlucides) g")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("Repas de même composition déjà enregistrés. Rattachés, ils apparaissent dans les prises de la fiche.")
                }
            }
            .navigationTitle("Repas semblables")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Plus tard", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Rattacher") {
                        FichesRepasService.rattacher(
                            repas.filter { selection.contains($0.id) }, a: fiche, contexte: modelContext
                        )
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
    }
}
