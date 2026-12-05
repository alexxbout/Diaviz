//
//  RapportMedecinPDF.swift
//  diaviz
//

import Foundation
import PDFKit
import UIKit
import WebKit

/// Transforme la page HTML du rapport en PDF A4, entièrement sur l'appareil.
///
/// Le gabarit dessine chaque page dans un bloc de 794 × 1123 px (A4 à
/// 96 dpi). On charge la page une fois dans un `WKWebView` hors écran, puis
/// pour chaque page : on n'affiche qu'elle (`afficherPage(i)`), on la capture
/// en PDF vectoriel, et on la recopie à l'échelle A4 (595 × 842 pt) dans le
/// document final. Le texte reste sélectionnable et les courbes vectorielles.
///
/// Aucune requête réseau : le gabarit n'a aucune ressource externe et la page
/// est chargée sans URL de base.
@MainActor
final class RapportMedecinPDF: NSObject, WKNavigationDelegate {

    static let largeurPage: CGFloat = 794
    static let hauteurPage: CGFloat = 1123
    static let tailleA4 = CGSize(width: 595.2, height: 841.8)

    private var webView: WKWebView?
    private var attenteChargement: CheckedContinuation<Void, Error>?

    /// Génère le PDF. `progression` reçoit (page courante, total).
    static func generer(html: String, progression: @escaping (Int, Int) -> Void = { _, _ in }) async throws -> Data {
        let moteur = RapportMedecinPDF()
        defer { moteur.nettoyer() }
        return try await moteur.rendre(html: html, progression: progression)
    }

    private func rendre(html: String, progression: (Int, Int) -> Void) async throws -> Data {
        let configuration = WKWebViewConfiguration()
        configuration.suppressesIncrementalRendering = true
        let vue = WKWebView(
            frame: CGRect(x: 0, y: 0, width: Self.largeurPage, height: Self.hauteurPage),
            configuration: configuration
        )
        vue.navigationDelegate = self
        vue.isUserInteractionEnabled = false
        vue.scrollView.contentInsetAdjustmentBehavior = .never
        // Placée tout en dessous de la hiérarchie de la fenêtre (invisible
        // pour l'utilisateur) : un WKWebView détaché de toute fenêtre peut
        // ne jamais peindre son contenu.
        if let fenetre = Self.fenetreActive() {
            fenetre.insertSubview(vue, at: 0)
        }
        webView = vue

        try await withCheckedThrowingContinuation { (suite: CheckedContinuation<Void, Error>) in
            attenteChargement = suite
            vue.loadHTMLString(html, baseURL: nil)
        }

        let total = try await nombrePages(vue)
        guard total > 0 else { throw ErreurRapport.rendu("aucune page") }

        // Les `PDFPage` ne retiennent pas leur document : on garde les
        // documents en vie jusqu'à l'assemblage.
        var documents: [PDFDocument] = []
        var pages: [PDFPage] = []
        var liens: [[Lien]] = []
        for index in 0..<total {
            progression(index + 1, total)
            _ = try await vue.evaluateJavaScript("afficherPage(\(index))")
            // Laisse WebKit refaire la mise en page avant la capture.
            try await Task.sleep(for: .milliseconds(40))
            let reglages = WKPDFConfiguration()
            reglages.rect = CGRect(x: 0, y: 0, width: Self.largeurPage, height: Self.hauteurPage)
            let donnees = try await vue.pdf(configuration: reglages)
            guard let document = PDFDocument(data: donnees), let page = document.page(at: 0) else {
                throw ErreurRapport.rendu("page \(index + 1) illisible")
            }
            documents.append(document)
            pages.append(page)
            liens.append(Self.lire(try? await vue.evaluateJavaScript("typeof liensPage === 'function' ? liensPage(\(index)) : []")))
        }
        let signets = Self.lireSignets(try? await vue.evaluateJavaScript("typeof signets === 'function' ? signets() : []"))
        let resultat = Self.assembler(pages)
        documents.removeAll()
        return Self.ajouterNavigation(resultat, liens: liens, signets: signets)
    }

    // MARK: - Liens et signets

    /// Zone cliquable, en px dans le repère de la page HTML (origine en haut).
    struct Lien { let cadre: CGRect; let cible: Int }
    struct Signet { let titre: String; let page: Int; let enfants: [Signet] }

