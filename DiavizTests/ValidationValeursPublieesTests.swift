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
        // Ancien format : le chiffre unique est lu comme la valeur par portion.
        #expect(resultat.valeurs.map(\.glucidesPortion) == [46, 42.5])
        #expect(resultat.valeurs.allSatisfy { $0.glucides100g == nil })
        #expect(resultat.valeurs.map(\.portionLibelle) == ["1 sandwich", "moyenne"])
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
        {"items":[{"nom":"Big Tasty","glucides_g":46,"source_url":"https://www.mcdonalds.fr/produits/big-tasty","extrait":"Glucides : 46 g",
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

    @Test("Recopie : le chiffre doit figurer dans l'extrait, formats français et anglais tolérés")
    func controleRecopie() {
        #expect(ValidationValeursPubliees.extraitContient(42.5, "Glucides 42,5 g"))
        #expect(ValidationValeursPubliees.extraitContient(42.5, "carbohydrates: 42.5g"))
        #expect(ValidationValeursPubliees.extraitContient(42, "Glucides (g) 42"))
        #expect(ValidationValeursPubliees.extraitContient(42, "42,0 g de glucides"))
        #expect(!ValidationValeursPubliees.extraitContient(42, "Glucides 24 g, sucres 4,2 g"))
        #expect(!ValidationValeursPubliees.extraitContient(42, "Glucides 142 g"))
    }

    @Test("Recopie non vérifiable : item écarté sans chiffre, même avec une source consultée")
    func recopieNonVerifiable() {
        let brute = ValidationValeursPubliees.extraireReponse(texte: #"""
        {"items":[
          {"nom":"Big Tasty","glucides_g":46,"source_url":"https://www.mcdonalds.fr/produits/big-tasty","extrait":"Glucides 64 g"},
          {"nom":"Frites","glucides_g":42,"source_url":"https://www.mcdonalds.fr/nutrition.pdf"}
        ],"introuvables":[]}
        """#)!
        let resultat = ValidationValeursPubliees.valider(
            brute, urlsConsultees: ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        )
        #expect(resultat.estVide)
        #expect(resultat.rejetes.map(\.nom) == ["Big Tasty", "Frites"])
        #expect(resultat.rejetes.allSatisfy { $0.raison == ValidationValeursPubliees.raisonRecopieNonVerifiable })
    }

    @Test("Coût : tarifs du modèle, palier Haiku au-delà de 100 k, recherches web à 10 $ / 1 000")
    func cout() {
        var haiku = CoutRecherche(modele: .haiku)
        haiku.ajouter(usage: ["input_tokens": 50_000, "output_tokens": 2_000,
                              "server_tool_use": ["web_search_requests": 2]])
        // 50 k × 0,10 + 2 k × 0,50 par Mtok + 2 × 0,01
        #expect(abs(haiku.dollars - (0.005 + 0.001 + 0.02)) < 1e-9)
        #expect(haiku.recherchesWeb == 2)

        var haikuGros = CoutRecherche(modele: .haiku)
        haikuGros.ajouter(usage: ["input_tokens": 200_000, "output_tokens": 1_000])
        #expect(abs(haikuGros.dollars - (0.1 + 0.0025)) < 1e-9)

        var opus = CoutRecherche(modele: .opus)
        opus.ajouter(usage: ["input_tokens": 10_000, "output_tokens": 1_000])
        opus.ajouter(usage: ["input_tokens": 10_000, "output_tokens": 1_000])
        #expect(abs(opus.dollars - 2 * (0.04 + 0.02)) < 1e-9)
        #expect(opus.tokensEntree == 20_000)
    }

    @Test("Modèle : Haiku par défaut, sans repli serveur ; outils récents ou de base")
    func modeleEtOutils() {
        #expect(ModeleRecherche.parDefaut == .haiku)
        #expect(!ModeleRecherche.haiku.accepteRepliServeur)
        #expect(ModeleRecherche.sonnet.accepteRepliServeur)
        let recents = RechercheValeursPubliees.outils(deBase: false)
        #expect(recents.map { $0["type"] as? String } == ["web_search_20260318", "web_fetch_20260318"])
        #expect(recents[1]["max_content_tokens"] as? Int == 12_000)
        let base = RechercheValeursPubliees.outils(deBase: true)
        #expect(base.map { $0["type"] as? String } == ["web_search_20250305", "web_fetch_20250910"])
    }

    @Test("Nouveau format : pour 100 g et par portion gardés séparément, chacun vérifié dans les extraits")
    func pour100gEtPortion() {
        let brute = ValidationValeursPubliees.extraireReponse(texte: #"""
        {"items":[
          {"nom":"Ciabatta","glucides_100g":"31,2","glucides_portion":62,"portion_libelle":"1 sandwich","portion_g":200,
           "source_url":"https://www.mcdonalds.fr/nutrition.pdf","extraits":["Glucides pour 100 g : 31,2 g","Par portion (200 g) : 62 g"]},
          {"nom":"Cookie","glucides_100g":55,"glucides_portion":40,
           "source_url":"https://www.mcdonalds.fr/nutrition.pdf","extrait":"Glucides 55 g / 100 g"}
        ],"introuvables":[]}
        """#)!
        let resultat = ValidationValeursPubliees.valider(
            brute, urlsConsultees: ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        )
        #expect(resultat.valeurs.count == 2)
        let ciabatta = resultat.valeurs[0]
        #expect(ciabatta.glucides100g == 31.2)
        #expect(ciabatta.glucidesPortion == 62)
        #expect(ciabatta.portionGrammes == 200)
        #expect(!ciabatta.portionCalculee)
        #expect(ciabatta.extraits.count == 2)
        // 40 g par portion absent de l'extrait : écarté seul, 55 g / 100 g gardé.
        let cookie = resultat.valeurs[1]
        #expect(cookie.glucides100g == 55)
        #expect(cookie.glucidesPortion == nil)
        // Le total ne compte que les portions.
        #expect(resultat.totalGlucides == 62)
        #expect(resultat.sansPortion.map(\.nom) == ["Cookie"])
    }

    @Test("Portion calculée : refaite dans le code depuis 100 g et poids publiés, jamais reprise du modèle")
    func portionCalculee() {
        let brute = ValidationValeursPubliees.extraireReponse(texte: #"""
        {"items":[
          {"nom":"Frites","glucides_100g":30,"glucides_portion":99,"portion_calculee":true,"portion_g":150,
           "source_url":"https://www.mcdonalds.fr/nutrition.pdf","extraits":["Glucides 30 g pour 100 g","Portion moyenne 150 g"]},
          {"nom":"Sauce","glucides_100g":20,"portion_calculee":true,"portion_g":25,
           "source_url":"https://www.mcdonalds.fr/nutrition.pdf","extraits":["Glucides 20 g pour 100 g"]}
        ],"introuvables":[]}
        """#)!
        let resultat = ValidationValeursPubliees.valider(
            brute, urlsConsultees: ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        )
        #expect(resultat.valeurs[0].glucidesPortion == 45)
        #expect(resultat.valeurs[0].portionCalculee)
        // Poids non cité : pas de calcul, seule la valeur pour 100 g reste.
        #expect(resultat.valeurs[1].glucidesPortion == nil)
        #expect(resultat.valeurs[1].portionGrammes == nil)
        #expect(resultat.valeurs[1].glucides100g == 20)
    }

    @Test("Aucun nombre recopié : élément écarté, même avec une source consultée")
    func aucunNombreRecopie() {
        let brute = ValidationValeursPubliees.extraireReponse(texte: #"""
        {"items":[{"nom":"Wrap","glucides_100g":28,"glucides_portion":51,
          "source_url":"https://www.mcdonalds.fr/nutrition.pdf","extraits":["Glucides 82 g"]}],"introuvables":[]}
        """#)!
        let resultat = ValidationValeursPubliees.valider(
            brute, urlsConsultees: ValidationValeursPubliees.urlsConsultees(blocs: blocs)
        )
        #expect(resultat.estVide)
        #expect(resultat.rejetes == [ElementIntrouvable(nom: "Wrap", raison: ValidationValeursPubliees.raisonRecopieNonVerifiable)])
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
