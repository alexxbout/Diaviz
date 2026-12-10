//
//  RechercheFiches.swift
//  diaviz
//

import Foundation

/// Ce dont la recherche unifiée de la saisie a besoin d'une fiche repas —
/// protocole pour tester le tri sans conteneur SwiftData.
nonisolated protocol FicheRecherchable {
    var id: UUID { get }
    var titre: String { get }
    var enseigne: String? { get }
}

extension FicheRepas: FicheRecherchable {}

/// Recherche des fiches repas dans la barre unique de la saisie d'un repas
/// (plus d'onglet « Mes fiches ») : filtrage local, sans réseau.
nonisolated enum RechercheFiches {

    /// Nombre de fiches montrées en tête quand la barre est vide.
    static let limiteAccueil = 3

    /// Nombre de prises de chaque fiche, compté sur les repas du hub.
    static func prisesParFiche(_ idsFiche: [UUID?]) -> [UUID: Int] {
        var compte: [UUID: Int] = [:]
        for id in idsFiche {
            if let id { compte[id, default: 0] += 1 }
        }
        return compte
    }

    /// Fiches dont le titre ou l'enseigne contient le terme (insensible à la
    /// casse et aux accents). Ordre : titre qui commence par le terme, puis
    /// fiches les plus reprises, puis ordre alphabétique. Terme vide → aucune.
    static func filtrer<F: FicheRecherchable>(_ fiches: [F], terme: String, prises: [UUID: Int]) -> [F] {
        let t = terme.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return [] }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let correspondantes = fiches.filter {
            $0.titre.localizedStandardContains(t)
                || ($0.enseigne?.localizedStandardContains(t) ?? false)
        }
        return correspondantes.sorted { a, b in
            let pa = a.titre.range(of: t, options: options.union(.anchored)) != nil
            let pb = b.titre.range(of: t, options: options.union(.anchored)) != nil
            if pa != pb { return pa }
            return plusRepriseAvant(a, b, prises: prises)
        }
    }

    /// Fiches les plus reprises, pour la barre vide.
    static func plusReprises<F: FicheRecherchable>(_ fiches: [F], prises: [UUID: Int], limite: Int = limiteAccueil) -> [F] {
        Array(fiches.sorted { plusRepriseAvant($0, $1, prises: prises) }.prefix(limite))
    }

    private static func plusRepriseAvant<F: FicheRecherchable>(_ a: F, _ b: F, prises: [UUID: Int]) -> Bool {
        let na = prises[a.id] ?? 0, nb = prises[b.id] ?? 0
        if na != nb { return na > nb }
        return a.titre.localizedStandardCompare(b.titre) == .orderedAscending
    }
}
