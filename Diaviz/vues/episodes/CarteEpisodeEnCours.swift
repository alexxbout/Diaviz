//
//  CarteEpisodeEnCours.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Ce dont dépend la synthèse d'un épisode : elle n'est recalculée que si
/// l'une de ces valeurs change (bornes, options, autres épisodes, quart
/// d'heure écoulé pour un épisode en cours).
struct CleSyntheseEpisode: Hashable {
    let id: UUID
    let debut: Date
    let fin: Date?
    let finPrevue: Date?
    let autres: [Date]
    let quartDHeure: Int

    init?(_ episode: EpisodeDeclare, tous: [EpisodeDeclare]) {
        guard episode.estEncoreDansLeHub else { return nil }
        id = episode.id
        debut = episode.debut
        fin = episode.fin
        finPrevue = episode.finPrevue
        autres = tous.filter { $0.estEncoreDansLeHub && $0.id != episode.id }.flatMap { [$0.debut, $0.fin ?? .distantFuture] }
        quartDHeure = episode.fin == nil ? Int(Date().timeIntervalSince1970 / 900) : 0
    }
}

/// Encart d'accueil, un par épisode en cours, posé avant « Nouvelles
/// tendances ». Disparaît dès qu'aucun épisode ne tourne.
struct SectionEpisodesEnCours: View {

    @Query(filter: #Predicate<EpisodeDeclare> { $0.fin == nil }, sort: \EpisodeDeclare.debut)
    private var enCours: [EpisodeDeclare]
    @Query private var tous: [EpisodeDeclare]

    @State private var episodeOuvert: EpisodeDeclare?
    @State private var episodeATerminer: EpisodeDeclare?

    var body: some View {
        let visibles = enCours.filter(\.estEncoreDansLeHub)
        if !visibles.isEmpty {
            VStack(spacing: 16) {
                ForEach(visibles) { episode in
                    CarteEpisodeEnCours(
                        episode: episode,
                        tous: tous,
                        onDetail: { episodeOuvert = episode },
                        onTerminer: { episodeATerminer = episode }
                    )
                }
            }
            .navigationDestination(item: $episodeOuvert) { episode in
                PageDetailEpisode(episode: episode)
            }
            .sheet(item: $episodeATerminer) { episode in
                SheetTerminerEpisode(episode: episode)
            }
        }
    }
}

struct CarteEpisodeEnCours: View {
    let episode: EpisodeDeclare
    let tous: [EpisodeDeclare]
    let onDetail: () -> Void
    let onTerminer: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var synthese: SyntheseEpisode?

    var body: some View {
        if episode.estEncoreDansLeHub {
            contenu
                .task(id: CleSyntheseEpisode(episode, tous: tous)) {
                    guard episode.estEncoreDansLeHub else { return }
                    synthese = await ChargeurEpisodesDeclares.calculer(
                        episode, tous: tous.filter(\.estEncoreDansLeHub), container: modelContext.container
                    )
                }
        }
    }

    private var contenu: some View {
        let bornes = episode.bornes
        let avancement = CalculEpisodesDeclares.avancement(bornes, maintenant: Date())
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                IconeCategorieEpisode(categorie: episode.categorie)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Épisode en cours")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TeinteEpisode.couleur)
                    Text(episode.titreAffiche)
                        .font(.title3.bold())
                        .lineLimit(2)
                    Text(ligneAvancement(avancement) + " · Depuis le \(FormatEpisode.date(episode.debut))")
                        .font(.subheadline)
                        .foregroundStyle(avancement.depasse ? .orange : .secondary)
                }
                Spacer(minLength: 0)
            }

            if let progression = avancement.progression {
                ProgressView(value: progression)
                    .tint(avancement.depasse ? .orange : TeinteEpisode.couleur)
            }

            chiffres

            HStack(spacing: 10) {
                Button(action: onDetail) {
                    Text("Voir le détail").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(action: onTerminer) {
                    Text("Terminer").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .tint(TeinteEpisode.couleur)
            .controlSize(.large)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
        .overlay(NiveauCarte.carte.forme.strokeBorder(TeinteEpisode.couleur.opacity(0.55), lineWidth: 1.5))
    }

    private func ligneAvancement(_ a: AvancementEpisode) -> String {
        guard let sur = a.sur else { return "Jour \(a.jour)" }
        return a.depasse ? "Jour \(a.jour), prévu sur \(sur)" : "Jour \(a.jour) sur \(sur)"
    }

    @ViewBuilder
    private var chiffres: some View {
        let c = synthese?.comparaison
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                chiffre("Moyenne", FormatEpisode.mgdl(c?.episode.moyenne),
                        habituel: c?.habituel.moyenne.map { "\($0)" }, comparable: c?.comparable == true)
                chiffre("Dans la cible", FormatEpisode.pourcent(c?.episode.tir),
                        habituel: c?.habituel.tir.map { FormatEpisode.pourcent($0) }, comparable: c?.comparable == true)
                chiffre("Rapide", FormatEpisode.unitesParJour(c?.episode.rapideParJour),
                        habituel: c?.habituel.rapideParJour.map { FormatEpisode.unitesParJour($0) }, comparable: c?.comparable == true)
            }
            .redacted(reason: synthese == nil ? .placeholder : [])
            if let c, !c.comparable {
                Label(
                    c.tropCourt ? "Trop court pour comparer : 48 h et 70 % de capteur au moins."
                                : "Habituel indisponible : trop peu de données les 14 jours avant.",
                    systemImage: "circle.dashed"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func chiffre(_ titre: String, _ valeur: String, habituel: String?, comparable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titre)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(valeur)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if comparable, let habituel {
                Text("habituel \(habituel)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