    private static func lire(_ valeur: Any?) -> [Lien] {
        guard let liste = valeur as? [[String: Any]] else { return [] }
        return liste.compactMap { d in
            guard let x = (d["x"] as? NSNumber)?.doubleValue, let y = (d["y"] as? NSNumber)?.doubleValue,
                  let w = (d["w"] as? NSNumber)?.doubleValue, let h = (d["h"] as? NSNumber)?.doubleValue,
                  let cible = (d["cible"] as? NSNumber)?.intValue else { return nil }
            return Lien(cadre: CGRect(x: x, y: y, width: w, height: h), cible: cible)
        }
    }

    private static func lireSignets(_ valeur: Any?) -> [Signet] {
        guard let liste = valeur as? [[String: Any]] else { return [] }
        return liste.compactMap { d in
            guard let titre = d["titre"] as? String, let page = (d["page"] as? NSNumber)?.intValue else { return nil }
            return Signet(titre: titre, page: page, enfants: lireSignets(d["enfants"]))
        }
    }

    /// Ajoute au PDF assemblé les liens internes (sommaire, « ↑ Sommaire »,
    /// jours du résumé) et les signets (parties, puis journées).
    private static func ajouterNavigation(_ donnees: Data, liens: [[Lien]], signets: [Signet]) -> Data {
        guard let document = PDFDocument(data: donnees) else { return donnees }
        let echelle = tailleA4.width / largeurPage
        func destination(_ index: Int) -> PDFDestination? {
            guard let page = document.page(at: index) else { return nil }
            return PDFDestination(page: page, at: CGPoint(x: 0, y: tailleA4.height))
        }
        for (index, zones) in liens.enumerated() {
            guard let page = document.page(at: index) else { continue }
            for zone in zones {
                guard let cible = destination(zone.cible) else { continue }
                // Repère HTML (origine en haut, px) → repère PDF (origine en bas, pt).
                let cadre = CGRect(
                    x: zone.cadre.minX * echelle,
                    y: tailleA4.height - zone.cadre.maxY * echelle,
                    width: zone.cadre.width * echelle,
                    height: zone.cadre.height * echelle
                )
                let lien = PDFAnnotation(bounds: cadre, forType: .link, withProperties: nil)
                let bordure = PDFBorder()
                bordure.lineWidth = 0
                lien.border = bordure
                lien.action = PDFActionGoTo(destination: cible)
                page.addAnnotation(lien)
            }
        }
        if !signets.isEmpty {
            let racine = PDFOutline()
            func ajouter(_ liste: [Signet], a parent: PDFOutline) {
                for signet in liste {
                    guard let cible = destination(signet.page) else { continue }
                    let entree = PDFOutline()
                    entree.label = signet.titre
                    entree.destination = cible
                    parent.insertChild(entree, at: parent.numberOfChildren)
                    ajouter(signet.enfants, a: entree)
                }
            }
            ajouter(signets, a: racine)
            document.outlineRoot = racine
        }
        return document.dataRepresentation() ?? donnees
    }

    private func nombrePages(_ vue: WKWebView) async throws -> Int {
        let valeur = try await vue.evaluateJavaScript("typeof nombrePages === 'function' ? nombrePages() : 0")
        if let nombre = valeur as? NSNumber { return nombre.intValue }
        throw ErreurRapport.rendu("script de mise en page en erreur")
    }

    /// Recopie chaque page capturée (794 × 1123 pt) dans un document A4.
    private static func assembler(_ pages: [PDFPage]) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "Diaviz — Rapport pour consultation",
            kCGPDFContextCreator as String: "Diaviz",
        ]
        let cadre = CGRect(origin: .zero, size: tailleA4)
        let echelle = tailleA4.width / largeurPage
        return UIGraphicsPDFRenderer(bounds: cadre, format: format).pdfData { contexte in
            for page in pages {
                contexte.beginPage()
                let cg = contexte.cgContext
                cg.saveGState()
                // Repère UIKit (origine en haut) → repère PDF (origine en bas).
                cg.translateBy(x: 0, y: cadre.height)
                cg.scaleBy(x: echelle, y: -echelle)
                page.draw(with: .mediaBox, to: cg)
                cg.restoreGState()
            }
        }
    }

    private func nettoyer() {
        webView?.navigationDelegate = nil
        webView?.removeFromSuperview()
        webView = nil
    }

    private static func fenetreActive() -> UIWindow? {
        let fenetres = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        return fenetres.first(where: \.isKeyWindow) ?? fenetres.first
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        attenteChargement?.resume()
        attenteChargement = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        attenteChargement?.resume(throwing: error)
        attenteChargement = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        attenteChargement?.resume(throwing: error)
        attenteChargement = nil
    }
}
