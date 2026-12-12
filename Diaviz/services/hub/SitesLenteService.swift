//
//  SitesLenteService.swift
//  diaviz
//

import Foundation
import Observation
import SwiftData

/// Cases à éviter et sauts de la rotation des sites de lente.
///
/// Persisté dans le hub (`MarqueSiteInjection`), donc synchronisé par
/// CloudKit. Pattern aligné sur `RepasARevoirMasquesService` : démarré une
/// fois sur le contexte du hub, rechargé après un import CloudKit, une
/// restauration d'archive ou une suppression.
///
/// Expose des valeurs (`evitees`, `sauts`) plutôt que les objets SwiftData :
/// la logique de proposition (`CalculRotationLente`) reste pure.
@Observable
@MainActor
final class SitesLenteService {
    static let shared = SitesLenteService()

    /// Cases actuellement marquées à éviter.
    private(set) var evitees: Set<CaseSite> = []

    /// Tous les sauts enregistrés, du plus ancien au plus récent.
    private(set) var sauts: [SautSiteLente] = []

    private var contexte: ModelContext?

    private init() {}

    /// Branche le service sur le hub et charge l'état. Idempotent.
    func demarrer(contexte: ModelContext) {
        guard self.contexte == nil else { return }
        self.contexte = contexte
        recharger()
    }

    /// Relit le store.
    func recharger() {
        guard let contexte else { return }
        let lignes = (try? contexte.fetch(
            FetchDescriptor<MarqueSiteInjection>(sortBy: [SortDescriptor(\.date)])
        )) ?? []
        evitees = Set(lignes.compactMap { ligne in
            guard ligne.nature == .aEviter, let c = ligne.caseInjection else { return nil }
            return CaseSite(site: ligne.site, caseInjection: c)
        })
        sauts = lignes
            .filter { $0.nature == .saut }
            .map { SautSiteLente(date: $0.date, site: $0.site, caseInjection: $0.caseInjection) }
    }

    // MARK: - Cases à éviter

    func estAEviter(_ caseSite: CaseSite) -> Bool {
        evitees.contains(caseSite)
    }

    func marquerAEviter(_ caseSite: CaseSite, date: Date = Date()) {
        guard !evitees.contains(caseSite) else { return }
        evitees.insert(caseSite)
        guard let contexte else { return }
        contexte.insert(MarqueSiteInjection(
            nature: .aEviter, date: date,
            site: caseSite.site, caseInjection: caseSite.caseInjection
        ))
        try? contexte.save()
    }

    /// Réactive une case. Supprime **objet par objet** (seule forme de
    /// suppression que CloudKit exporte) toutes les marques correspondantes,
    /// doublons de sync compris.
    func reactiver(_ caseSite: CaseSite) {
        evitees.remove(caseSite)
        guard let contexte else { return }
        let lignes = (try? contexte.fetch(FetchDescriptor<MarqueSiteInjection>())) ?? []
        for ligne in lignes where ligne.nature == .aEviter
            && ligne.site == caseSite.site
            && ligne.caseInjection == caseSite.caseInjection {
            contexte.delete(ligne)
        }
        try? contexte.save()
    }

    func basculerAEviter(_ caseSite: CaseSite) {
        if estAEviter(caseSite) { reactiver(caseSite) } else { marquerAEviter(caseSite) }
    }

    // MARK: - Sauts

    func enregistrerSaut(site: SiteLente, caseInjection: CaseInjection?, motif: MotifSautSite?, date: Date = Date()) {
        sauts.append(SautSiteLente(date: date, site: site, caseInjection: caseInjection))
        guard let contexte else { return }
        contexte.insert(MarqueSiteInjection(
            nature: .saut, date: date, site: site,
            caseInjection: caseInjection, motifSaut: motif
        ))
        try? contexte.save()
    }
}
