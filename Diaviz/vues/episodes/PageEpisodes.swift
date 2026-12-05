//
//  PageEpisodes.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Journal → Épisodes : épisode en cours, épisodes passés, et le « + » pour
/// en démarrer un ou ajouter un épisode passé.
struct PageEpisodes: View {

    @Query(sort: \EpisodeDeclare.debut, order: .reverse) private var episodes: [EpisodeDeclare]

    @State private var sheet: SheetOuverte?

    private enum SheetOuverte: String, Identifiable {
        case demarrer, passe
        var id: String { rawValue }
    }

    var body: some View {
        let presents = episodes.filter(\.estEncoreDansLeHub)
        let enCours = presents.filter(\.estEnCours)
        let passes = presents.filter { !$0.estEnCours }
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                presentation(vide: presents.isEmpty)

                if !enCours.isEmpty {
                    TitreSectionEpisode(texte: "En cours").padding(.top, 16)
                    ListeEpisode {
                        ForEach(enCours) { e in lien(e, tous: presents) }
                    }
                }
                if !passes.isEmpty {
                    TitreSectionEpisode(texte: "Passés").padding(.top, 16)
                    ListeEpisode {
                        ForEach(passes) { e in lien(e, tous: presents) }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Épisodes")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Démarrer maintenant", systemImage: "play.fill") { sheet = .demarrer }
                    Button("Ajouter un épisode passé", systemImage: "calendar.badge.plus") { sheet = .passe }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Nouvel épisode")
            }
        }
        .sheet(item: $sheet) { s in
            SheetEpisode(mode: s == .demarrer ? .demarrer : .passe)
        }
    }

    private func presentation(vide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.clock")
                    .font(.title2)
                    .foregroundStyle(TeinteEpisode.couleur)
                Text("Bornez une période particulière")
                    .font(.headline)
            }
            Text("Traitement, maladie, voyage : démarrez un épisode, puis retrouvez ses glycémies face à votre habituel.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if vide {
                Button {
                    sheet = .demarrer
                } label: {
                    Text("Démarrer un épisode").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(TeinteEpisode.couleur)
                .controlSize(.large)
                .padding(.top, 4)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte(fond: TeinteEpisode.couleur.opacity(0.10))
    }

    private func lien(_ episode: EpisodeDeclare, tous: [EpisodeDeclare]) -> some View {
        NavigationLink {
            PageDetailEpisode(episode: episode)
        } label: {
            LigneEpisodeDeclare(episode: episode, tous: tous)
        }
        .buttonStyle(.plain)
    }
}

/// Ligne de la liste : titre, dates · durée, barre bas / cible / haut ; à
/// droite le temps dans la cible et l'écart avec l'habituel.
struct LigneEpisodeDeclare: View {
    let episode: EpisodeDeclare
    let tous: [EpisodeDeclare]

    @Environment(\.modelContext) private var modelContext
    @State private var synthese: SyntheseEpisode?

    var body: some View {
        if episode.estEncoreDansLeHub {
            let m = synthese?.comparaison.episode
            HStack(alignment: .center, spacing: 12) {
                IconeCategorieEpisode(categorie: episode.categorie, taille: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text(episode.titreAffiche)
                        .lineLimit(1)
                    Text(FormatEpisode.bornes(episode.bornes))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    BarreZonesEpisode(sous70: m?.sous70, cible: m?.tir, dessus: m?.dessus180)
                        .frame(maxWidth: 140)
                }
                Spacer(minLength: 8)
                droite
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
            .task(id: CleSyntheseEpisode(episode, tous: tous)) {
                guard episode.estEncoreDansLeHub else { return }
                synthese = await ChargeurEpisodesDeclares.calculer(
                    episode, tous: tous.filter(\.estEncoreDansLeHub), container: modelContext.container
                )
            }
        }
    }

    @ViewBuilder
    private var droite: some View {
        if let c = synthese?.comparaison {
            VStack(alignment: .trailing, spacing: 1) {
                if c.tropCourt {
                    Text("trop court")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(FormatEpisode.pourcent(c.episode.tir))
                        .monospacedDigit()
                    if c.habituelDisponible, let ecart = FormatEpisode.ecartPoints(c.episode.tir, c.habituel.tir) {
                        Text(ecart)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("dans la cible")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            ProgressView()
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        PageEpisodes()
    }
    .modelContainer(for: EpisodeDeclare.self, inMemory: true)
}
#endif
