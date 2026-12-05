//
//  EpisodesDeclaresService.swift
//  diaviz
//

import Foundation
import SwiftData
import UserNotifications

/// Écritures des épisodes déclarés et leurs rappels. Toujours `save()` :
/// `MarqueurFraicheur` et `LecteurHub` ne voient que ce qui est enregistré.
@MainActor
enum EpisodesDeclaresService {

    static func demarrer(_ episode: EpisodeDeclare, contexte: ModelContext) {
        contexte.insert(episode)
        try? contexte.save()
        RappelsEpisodes.synchroniser(contexte: contexte, demanderAutorisation: episode.estEnCours)
    }

    static func terminer(
        _ episode: EpisodeDeclare, fin: Date, titre: String, bilan: String?, contexte: ModelContext
    ) {
        episode.fin = max(episode.debut, fin)
        episode.titre = titre
        episode.bilan = bilan
        try? contexte.save()
        RappelsEpisodes.synchroniser(contexte: contexte)
    }

    /// Enregistre une modification faite sur place (bornes, titre, options).
    static func enregistrer(contexte: ModelContext) {
        try? contexte.save()
        RappelsEpisodes.synchroniser(contexte: contexte)
    }

    /// Suppression objet par objet — la seule que CloudKit exporte.
    static func supprimer(_ episode: EpisodeDeclare, contexte: ModelContext) {
        contexte.delete(episode)
        try? contexte.save()
        RappelsEpisodes.synchroniser(contexte: contexte)
    }
}

/// Rappels locaux des épisodes en cours. Aucun arrêt automatique :
/// - durée fixée : un rappel le jour prévu pour terminer ;
/// - durée indéterminée : « Toujours en cours ? » tous les 7 jours.
///
/// Recalculés en bloc à chaque écriture et au lancement : on retire tous les
/// rappels d'épisode en attente et on reprogramme ceux des épisodes en
/// cours. Idempotent, sans état à tenir.
@MainActor
enum RappelsEpisodes {

    nonisolated private static let prefixe = "episode."
    /// Rappels hebdomadaires programmés d'avance pour un épisode sans durée
    /// (iOS limite à 64 rappels en attente pour toute l'app).
    nonisolated private static let rappelsHebdomadaires = 8

    static func synchroniser(contexte: ModelContext, demanderAutorisation: Bool = false) {
        #if DEMO
        return
        #else
        let tous: [EpisodeDeclare] = (try? contexte.fetch(FetchDescriptor<EpisodeDeclare>())) ?? []
        let enCours = tous.filter { $0.fin == nil }
        let rappels = enCours.flatMap { planifier($0.bornes, maintenant: Date()) }
        Task {
            let centre = UNUserNotificationCenter.current()
            if demanderAutorisation {
                _ = try? await centre.requestAuthorization(options: [.alert, .sound])
            }
            let enAttente = await centre.pendingNotificationRequests()
            centre.removePendingNotificationRequests(
                withIdentifiers: enAttente.map(\.identifier).filter { $0.hasPrefix(prefixe) }
            )
            for rappel in rappels {
                let contenu = UNMutableNotificationContent()
                contenu.title = rappel.titre
                contenu.body = rappel.texte
                contenu.sound = .default
                let composantes = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: rappel.date
                )
                let requete = UNNotificationRequest(
                    identifier: rappel.identifiant, content: contenu,
                    trigger: UNCalendarNotificationTrigger(dateMatching: composantes, repeats: false)
                )
                try? await centre.add(requete)
            }
        }
        #endif
    }

    nonisolated struct Rappel: Equatable, Sendable {
        let identifiant: String
        let date: Date
        let titre: String
        let texte: String
    }

    /// Partie pure : les rappels futurs d'un épisode en cours.
    nonisolated static func planifier(_ episode: BornesEpisode, maintenant: Date) -> [Rappel] {
        guard episode.fin == nil else { return [] }
        let base = "\(prefixe)\(episode.id.uuidString)"
        if let prevue = episode.finPrevue {
            guard prevue > maintenant else { return [] }
            return [Rappel(
                identifiant: base + ".fin", date: prevue, titre: "Épisode : durée prévue atteinte",
                texte: "« \(episode.titre) » arrive au terme prévu. Vous pouvez le terminer depuis l'accueil."
            )]
        }
        var rappels: [Rappel] = []
        var k = 1
        while rappels.count < rappelsHebdomadaires, k <= 520 {
            let date = episode.debut.addingTimeInterval(Double(k) * 7 * 86_400)
            if date > maintenant {
                rappels.append(Rappel(
                    identifiant: base + ".semaine\(k)", date: date, titre: "Toujours en cours ?",
                    texte: "« \(episode.titre) » dure depuis \(k * 7) jours. Terminez-le depuis l'accueil s'il est fini."
                ))
            }
            k += 1
        }
        return rappels
    }
}

