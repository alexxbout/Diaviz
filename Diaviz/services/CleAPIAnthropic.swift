//
//  CleAPIAnthropic.swift
//  diaviz
//

import Foundation
import Security

/// Clé d'API Anthropic saisie par l'utilisateur (Réglages → Repas), rangée
/// dans le **Trousseau** de l'iPhone, jamais dans le code, un fichier ou
/// `UserDefaults`. Accessible seulement iPhone déverrouillé, et propre à cet
/// appareil : elle ne part ni dans iCloud ni dans une sauvegarde.
///
/// Sans clé, la recherche des valeurs publiées n'apparaît pas.
nonisolated enum CleAPIAnthropic {

    private static let service = "fr.al3xdre.diaviz.anthropic"
    private static let compte = "cle-api"

    static var estConfiguree: Bool { lire() != nil }

    static func lire() -> String? {
        let requete: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: compte,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var resultat: AnyObject?
        guard SecItemCopyMatching(requete as CFDictionary, &resultat) == errSecSuccess,
              let donnees = resultat as? Data,
              let cle = String(data: donnees, encoding: .utf8), !cle.isEmpty else { return nil }
        return cle
    }

    @discardableResult
    static func enregistrer(_ cle: String) -> Bool {
        let nettoyee = cle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nettoyee.isEmpty else { return false }
        supprimer()
        let ajout: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: compte,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: Data(nettoyee.utf8),
        ]
        return SecItemAdd(ajout as CFDictionary, nil) == errSecSuccess
    }

    static func supprimer() {
        let requete: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: compte,
        ]
        SecItemDelete(requete as CFDictionary)
    }
}
