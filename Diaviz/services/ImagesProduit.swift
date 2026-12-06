//
//  ImagesProduit.swift
//  diaviz
//

import Foundation
import OSLog
import UIKit

/// Photo de produit candidate, déjà téléchargée et lisible.
nonisolated struct PhotoProduitTrouvee: Identifiable, Sendable, Equatable {
    var id: URL { url }
    let url: URL
    let donnees: Data
}

/// Photos du produit pour une valeur publiée : celles rapportées par le
/// modèle et l'image d'aperçu (`og:image`) de la page source, lue par l'app.
/// Seules les images dont le domaine correspond à une page réellement
/// consultée sont gardées (`ValidationValeursPubliees.imagesRetenues`).
/// Une image qui ne se charge pas est ignorée, sans message.
///
/// Seul le site de l'enseigne est contacté, pour la page source et ses
/// images : aucune donnée de l'utilisateur n'est envoyée.
nonisolated enum ImagesProduit {

    private static let tailleMaxPage = 1_500_000
    private static let tailleMaxImage = 15_000_000
    private static let delai: TimeInterval = 15
    private static let journal = Logger(subsystem: "fr.al3xdre.diaviz", category: "ImagesProduit")

    /// Diagnostic en Debug seulement : aucune trace en Release.
    private static func diagnostic(_ message: String) {
        #if DEBUG
        journal.debug("\(message, privacy: .public)")
        #endif
    }

    static func candidats(
        pour valeur: ValeurPubliee, urlsConsultees: Set<String>, session: URLSession = .shared
    ) async -> [PhotoProduitTrouvee] {
        // Images du modèle : déjà filtrées par `ValidationValeursPubliees`
        // (domaine consulté, hôte ou adresse cités dans une page lue).
        var urls = valeur.images
        // Image d'aperçu déclarée par la page source elle-même (page
        // consultée) : acceptée quel que soit son domaine (CDN de l'enseigne).
        if let page = URL(string: valeur.sourceURL), let apercu = await imageApercu(de: page, session: session),
           apercu.scheme?.lowercased() == "https", !urls.contains(apercu) {
            urls.append(apercu)
        }
        diagnostic("\(valeur.nom) : \(valeur.images.count) image(s) du modèle, \(urls.count) candidate(s)")
        return await withTaskGroup(of: (Int, PhotoProduitTrouvee?).self) { groupe in
            for (index, url) in urls.enumerated() {
                groupe.addTask { (index, await charger(url, session: session)) }
            }
            var resultats: [(Int, PhotoProduitTrouvee)] = []
            for await (index, image) in groupe {
                if let image { resultats.append((index, image)) }
            }
            return resultats.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// `og:image` de la page source, si c'est une page HTML.
    static func imageApercu(de page: URL, session: URLSession) async -> URL? {
        guard page.scheme?.lowercased() == "https", !page.path().lowercased().hasSuffix(".pdf") else { return nil }
        var requete = URLRequest(url: page, timeoutInterval: delai)
        requete.setValue("text/html", forHTTPHeaderField: "Accept")
        guard let (donnees, reponse) = try? await session.data(for: requete),
              let http = reponse as? HTTPURLResponse else {
            diagnostic("Aperçu \(page.host() ?? "") : échec réseau")
            return nil
        }
        guard http.statusCode == 200,
              (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased().contains("html") else {
            // Un site qui refuse l'app (403…) n'est pas contourné.
            diagnostic("Aperçu \(page.host() ?? "") : HTTP \(http.statusCode)")
            return nil
        }
        let html = String(decoding: donnees.prefix(tailleMaxPage), as: UTF8.self)
        guard let lien = extraireImageApercu(html: html) else {
            diagnostic("Aperçu \(page.host() ?? "") : pas d'og:image")
            return nil
        }
        return URL(string: lien, relativeTo: page)?.absoluteURL
    }

    /// Contenu de la balise `<meta property="og:image" content="…">`
    /// (attributs dans n'importe quel ordre, `name=` accepté).
    static func extraireImageApercu(html: String) -> String? {
        guard let balises = try? NSRegularExpression(pattern: "<meta\\b[^>]*>", options: .caseInsensitive) else { return nil }
        let texte = html as NSString
        for resultat in balises.matches(in: html, range: NSRange(location: 0, length: texte.length)) {
            let balise = texte.substring(with: resultat.range)
            guard let propriete = attribut("property", dans: balise) ?? attribut("name", dans: balise),
                  ["og:image", "og:image:url", "og:image:secure_url"].contains(propriete.lowercased()),
                  let contenu = attribut("content", dans: balise), !contenu.isEmpty else { continue }
            return contenu.replacingOccurrences(of: "&amp;", with: "&")
        }
        return nil
    }

    private static func attribut(_ nom: String, dans balise: String) -> String? {
        let motif = "\\b\(nom)\\s*=\\s*(\"([^\"]*)\"|'([^']*)')"
        guard let regex = try? NSRegularExpression(pattern: motif, options: .caseInsensitive),
              let m = regex.firstMatch(in: balise, range: NSRange(location: 0, length: (balise as NSString).length)) else { return nil }
        for groupe in [2, 3] {
            let r = m.range(at: groupe)
            if r.location != NSNotFound { return (balise as NSString).substring(with: r) }
        }
        return nil
    }

    private static func charger(_ url: URL, session: URLSession) async -> PhotoProduitTrouvee? {
        guard let (donnees, reponse) = try? await session.data(for: URLRequest(url: url, timeoutInterval: delai)),
              (reponse as? HTTPURLResponse)?.statusCode == 200,
              donnees.count <= tailleMaxImage,
              let image = UIImage(data: donnees), image.size.width >= 80, image.size.height >= 80 else {
            diagnostic("Image ignorée (illisible, trop petite ou refusée) : \(url.host() ?? "")")
            return nil
        }
        return PhotoProduitTrouvee(url: url, donnees: donnees)
    }
}
