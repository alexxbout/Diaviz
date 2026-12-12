//
//  CalculRotationLente.swift
//  diaviz
//
//  Proposition du prochain site (et de la case) pour l'insuline lente.
//

import Foundation

/// Une injection de lente réduite à ce qui compte pour la rotation.
nonisolated struct UsageSiteLente: Equatable, Sendable {
    var date: Date
    var site: SiteLente
    /// `nil` pour les injections antérieures aux cases repères : elles
    /// comptent pour la rotation des sites, pas pour celle des cases.
    var caseInjection: CaseInjection?
}

/// Un saut de site enregistré à la saisie.
nonisolated struct SautSiteLente: Equatable, Sendable {
    var date: Date
    var site: SiteLente
    var caseInjection: CaseInjection?
}

/// Site + case proposés (ou choisis).
nonisolated struct PropositionSiteLente: Equatable, Sendable {
    var site: SiteLente
    /// `nil` si toutes les cases du site sont marquées à éviter.
    var caseInjection: CaseInjection?
}

/// État d'une case pour l'affichage de la grille.
nonisolated struct EtatCaseLente: Equatable, Sendable {
    var caseInjection: CaseInjection
    var derniereUtilisation: Date?
    var aEviter: Bool
    /// Passée récemment : pas reproposée avant le prochain passage sur le site.
    var enPause: Bool
}

