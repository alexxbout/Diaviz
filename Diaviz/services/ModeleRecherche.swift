//
//  ModeleRecherche.swift
//  diaviz
//

import Foundation

/// Modèle Claude utilisé pour chercher les valeurs publiées d'une fiche.
/// Choisi dans Profil → Repas ; Haiku 5.5 par défaut (le moins cher : la
/// tâche est de la recherche et de la recopie, et le contrôle des sources est
/// fait par le code, quel que soit le modèle).
///
/// Le choix est rangé dans `UserDefaults` : il accompagne la clé d'API, qui
/// est elle-même propre à cet iPhone (Trousseau, jamais synchronisée).
nonisolated enum ModeleRecherche: String, CaseIterable, Identifiable, Sendable {
    case haiku = "claude-haiku-5-5"
    case sonnet = "claude-sonnet-5-5"
    case opus = "claude-opus-5-5"

    var id: String { rawValue }

    static let cleReglage = "modeleValeursPubliees"
    static let parDefaut: ModeleRecherche = .haiku

    static var courant: ModeleRecherche {
        UserDefaults.standard.string(forKey: cleReglage).flatMap(ModeleRecherche.init(rawValue:)) ?? parDefaut
    }

    var libelle: String {
        switch self {
        case .haiku: "Haiku 5.5"
        case .sonnet: "Sonnet 5.5"
        case .opus: "Opus 5.5"
        }
    }

    var description: String {
        switch self {
        case .haiku: "Le plus rapide et le moins cher"
        case .sonnet: "Plus fiable, environ 20 fois plus cher que Haiku"
        case .opus: "Le plus capable, environ 40 fois plus cher que Haiku"
        }
    }

    /// Repli côté serveur si le modèle décline : pas pour Haiku 5.5, qui
    /// n'en a pas (le paramètre est alors à ne pas envoyer).
    var accepteRepliServeur: Bool { self != .haiku }

    /// Tarif en dollars par million de tokens (entrée, sortie), selon la
    /// taille de l'entrée de la requête (Haiku : plus cher au-delà de 100 k).
    func tarif(entreeRequete: Int) -> (entree: Double, sortie: Double) {
        switch self {
        case .haiku: entreeRequete > 100_000 ? (0.50, 2.50) : (0.10, 0.50)
        case .sonnet: (2, 10)
        case .opus: (4, 20)
        }
    }

    /// Lecture en cache, en dollars par million de tokens.
    func tarifCache(entreeRequete: Int) -> Double {
        switch self {
        case .haiku: tarif(entreeRequete: entreeRequete).entree * 0.1
        case .sonnet: 0.10
        case .opus: 0.20
        }
    }
}

/// Coût réel d'une recherche, d'après le `usage` renvoyé par l'API.
/// Affiché en build Debug seulement.
nonisolated struct CoutRecherche: Sendable, Equatable {
    let modele: ModeleRecherche
    var tokensEntree = 0
    var tokensSortie = 0
    var recherchesWeb = 0
    var dollars: Double = 0

    /// Recherche web : 10 $ les 1 000.
    static let prixRechercheWeb = 0.01

    init(modele: ModeleRecherche) { self.modele = modele }

    /// Ajoute une réponse de l'API (un appel, reprises comprises).
    mutating func ajouter(usage: [String: Any]) {
        func entier(_ cle: String) -> Int { (usage[cle] as? NSNumber)?.intValue ?? 0 }
        let entree = entier("input_tokens")
        let creationCache = entier("cache_creation_input_tokens")
        let lectureCache = entier("cache_read_input_tokens")
        let sortie = entier("output_tokens")
        let recherches = ((usage["server_tool_use"] as? [String: Any])?["web_search_requests"] as? NSNumber)?.intValue ?? 0

        let entreeRequete = entree + creationCache + lectureCache
        let tarif = modele.tarif(entreeRequete: entreeRequete)
        dollars += Double(entree) * tarif.entree / 1_000_000
            // Écriture en cache (5 min) : 1,25 × le prix d'entrée.
            + Double(creationCache) * tarif.entree * 1.25 / 1_000_000
            + Double(lectureCache) * modele.tarifCache(entreeRequete: entreeRequete) / 1_000_000
            + Double(sortie) * tarif.sortie / 1_000_000
            + Double(recherches) * Self.prixRechercheWeb
        tokensEntree += entreeRequete
        tokensSortie += sortie
        recherchesWeb += recherches
    }

    var libelle: String {
        let montant = dollars.formatted(.number.precision(.fractionLength(dollars < 0.1 ? 4 : 3)))
        return "\(modele.libelle) · \(montant) $ · \(tokensEntree) tokens en entrée, \(tokensSortie) en sortie · \(recherchesWeb) recherche\(recherchesWeb > 1 ? "s" : "")"
    }
}
