//
//  RechercheFichesTests.swift
//  DiavizTests
//
//  Recherche unifiée de la saisie : fiches filtrées par titre ou enseigne,
//  tri (début de titre, prises, alphabétique), fiches mises en avant quand
//  la barre est vide.
//

import Foundation
import Testing
@testable import Diaviz

struct RechercheFichesTests {

    private struct F: FicheRecherchable {
        let id = UUID()
        let titre: String
        var enseigne: String? = nil
    }

    private let burger = F(titre: "Burger maison", enseigne: "Big Fernand")
    private let poke = F(titre: "Poké saumon", enseigne: "Pokawa")
    private let pates = F(titre: "Pâtes carbonara")
    private let cheese = F(titre: "Cheeseburger", enseigne: "Five Guys")

    private var toutes: [F] { [burger, poke, pates, cheese] }

    @Test("Terme vide → aucune fiche")
    func termeVide() {
        #expect(RechercheFiches.filtrer(toutes, terme: "  ", prises: [:]).isEmpty)
    }

    @Test("Correspondance sur le titre ou l'enseigne, sans casse ni accents")
    func correspondance() {
        #expect(RechercheFiches.filtrer(toutes, terme: "poke", prises: [:]).map(\.titre) == ["Poké saumon"])
        #expect(RechercheFiches.filtrer(toutes, terme: "PATES", prises: [:]).map(\.titre) == ["Pâtes carbonara"])
        #expect(RechercheFiches.filtrer(toutes, terme: "five", prises: [:]).map(\.titre) == ["Cheeseburger"])
    }

    @Test("Le titre qui commence par le terme passe avant, même moins repris")
    func debutDeTitre() {
        let prises = [cheese.id: 10]
        let r = RechercheFiches.filtrer(toutes, terme: "burger", prises: prises)
        #expect(r.map(\.titre) == ["Burger maison", "Cheeseburger"])
    }

    @Test("À égalité, la fiche la plus reprise passe avant")
    func prisesDepartagent() {
        let a = F(titre: "Salade César"), b = F(titre: "Salade niçoise")
        let r = RechercheFiches.filtrer([a, b], terme: "salade", prises: [b.id: 3, a.id: 1])
        #expect(r.map(\.titre) == ["Salade niçoise", "Salade César"])
    }

    @Test("Barre vide : les 3 plus reprises, puis ordre alphabétique")
    func accueil() {
        let prises = [poke.id: 5, pates.id: 2]
        let r = RechercheFiches.plusReprises(toutes, prises: prises)
        #expect(r.map(\.titre) == ["Poké saumon", "Pâtes carbonara", "Burger maison"])
    }

    @Test("Prises comptées par fiche, repas sans fiche ignorés")
    func comptePrises() {
        let id = UUID()
        let compte = RechercheFiches.prisesParFiche([id, nil, id, nil])
        #expect(compte == [id: 2])
    }
}
