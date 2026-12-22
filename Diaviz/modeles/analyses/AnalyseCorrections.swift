//
//  AnalyseCorrections.swift
//  diaviz
//
//  Created by Alexandre on 31/05/2026.
//

import Foundation

// MARK: - Issue d'une correction du soir

/// Résultat **factuel** d'une correction prise au coucher, classé selon où la
/// glycémie a atterri par rapport à la cible. Observation rétrospective, jamais
/// une recommandation de dose.
nonisolated enum IssueCorrection: Sendable, Equatable {

    /// La glycémie est restée au-dessus de la cible (correction trop faible).
    case insuffisant

    /// La glycémie est revenue en cible.
    case adapte

    /// La glycémie est descendue sous la cible / hypo (correction trop forte).
    case surCorrection
}

// MARK: - Une correction du soir

/// Une correction d'insuline rapide prise au coucher, avec son contexte et son
/// issue. B3 est **event-based** : déclenché par la présence d'une correction,
/// sans seuil de glycémie.
nonisolated struct CorrectionSoir: Identifiable, Sendable, Equatable {

    let id: UUID
    let date: Date

    /// Glycémie (mg/dL) au moment de la correction.
    let glycemie: Int

    /// Tendance de la glycémie au moment de la correction (trajectoire).
    let tendance: TendanceGlycemie

    /// Glucides ingérés autour de la correction (g). `nil` si aucun.
    let glucides: Double?

    /// Dose de correction (unités de rapide).
    let dose: Double

    /// IOB résiduel au moment de la correction (unités). `nil` si nul.
    /// Facteur clé : corriger par-dessus de l'IOB → risque de sur-correction.
    let iob: Double?

    /// Séance de sport le jour même (détail au tap). `nil` si aucune.
    let sport: SportResume?

    /// Niveau de charge active du jour (contexte transverse), `nil` si
    /// pas assez de recul.
    let charge: NiveauChargeActive?

    let issue: IssueCorrection

    /// `true` si un resucrage **correctif** pris après cette correction a été
    /// suivi d'une **nouvelle** hypo dans l'heure. Même définition que B1 et
    /// B2 (`DetectionRechute`).
    var rechute: Bool = false

    /// `true` si l'hypo d'une sur-correction survient **après** la lente du
    /// soir. Une correction prise avant la lente (zone 1) peut faire chuter
    /// la glycémie avant même l'injection : l'issue reste `.surCorrection`
    /// (c'est un fait sur la correction), mais ce soir n'alimente plus le
    /// compteur d'hypos de la page « Hypos au coucher ». Sans objet (et
    /// laissé à `true`) hors sur-correction.
    var hypoApresLente: Bool = true

    /// Nuit à laquelle appartient la correction (même clé que
    /// `NightChartData.date`). `nil` → déduite de `date`.
    var dateNuit: Date? = nil

    /// Minutes entre la lente et la première hypo de la **nuit**
    /// (`VerdictNuit`), même plus de 6 h après la correction.
    var delaiHypoMinutes: Int? = nil

    /// Hypo de la soirée antérieure à la lente (`VerdictNuit`) — hors compteur.
    var hypoAvantLente: Bool = false

    /// La nuit a fini en hypo après la lente — seul cas compté au coucher.
    var estHypoApresLente: Bool {
        delaiHypoMinutes != nil || (issue == .surCorrection && hypoApresLente)
    }
}

// MARK: - Snapshot B3

/// Snapshot prêt à afficher de l'analyse « Corrections du soir ».
/// `corrections` triée par glycémie croissante (l'axe de comparaison premier).
nonisolated struct AnalyseCorrections: Sendable, Equatable {

    let corrections: [CorrectionSoir]

    var nombre: Int { corrections.count }
}
