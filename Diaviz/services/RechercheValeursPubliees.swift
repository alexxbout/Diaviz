//
//  RechercheValeursPubliees.swift
//  diaviz
//

import Foundation
import OSLog

/// Recherche, pour une fiche repas, des **glucides publiés par l'enseigne**,
/// via l'API Claude (recherche et lecture web côté serveur Anthropic).
///
/// Optionnelle : n'apparaît que si une clé d'API est configurée
/// (`CleAPIAnthropic`). N'envoie que le titre de la fiche, l'enseigne et le
/// pays. Aucune glycémie, aucune dose, aucune photo ne quitte l'iPhone.
///
/// Toute valeur dont la source n'a pas été réellement consultée pendant la
/// recherche est écartée par `ValidationValeursPubliees`, dans le code.
nonisolated enum RechercheValeursPubliees {

    enum Erreur: LocalizedError, Equatable {
        case cleAbsente
        case cleRefusee
        case limiteAtteinte
        case serviceIndisponible
        case refus
        case reponseIllisible
        case reseau(String)
        case http(Int, String)

        var errorDescription: String? {
            switch self {
            case .cleAbsente: "Aucune clé d'API n'est configurée (Profil → Repas)."
            case .cleRefusee: "La clé d'API a été refusée. Vérifiez-la dans Profil → Repas."
            case .limiteAtteinte: "Trop de requêtes pour le moment. Réessayez dans quelques minutes."
            case .serviceIndisponible: "Le service est momentanément surchargé. Réessayez plus tard."
            case .refus: "La recherche n'a pas abouti pour ce repas."
            case .reponseIllisible: "La réponse reçue n'a pas pu être lue. Aucune valeur n'est proposée."
            case .reseau(let detail): "La recherche a échoué (réseau) : \(detail)"
            case .http(let code, let detail): "La recherche a échoué (erreur \(code)). \(detail)"
            }
        }
    }

    struct Resultat: Sendable, Equatable {
        let valeurs: ResultatValeursPubliees
        let dateConsultation: Date
        /// Pages réellement consultées (forme normalisée) : sert aussi au
        /// filtrage des photos du produit.
        var urlsConsultees: Set<String> = []
        /// Coût réel, d'après l'`usage` des réponses.
        var cout: CoutRecherche?
    }

    // MARK: - Paramètres de l'API

    private static let urlAPI = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let versionAPI = "2026-10-21"
    /// Reprises après `pause_turn` (boucle serveur interrompue) au plus.
    private static let reprisesMax = 4

    private static let consignes = """
    Tu cherches les valeurs nutritionnelles officiellement publiées par une enseigne de restauration, \
    pour une personne qui compte ses glucides.

    Règles strictes :
    - Décompose le repas en ses éléments (par exemple : burger, frites, boisson, sauce).
    - Pour chaque élément, ne retiens QUE les glucides publiés par l'enseigne elle-même \
    (site officiel, fiche ou PDF nutritionnel officiel), pour le pays indiqué.
    - Donne séparément, quand la source les publie : "glucides_100g" (glucides pour 100 g) et \
    "glucides_portion" (glucides pour une portion, le produit tel que servi), avec "portion_libelle" \
    (ex. « 1 sandwich », « moyenne ») et "portion_g" (poids de la portion en grammes) si la source le donne. \
    Mets null pour toute valeur que la source ne publie pas.
    - Ne calcule jamais une valeur à partir de l'autre. Seule exception : si la source publie les glucides \
    pour 100 g ET le poids exact de la portion, mais pas les glucides par portion, mets "glucides_portion" à null \
    et "portion_calculee" à true ; le calcul sera fait ensuite.
    - Chaque valeur retenue doit venir d'une page que tu as réellement consultée avec tes outils ; \
    donne son URL exacte et, dans "extraits", un ou plusieurs extraits courts cités mot pour mot : \
    chaque nombre donné (glucides_100g, glucides_portion, portion_g) doit apparaître dans l'un d'eux.
    - Privilégie l'ouverture du PDF ou de la page nutrition officielle de l'enseigne \
    (fiche produit, page nutrition ou allergènes) plutôt que des recherches supplémentaires.
    - Si tu ne trouves pas de valeur publiée pour un élément, mets-le dans "introuvables" : \
    "nom" est le nom court de l'élément (quelques mots), "raison" une raison de 80 caractères au plus. \
    N'estime jamais, ne déduis jamais, n'utilise jamais une base générique ou une recette type.
    - Si une page officielle que tu as consultée montre une photo du produit, donne l'URL https \
    directe et complète de l'image dans "images" (4 au plus par élément, vide sinon), \
    telle qu'elle apparaît dans la page, même si elle est hébergée sur un autre domaine. N'invente jamais une URL d'image.
    - Ne donne aucun conseil, aucune dose, aucun commentaire.

    Réponds uniquement par un objet JSON, sans texte autour :
    {"items":[{"nom":"…","glucides_100g":null,"glucides_portion":0,"portion_libelle":"…","portion_g":null,"portion_calculee":false,"source_url":"https://…","extraits":["…"],"images":["https://…"]}],"introuvables":[{"nom":"…","raison":"…"}]}
    """

    // MARK: - Recherche

    static func rechercher(
        titre: String, enseigne: String?, modele: ModeleRecherche = .courant, session: URLSession = .shared
    ) async throws -> Resultat {
        guard let cle = CleAPIAnthropic.lire() else { throw Erreur.cleAbsente }

        var demande = "Repas : « \(titre.trimmingCharacters(in: .whitespacesAndNewlines)) »"
        if let enseigne = enseigne?.trimmingCharacters(in: .whitespacesAndNewlines), !enseigne.isEmpty {
            demande += "\nEnseigne : « \(enseigne) »"
        }
        demande += "\nPays : France"

        let messageUtilisateur: [String: Any] = ["role": "user", "content": demande]
        var contenuAssistant: [Any] = []
        var tousLesBlocs: [Any] = []
        var dernierTexte = ""
        var cout = CoutRecherche(modele: modele)
        var outilsDeBase = false

        for _ in 0...reprisesMax {
            var messages: [Any] = [messageUtilisateur]
            if !contenuAssistant.isEmpty {
                // Reprise après `pause_turn` : le tour en cours est renvoyé
                // tel quel, le serveur reprend là où il s'était arrêté.
                messages.append(["role": "assistant", "content": contenuAssistant])
            }
            let reponse: [String: Any]
            do {
                reponse = try await envoyer(
                    messages: messages, cle: cle, modele: modele, outilsDeBase: outilsDeBase, session: session
                )
            } catch Erreur.http(400, let detail) where !outilsDeBase && contenuAssistant.isEmpty
                        && detail.lowercased().contains("web_") {
                // Version d'outil refusée pour ce modèle : une seule nouvelle
                // tentative avec les versions de base.
                outilsDeBase = true
                reponse = try await envoyer(
                    messages: messages, cle: cle, modele: modele, outilsDeBase: true, session: session
                )
            }
            if let usage = reponse["usage"] as? [String: Any] { cout.ajouter(usage: usage) }
            let blocs = reponse["content"] as? [Any] ?? []
            tousLesBlocs.append(contentsOf: blocs)
            contenuAssistant.append(contentsOf: blocs)
            let texte = blocs.compactMap { bloc -> String? in
                guard let dict = bloc as? [String: Any], dict["type"] as? String == "text" else { return nil }
                return dict["text"] as? String
            }.joined()
            if !texte.isEmpty { dernierTexte = texte }

            switch reponse["stop_reason"] as? String {
            case "pause_turn":
                continue
            case "refusal":
                throw Erreur.refus
            default:
                return try analyser(texte: dernierTexte, blocs: tousLesBlocs, cout: cout)
            }
        }
        return try analyser(texte: dernierTexte, blocs: tousLesBlocs, cout: cout)
    }

    private static func analyser(texte: String, blocs: [Any], cout: CoutRecherche) throws -> Resultat {
        guard let brute = ValidationValeursPubliees.extraireReponse(texte: texte) else {
            throw Erreur.reponseIllisible
        }
        let urls = ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        var valeurs = ValidationValeursPubliees.valider(
            brute, urlsConsultees: urls, textesLus: ValidationValeursPubliees.textesLus(blocs: blocs)
        )
        valeurs.rechercheIncomplete = ValidationValeursPubliees.limiteOutilsAtteinte(blocs: blocs)
            || ValidationValeursPubliees.limiteMentionnee(valeurs.introuvables)
        #if DEBUG
        let proposees = brute.items.reduce(0) { $0 + $1.images.count }
        let gardees = valeurs.valeurs.reduce(0) { $0 + $1.images.count }
        Logger(subsystem: "fr.al3xdre.diaviz", category: "ImagesProduit").debug(
            "Pages consultées : \(urls.count, privacy: .public) ; images proposées par le modèle : \(proposees, privacy: .public), gardées : \(gardees, privacy: .public)"
        )
        #endif
        return Resultat(valeurs: valeurs, dateConsultation: Date(), urlsConsultees: urls, cout: cout)
    }

    /// Taille maximale d'une page lue : borne le coût (Haiku coûte 5 fois
    /// plus au-delà de 100 k tokens d'entrée par requête).
    private static let tokensMaxParPage = 12_000

    /// Outils web. Versions récentes (filtrage dynamique) par défaut ; les
    /// versions de base si le modèle refuse les récentes.
    static func outils(deBase: Bool) -> [[String: Any]] {
        [
            [
                "type": deBase ? "web_search_20250305" : "web_search_20260318",
                "name": "web_search",
                "max_uses": 5,
                "user_location": ["type": "approximate", "country": "FR"],
            ],
            [
                "type": deBase ? "web_fetch_20250910" : "web_fetch_20260318",
                "name": "web_fetch",
                "max_uses": 8,
                "max_content_tokens": tokensMaxParPage,
            ],
        ]
    }

    private static func envoyer(
        messages: [Any], cle: String, modele: ModeleRecherche, outilsDeBase: Bool, session: URLSession
    ) async throws -> [String: Any] {
        var corps: [String: Any] = [
            "model": modele.rawValue,
            "max_tokens": 16000,
            "system": consignes,
            "messages": messages,
            "tools": outils(deBase: outilsDeBase),
        ]
        if modele.accepteRepliServeur {
            // Si le modèle décline, le serveur bascule sur un modèle de repli
            // adapté plutôt que d'échouer. Haiku 5.5 n'en a pas.
            corps["fallbacks"] = "default"
        }

        var requete = URLRequest(url: urlAPI)
        requete.httpMethod = "POST"
        requete.timeoutInterval = 300
        requete.setValue(cle, forHTTPHeaderField: "x-api-key")
        requete.setValue(versionAPI, forHTTPHeaderField: "anthropic-version")
        if modele.accepteRepliServeur {
            requete.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        requete.setValue("application/json", forHTTPHeaderField: "content-type")
        requete.httpBody = try JSONSerialization.data(withJSONObject: corps)

        let donnees: Data
        let reponse: URLResponse
        do {
            (donnees, reponse) = try await session.data(for: requete)
        } catch {
            throw Erreur.reseau(error.localizedDescription)
        }
        let code = (reponse as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: donnees)) as? [String: Any]
        switch code {
        case 200:
            guard let json else { throw Erreur.reponseIllisible }
            return json
        case 401, 403: throw Erreur.cleRefusee
        case 429: throw Erreur.limiteAtteinte
        case 500..<600: throw Erreur.serviceIndisponible
        default:
            let detail = ((json?["error"] as? [String: Any])?["message"] as? String) ?? ""
            throw Erreur.http(code, detail)
        }
    }
}