// MARK: - Lecture des faits autour d'un épisode

/// Lit le hub autour d'un ou plusieurs épisodes et le réduit aux value types
/// de `CalculEpisodesDeclares`. `nonisolated` : s'exécute dans `LecteurHub`.
nonisolated enum ChargeurEpisodesDeclares {

    /// Faits couvrant `intervalle`, plus l'historique des lentes depuis 180 j
    /// avant (dose « avant » d'un épisode).
    static func faits(_ contexte: ModelContext, intervalle: DateInterval, sectionsRepas: HorairesRepas?) -> FaitsEpisodes {
        let debut = intervalle.start, fin = intervalle.end
        let debutLentes = debut.addingTimeInterval(-180 * 86_400)

        let glycemies = (try? contexte.fetch(FetchDescriptor<GlucoseReading>(
            predicate: #Predicate { $0.date >= debut && $0.date < fin },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        var vues = Set<Int>()
        let mesures: [MesureGlycemie] = glycemies.compactMap {
            // Dexcom et Apple Santé peuvent livrer le même échantillon deux fois.
            guard vues.insert(Int($0.date.timeIntervalSince1970 / 60)).inserted else { return nil }
            return MesureGlycemie(date: $0.date, valeur: $0.valeur)
        }

        let injections = (try? contexte.fetch(FetchDescriptor<Injection>(
            predicate: #Predicate { $0.heure >= debutLentes && $0.heure < fin }
        ))) ?? []
        let resucrages = (try? contexte.fetch(FetchDescriptor<Resucrage>(
            predicate: #Predicate { $0.date >= debut && $0.date < fin }
        ))) ?? []
        let repas = (try? contexte.fetch(FetchDescriptor<Repas>(
            predicate: #Predicate { $0.heure >= debut && $0.heure < fin }
        ))) ?? []
        let changements = (try? contexte.fetch(FetchDescriptor<ChangementParametre>())) ?? []

        return FaitsEpisodes(
            glycemies: mesures,
            injections: injections.compactMap { i in
                // Hors des lentes, seule la fenêtre demandée compte.
                guard i.type == .lente || i.heure >= debut else { return nil }
                return InjectionEpisode(
                    heure: i.heure, dose: i.dose, estLente: i.type == .lente,
                    estCorrection: i.type == .rapideCorrection || i.motif == .correction
                )
            },
            resucrages: resucrages.map(\.date),
            repas: repas.map { r in
                RepasEpisode(
                    id: r.id, heure: r.heure,
                    libelle: sectionsRepas.map { r.section(horaires: $0).titre } ?? "Repas",
                    glucides: r.totalGlucides
                )
            },
            changements: changements.compactMap { c in
                c.cle.map {
                    ChangementReglageEpisode(date: c.date, cle: $0, ancienne: c.ancienneValeur, nouvelle: c.nouvelleValeur)
                }
            }
        )
    }

    /// Intervalle à lire pour comparer `episode` à son habituel, avec les
    /// deux jours d'avant du graphique et les 48 h d'après.
    static func intervalleLecture(_ episode: BornesEpisode, maintenant: Date) -> DateInterval {
        let debut = episode.debut.addingTimeInterval(-Double(CalculEpisodesDeclares.joursHabituel + 1) * 86_400)
        let fin = episode.fin.map { min($0.addingTimeInterval(CalculEpisodesDeclares.apresFin), maintenant) } ?? maintenant
        return DateInterval(start: debut, end: max(debut, fin.addingTimeInterval(1)))
    }
}

// MARK: - Synthèse d'un épisode

/// Tout ce que la liste, l'accueil et le détail affichent d'un épisode.
nonisolated struct SyntheseEpisode: Sendable, Equatable {
    let bornes: BornesEpisode
    let comparaison: ComparaisonEpisode
    let jours: [JourEpisode]
    let reperesReglages: [Date]
    let journeeEpisode: [Int?]
    let journeeHabituel: [Int?]
    let plage: PlageHoraireTouchee?
    let reglages: [LigneReglageEpisode]
    let repasTouches: [RepasTouche]
    let chevauchements: [BornesEpisode]
}

extension ChargeurEpisodesDeclares {

    nonisolated static func synthese(
        _ contexte: ModelContext,
        episode: BornesEpisode,
        autres: [BornesEpisode],
        actuelles: [ReglageEpisodeDeclare: Double],
        horaires: HorairesRepas?,
        maintenant: Date
    ) -> SyntheseEpisode {
        let lecture = intervalleLecture(episode, maintenant: maintenant)
        let faits = faits(contexte, intervalle: lecture, sectionsRepas: horaires)
        let intervalleEpisode = episode.intervalle(maintenant)
        let habituel = CalculEpisodesDeclares.intervallesHabituels(episode, autres: autres, maintenant: maintenant)
        let jours = CalculEpisodesDeclares.joursParJour(faits, episode: episode, maintenant: maintenant)
        let journeeEpisode = CalculEpisodesDeclares.journeeType(faits.glycemies, sur: [intervalleEpisode])
        let journeeHabituel = CalculEpisodesDeclares.journeeType(faits.glycemies, sur: habituel)
        let debutGraphe = jours.first?.jour ?? episode.debut
        let finGraphe = (jours.last?.jour ?? maintenant).addingTimeInterval(86_400)
        return SyntheseEpisode(
            bornes: episode,
            comparaison: CalculEpisodesDeclares.comparer(episode, autres: autres, faits: faits, maintenant: maintenant),
            jours: jours,
            reperesReglages: CalculEpisodesDeclares.datesReglagesModifies(
                faits, dans: DateInterval(start: debutGraphe, end: max(debutGraphe, finGraphe))
            ),
            journeeEpisode: journeeEpisode,
            journeeHabituel: journeeHabituel,
            plage: CalculEpisodesDeclares.plageLaPlusTouchee(episode: journeeEpisode, habituel: journeeHabituel),
            reglages: CalculEpisodesDeclares.reglages(faits, episode: episode, actuelles: actuelles, maintenant: maintenant),
            repasTouches: CalculEpisodesDeclares.repasPlusTouches(faits, dans: intervalleEpisode),
            chevauchements: CalculEpisodesDeclares.chevauchements(episode, autres: autres, maintenant: maintenant)
        )
    }

    /// Valeurs actuelles des réglages du profil (ratios, facteur de
    /// correction, ratios sport renseignés). La lente vient des injections.
    @MainActor
    static func reglagesActuels(_ profil: ProfilUtilisateur) -> [ReglageEpisodeDeclare: Double] {
        var d: [ReglageEpisodeDeclare: Double] = [:]
        func pose(_ p: ParametreSuivi, _ v: Double?, sport: String? = nil) {
            if let v { d[.parametre(CleParametre(parametre: p, typeSport: sport))] = v }
        }
        switch profil.modeRatio {
        case .unique:
            pose(.ratioUnique, profil.ratioUnique)
        case .parMoment:
            let r = profil.ratiosParMoment
            pose(.ratioPetitDejeuner, r.petitDejeuner)
            pose(.ratioDejeuner, r.dejeuner)
            pose(.ratioGouter, r.gouter)
            pose(.ratioDiner, r.diner)
        }
        pose(.facteurCorrection, profil.ratioCorrection)
        for type in TypeSport.allCases {
            pose(.ratioSport, profil.ratiosSportEffectifs.ratio(pour: type), sport: type.rawValue)
        }
        return d
    }

    /// Calcule la synthèse hors du thread principal.
    @MainActor
    static func calculer(
        _ episode: EpisodeDeclare, tous: [EpisodeDeclare], container: ModelContainer, maintenant: Date = Date()
    ) async -> SyntheseEpisode {
        let bornes = episode.bornes
        let autres = tous.filter { $0.id != episode.id }.map(\.bornes)
        let profil = ProfilService.shared.profil
        let actuelles = reglagesActuels(profil)
        let horaires = profil.horairesRepas
        return await LecteurHub.lire(container: container) { contexte in
            synthese(contexte, episode: bornes, autres: autres, actuelles: actuelles,
                     horaires: horaires, maintenant: maintenant)
        }
    }
}
