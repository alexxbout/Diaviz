//
//  CalculSitesRapide.swift
//  diaviz
//
//  Répartition des injections rapides sur les cases du ventre.
//

import Foundation

/// Une injection rapide réduite à ce qui compte pour la répartition.
nonisolated struct UsageSiteRapide: Equatable, Sendable {
    var date: Date
    var zone: ZoneInjection
    var cote: CoteInjection
    var caseInjection: CaseInjection?
}

/// Logique pure des sites de la rapide (`CalculSitesRapideTests`).
///
/// À 4 ou 5 rapides par jour, chaque case du ventre revient tous les un à
/// deux jours : l'ancienneté de la dernière injection (utilisée pour la
/// lente) serait toujours « récente » et ne dirait rien. La mesure retenue
/// est le **nombre d'injections par case sur 7 jours glissants**, qui fait
/// ressortir le déséquilibre entre cases.
///
/// Rien n'est imposé : la case la moins chargée est pré-sélectionnée, un tap
/// ailleurs suffit.
nonisolated enum CalculSitesRapide {

    /// Fenêtre du comptage.
    static let fenetreJours: Double = 7

    /// Ordre d'affichage et de départage des cases du ventre : gauche puis
    /// droite, du nombril vers le flanc.
    static let casesVentre: [CaseSite] = [SiteLente.ventreGauche, .ventreDroite].flatMap { site in
        site.cases.map { CaseSite(site: site, caseInjection: $0) }
    }

    /// Rapides (repas et corrections) de l'historique.
    static func usages(depuis injections: [Injection]) -> [UsageSiteRapide] {
        injections
            .filter { $0.type != .lente }
            .map {
                UsageSiteRapide(
                    date: $0.heure, zone: $0.zoneInjection,
                    cote: $0.coteInjection, caseInjection: $0.caseInjection
                )
            }
    }

    /// Nombre d'injections par case du ventre sur les 7 derniers jours
    /// (toutes les cases présentes, à 0 si aucune injection).
    static func comptes(usages: [UsageSiteRapide], maintenant: Date) -> [CaseSite: Int] {
        let debut = maintenant.addingTimeInterval(-fenetreJours * 86_400)
        var resultat = Dictionary(uniqueKeysWithValues: casesVentre.map { ($0, 0) })
        for usage in usages where usage.date >= debut && usage.date <= maintenant {
            guard let c = usage.caseInjection,
                  let site = SiteLente(zone: usage.zone, cote: usage.cote),
                  site.zone == .ventre else { continue }
            resultat[CaseSite(site: site, caseInjection: c), default: 0] += 1
        }
        return resultat
    }

    /// Case du ventre la moins chargée sur 7 jours, hors cases à éviter.
    /// Départage : la moins récemment utilisée, puis l'ordre d'affichage.
    /// `nil` si toutes les cases sont à éviter.
    static func proposer(
        usages: [UsageSiteRapide],
        evitees: Set<CaseSite>,
        maintenant: Date
    ) -> CaseSite? {
        let comptes = comptes(usages: usages, maintenant: maintenant)
        let candidates = casesVentre.enumerated().filter { !evitees.contains($0.element) }
        return candidates.min { a, b in
            let ca = comptes[a.element] ?? 0
            let cb = comptes[b.element] ?? 0
            if ca != cb { return ca < cb }
            let da = derniereUtilisation(a.element, usages: usages)
            let db = derniereUtilisation(b.element, usages: usages)
            switch (da, db) {
            case (nil, nil): return a.offset < b.offset
            case (nil, _): return true
            case (_, nil): return false
            case let (x?, y?): return x == y ? a.offset < b.offset : x < y
            }
        }?.element
    }

    /// Site pré-rempli à l'ouverture d'une saisie rapide : la case proposée,
    /// ou à défaut le ventre gauche sans case.
    static func sitePropose(usages: [UsageSiteRapide], evitees: Set<CaseSite>, maintenant: Date) -> SiteInjection {
        guard let c = proposer(usages: usages, evitees: evitees, maintenant: maintenant) else {
            return .parDefaut
        }
        return SiteInjection(zone: c.site.zone, cote: c.site.cote, caseInjection: c.caseInjection)
    }

    /// Case nettement plus chargée que les autres : au moins 4 injections et
    /// au moins le double de la moyenne des autres cases utilisables. Sert
    /// d'alerte douce, jamais bloquante.
    static func caseSurchargee(comptes: [CaseSite: Int], evitees: Set<CaseSite>) -> (CaseSite, Int)? {
        let utilisables = casesVentre.filter { !evitees.contains($0) }
        guard utilisables.count >= 2 else { return nil }
        let pire = utilisables.max { (comptes[$0] ?? 0) < (comptes[$1] ?? 0) }!
        let n = comptes[pire] ?? 0
        let autres = utilisables.filter { $0 != pire }
        let moyenne = Double(autres.reduce(0) { $0 + (comptes[$1] ?? 0) }) / Double(autres.count)
        guard n >= 4, Double(n) >= 2 * moyenne else { return nil }
        return (pire, n)
    }

    private static func derniereUtilisation(_ caseSite: CaseSite, usages: [UsageSiteRapide]) -> Date? {
        usages
            .filter {
                $0.caseInjection == caseSite.caseInjection
                    && $0.zone == caseSite.site.zone && $0.cote == caseSite.site.cote
            }
            .map(\.date).max()
    }
}
