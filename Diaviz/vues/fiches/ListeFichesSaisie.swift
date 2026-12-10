//
//  ListeFichesSaisie.swift
//  diaviz
//

import SwiftUI
import SwiftData

/// Page « Toutes mes fiches » de la saisie d'un repas, ouverte en sheet depuis
/// la section « Mes fiches » de la barre vide (plus poussée dans la pile : la
/// poussée figeait l'app). La recherche courante passe par la barre unique de
/// `AjouterRepasVue` ; cette page sert à parcourir toutes les fiches. Toucher
/// une fiche ouvre sa page d'aliment (photo, quantité, dose, note) puis ferme
/// cette sheet et revient à la saisie une fois l'aliment ajouté.
struct ListeFichesSaisie: View {

    let onAjouter: (EntreeAliment) -> Void

    @Environment(RepasService.self) private var repasService
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<FicheRepas> { !$0.archivee }, sort: \FicheRepas.titre)
    private var fiches: [FicheRepas]

    @State private var recherche = ""
    @State private var ficheChoisie: FicheRepas?
    @State private var ficheOuverte: FicheRepas?
    @State private var creationPresentee = false
    /// Aliment ajouté depuis cette page → retour à la saisie, une fois la
    /// sheet de l'aliment refermée (pas pendant sa fermeture).
    @State private var ajoutFait = false

    var body: some View {
        let prises = RechercheFiches.prisesParFiche(repasService.repas.map(\.idFiche))
        let affichees = recherche.isEmpty
            ? fiches
            : RechercheFiches.filtrer(fiches, terme: recherche, prises: prises)
        List {
            if fiches.isEmpty {
                ContentUnavailableView(
                    "Aucune fiche",
                    systemImage: "menucard",
                    description: Text("Une fiche garde un plat que vous reprenez souvent : ses glucides, ses photos et toutes ses prises.")
                )
                .listRowBackground(Color.clear)
            } else if affichees.isEmpty {
                ContentUnavailableView.search(text: recherche)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(affichees) { fiche in
                    LigneFicheSaisie(
                        fiche: fiche,
                        prises: prises[fiche.id] ?? 0,
                        onChoisir: { ficheChoisie = fiche },
                        onOuvrir: { ficheOuverte = fiche }
                    )
                }
            }
        }
        .searchable(text: $recherche, prompt: "Rechercher une fiche")
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle("Mes fiches")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Fermer") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    creationPresentee = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Nouvelle fiche")
            }
        }
        .sheet(item: $ficheChoisie, onDismiss: {
            if ajoutFait { dismiss() }
        }) { fiche in
            // Même page qu'un aliment, préremplie depuis la fiche (dose vide).
            DetailAlimentSheet(fiche: ContexteFicheAliment(fiche: fiche)) { entree in
                onAjouter(entree)
                ajoutFait = true
            }
        }
        .sheet(item: $ficheOuverte) { fiche in
            PageFicheRepasSheet(fiche: fiche) { ficheOuverte = nil }
        }
        .sheet(isPresented: $creationPresentee) {
            EditionFicheVue(fiche: nil)
        }
    }
}

/// Page d'une fiche ouverte en sheet depuis la saisie (appui long ou swipe).
struct PageFicheRepasSheet: View {
    let fiche: FicheRepas
    let onFermer: () -> Void

    var body: some View {
        NavigationStack {
            PageFicheRepas(fiche: fiche)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Fermer", action: onFermer)
                    }
                }
        }
    }
}

/// Ligne d'une fiche dans la saisie : vignette, titre, enseigne et nombre de
/// prises, glucides. Toucher ajoute la fiche au repas en cours ; appui long ou
/// swipe ouvre la fiche elle-même.
struct LigneFicheSaisie: View {
    let fiche: FicheRepas
    let prises: Int
    let onChoisir: () -> Void
    let onOuvrir: () -> Void

    var body: some View {
        Button(action: onChoisir) {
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
            Button(action: onOuvrir) {
                Label("Voir la fiche", systemImage: "menucard")
            }
        }
        .swipeActions(edge: .trailing) {
            Button(action: onOuvrir) {
                Label("Fiche", systemImage: "menucard")
            }
            .tint(.blue)
        }
        .accessibilityHint("Ajoute cette fiche au repas en cours")
    }
}
