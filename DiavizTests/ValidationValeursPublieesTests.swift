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

    @Test("Photos : gardées seulement si elles viennent du domaine d'une page consultée")
    func filtrageDomainesImages() {
        let consultees: Set<String> = ["columbuscafe.com/fr/menu", "mcdonalds.fr/nutrition.pdf"]
        let retenues = ValidationValeursPubliees.imagesRetenues([
            "https://www.columbuscafe.com/img/ciabatta.jpg",        // même domaine
            "https://cdn.columbuscafe.com/cookie.png",              // sous-domaine du même site
            "https://images.exemple-cdn.net/ciabatta.jpg",          // autre domaine
            "http://www.columbuscafe.com/img/http.jpg",             // pas https
            "https://www.columbuscafe.com/img/ciabatta.jpg",        // doublon
            "pas une url",
        ], urlsConsultees: consultees)
        #expect(retenues.map(\.absoluteString) == [
            "https://www.columbuscafe.com/img/ciabatta.jpg",
            "https://cdn.columbuscafe.com/cookie.png",
        ])
    }

    @Test("Photos : autre domaine accepté seulement si l'adresse figure dans une page lue")
    func imageCiteeDansPageLue() {
        let url = "https://images.exemple-cdn.net/ciabatta.jpg"
        #expect(ValidationValeursPubliees.imagesRetenues([url], urlsConsultees: ["columbuscafe.com/fr/menu"]).isEmpty)
        #expect(ValidationValeursPubliees.imagesRetenues(
            [url], urlsConsultees: ["columbuscafe.com/fr/menu"], textesLus: "![Ciabatta](\(url))"
        ).count == 1)
    }

    @Test("Photos : CDN d'images accepté s'il est cité dans une page lue, URL relative résolue")
    func cdnEtRelatives() {
        let consultees: Set<String> = ["mcdonalds.fr/nos-produits/nos-burgers/filet-o-fish"]
        let lu = #"<img src="https://eu-images.contentstack.com/v3/assets/autre.jpg">"#
        let retenues = ValidationValeursPubliees.imagesRetenues([
            "https://eu-images.contentstack.com/v3/assets/filet.jpg",   // hôte cité dans la page lue
            "/images/filet-o-fish.png",                                   // relative à la page source
            "https://autre-cdn.net/filet.jpg",                            // ni consulté ni cité
        ], urlsConsultees: consultees, textesLus: lu,
           base: URL(string: "https://www.mcdonalds.fr/nos-produits/nos-burgers/filet-o-fish"))
        #expect(retenues.map(\.absoluteString) == [
            "https://eu-images.contentstack.com/v3/assets/filet.jpg",
            "https://www.mcdonalds.fr/images/filet-o-fish.png",
        ])
    }

    @Test("Domaine enregistrable : sous-domaines et suffixes à deux niveaux")
    func domaineEnregistrable() {
        #expect(ValidationValeursPubliees.domaine(hote: "www.mcdonalds.fr") == "mcdonalds.fr")
        #expect(ValidationValeursPubliees.domaine(hote: "img.cdn.mcdonalds.fr") == "mcdonalds.fr")
        #expect(ValidationValeursPubliees.domaine(hote: "www.pret.co.uk") == "pret.co.uk")
        #expect(ValidationValeursPubliees.domaine(hote: "co.uk") == nil)
        #expect(ValidationValeursPubliees.domaine(hote: "localhost") == nil)
    }

    @Test("Photos : 4 au plus par élément")
    func imagesMax() {
        let urls = (1...6).map { "https://exemple.fr/\($0).jpg" }
        #expect(ValidationValeursPubliees.imagesRetenues(urls, urlsConsultees: ["exemple.fr/page"]).count == 4)
    }

    @Test("Photos rapportées par le modèle : validées avec la valeur, rien pour une valeur rejetée")
    func imagesDansValeurs() {
        let brute = ValidationValeursPubliees.extraireReponse(texte: #"""
        {"items":[{"nom":"Big Tasty","glucides_g":46,"source_url":"https://www.mcdonalds.fr/produits/big-tasty",
        "images":["https://www.mcdonalds.fr/big-tasty.png","https://ailleurs.com/x.png"]}],"introuvables":[]}
        """#)!
        let resultat = ValidationValeursPubliees.valider(
            brute, urlsConsultees: ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        )
        #expect(resultat.valeurs.first?.images.map(\.absoluteString) == ["https://www.mcdonalds.fr/big-tasty.png"])
    }

    @Test("Image d'aperçu : og:image lue dans le HTML, attributs dans n'importe quel ordre")
    func imageApercu() {
        #expect(ImagesProduit.extraireImageApercu(
            html: #"<head><meta name="x" content="y"><meta content="https://a.fr/p.jpg?w=1&amp;h=2" property="og:image"></head>"#
        ) == "https://a.fr/p.jpg?w=1&h=2")
        #expect(ImagesProduit.extraireImageApercu(html: "<meta property='og:image' content='/img/p.png'>") == "/img/p.png")
        #expect(ImagesProduit.extraireImageApercu(html: "<meta property=\"og:title\" content=\"x\">") == nil)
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
