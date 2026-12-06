//
//  PageDetailEpisode.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Détail d'un épisode déclaré : face à l'habituel, jour par jour, journée
/// type, réglages, résultats, repas, bilan. Descriptif strict : aucun
/// conseil, aucune suggestion de dose.
struct PageDetailEpisode: View {

    let episode: EpisodeDeclare

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var tous: [EpisodeDeclare]

    @State private var synthese: SyntheseEpisode?
    @State private var modifier = false
    @State private var terminer = false
    @State private var confirmerSuppression = false
    /// Journée ouverte depuis « Jour par jour ».
    @State private var jourOuvert: Date?

    /// Premier jour où l'historique des réglages existe (`ChangementParametre`).
    private static let debutHistoriqueReglages = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 23))

    var body: some View {
        Group {
            if episode.estEncoreDansLeHub {
                page
            } else {
                Color(.systemGroupedBackground)
            }
        }
        .navigationDestination(item: $jourOuvert) { PageJournee(jour: $0) }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                EnTeteAnalyse(
                    surtitre: episode.categorie.libelle,
                    titre: episode.titreAffiche,
                    accroche: FormatEpisode.bornes(episode.bornes),
                    ambiance: .episodes
                )
                enTete
                if let s = synthese {
                    sections(s)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                }
                TitreSectionEpisode(texte: "Votre bilan").padding(.top, 16)
                bilan
                TitreSectionEpisode(texte: "Options").padding(.top, 16)
                options
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .pageAvecBandeau(titre: episode.titreAffiche)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Modifier", systemImage: "pencil") { modifier = true }
                    if episode.estEnCours {
                        Button("Terminer", systemImage: "stop.circle") { terminer = true }
                    }
                    Divider()
                    Button("Supprimer", systemImage: "trash", role: .destructive) { confirmerSuppression = true }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Plus d'actions")
            }
        }
        .sheet(isPresented: $modifier) { SheetEpisode(mode: .modifier(episode)) }
        .sheet(isPresented: $terminer) { SheetTerminerEpisode(episode: episode) }
        .confirmationDialog(
            "Supprimer cet épisode ?", isPresented: $confirmerSuppression, titleVisibility: .visible
        ) {
            Button("Supprimer l'épisode", role: .destructive) {
                dismiss()
                EpisodesDeclaresService.supprimer(episode, contexte: modelContext)
            }
        } message: {
            Text("Les glycémies, repas et injections de la période restent enregistrés.")
        }
        .task(id: CleSyntheseEpisode(episode, tous: tous)) {
            guard episode.estEncoreDansLeHub else { return }
            synthese = await ChargeurEpisodesDeclares.calculer(
                episode, tous: tous.filter(\.estEncoreDansLeHub), container: modelContext.container
            )
        }
    }

    // MARK: - En-tête

    @ViewBuilder
    private var enTete: some View {
        let chevauchements = synthese?.chevauchements ?? []
        if episode.estEnCours || !chevauchements.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if episode.estEnCours {
                    let a = CalculEpisodesDeclares.avancement(episode.bornes, maintenant: Date())
                    HStack {
                        Text(a.sur.map { "Jour \(a.jour) sur \($0)" } ?? "Jour \(a.jour)")
                            .font(.headline)
                        Spacer()
                        Button("Terminer") { terminer = true }
                            .buttonStyle(.borderedProminent)
                    }
                    if let p = a.progression {
                        ProgressView(value: p).tint(a.depasse ? .orange : TeinteEpisode.couleur)
                    }
                }
                ForEach(chevauchements) { autre in
                    Label(
                        "Chevauche « \(autre.titre) » du \(FormatEpisode.date(autre.debut))"
                            + (autre.fin.map { " au \(FormatEpisode.date($0))" } ?? ", toujours en cours"),
                        systemImage: "rectangle.on.rectangle"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCarte()
        }
    }

    // MARK: - Sections calculées

    @ViewBuilder
    private func sections(_ s: SyntheseEpisode) -> some View {
        let c = s.comparaison
        TitreSectionEpisode(texte: "Face à votre habituel").padding(.top, 16)
        SousTitreSectionEpisode(texte: c.comparable
            ? "Habituel : les 14 jours avant, hors autres épisodes."
            : (c.tropCourt ? "Trop court pour comparer : il faut 48 h et 70 % de capteur au moins."
                           : "Habituel indisponible : trop peu de données les 14 jours avant."))
        ListeEpisode {
            ligneComparee("Temps dans la cible", FormatEpisode.pourcent(c.episode.tir), FormatEpisode.pourcent(c.habituel.tir), c)
            ligneComparee("Moyenne", FormatEpisode.mgdl(c.episode.moyenne), FormatEpisode.mgdl(c.habituel.moyenne), c)
            ligneComparee("Score moyen", c.episode.scoreMoyen.map { "\($0)/100" } ?? "—",
                          c.habituel.scoreMoyen.map { "\($0)/100" } ?? "—", c)
            ligneComparee("Au-dessus de 250", FormatEpisode.pourcent(c.episode.dessus250), FormatEpisode.pourcent(c.habituel.dessus250), c)
            ligneComparee("Insuline rapide", FormatEpisode.unitesParJour(c.episode.rapideParJour),
                          FormatEpisode.unitesParJour(c.habituel.rapideParJour), c)
            ligneComparee("Sous 70", FormatEpisode.pourcent(c.episode.sous70), FormatEpisode.pourcent(c.habituel.sous70), c)
        }
        if let apres = c.apres, apres.dureeJours >= 0.5, apres.tir != nil {
            SousTitreSectionEpisode(
                texte: "48 h après la fin : \(FormatEpisode.pourcent(apres.tir)) dans la cible, moyenne \(FormatEpisode.mgdl(apres.moyenne))."
            )
            .padding(.top, 4)
        }

        TitreSectionEpisode(texte: "Jour par jour").padding(.top, 16)
        SousTitreSectionEpisode(texte: "Score du jour (100 − GRI), de 6 h à 6 h, indisponible sous 70 % de capteur.")
        VStack(alignment: .leading, spacing: 12) {
            GraphiqueJoursEpisode(jours: s.jours, reperes: s.reperesReglages, ouvrirJour: { jourOuvert = $0 })
            Button { jourOuvert = episode.debut } label: {
                HStack {
                    Text("Voir les journées en détail")
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DomaineDiaviz.episodes.couleur)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()

        if s.journeeEpisode.compactMap({ $0 }).count >= 6 {
            TitreSectionEpisode(texte: "Journée type").padding(.top, 16)
            VStack(alignment: .leading, spacing: 10) {
                GraphiqueJourneeType(episode: s.journeeEpisode, habituel: s.journeeHabituel, plage: s.plage)
                if let plage = s.plage {
                    Text("Plage la plus touchée : \(plage.heureDebut) h – \((plage.heureDebut + 3) % 24) h, \(plage.ecart > 0 ? "+" : "−")\(abs(plage.ecart)) mg/dL face à l'habituel (médianes).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCarte()
        }

        TitreSectionEpisode(texte: "Vos réglages").padding(.top, 16)
        SousTitreSectionEpisode(texte: "Pendant l'épisode et les 48 h qui suivent.")
        if s.reglages.isEmpty {
            Text("Aucun réglage connu.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCarte()
        } else {
            ListeEpisode {
                ForEach(s.reglages) { ligneReglage($0) }
            }
        }
        if let borne = Self.debutHistoriqueReglages, episode.debut < borne {
            SousTitreSectionEpisode(texte: "Historique des ratios disponible depuis le \(FormatEpisode.date(borne)).")
                .padding(.top, 4)
        }

        TitreSectionEpisode(texte: "Résultats").padding(.top, 16)
        ListeEpisode {
            ligneComparee("Corrections", FormatEpisode.parJour(c.episode.correctionsParJour),
                          FormatEpisode.parJour(c.habituel.correctionsParJour), c)
            ligneComparee("Resucrages", FormatEpisode.parJour(c.episode.resucragesParJour),
                          FormatEpisode.parJour(c.habituel.resucragesParJour), c)
            ligneComparee("Repas notés", "\(c.episode.repas)",
                          c.habituel.dureeJours > 0 ? FormatEpisode.parJour(Double(c.habituel.repas) / c.habituel.dureeJours) : "—",
                          c, legendeEpisode: c.episode.dureeJours > 0 ? FormatEpisode.parJour(Double(c.episode.repas) / c.episode.dureeJours) : nil)
            ligneComparee("Couverture capteur", FormatEpisode.pourcent(c.episode.couverture * 100),
                          FormatEpisode.pourcent(c.habituel.couverture * 100), c, toujoursHabituel: true)
        }

        if !s.repasTouches.isEmpty {
            TitreSectionEpisode(texte: "Repas les plus touchés").padding(.top, 16)
            ListeEpisode {
                ForEach(s.repasTouches) { r in
                    LigneEpisode(
                        icone: (nom: "fork.knife", couleur: .blue),
                        titre: r.libelle,
                        sousTitre: "\(FormatEpisode.dateHeure(r.heure)) · \(r.glucides) g",
                        valeur: "\(r.pic) mg/dL",
                        legende: "pic sur 4 h"
                    )
                }
            }
        }
    }

    private func ligneComparee(
        _ titre: String, _ valeur: String, _ habituel: String, _ c: ComparaisonEpisode,
        legendeEpisode: String? = nil, toujoursHabituel: Bool = false
    ) -> some View {
        let montrer = c.comparable || (toujoursHabituel && c.habituel.dureeJours > 0)
        return LigneEpisode(
            titre: titre,
            sousTitre: legendeEpisode,
            valeur: valeur,
            legende: montrer ? "habituel \(habituel)" : nil
        )
    }

    private func ligneReglage(_ l: LigneReglageEpisode) -> some View {
        let libelle = FormatEpisode.libelle(l.reglage)
        let actuelle = "actuel " + FormatEpisode.valeur(l.actuelle, reglage: l.reglage)
        guard l.estChange else {
            return LigneEpisode(
                icone: (nom: "circle.dashed", couleur: .secondary),
                titre: libelle,
                sousTitre: "Inchangé",
                valeur: FormatEpisode.valeur(l.actuelle, reglage: l.reglage)
            )
        }
        let etat: String
        switch l.etat {
        case .pendantEpisode:            etat = "épisode en cours"
        case .toujoursEnPlace(let jours): etat = jours == 0 ? "toujours en place" : "toujours en place \(jours) j après la fin"
        case .revenu:                    etat = "revenu à la valeur d'avant"
        case .inchange:                  etat = ""
        }
        let quand = l.date.map { "Modifié le \(FormatEpisode.date($0))" + (l.jourEpisode.map { " (jour \($0))" } ?? "") } ?? ""
        return LigneEpisode(
            icone: (nom: "slider.horizontal.3", couleur: TeintesCharge.reglage),
            titre: libelle,
            ligneValeur: "\(FormatEpisode.valeur(l.avant, reglage: l.reglage)) → \(FormatEpisode.valeur(l.apres, reglage: l.reglage))",
            sousTitre: [quand, etat].filter { !$0.isEmpty }.joined(separator: " · "),
            legende: actuelle
        )
    }

    // MARK: - Bilan et options

    private var bilan: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let b = episode.bilan, !b.isEmpty {
                Text(b)
            } else {
                Text(episode.estEnCours ? "Le bilan se saisit à la fin de l'épisode." : "Aucun bilan.")
                    .foregroundStyle(.secondary)
            }
            if let note = episode.note, !note.isEmpty {
                Text("Note : \(note)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
    }

    private var options: some View {
        VStack(spacing: 0) {
            Toggle("Exclure des analyses", isOn: Binding(
                get: { episode.estEncoreDansLeHub && episode.exclureDesAnalyses },
                set: { episode.exclureDesAnalyses = $0; EpisodesDeclaresService.enregistrer(contexte: modelContext) }
            ))
            .padding(.horizontal, 16).padding(.vertical, 11)
            Divider().padding(.leading, 16)
            Toggle("Inclure au rapport médecin", isOn: Binding(
                get: { episode.estEncoreDansLeHub && episode.inclureAuRapport },
                set: { episode.inclureAuRapport = $0; EpisodesDeclaresService.enregistrer(contexte: modelContext) }
            ))
            .padding(.horizontal, 16).padding(.vertical, 11)
        }
        .surfaceCarte()
    }
}
