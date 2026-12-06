//
//  Journee.swift
//  diaviz
//

import Foundation

/// Une journée calendaire complète, de minuit à minuit : glycémie, insuline,
/// repas, resucrages, séances, réglages modifiés, épisodes déclarés, IOB.
///
/// Value type pur, construit par `CalculJournee` à partir des lectures du hub
/// (`ChargeurJournee`). C'est la même agrégation que la page « Journée » du
/// rapport médecin, mais typée (dates réelles, enums) au lieu d'indices et de
/// chaînes destinés au gabarit HTML.
nonisolated struct Journee: Sendable, Equatable {

    /// Minuit local du jour.
    let debut: Date
    /// Minuit du lendemain, ou « maintenant » pour le jour en cours.
    let fin: Date

    /// Une glycémie par minute au plus (Dexcom et Apple Santé peuvent livrer
    /// le même échantillon deux fois), triées.
    let glycemies: [Point]
    /// Trous capteur de plus de 20 min, à hachurer.
    let trous: [DateInterval]

    let injections: [InjectionJ]
    let repas: [RepasJ]
    let resucrages: [ResucrageJ]
    let seances: [SeanceJ]
    let reglages: [ReglageJ]
    let episodes: [EpisodeJ]

    /// IOB de la rapide par pas de 15 min, du début du jour à `fin`.
    let iob: [Point]

    /// Score du jour (100 − GRI) sur la journée calendaire, `nil` sous 70 %
    /// de couverture.
    let score: FaitsJour?

    // MARK: Types

    nonisolated struct Point: Sendable, Equatable, Hashable {
        let date: Date
        let valeur: Double
    }

    nonisolated enum TypeInjection: Sendable, Equatable {
        case lente, bolus, correction
    }

    nonisolated struct InjectionJ: Sendable, Equatable, Identifiable {
        let id: UUID
        let date: Date
        let type: TypeInjection
        let dose: Double
        /// Bolus rattaché à un repas : affiché avec le repas, pas en double.
        let rattacheARepas: Bool
    }

    nonisolated struct RepasJ: Sendable, Equatable, Identifiable {
        let id: UUID
        let date: Date
        let libelle: String
        let glucides: Int
        /// Somme des bolus rattachés (ou insuline saisie avec le repas).
        let bolus: Double?
    }

    nonisolated struct ResucrageJ: Sendable, Equatable, Identifiable {
        let id: UUID
        let date: Date
        let glucides: Int
        let intention: IntentionResucrage
        let verdict: VerdictResucrage?
    }

    nonisolated struct SeanceJ: Sendable, Equatable, Identifiable {
        let id: UUID
        let debut: Date
        let fin: Date
        let type: TypeSport
        let intensite: IntensiteSport
        let dureeMinutes: Int
        /// Fenêtre d'observation post-effort (6 h, comme le rapport).
        var finObservation: Date { fin.addingTimeInterval(CalculJournee.fenetreApresSeance) }
    }

    nonisolated struct ReglageJ: Sendable, Equatable, Identifiable {
        let id: UUID
        let date: Date
        let libelle: String
        let avant: String
        let apres: String
    }

    nonisolated struct EpisodeJ: Sendable, Equatable, Identifiable {
        let id: UUID
        let titre: String
        let categorie: CategorieEpisode
        let debut: Date
        /// `nil` = en cours.
        let fin: Date?
        /// « Jour 3 », ou « Jour 3 sur 5 » si une durée est prévue.
        let jourLibelle: String
    }
}

// MARK: - Lecture

nonisolated extension Journee {

    /// Événement ponctuel, tous types confondus, pour le journal et la sélection.
    nonisolated enum Evenement: Sendable, Equatable, Identifiable {
        case repas(RepasJ)
        case injection(InjectionJ)
        case resucrage(ResucrageJ)
        case seance(SeanceJ)
        case reglage(ReglageJ)

        var id: UUID {
            switch self {
            case .repas(let e): e.id
            case .injection(let e): e.id
            case .resucrage(let e): e.id
            case .seance(let e): e.id
            case .reglage(let e): e.id
            }
        }

        var date: Date {
            switch self {
            case .repas(let e): e.date
            case .injection(let e): e.date
            case .resucrage(let e): e.date
            case .seance(let e): e.debut
            case .reglage(let e): e.date
            }
        }

        var filtre: FiltreJournee {
            switch self {
            case .repas: .repas
            case .injection: .insuline
            case .resucrage: .resucrage
            case .seance: .sport
            case .reglage: .reglages
            }
        }
    }

    /// Tous les événements du jour, triés. Les bolus rattachés à un repas sont
    /// portés par le repas.
    var evenements: [Evenement] {
        var l: [Evenement] = []
        l += repas.map { .repas($0) }
        l += injections.filter { !$0.rattacheARepas }.map { .injection($0) }
        l += resucrages.map { .resucrage($0) }
        l += seances.map { .seance($0) }
        l += reglages.map { .reglage($0) }
        return l.sorted { $0.date < $1.date }
    }

    /// Glycémie à un instant, interpolée entre les deux points voisins s'ils
    /// sont à moins de 20 min l'un de l'autre.
    func glycemie(a instant: Date) -> Double? {
        guard let i = glycemies.firstIndex(where: { $0.date >= instant }) else {
            if let d = glycemies.last, instant.timeIntervalSince(d.date) <= 10 * 60 { return d.valeur }
            return nil
        }
        let apres = glycemies[i]
        if apres.date == instant { return apres.valeur }
        guard i > 0 else { return apres.date.timeIntervalSince(instant) <= 10 * 60 ? apres.valeur : nil }
        let avant = glycemies[i - 1]
        let ecart = apres.date.timeIntervalSince(avant.date)
        guard ecart <= 20 * 60, ecart > 0 else { return nil }
        let t = instant.timeIntervalSince(avant.date) / ecart
        return avant.valeur + (apres.valeur - avant.valeur) * t
    }

    /// IOB au quart d'heure le plus proche.
    func iob(a instant: Date) -> Double? {
        iob.min { abs($0.date.timeIntervalSince(instant)) < abs($1.date.timeIntervalSince(instant)) }?.valeur
    }

    var glucidesTotal: Int { repas.reduce(0) { $0 + $1.glucides } }
    var rapideTotale: Double { injections.filter { $0.type != .lente }.reduce(0) { $0 + $1.dose } }
    var lenteTotale: Double { injections.filter { $0.type == .lente }.reduce(0) { $0 + $1.dose } }
    var moyenne: Double? {
        glycemies.isEmpty ? nil : glycemies.reduce(0) { $0 + $1.valeur } / Double(glycemies.count)
    }
}

/// Familles d'événements affichables, pour les filtres du graphique.
nonisolated enum FiltreJournee: String, CaseIterable, Sendable, Hashable, Identifiable {
    case repas, insuline, resucrage, sport, reglages, iob
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .repas: "Repas"
        case .insuline: "Insuline"
        case .resucrage: "Resucrage"
        case .sport: "Sport"
        case .reglages: "Réglages"
        case .iob: "IOB"
        }
    }
}
