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

    /// `false` sur l'accueil, où les épisodes font partie des cartes
    /// « maintenant » sous le halo, sans titre de section.
    var afficherTitre: Bool = true

    init(afficherTitre: Bool = true) {
        self.afficherTitre = afficherTitre
    }

    var body: some View {
        let visibles = enCours.filter(\.estEncoreDansLeHub)
        if !visibles.isEmpty {
            // Sous un titre de section, comme « Nouvelle tendance » et
            // « Résumé » : même patron, spacing 8 titre → contenu.
            VStack(alignment: .leading, spacing: 8) {
                if afficherTitre {
                    Text(visibles.count > 1 ? "Épisodes en cours" : "Épisode en cours")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .padding(.leading, 4)
                        .accessibilityAddTraits(.isHeader)
                }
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

/// Une question : « un épisode tourne, où en est-il ? ». Toute la carte ouvre
/// le détail. « Terminer » passe par l'appui long, le détail, ou un petit
/// bouton qui n'apparaît qu'une fois la durée prévue dépassée (maquette v3
/// validée le 2026-12-05).
struct CarteEpisodeEnCours: View {
    let episode: EpisodeDeclare
    let tous: [EpisodeDeclare]
    let onDetail: () -> Void
    let onTerminer: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduireAnimations
    @State private var synthese: SyntheseEpisode?
    /// Posée sur le halo de l'accueil : verre, texte calculé du halo.
    @Environment(\.verreSurHalo) private var verreSurHalo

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
        let avancement = CalculEpisodesDeclares.avancement(episode.bornes, maintenant: Date())
        // Sur le halo, le texte suit le contraste calculé ; la catégorie et
        // le dépassement restent portés par l'icône, la bordure et la barre.
        let surHalo = verreSurHalo != nil
        let teinteJour: Color = avancement.depasse && !surHalo ? .orange : verreSurHalo.principal
        let teinteCategorie: Color = surHalo ? verreSurHalo.principal : TeinteEpisode.couleur
        let forme = NiveauCarte.carte.forme
        return Button(action: onDetail) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    // Le titre de section dit déjà « Épisode en cours » : la
                    // carte porte la catégorie.
                    Image(systemName: episode.categorie.icone)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TeinteEpisode.couleur)
                    Text(episode.categorie.libelle.uppercased())
                        .font(.footnote.weight(.bold))
                        .tracking(0.6)
                        .foregroundStyle(teinteCategorie)
                    Spacer(minLength: 8)
                    Text(ligneJour(avancement))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(teinteJour)
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(verreSurHalo.tertiaire)
                }

                Text(episode.titreAffiche)
                    .font(.title2.bold())
                    .foregroundStyle(verreSurHalo.principal)
                    .lineLimit(2)
                    .padding(.top, 8)

                if let progression = avancement.progression {
                    ProgressView(value: min(1, progression))
                        .tint(avancement.depasse ? .orange : TeinteEpisode.couleur)
                        .padding(.top, 12)
                } else {
                    Text(depuis)
                        .font(.subheadline)
                        .foregroundStyle(verreSurHalo.secondaire)
                        .padding(.top, 6)
                }

                // Ligne du bas : la comparaison dès qu'elle tient ; avant, le
                // début de l'épisode quand la barre a remplacé « Depuis… ».
                let basDeCarte = fait ?? (avancement.progression != nil ? depuis : nil)
                if basDeCarte != nil || avancement.depasse {
                    HStack(alignment: .center) {
                        if let basDeCarte {
                            Text(basDeCarte)
                                .font(.subheadline)
                                .foregroundStyle(fait != nil ? verreSurHalo.principal : verreSurHalo.secondaire)
                                .monospacedDigit()
                        }
                        Spacer(minLength: 8)
                        if avancement.depasse {
                            Button("Terminer", action: onTerminer)
                                .font(.subheadline.weight(.semibold))
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .tint(verreSurHalo.principal)
                        }
                    }
                    .padding(.top, 12)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if let verreSurHalo {
                    // Verre en arrière-plan : le contenu reste plein.
                    forme.fill(.clear).glassEffect(.regular.tint(verreSurHalo.teinte), in: forme)
                } else {
                    forme.fill(Color(.secondarySystemGroupedBackground))
                    forme.fill(LinearGradient(
                        colors: [TeinteEpisode.couleur.opacity(0.14), TeinteEpisode.couleur.opacity(0.06)],
                        startPoint: .top, endPoint: .bottom
                    ))
                }
            }
            .overlay(forme.strokeBorder(TeinteEpisode.couleur, lineWidth: 3))
            .contentShape(forme)
        }
        .buttonStyle(.plain)
        // Pulsation lente du halo autour de la bordure : l'épisode « tourne ».
        // Posée hors du bouton, derrière la carte, pour ne pas être rognée.
        // Réduire les animations : halo fixe et discret.
        .background { halo(forme) }
        .contextMenu {
            Button("Voir le détail", systemImage: "chevron.right", action: onDetail)
            Button("Terminer l'épisode", systemImage: "stop.circle", action: onTerminer)
        }
        .accessibilityHint("Ouvre le détail de l'épisode")
        .accessibilityAction(named: "Terminer l'épisode", onTerminer)
    }

    @ViewBuilder
    private func halo(_ forme: some InsettableShape) -> some View {
        if reduireAnimations {
            forme.stroke(TeinteEpisode.couleur, lineWidth: 3).blur(radius: 4).opacity(0.35)
        } else {
            PhaseAnimator([false, true]) { fort in
                forme.stroke(TeinteEpisode.couleur, lineWidth: 3)
                    .blur(radius: fort ? 12 : 3)
                    .opacity(fort ? 0.9 : 0.2)
            } animation: { _ in
                .easeInOut(duration: 1.6)
            }
            .allowsHitTesting(false)
        }
    }

    private func ligneJour(_ a: AvancementEpisode) -> String {
        guard let sur = a.sur else { return "Jour \(a.jour)" }
        return a.depasse ? "Jour \(a.jour), prévu sur \(sur)" : "Jour \(a.jour) sur \(sur)"
    }

    /// Durée indéterminée : « Depuis aujourd'hui, 8:05 », « Depuis hier,
    /// 21:30 » ou « Depuis le 27 nov. ».
    private var depuis: String {
        let cal = Calendar.current
        if cal.isDateInToday(episode.debut) { return "Depuis aujourd'hui, \(FormatEpisode.heure(episode.debut))" }
        if cal.isDateInYesterday(episode.debut) { return "Depuis hier, \(FormatEpisode.heure(episode.debut))" }
        return "Depuis le \(FormatEpisode.date(episode.debut))"
    }

    /// Seul chiffre de la carte, et seulement quand la comparaison tient
    /// (48 h et 70 % de capteur, habituel disponible). Avant, rien.
    private var fait: String? {
        guard let c = synthese?.comparaison, c.comparable, let tir = c.episode.tir else { return nil }
        let base = "Dans la cible \(FormatEpisode.pourcent(tir))"
        guard let h = c.habituel.tir else { return base }
        return base + " · habituel \(FormatEpisode.pourcent(h))"
    }
}
