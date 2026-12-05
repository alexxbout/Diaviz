//
//  SheetTerminerEpisode.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Fin d'un épisode : maintenant, à la date prévue ou à une autre date
/// (passée), puis titre et bilan en une phrase.
struct SheetTerminerEpisode: View {

    let episode: EpisodeDeclare

    enum ChoixFin: String, CaseIterable, Identifiable {
        case maintenant = "Maintenant"
        case prevue = "Date prévue"
        case autre = "Autre"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var choix: ChoixFin = .maintenant
    @State private var autre = Date()
    @State private var titre = ""
    @State private var bilan = ""
    @State private var initialise = false

    private var choixDisponibles: [ChoixFin] {
        episode.finPrevue.map { $0 <= Date() } == true ? ChoixFin.allCases : [.maintenant, .autre]
    }

    private var finChoisie: Date {
        switch choix {
        case .maintenant: Date()
        case .prevue:     min(episode.finPrevue ?? Date(), Date())
        case .autre:      autre
        }
    }

    private var depassement: TimeInterval? {
        guard let prevue = episode.finPrevue, Date() > prevue else { return nil }
        return Date().timeIntervalSince(prevue)
    }

    var body: some View {
        NavigationStack {
            Form {
                if episode.estEncoreDansLeHub {
                    if let depassement {
                        Section {
                            Label(
                                "Durée prévue dépassée de \(FormatEpisode.duree(depassement)) (fin prévue le \(FormatEpisode.date(episode.finPrevue ?? Date())))",
                                systemImage: "exclamationmark.circle"
                            )
                            .foregroundStyle(.orange)
                        }
                    }

                    Section {
                        Picker("Fin", selection: $choix) {
                            ForEach(choixDisponibles) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.large)
                        .labelsHidden()
                        if choix == .autre {
                            DatePicker(selection: $autre, in: episode.debut...Date(), displayedComponents: .date) {
                                Label("Date", systemImage: "calendar")
                            }
                            DatePicker(selection: $autre, in: episode.debut...Date(), displayedComponents: .hourAndMinute) {
                                Label("Heure", systemImage: "clock")
                            }
                        }
                    } header: {
                        Text("Fin")
                    } footer: {
                        Text("Commencé le \(FormatEpisode.dateHeure(episode.debut)) · \(FormatEpisode.duree(finChoisie.timeIntervalSince(episode.debut)))")
                    }

                    Section("Titre") {
                        TextField(episode.categorie.titreParDefaut, text: $titre)
                    }

                    Section("Bilan") {
                        TextField("En une phrase (facultatif)", text: $bilan, axis: .vertical)
                            .lineLimit(1...4)
                    }

                    Section {
                        Button(action: terminer) {
                            Text("Terminer l'épisode")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TeinteEpisode.couleur)
                        .controlSize(.large)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .navigationTitle("Terminer l'épisode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
            }
            .onAppear {
                guard !initialise, episode.estEncoreDansLeHub else { return }
                initialise = true
                titre = episode.titre
                bilan = episode.bilan ?? ""
                autre = Date()
                if depassement != nil { choix = .prevue }
            }
        }
    }

    private func terminer() {
        guard episode.estEncoreDansLeHub else { dismiss(); return }
        let propre = bilan.trimmingCharacters(in: .whitespacesAndNewlines)
        EpisodesDeclaresService.terminer(
            episode, fin: finChoisie,
            titre: titre.trimmingCharacters(in: .whitespacesAndNewlines),
            bilan: propre.isEmpty ? nil : propre,
            contexte: modelContext
        )
        dismiss()
    }
}
