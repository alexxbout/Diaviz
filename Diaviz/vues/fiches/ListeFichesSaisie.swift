//
//  ListeFichesSaisie.swift
//  diaviz
//

import SwiftUI
import SwiftData

/// Onglet « Mes fiches » de la saisie d'un repas : les repas personnalisés
/// (plats de restaurant, recettes récurrentes) avec leurs glucides et leur
/// nombre de prises. Toucher une fiche ouvre sa page d'aliment (photo,
/// quantité, dose, note) pour l'ajouter au repas en cours.
struct ListeFichesSaisie: View {

    /// Texte de la barre de recherche de la saisie.
    let recherche: String
    /// Marge basse quand la bulle du repas en cours est affichée.
    let margeBasse: CGFloat
    let onAjouter: (EntreeAliment) -> Void

    @Environment(RepasService.self) private var repasService
    @Query(filter: #Predicate<FicheRepas> { !$0.archivee }, sort: \FicheRepas.titre)
    private var fiches: [FicheRepas]

    @State private var ficheChoisie: FicheRepas?
    @State private var ficheOuverte: FicheRepas?
    @State private var creationPresentee = false

    private var fichesFiltrees: [FicheRepas] {
        let terme = recherche.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !terme.isEmpty else { return fiches }
        return fiches.filter {
            $0.titre.localizedStandardContains(terme)
                || ($0.enseigne?.localizedStandardContains(terme) ?? false)
        }
    }

    private var prisesParFiche: [UUID: Int] {
        var compte: [UUID: Int] = [:]
        for repas in repasService.repas {
            if let id = repas.idFiche { compte[id, default: 0] += 1 }
        }
        return compte
    }

    var body: some View {
        let prises = prisesParFiche
        List {
            Section {
                Button {
                    creationPresentee = true
                } label: {
                    Label("Nouvelle fiche", systemImage: "plus.circle")
                }
            }

            if fiches.isEmpty {
                Section {
                    ContentUnavailableView(
                        "Aucune fiche",
                        systemImage: "menucard",
                        description: Text("Une fiche garde un plat que vous reprenez souvent : ses glucides, ses photos et toutes ses prises.")
                    )
                }
                .listRowBackground(Color.clear)
            } else if fichesFiltrees.isEmpty {
                ContentUnavailableView.search(text: recherche)
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(fichesFiltrees) { fiche in
                        ligne(fiche, prises: prises[fiche.id] ?? 0)
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaPadding(.bottom, margeBasse)
        .sheet(item: $ficheChoisie) { fiche in
            // Même page qu'un aliment, préremplie depuis la fiche (dose vide).
            DetailAlimentSheet(fiche: ContexteFicheAliment(fiche: fiche), onValider: onAjouter)
        }
        .sheet(item: $ficheOuverte) { fiche in
            NavigationStack {
                PageFicheRepas(fiche: fiche)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Fermer") { ficheOuverte = nil }
                        }
                    }
            }
        }
        .sheet(isPresented: $creationPresentee) {
            EditionFicheVue(fiche: nil)
        }
    }

    private func ligne(_ fiche: FicheRepas, prises: Int) -> some View {
        Button {
            ficheChoisie = fiche
        } label: {
            HStack(spacing: 12) {
                VignetteFiche(fiche: fiche)
                VStack(alignment: .leading, spacing: 2) {
                    Text(fiche.titre)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text([fiche.enseigne, FormatFiche.nombrePrises(prises)].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(fiche.glucidesEstimes) g")
                    .font(.body.bold())
                    .monospacedDigit()
                    .foregroundStyle(.green)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                ficheOuverte = fiche
            } label: {
                Label("Voir la fiche", systemImage: "menucard")
            }
        }
        .swipeActions(edge: .trailing) {
            Button {
                ficheOuverte = fiche
            } label: {
                Label("Fiche", systemImage: "menucard")
            }
            .tint(.blue)
        }
        .accessibilityHint("Ajoute cette fiche au repas en cours")
    }
}
