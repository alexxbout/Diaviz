//
//  ChargeurSuiviCharge.swift
//  diaviz
//

import Foundation
import SwiftData

/// Traduit les faits du hub en entrées des calculateurs purs de la page
/// « Charge et glycémie » : historique des réglages, repas jugés, nuits,
/// séances, hypos.
enum ChargeurSuiviCharge {

    // MARK: Historique des réglages

    /// Changement de paramètre copié hors du `@Model`.
    nonisolated struct ChangementCopie: Sendable {
        let date: Date
        let cle: CleParametre
        let ancienne: Double?
        let nouvelle: Double?
    }

    nonisolated static func changements(_ contexte: ModelContext) -> [ChangementCopie] {
        ((try? contexte.fetch(FetchDescriptor<ChangementParametre>())) ?? []).compactMap { c in
            c.cle.map { ChangementCopie(date: c.date, cle: $0, ancienne: c.ancienneValeur, nouvelle: c.nouvelleValeur) }
        }
    }

    /// Réglage suivi correspondant à un paramètre historisé — `nil` pour le
    /// facteur de correction et la fenêtre d'effet du sport.
    nonisolated static func reglage(_ cle: CleParametre) -> ReglageSuivi? {
        switch cle.parametre {
        case .ratioUnique:        return .ratio(.unique)
        case .ratioPetitDejeuner: return .ratio(.matin)
        case .ratioDejeuner:      return .ratio(.midi)
        case .ratioGouter:        return .ratio(.gouter)
        case .ratioDiner:         return .ratio(.soir)
        case .ratioSport:         return cle.typeSport.map { .ratioSport($0) }
        default:                  return nil
        }
    }

    /// Valeurs successives : la lente depuis chaque injection, les ratios
    /// depuis l'historique des paramètres (valeur courante si aucun
    /// changement ; inconnue avant un changement antérieur à l'enregistreur).
    nonisolated static func historique(
        lentes: [(heure: Date, dose: Double)],
        changements: [ChangementCopie],
        reglages: ChargeurEpisodesCharge.ReglagesRepas
    ) -> HistoriqueReglages {
        var entrees: [ReglageSuivi: [HistoriqueReglages.Entree]] = [:]
        let triees = lentes.sorted { $0.heure < $1.heure }
        if !triees.isEmpty {
            entrees[.lente] = triees.map { HistoriqueReglages.Entree(date: $0.heure, valeur: $0.dose) }
        }

        var cles = Set(reglages.valeursCourantes.keys)
        changements.forEach { cles.insert($0.cle) }
        for cle in cles {
            guard let reglage = reglage(cle) else { continue }
            let liste = changements.filter { $0.cle == cle }.sorted { $0.date < $1.date }
            let courante = reglages.valeursCourantes[cle]
            var serie: [HistoriqueReglages.Entree] = []
            let initiale = liste.first.map(\.ancienne) ?? courante
            if case .ratio(let moment) = reglage, let inconnue = reglages.inconnueAvant[moment] {
                serie.append(.init(date: .distantPast, valeur: nil))
                serie.append(.init(date: inconnue, valeur: initiale))
            } else {
                serie.append(.init(date: .distantPast, valeur: initiale))
            }
            serie += liste.map { .init(date: $0.date, valeur: $0.nouvelle) }
            if serie.contains(where: { $0.valeur != nil }) { entrees[reglage] = serie }
        }
        return HistoriqueReglages(entrees: entrees)
    }

    // MARK: Repas jugés

