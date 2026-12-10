//
//  EntreeAlimentDepuisRepasTests.swift
//  DiavizTests
//
//  Rouvrir un aliment enregistré pour modifier le repas : les glucides, le
//  nom et l'emoji restent ceux enregistrés tant que rien n'est retouché.
//

import Foundation
import Testing
@testable import Diaviz

@MainActor
struct EntreeAlimentDepuisRepasTests {

    private func aliment(quantite: Int, glucides: Int, insuline: Double = 0) -> Aliment {
        Aliment(emoji: "🍝", nom: "Produit inconnu du référentiel", quantite: quantite, glucides: glucides, insuline: insuline)
    }

    @Test("Sans fiche d'origine, les glucides enregistrés sont conservés")
    func glucidesConserves() {
        let entree = EntreeAliment(depuis: aliment(quantite: 130, glucides: 47))
        #expect(entree.quantiteGrammes == 130)
        #expect(abs(entree.glucides - 47) < 0.001)
    }

    @Test("Changer la quantité recalcule les glucides au prorata")
    func prorata() {
        var entree = EntreeAliment(depuis: aliment(quantite: 100, glucides: 40))
        entree.quantiteGrammes = 150
        #expect(abs(entree.glucides - 60) < 0.001)
    }

    @Test("Quantité nulle : les glucides ne sont pas perdus")
    func quantiteNulle() {
        let entree = EntreeAliment(depuis: aliment(quantite: 0, glucides: 15))
        #expect(abs(entree.glucides - 15) < 0.001)
    }

    @Test("Le nom et l'emoji enregistrés repartent tels quels")
    func nomEtEmojiFiges() {
        let source = aliment(quantite: 100, glucides: 40, insuline: 2)
        let retour = Aliment(depuis: EntreeAliment(depuis: source))
        #expect(retour.nom == source.nom)
        #expect(retour.emoji == source.emoji)
        #expect(retour.insuline == 2)
        #expect(retour.glucides == 40)
    }

    @Test("Une fiche reconstruite n'enregistre pas de faux code-barres")
    func pasDeFauxCode() {
        let retour = Aliment(depuis: EntreeAliment(depuis: aliment(quantite: 100, glucides: 40)))
        #expect(retour.codeProduitOFF == nil)
    }

    @Test("Sans dose, l'aliment repart sans insuline")
    func sansDose() {
        #expect(EntreeAliment(depuis: aliment(quantite: 100, glucides: 40)).doseInsuline == nil)
    }

    // MARK: - Prises de fiche repas

    @Test("Prise de fiche sans poids : enregistrée à 0 g, liée à sa fiche, rouverte comme une prise")
    func priseSansPoids() {
        let id = UUID()
        let entree = EntreeAliment(fiche: id, titre: "Menu burger", emoji: "🍔", glucides: 95)
        #expect(entree.priseSansPoids)
        #expect(entree.doseInsuline == nil)
        let enregistre = Aliment(depuis: entree)
        #expect(enregistre.quantite == 0)
        #expect(enregistre.glucides == 95)
        #expect(enregistre.idFicheSource == id)
        let rouverte = EntreeAliment(depuis: enregistre)
        #expect(rouverte.idFiche == id)
        #expect(rouverte.priseSansPoids)
        #expect(abs(rouverte.glucides - 95) < 0.001)
    }

    @Test("Prise de fiche avec glucides pour 100 g : saisie en grammes, poids enregistré")
    func priseAvecPoids() {
        let id = UUID()
        var entree = EntreeAliment(fiche: id, titre: "Ciabatta", emoji: "🥪", glucides100g: 31, grammes: 200)
        #expect(!entree.priseSansPoids)
        #expect(abs(entree.glucides - 62) < 0.001)
        entree.quantiteGrammes = 100
        entree.doseInsuline = 3
        let enregistre = Aliment(depuis: entree)
        #expect(enregistre.quantite == 100)
        #expect(enregistre.glucides == 31)
        #expect(enregistre.insuline == 3)
        #expect(enregistre.idFicheSource == id)
        let rouverte = EntreeAliment(depuis: enregistre)
        #expect(rouverte.idFiche == id)
        #expect(abs(rouverte.glucides - 31) < 0.001)
    }

    @Test("Vignette : prise ancienne sans code reconnue à sa quantité nulle dans un repas de fiche")
    func priseAncienne() {
        let id = UUID()
        let prise = Aliment(emoji: "🍔", nom: "Menu burger", quantite: 0, glucides: 95, insuline: 0)
        let pain = Aliment(emoji: "🍞", nom: "Pain", quantite: 50, glucides: 25, insuline: 0)
        let repas = Repas(heure: Date(), aliments: [prise, pain])
        repas.idFiche = id
        #expect(repas.idFiche(de: prise) == id)
        #expect(repas.idFiche(de: pain) == nil)
    }
}
