//
//  ComposantsFiche.swift
//  diaviz
//

import SwiftUI
import UIKit

/// Vignette carrée d'une fiche repas : première photo, sinon l'emoji.
struct VignetteFiche: View {
    let fiche: FicheRepas
    var taille: CGFloat = 44

    var body: some View {
        Group {
            if let donnees = fiche.premierePhoto?.donnees, let image = UIImage(data: donnees) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(fiche.emojiAffiche)
                    .font(.system(size: taille * 0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.tertiarySystemFill))
            }
        }
        .frame(width: taille, height: taille)
        .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Photo de fiche dans un cadre aux dimensions fixes. Ratio courant :
/// remplit le cadre et rogne. Ratio extrême (plus large que 2:1 ou plus
/// haut que 1:2, typique d'une bannière ou d'un visuel marketing) : image
/// entière centrée sur un fond neutre, pour ne rien couper d'important.
struct PhotoFicheCadree: View {
    let image: UIImage
    var largeur: CGFloat? = nil
    var hauteur: CGFloat
    var coinArrondi: CGFloat = Radius.large

    private var ratioExtreme: Bool {
        guard image.size.height > 0 else { return false }
        let ratio = image.size.width / image.size.height
        return ratio > 2 || ratio < 0.5
    }

    var body: some View {
        Color(.tertiarySystemFill)
            .frame(width: largeur, height: hauteur)
            .frame(maxWidth: largeur == nil ? .infinity : nil)
            .overlay {
                if ratioExtreme {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: coinArrondi, style: .continuous))
    }
}

/// Appareil photo système (`UIImagePickerController`), pour photographier un
/// plat depuis la fiche. Rend le JPEG brut ; la réduction est faite à
/// l'enregistrement.
struct AppareilPhoto: UIViewControllerRepresentable {
    let onPhoto: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    static var estDisponible: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controleur = UIImagePickerController()
        controleur.sourceType = .camera
        controleur.delegate = context.coordinator
        return controleur
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinateur { Coordinateur(parent: self) }

    final class Coordinateur: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: AppareilPhoto
        init(parent: AppareilPhoto) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage, let donnees = image.jpegData(compressionQuality: 0.9) {
                parent.onPhoto(donnees)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Formats partagés des écrans de fiche.
enum FormatFiche {
    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "fr_FR")))
    }

    static func dateCourte(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "fr_FR")))
    }

    static func heure(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR")))
    }

    static func glycemie(_ valeur: Double?) -> String {
        valeur.map { "\(Int($0.rounded()))" } ?? "—"
    }

    static func nombrePrises(_ n: Int) -> String {
        n == 0 ? "Aucune prise" : (n == 1 ? "1 prise" : "\(n) prises")
    }

    /// « Par portion · 1 sandwich (150 g) », « Par portion (150 g) »,
    /// « Par portion ».
    static func libellePortion(_ libelle: String?, grammes: Double?) -> String {
        var texte = "Par portion"
        if let libelle, !libelle.isEmpty { texte += " · \(libelle)" }
        if let grammes { texte += " (\(poids(grammes)))" }
        return texte
    }

    static func poids(_ grammes: Double) -> String {
        grammes.rounded() == grammes ? "\(Int(grammes)) g" : String(format: "%.1f g", grammes).replacingOccurrences(of: ".", with: ",")
    }

    static func glucides(_ valeur: Double) -> String {
        valeur.rounded() == valeur ? "\(Int(valeur)) g" : String(format: "%.1f g", valeur).replacingOccurrences(of: ".", with: ",")
    }
}
