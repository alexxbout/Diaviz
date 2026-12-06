//
//  ValidationValeursPublieesTests.swift
//  DiavizTests
//
//  Contrôle dans le code des valeurs publiées renvoyées par le modèle : une
//  valeur n'est gardée que si sa source figure parmi les pages réellement
//  renvoyées par les outils web de la même réponse.
//

import Foundation
import Testing
@testable import Diaviz

struct ValidationValeursPublieesTests {

    /// Blocs tels que renvoyés par l'API : un résultat de recherche, une
    /// lecture de page, et du texte qui cite une autre URL.
    private var blocs: [Any] {
        [
            ["type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search",
             "input": ["query": "Big Tasty glucides"]],
            ["type": "web_search_tool_result", "tool_use_id": "srvtoolu_1", "content": [
                ["type": "web_search_result", "url": "https://www.mcdonalds.fr/produits/big-tasty",
                 "title": "Big Tasty", "encrypted_content": "…"],
                ["type": "web_search_result", "url": "https://exemple.fr/forum", "title": "Forum"],
            ]],
            ["type": "web_fetch_tool_result", "tool_use_id": "srvtoolu_2", "content": [
                "type": "web_fetch_result", "url": "https://www.mcdonalds.fr/nutrition.pdf",
                "content": ["type": "document", "source": ["type": "text", "data": "…"]],
            ]],
            ["type": "text", "text": "Voir https://inventee.fr/page", "citations": [
                ["type": "web_search_result_location", "url": "https://inventee.fr/page"],
            ]],
        ]
    }

    @Test("URLs consultées : seulement celles des résultats d'outils web")
    func urlsConsultees() {
        let urls = ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        #expect(urls == ["mcdonalds.fr/produits/big-tasty", "exemple.fr/forum", "mcdonalds.fr/nutrition.pdf"])
    }

    @Test("URLs consultées : résultats imbriqués (filtrage dynamique) pris en compte")
    func urlsImbriquees() {
        let imbriques: [Any] = [
            ["type": "code_execution_tool_result", "content": [
                ["type": "web_search_tool_result", "content": [
                    ["type": "web_search_result", "url": "https://kfc.fr/carte"],
                ]],
            ]],
        ]
        #expect(ValidationValeursPubliees.urlsConsultees(blocs: imbriques) == ["kfc.fr/carte"])
    }

    @Test("Une valeur dont la source n'a pas été consultée est rejetée, jamais affichée avec son chiffre")
    func rejetSourceNonConsultee() {
        let texte = """
        ```json
        {"items":[
          {"nom":"Big Tasty","glucides_g":46,"portion":"1 sandwich","source_url":"https://mcdonalds.fr/produits/big-tasty/","extrait":"Glucides 46 g"},
          {"nom":"Frites moyennes","glucides_g":"42,5","portion":"moyenne","source_url":"https://www.mcdonalds.fr/nutrition.pdf","extrait":"42,5 g"},
          {"nom":"Sauce","glucides_g":12,"source_url":"https://inventee.fr/page","extrait":"12 g"},
          {"nom":"Boisson","glucides_g":null,"source_url":"https://www.mcdonalds.fr/nutrition.pdf"}
        ],"introuvables":[{"nom":"Dessert","raison":"Pas de valeur sur la page nutrition"}]}
        ```
        """
        let brute = ValidationValeursPubliees.extraireReponse(texte: texte)
        #expect(brute != nil)
        let resultat = ValidationValeursPubliees.valider(
            brute!, urlsConsultees: ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        )
        #expect(resultat.valeurs.map(\.nom) == ["Big Tasty", "Frites moyennes"])
        #expect(resultat.valeurs.map(\.glucides) == [46, 42.5])
        #expect(resultat.totalGlucides == 88.5)
        #expect(resultat.rejetes.map(\.nom) == ["Sauce", "Boisson"])
        #expect(resultat.rejetes.allSatisfy { $0.raison == ValidationValeursPubliees.raisonSourceNonConsultee })
        #expect(resultat.introuvables == [ElementIntrouvable(nom: "Dessert", raison: "Pas de valeur sur la page nutrition")])
    }

    @Test("Sans URL ou sans aucune page consultée : tout est rejeté")
    func aucunePageConsultee() {
        let brute = ValidationValeursPubliees.extraireReponse(
            texte: #"{"items":[{"nom":"Burger","glucides_g":40},{"nom":"Frites","glucides_g":30,"source_url":"https://a.fr"}],"introuvables":[]}"#
        )!
        let resultat = ValidationValeursPubliees.valider(brute, urlsConsultees: [])
        #expect(resultat.estVide)
        #expect(resultat.rejetes.map(\.nom) == ["Burger", "Frites"])
    }

    @Test("Introuvables : ancien format (chaîne simple) accepté, nom sans raison")
    func introuvablesAncienFormat() {
        let brute = ValidationValeursPubliees.extraireReponse(
            texte: #"{"items":[],"introuvables":["Ciabatta",{"nom":"Cookie","raison":"Limite de recherche atteinte"},{"nom":"  "}]}"#
        )!
        let resultat = ValidationValeursPubliees.valider(brute, urlsConsultees: [])
        #expect(resultat.introuvables == [
            ElementIntrouvable(nom: "Ciabatta"),
            ElementIntrouvable(nom: "Cookie", raison: "Limite de recherche atteinte"),
        ])
        #expect(ValidationValeursPubliees.limiteMentionnee(resultat.introuvables))
        #expect(!ValidationValeursPubliees.limiteMentionnee([ElementIntrouvable(nom: "Ciabatta", raison: "Pas publié")]))
    }

    @Test("Limite des outils : max_uses_exceeded détecté, même imbriqué")
    func limiteOutils() {
        let avecLimite: [Any] = [
            ["type": "web_fetch_tool_result", "content": [
                "type": "web_fetch_tool_result_error", "error_code": "max_uses_exceeded",
            ]],
        ]
        #expect(ValidationValeursPubliees.limiteOutilsAtteinte(blocs: avecLimite))
        #expect(!ValidationValeursPubliees.limiteOutilsAtteinte(blocs: blocs))
    }

    @Test("Texte trop long coupé à l'affichage")
    func troncature() {
        let long = String(repeating: "a", count: 200)
        let coupe = ValidationValeursPubliees.tronquer(long, a: 80)
        #expect(coupe.count == 80)
        #expect(coupe.hasSuffix("…"))
        #expect(ValidationValeursPubliees.tronquer("Ciabatta", a: 80) == "Ciabatta")
    }

    @Test("Réponse sans JSON → illisible")
    func illisible() {
        #expect(ValidationValeursPubliees.extraireReponse(texte: "Je n'ai rien trouvé.") == nil)
    }

    @Test("Normalisation : schéma, www, casse de l'hôte, fragment et / final ignorés ; requête gardée")
    func normaliser() {
        #expect(ValidationValeursPubliees.normaliser("https://WWW.Exemple.fr/a/b/#x") == "exemple.fr/a/b")
        #expect(ValidationValeursPubliees.normaliser("http://exemple.fr/a?p=1") == "exemple.fr/a?p=1")
        #expect(ValidationValeursPubliees.normaliser("http://exemple.fr/a?p=1") != ValidationValeursPubliees.normaliser("http://exemple.fr/a?p=2"))
        #expect(ValidationValeursPubliees.normaliser("pas une url") == nil)
    }
}
