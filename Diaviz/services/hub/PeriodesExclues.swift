//
//  PeriodesExclues.swift
//  diaviz
//

import Foundation
import SwiftData

/// Périodes dont les faits restent enregistrés mais **n'alimentent pas les
/// analyses** : les `PeriodePause` (sans écran à ce jour) et les épisodes
/// déclarés dont « Exclure des analyses » est actif.
///
/// Point de lecture unique pour B1, B2/B3, C1 et R1 : avant, chaque service
/// relisait `PeriodePause` à sa façon. Un épisode ajouté, terminé ou dont on
/// coupe l'exclusion s'applique ainsi partout à la fois.
nonisolated enum PeriodesExclues {

    typealias Periode = (debut: Date, fin: Date?)

    /// Pauses et épisodes exclus encore utiles à partir de `depuis` (une
    /// période ouverte, `fin == nil`, l'est toujours).
    static func lire(_ contexte: ModelContext, depuis: Date) -> [Periode] {
        // Peu nombreuses : tout est lu et filtré en Swift (les bornes
        // `Date?` sont délicates dans un #Predicate).
        let pauses = ((try? contexte.fetch(FetchDescriptor<PeriodePause>())) ?? [])
            .map { (debut: $0.debut, fin: $0.fin) }
        let episodes = ((try? contexte.fetch(FetchDescriptor<EpisodeDeclare>())) ?? [])
            .map { (debut: $0.debut, fin: $0.fin, exclure: $0.exclureDesAnalyses) }
        return fusionner(pauses: pauses, episodes: episodes, depuis: depuis)
    }

    /// Partie pure de `lire`.
    static func fusionner(
        pauses: [Periode],
        episodes: [(debut: Date, fin: Date?, exclure: Bool)],
        depuis: Date
    ) -> [Periode] {
        let exclus = episodes.filter(\.exclure).map { (debut: $0.debut, fin: $0.fin) }
        return (pauses + exclus).filter { ($0.fin ?? .distantFuture) >= depuis }
    }

    /// `true` si `instant` tombe dans l'une des périodes (fin ouverte si `nil`).
    static func contient(_ periodes: [Periode], _ instant: Date) -> Bool {
        periodes.contains { instant >= $0.debut && ($0.fin.map { instant <= $0 } ?? true) }
    }
}
