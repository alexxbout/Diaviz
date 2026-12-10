//
//  ContexteFicheAliment.swift
//  diaviz
//

import SwiftUI
import SwiftData
import UIKit

/// Ce que la page d'un aliment (`DetailAlimentSheet`) doit savoir d'une
/// fiche repas pour en saisir une prise : photo, glucides par prise et pour
/// 100 g, et d'où ils viennent (pour le bandeau « à vérifier »).
///
/// **Aucune dose** : la fiche n'en porte jamais, la page d'aliment laisse le
/// champ dose vide.
struct ContexteFicheAliment {
    let ficheId: UUID
    let titre: String
    let emoji: String
    let enseigne: String?
    /// Première photo (personnelle d'abord, sinon celle de l'enseigne).
    let photo: Data?
    /// `nil` : fiche introuvable (supprimée depuis l'ajout au repas).
    let source: SourceGlucidesFiche?
    let liens: [URL]
    let glucidesPrise: Double
    let glucides100g: Double?
    let poidsPrise: Double?

    init(fiche: FicheRepas) {
        ficheId = fiche.id
        titre = fiche.titre
        emoji = fiche.emojiAffiche
        enseigne = fiche.enseigne
        photo = fiche.premierePhoto?.donnees
        source = fiche.sourceGlucides
        liens = fiche.sourceGlucides == .web
            ? (fiche.sourceURL ?? "").split(whereSeparator: \.isNewline).compactMap {
                URL(string: $0.trimmingCharacters(in: .whitespaces))
            }
            : []
        glucidesPrise = Double(fiche.glucidesEstimes)
        glucides100g = fiche.glucidesPour100g.flatMap { $0 > 0 && $0 <= 100 ? $0 : nil }
        poidsPrise = fiche.poidsPortion.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Prise déjà dans le repas dont la fiche n'existe plus : ses propres
    /// valeurs seulement.
    init(entree: EntreeAliment, ficheId: UUID) {
        self.ficheId = ficheId
        titre = entree.nomFige ?? entree.aliment.nom
        emoji = entree.emojiFige ?? "🍽"
        enseigne = nil
        photo = nil
        source = nil
        liens = []
        glucidesPrise = entree.glucides
        glucides100g = entree.priseSansPoids ? nil : entree.aliment.glucides
        poidsPrise = nil
    }

    /// Les glucides pour 100 g sont connus : la prise se saisit en grammes.
    var avecPoids: Bool { glucides100g != nil }

    /// Poids d'une prise : publié ou saisi, sinon déduit des glucides par
    /// prise et pour 100 g.
    var poidsParDefaut: Double? {
        if let poidsPrise { return poidsPrise }
        guard let glucides100g, glucides100g > 0, glucidesPrise > 0 else { return nil }
        return (glucidesPrise * 100 / glucides100g).rounded()
    }

    /// « Votre estimation, à vérifier », « Site de Columbus Café, à vérifier ».
    var bandeau: String {
        let origine: String
        switch source {
        case .web:
            if let enseigne, !enseigne.isEmpty {
                origine = "Site de \(enseigne)"
            } else if let hote = liens.first?.host() {
                origine = "Valeurs de \(hote)"
            } else {
                origine = "Valeurs en ligne"
            }
        case .estimation: origine = "Votre estimation"
        case .aliments: origine = "Somme des aliments saisis"
        case nil: origine = "Valeurs de la fiche"
        }
        return "\(origine), à vérifier"
    }

    /// Entrée d'une nouvelle prise, aux valeurs de la fiche. Dose vide.
    func entreeNouvelle() -> EntreeAliment {
        if let glucides100g, let poids = poidsParDefaut {
            return EntreeAliment(fiche: ficheId, titre: titre, emoji: emoji, glucides100g: glucides100g, grammes: poids)
        }
        return EntreeAliment(fiche: ficheId, titre: titre, emoji: emoji, glucides: Int(glucidesPrise.rounded()))
    }
}

// MARK: - Vignette d'un aliment pris depuis une fiche

/// Miniatures décodées des photos de fiche : décoder un JPEG de 1600 px à
/// chaque affichage d'une ligne de 28 pt coûterait cher.
@MainActor
enum CacheVignettesFiche {
    private static let cache = NSCache<NSString, UIImage>()

    static func vignette(_ photo: PhotoFiche, cote: CGFloat) -> UIImage? {
        let cle = "\(photo.id.uuidString)-\(Int(cote))" as NSString
        if let image = cache.object(forKey: cle) { return image }
        guard let donnees = photo.donnees, let image = UIImage(data: donnees) else { return nil }
        let pixels = cote * 3
        let echelle = pixels / max(1, min(image.size.width, image.size.height))
        let taille = CGSize(width: image.size.width * echelle, height: image.size.height * echelle)
        let reduite = image.preparingThumbnail(of: taille) ?? image
        cache.setObject(reduite, forKey: cle)
        return reduite
    }
}

/// Vignette d'un aliment issu d'une fiche repas : première photo de la
/// fiche, lue à l'affichage par son id (rien n'est copié dans l'aliment),
/// sinon l'emoji enregistré.
struct VignetteAlimentFiche: View {
    let emojiRepli: String
    var taille: CGFloat = 28
    var coinArrondi: CGFloat = 6

    @Query private var fiches: [FicheRepas]

    init(ficheId: UUID, emojiRepli: String, taille: CGFloat = 28, coinArrondi: CGFloat = 6) {
        self.emojiRepli = emojiRepli
        self.taille = taille
        self.coinArrondi = coinArrondi
        _fiches = Query(filter: #Predicate<FicheRepas> { $0.id == ficheId })
    }

    var body: some View {
        Group {
            if let photo = fiches.first?.premierePhoto,
               let image = CacheVignettesFiche.vignette(photo, cote: taille) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: taille, height: taille)
                    .clipShape(RoundedRectangle(cornerRadius: coinArrondi, style: .continuous))
            } else {
                Text(emojiRepli)
                    .font(.system(size: taille * 0.75))
            }
        }
        .frame(width: taille, height: taille)
        .accessibilityHidden(true)
    }
}
