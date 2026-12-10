//
//  FicheRepas.swift
//  diaviz
//

import Foundation
import SwiftData

/// D'où viennent les glucides déclarés d'une fiche. Stocké par `rawValue` :
/// renommer un cas casserait la lecture des fiches déjà enregistrées.
nonisolated enum SourceGlucidesFiche: String, Codable, Sendable, CaseIterable {
    /// Le chiffre que l'utilisateur pense, sans référence.
    case estimation
    /// Valeurs publiées par l'enseigne, retrouvées en ligne (URL, extrait et
    /// date de consultation conservés sur la fiche).
    case web
    /// Somme des aliments du repas qui a servi à créer la fiche.
    case aliments

    var libelle: String {
        switch self {
        case .estimation: "Mon estimation"
        case .web:        "Valeurs publiées"
        case .aliments:   "Somme des aliments saisis"
        }
    }
}

/// Repas personnalisé, réutilisable d'une prise à l'autre (« Burger + frites
/// moyennes », « Pizza du resto Luigi »). Une fiche décrit **ce qu'on mange**,
/// jamais la dose : la dose se note à chaque prise, dans le repas, et la fiche
/// n'en montre que l'historique. Règle produit : l'app ne suggère aucune dose.
///
/// Les prises sont des `Repas` ordinaires qui portent `idFiche` : aucune
/// relation SwiftData entre les deux, pour qu'archiver ou supprimer une fiche
/// ne touche jamais à un repas enregistré.
///
/// Contraintes CloudKit : aucun `@Attribute(.unique)`, toute propriété stockée
/// optionnelle ou pourvue d'une valeur par défaut, relation avec son inverse.
/// Nouveau `@Model` : à déployer sur CloudKit Production avant la prochaine
/// build TestFlight.
@Model
nonisolated final class FicheRepas {
    var id: UUID = UUID()
    var titre: String = ""
    var emoji: String?
    /// Enseigne ou lieu (« Fast-food du centre »), facultatif. Seule
    /// information envoyée, avec le titre, à la recherche des valeurs publiées.
    var enseigne: String?
    var note: String?
    /// Glucides retenus pour une prise (g). Préremplissent le repas, toujours
    /// modifiables au moment de la saisie.
    var glucidesEstimes: Int = 0
    /// Glucides pour 100 g, quand on les connaît (valeur publiée ou saisie).
    /// Permettent de saisir une prise en grammes. `nil` : seule la prise
    /// entière a des glucides connus.
    var glucidesPour100g: Double?
    /// Poids d'une prise (g), quand on le connaît. Champ ajouté après le
    /// premier déploiement : à déployer sur CloudKit Production.
    var poidsPortion: Double?
    /// `SourceGlucidesFiche.rawValue`.
    var sourceGlucidesBrute: String = SourceGlucidesFiche.estimation.rawValue
    /// Renseignés seulement pour une source `web`.
    var sourceURL: String?
    var sourceExtrait: String?
    var sourceDateConsultation: Date?
    var dateCreation: Date = Date()
    /// Fiche retirée de la liste de saisie. Ses prises restent intactes.
    var archivee: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \PhotoFiche.fiche) var _photos: [PhotoFiche]? = []

    /// Photos personnelles dans l'ordre d'ajout, puis photos de l'enseigne.
    var photos: [PhotoFiche] {
        get {
            (_photos ?? []).sorted {
                $0.deLEnseigne == $1.deLEnseigne ? $0.ordre < $1.ordre : !$0.deLEnseigne
            }
        }
        set { _photos = newValue }
    }

    var sourceGlucides: SourceGlucidesFiche {
        get { SourceGlucidesFiche(rawValue: sourceGlucidesBrute) ?? .estimation }
        set { sourceGlucidesBrute = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        titre: String,
        emoji: String? = nil,
        enseigne: String? = nil,
        note: String? = nil,
        glucidesEstimes: Int,
        sourceGlucides: SourceGlucidesFiche = .estimation,
        dateCreation: Date = Date()
    ) {
        self.id = id
        self.titre = titre
        self.emoji = emoji
        self.enseigne = enseigne
        self.note = note
        self.glucidesEstimes = glucidesEstimes
        self.sourceGlucidesBrute = sourceGlucides.rawValue
        self.dateCreation = dateCreation
    }

    /// Première photo à montrer : photos personnelles d'abord, sinon celle
    /// de l'enseigne.
    var premierePhoto: PhotoFiche? {
        photos.first { $0.donnees != nil }
    }

    /// Emoji à afficher quand la fiche n'a pas de photo.
    var emojiAffiche: String {
        if let emoji, !emoji.isEmpty { return emoji }
        return "🍽"
    }
}

/// Photo d'une fiche repas. Le JPEG (1600 px au plus grand côté) vit hors de
/// la base (`externalStorage`) ; CloudKit le synchronise comme un fichier.
@Model
nonisolated final class PhotoFiche {
    var id: UUID = UUID()
    @Attribute(.externalStorage) var donnees: Data?
    var ordre: Int = 0
    var dateAjout: Date = Date()
    var fiche: FicheRepas?
    /// Photo du produit trouvée sur le site de l'enseigne (« Photo de
    /// l'enseigne »), pas une photo prise par l'utilisateur.
    var deLEnseigne: Bool = false

    init(id: UUID = UUID(), donnees: Data, ordre: Int, dateAjout: Date = Date(), deLEnseigne: Bool = false) {
        self.id = id
        self.donnees = donnees
        self.ordre = ordre
        self.dateAjout = dateAjout
        self.deLEnseigne = deLEnseigne
    }
}