/// Logique pure de rotation des sites de lente. Aucune dépendance au store :
/// testable en isolation (`CalculRotationLenteTests`).
///
/// **Règles**
/// - **Site** : le moins récemment utilisé des 4. Un saut compte comme un
///   tour consommé, pour que le site passé revienne au cycle suivant au
///   lieu d'être reproposé dès le lendemain. Un site dont toutes les cases
///   sont à éviter est écarté (sauf s'ils le sont tous).
/// - **Case** : la moins récemment utilisée du site, hors cases à éviter et
///   hors cases en pause. Une case est en pause si elle a été passée et que
///   le site n'a pas été utilisé depuis : elle reviendra au passage suivant.
/// - Départage à égalité : ordre de déclaration (`SiteLente.rotationLente`,
///   `SiteLente.cases`).
nonisolated enum CalculRotationLente {

    /// Extrait les usages de rotation depuis l'historique d'injections.
    /// Ne retient que les lentes posées sur un des 4 sites de la rotation.
    static func usages(depuis injections: [Injection]) -> [UsageSiteLente] {
        injections.compactMap { injection in
            guard injection.type == .lente,
                  let site = SiteLente.lente(zone: injection.zoneInjection, cote: injection.coteInjection)
            else { return nil }
            return UsageSiteLente(date: injection.heure, site: site, caseInjection: injection.caseInjection)
        }
    }

    // MARK: - Sites

    /// Sites triés du plus prioritaire au moins prioritaire.
    static func ordreSites(
        usages: [UsageSiteLente],
        sauts: [SautSiteLente],
        evitees: Set<CaseSite>
    ) -> [SiteLente] {
        let candidats = SiteLente.rotationLente.filter { site in
            site.cases.contains { !evitees.contains(CaseSite(site: site, caseInjection: $0)) }
        }
        let base = candidats.isEmpty ? SiteLente.rotationLente : candidats
        return base.enumerated().sorted { a, b in
            let da = dernierTour(a.element, usages: usages, sauts: sauts)
            let db = dernierTour(b.element, usages: usages, sauts: sauts)
            switch (da, db) {
            case (nil, nil): return a.offset < b.offset
            case (nil, _): return true
            case (_, nil): return false
            case let (x?, y?): return x == y ? a.offset < b.offset : x < y
            }
        }.map(\.element)
    }

    /// Dernier « tour » du site : injection ou saut, le plus récent des deux.
    private static func dernierTour(_ site: SiteLente, usages: [UsageSiteLente], sauts: [SautSiteLente]) -> Date? {
        let u = usages.filter { $0.site == site }.map(\.date)
        let s = sauts.filter { $0.site == site }.map(\.date)
        return (u + s).max()
    }

    // MARK: - Cases

    /// État de chaque case d'un site, dans l'ordre de `site.cases`.
    static func etatsCases(
        site: SiteLente,
        usages: [UsageSiteLente],
        sauts: [SautSiteLente],
        evitees: Set<CaseSite>
    ) -> [EtatCaseLente] {
        let dernierUsageSite = usages.filter { $0.site == site }.map(\.date).max()
        return site.cases.map { c in
            let derniere = usages
                .filter { $0.site == site && $0.caseInjection == c }
                .map(\.date).max()
            let dernierSaut = sauts
                .filter { $0.site == site && $0.caseInjection == c }
                .map(\.date).max()
            let enPause: Bool
            if let dernierSaut {
                enPause = dernierUsageSite.map { $0 < dernierSaut } ?? true
            } else {
                enPause = false
            }
            return EtatCaseLente(
                caseInjection: c,
                derniereUtilisation: derniere,
                aEviter: evitees.contains(CaseSite(site: site, caseInjection: c)),
                enPause: enPause
            )
        }
    }

    /// Meilleure case parmi des états : hors « à éviter », la moins
    /// récemment utilisée. Les cases en pause ne sont retenues qu'en dernier
    /// recours (toutes les autres sont à éviter).
    static func meilleureCase(_ etats: [EtatCaseLente]) -> CaseInjection? {
        let utilisables = etats.filter { !$0.aEviter }
        let horsPause = utilisables.filter { !$0.enPause }
        let pool = horsPause.isEmpty ? utilisables : horsPause
        return pool.enumerated().min { a, b in
            switch (a.element.derniereUtilisation, b.element.derniereUtilisation) {
            case (nil, nil): return a.offset < b.offset
            case (nil, _): return true
            case (_, nil): return false
            case let (x?, y?): return x == y ? a.offset < b.offset : x < y
            }
        }?.element.caseInjection
    }

    // MARK: - Propositions

    /// Site et case proposés pour la prochaine lente.
    static func proposer(
        usages: [UsageSiteLente],
        sauts: [SautSiteLente],
        evitees: Set<CaseSite>
    ) -> PropositionSiteLente {
        let site = ordreSites(usages: usages, sauts: sauts, evitees: evitees).first ?? .cuisseDroite
        return proposition(pour: site, usages: usages, sauts: sauts, evitees: evitees)
    }

    /// Meilleure case d'un site imposé.
    static func proposition(
        pour site: SiteLente,
        usages: [UsageSiteLente],
        sauts: [SautSiteLente],
        evitees: Set<CaseSite>
    ) -> PropositionSiteLente {
        let etats = etatsCases(site: site, usages: usages, sauts: sauts, evitees: evitees)
        return PropositionSiteLente(site: site, caseInjection: meilleureCase(etats))
    }

    /// Sites de secours quand l'utilisateur passe `site` : les autres sites,
    /// par ordre de priorité, chacun avec sa meilleure case.
    static func secours(
        enPassant site: SiteLente,
        usages: [UsageSiteLente],
        sauts: [SautSiteLente],
        evitees: Set<CaseSite>,
        limite: Int = 2
    ) -> [PropositionSiteLente] {
        ordreSites(usages: usages, sauts: sauts, evitees: evitees)
            .filter { $0 != site }
            .prefix(limite)
            .map { proposition(pour: $0, usages: usages, sauts: sauts, evitees: evitees) }
    }

    // MARK: - Affichage

    /// Jours calendaires écoulés entre `date` et `maintenant`.
    static func joursDepuis(_ date: Date, maintenant: Date, calendrier: Calendar = .current) -> Int {
        let debut = calendrier.startOfDay(for: date)
        let fin = calendrier.startOfDay(for: maintenant)
        return max(0, calendrier.dateComponents([.day], from: debut, to: fin).day ?? 0)
    }
}
