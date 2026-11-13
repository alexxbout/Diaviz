//
//  CalculSuiviReglages.swift
//  diaviz
//

import Foundation

// MARK: - Faits jugés

/// Ce qu'une nuit ou un repas a donné — un point de « Au jour le jour ».
nonisolated enum NaturePoint: Sendable, Equatable {
    case enCible
    /// Pic hors cible (repas) ou dérive de la nuit, sans hypo.
    case pic
    case hypo
    /// Nuit d'observation après un changement de dose de lente.
    case observation
    /// Non évaluable : repas écarté par la règle commune, nuit exclue par B1.
    case ecarte
}

/// Un repas jugé pour un ratio (ratio d'un moment ou ratio sport).
nonisolated struct PointReglage: Sendable, Equatable, Identifiable {
    let date: Date
    let reglage: ReglageSuivi
    /// Valeur du ratio en vigueur, `nil` si inconnue.
    let valeur: Double?
    let nature: NaturePoint
    /// Repas pris après une séance de ce type de sport (ratio sport).
    var typeSport: String? = nil
    var section: SectionRepas? = nil
    /// Durée de la séance qui précède (ratio sport).
    var minutesSeance: Int? = nil

    var id: String { "\(date.timeIntervalSince1970)|\(reglage)" }
}

/// Une nuit B1 vue pour la lente.
nonisolated struct NuitLente: Sendable, Equatable, Identifiable {
    /// Date de la soirée.
    let date: Date
    let dose: Double
    let nature: NaturePoint
    /// Glycémie au réveil − glycémie au coucher (mg/dL).
    let ecart: Int?
    let plusBas: Int?
    let hypo: HypoRetenue?

    var id: Date { date }
}

/// Une ligne de « Au jour le jour ».
nonisolated struct LigneSuivi: Sendable, Equatable, Identifiable {
    let reglage: ReglageSuivi
    let valeur: Double?
    /// Les derniers points de la fenêtre (au plus `pointsAffiches`).
    let points: [NaturePoint]
    /// Résumé factuel de toute la fenêtre.
    let resume: String?

    var id: Int { reglage.hashValue }
}

/// Usage d'une dose de lente sur une suite de nuits.
nonisolated struct UsageDose: Sendable, Equatable, Identifiable {
    let dose: Double
    let premiereNuit: Date
    let derniereNuit: Date
    let nuits: Int
    let hypos: Int
    /// Écart moyen coucher → réveil, sur les nuits où il est connu.
    let ecartMoyen: Int?

    var id: Date { premiereNuit }
}

/// Usage d'une valeur de ratio sport.
nonisolated struct UsageRatio: Sendable, Equatable, Identifiable {
    let valeur: Double?
    let premier: Date
    let dernier: Date
    let repas: Int
    let hypos: Int
    let pics: Int

    var id: Date { premier }
}

/// Un ratio sport (un type de séance) dans « Analyse des ratios ».
nonisolated struct SuiviRatioSport: Sendable, Equatable, Identifiable {
    let type: String
    let valeur: Double?
    /// Repas jugés à la valeur actuelle, plus récent d'abord.
    let repas: [PointReglage]
    let usages: [UsageRatio]
    /// Repas jugés (hors écartés) à la valeur actuelle.
    var juges: Int { repas.filter { $0.nature != .ecarte }.count }

    var id: String { type }
}

// MARK: - Calculateur