    /// Repas depuis `depuis` → points de ratio : le ratio du moment, ou le
    /// ratio sport du type de séance quand il était en vigueur. Règle commune
    /// `CalculEligibiliteRepas` ; un repas qu'elle écarte reste un point
    /// « écarté ». Verdict `bon` → en cible, `moyen` → pic revenu, `mauvais`
    /// → hypo ou pic.
    nonisolated static func pointsRepas(
        _ contexte: ModelContext, depuis: Date, reglages: ChargeurEpisodesCharge.ReglagesRepas,
        historique: HistoriqueReglages
    ) -> [PointReglage] {
        let borneFaits = depuis.addingTimeInterval(-86_400)
        let repas = (try? contexte.fetch(FetchDescriptor<Repas>(predicate: #Predicate { $0.heure >= borneFaits }))) ?? []
        let activites = (try? contexte.fetch(FetchDescriptor<ActiviteSportive>())) ?? []
        let faits = AnalyseRatioService.faitsFenetre(
            repas: repas, contexte: contexte, activites: activites,
            diaHeures: reglages.diaHeures, picMinutes: reglages.picMinutes
        )
        let seancesSport = AnalyseRatioService.seancesRatioSport(activites, ratios: reglages.ratiosSport)
        let fenetreSport = reglages.ratiosSport.fenetreEffetHeures * 3600

        return repas.compactMap { r -> PointReglage? in
            guard r.heure >= depuis, r.totalGlucides > 0 else { return nil }
            let eligibilite = CalculEligibiliteRepas.evaluer(
                AnalyseRatioService.repasAJuger(r), faits: faits,
                seancesRatioSport: seancesSport, fenetreEffetSport: fenetreSport
            )
            let nature: NaturePoint
            if !eligibilite.estEligible || r.totalInsuline - (r.doseCorrection ?? 0) <= 0 {
                nature = .ecarte
            } else {
                switch r.verdictPersiste {
                case .bon?:              nature = .enCible
                case .moyen?:            nature = .pic
                case .mauvais?:          nature = r.raisonMauvaisPersistee == .hypoglycemie ? .hypo : .pic
                case .indetermine?, nil: nature = .ecarte
                }
            }
            let section = r.section(horaires: reglages.horaires)
            switch eligibilite.ratio {
            case .sport(let type):
                let reglage = ReglageSuivi.ratioSport(type)
                let seance = seancesSport
                    .filter { $0.type == type && $0.debut <= r.heure && r.heure.timeIntervalSince($0.fin) <= fenetreSport }
                    .max { $0.fin < $1.fin }
                return PointReglage(
                    date: r.heure, reglage: reglage, valeur: historique.valeur(reglage, a: r.heure), nature: nature,
                    typeSport: type, section: section,
                    minutesSeance: seance.map { Int($0.fin.timeIntervalSince($0.debut) / 60) }
                )
            case .moment:
                let reglage = ReglageSuivi.ratio(ChargeurEpisodesCharge.moment(section: section, modeRatio: reglages.modeRatio))
                return PointReglage(
                    date: r.heure, reglage: reglage, valeur: historique.valeur(reglage, a: r.heure), nature: nature,
                    section: section
                )
            }
        }
    }

    // MARK: Nuits

    /// Nuits B1 → nuits de lente. Nuit en cours et nuit sans lente écartées.
    /// Une hypo que l'insuline rapide n'explique pas prime ; puis les nuits
    /// d'observation d'une nouvelle dose ; sinon le classement B1.
    nonisolated static func nuitsLente(_ nuits: [NightChartData]) -> [NuitLente] {
        nuits.compactMap { nuit in
            guard !nuit.enCours, nuit.basaleDose > 0 else { return nil }
            let nature: NaturePoint
            if nuit.hyposNonExpliquees > 0 {
                nature = .hypo
            } else if nuit.enObservation {
                nature = .observation
            } else {
                switch nuit.categorieVerdict {
                case .stable:                        nature = .enCible
                case .tendanceBasse, .tendanceHaute: nature = .pic
                case nil:                            nature = .ecarte
                }
            }
            let valeurs = nuit.glucoseValues.map(\.value)
            return NuitLente(
                date: nuit.date,
                dose: nuit.basaleDose,
                nature: nature,
                ecart: nuit.startGlucose > 0 && nuit.wakeUpGlucose > 0
                    ? Int((nuit.wakeUpGlucose - nuit.startGlucose).rounded()) : nil,
                plusBas: valeurs.min().map { Int($0.rounded()) },
                hypo: nuit.hypoRetenue
            )
        }
    }

    // MARK: Séances et hypos

    nonisolated static func seances(_ contexte: ModelContext, depuis: Date) -> [SeanceResumee] {
        ((try? contexte.fetch(FetchDescriptor<ActiviteSportive>(predicate: #Predicate { $0.dateDebut >= depuis }))) ?? [])
            .map { SeanceResumee(debut: $0.dateDebut, minutes: $0.dureeMinutes, type: $0.type.rawValue) }
    }

    /// Épisodes sous le seuil d'hypo retenus avec la règle de B1 (au moins
    /// 15 min, ou sous 54 mg/dL), datés de leur point le plus bas.
    nonisolated static func hypos(_ lectures: [(date: Date, valeur: Int)], config: ConfigBasale) -> [HypoDatee] {
        CalculAnalyseBasale.episodesHypoDetail(lectures, seuil: config.seuilHypo)
            .filter { CalculAnalyseBasale.estEpisodeHypo($0, config: config) }
            .map { HypoDatee(date: $0.bas, valeur: $0.valeur) }
    }
}