/// Mise en forme descriptive des nuits et des repas jugés : points par
/// réglage depuis une date, usages de dose, ratios sport. Aucun verdict sur
/// un réglage — seulement ce qui s'est passé.
nonisolated enum CalculSuiviReglages {

    static let pointsAffiches = 7
    /// Repas jugés requis avant que la page des ratios dise quoi que ce soit
    /// d'un ratio sport (même minimum que l'état C1 du ratio sport).
    static let repasMinimumSport = RegleEtatReglage.ratioSport.minimum
    static let repasAffichesSport = 6

    static func lignes(
        reglages: [ReglageSuivi],
        valeurs: [ReglageSuivi: Double],
        nuits: [NuitLente],
        points: [PointReglage],
        depuis: Date
    ) -> [LigneSuivi] {
        reglages.map { reglage in
            let valeur = valeurs[reglage]
            switch reglage {
            case .lente:
                let fenetre = nuits.filter { $0.date >= depuis }.sorted { $0.date < $1.date }
                return LigneSuivi(
                    reglage: reglage, valeur: valeur,
                    points: fenetre.suffix(pointsAffiches).map(\.nature),
                    resume: resumeNuits(fenetre, doseActuelle: valeur)
                )
            case .ratio, .ratioSport:
                let fenetre = points.filter { $0.reglage == reglage && $0.date >= depuis }.sorted { $0.date < $1.date }
                return LigneSuivi(
                    reglage: reglage, valeur: valeur,
                    points: fenetre.suffix(pointsAffiches).map(\.nature),
                    resume: resumeRepas(fenetre.map(\.nature))
                )
            }
        }
    }

    static func resumeNuits(_ nuits: [NuitLente], doseActuelle: Double?) -> String? {
        guard !nuits.isEmpty else { return nil }
        if let doseActuelle, nuits.contains(where: { $0.dose != doseActuelle }) {
            let aLaDose = nuits.filter { $0.dose == doseActuelle }
            guard !aLaDose.isEmpty else { return "1re nuit à \(Format.dose(doseActuelle)) à venir" }
            let hypos = aLaDose.filter { $0.nature == .hypo }.count
            let n = aLaDose.count
            let debut = n == 1 ? "1re nuit à \(Format.dose(doseActuelle))" : "\(n) nuits à \(Format.dose(doseActuelle))"
            return debut + (hypos == 0 ? " sans hypo" : ", \(Format.compte(hypos, "hypo"))")
        }
        let hypos = nuits.filter { $0.nature == .hypo }.count
        return Format.compte(nuits.count, "nuit") + (hypos == 0 ? " sans hypo" : ", \(Format.compte(hypos, "hypo"))")
    }

    static func resumeRepas(_ natures: [NaturePoint]) -> String? {
        guard !natures.isEmpty else { return nil }
        let ecartes = natures.filter { $0 == .ecarte }.count
        let juges = natures.count - ecartes
        let hypos = natures.filter { $0 == .hypo }.count
        let pics = natures.filter { $0 == .pic }.count
        guard juges > 0 else { return Format.compte(ecartes, "repas écarté", pluriel: "repas écartés") }
        var texte: String
        if hypos == 0 && pics == 0 {
            texte = Format.compte(juges, "repas") + " en cible"
        } else {
            let details = [hypos > 0 ? Format.compte(hypos, "hypo") : nil, pics > 0 ? Format.compte(pics, "pic") : nil]
                .compactMap { $0 }.joined(separator: ", ")
            texte = Format.compte(juges, "repas") + " : " + details
        }
        if ecartes > 0 { texte += ", " + Format.compte(ecartes, "écarté") }
        return texte
    }

    /// Doses de lente utilisées sur `[debut, fin[`, une ligne par suite de
    /// nuits à la même dose.
    static func usagesDoses(_ nuits: [NuitLente], de debut: Date, a fin: Date) -> [UsageDose] {
        let dedans = nuits.filter { $0.date >= debut && $0.date < fin }.sorted { $0.date < $1.date }
        var groupes: [[NuitLente]] = []
        for nuit in dedans {
            if let dernier = groupes.last?.last, dernier.dose == nuit.dose {
                groupes[groupes.count - 1].append(nuit)
            } else {
                groupes.append([nuit])
            }
        }
        return groupes.compactMap { g in
            guard let premiere = g.first, let derniere = g.last else { return nil }
            let ecarts = g.compactMap(\.ecart)
            return UsageDose(
                dose: premiere.dose,
                premiereNuit: premiere.date,
                derniereNuit: derniere.date,
                nuits: g.count,
                hypos: g.filter { $0.nature == .hypo }.count,
                ecartMoyen: ecarts.isEmpty ? nil : Int((Double(ecarts.reduce(0, +)) / Double(ecarts.count)).rounded())
            )
        }
    }

    /// Ratios sport, un par type ayant un ratio réglé ou des repas jugés.
    static func ratiosSport(points: [PointReglage], valeurs: [ReglageSuivi: Double]) -> [SuiviRatioSport] {
        var types = Set<String>()
        for (r, _) in valeurs { if case .ratioSport(let t) = r { types.insert(t) } }
        for p in points { if case .ratioSport(let t) = p.reglage { types.insert(t) } }
        return types.sorted().map { type in
            let reglage = ReglageSuivi.ratioSport(type)
            let valeur = valeurs[reglage]
            let tous = points.filter { $0.reglage == reglage }.sorted { $0.date < $1.date }
            var groupes: [[PointReglage]] = []
            for p in tous {
                if let dernier = groupes.last?.last, dernier.valeur == p.valeur {
                    groupes[groupes.count - 1].append(p)
                } else {
                    groupes.append([p])
                }
            }
            let usages = groupes.compactMap { g -> UsageRatio? in
                let juges = g.filter { $0.nature != .ecarte }
                guard let premier = g.first, let dernier = g.last, !juges.isEmpty else { return nil }
                return UsageRatio(
                    valeur: premier.valeur, premier: premier.date, dernier: dernier.date,
                    repas: juges.count,
                    hypos: juges.filter { $0.nature == .hypo }.count,
                    pics: juges.filter { $0.nature == .pic }.count
                )
            }
            let actuels = (groupes.last?.first?.valeur == valeur ? groupes.last ?? [] : [])
                .filter { $0.nature != .ecarte }
            return SuiviRatioSport(
                type: type,
                valeur: valeur,
                repas: Array(actuels.reversed()),
                usages: Array(usages.reversed())
            )
        }
    }

    // MARK: Formats partagés

    enum Format {
        static func dose(_ v: Double) -> String {
            v.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR"))) + " U"
        }

        static func compte(_ n: Int, _ mot: String, pluriel: String? = nil) -> String {
            "\(n) " + (n > 1 ? (pluriel ?? (mot.hasSuffix("s") ? mot : mot + "s")) : mot)
        }
    }
}
