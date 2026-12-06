//
//  ValidationValeursPubliees.swift
//  diaviz
//

import Foundation

/// Une valeur publiée par l'enseigne, retenue parce que sa source a bien été
/// consultée pendant la recherche.
nonisolated struct ValeurPubliee: Identifiable, Sendable, Equatable {
    var id: String { nom + sourceURL }
    let nom: String
    let glucides: Double
    let portion: String?
    let sourceURL: String
    let extrait: String?
    /// Photos du produit retenues (voir `imagesRetenues`).
    var images: [URL] = []
}

/// Élément sans valeur publiée retenue : listé sans chiffre, avec une raison
/// courte quand elle est connue.
nonisolated struct ElementIntrouvable: Identifiable, Sendable, Equatable {
    var id: String { nom + "|" + (raison ?? "") }
    let nom: String
    let raison: String?

    init(nom: String, raison: String? = nil) {
        self.nom = nom
        self.raison = raison
    }
}

/// Résultat contrôlé d'une recherche des valeurs publiées.
nonisolated struct ResultatValeursPubliees: Sendable, Equatable {
    let valeurs: [ValeurPubliee]
    /// Éléments sans valeur publiée trouvée : listés sans chiffre.
    let introuvables: [ElementIntrouvable]
    /// Éléments écartés par le contrôle : chiffre annoncé, mais source jamais
    /// consultée pendant la recherche (ou sans chiffre exploitable). Affichés
    /// comme introuvables, jamais avec le chiffre annoncé.
    let rejetes: [ElementIntrouvable]
    /// La limite d'utilisation des outils web a été atteinte : un élément
    /// introuvable n'a peut-être simplement pas été cherché jusqu'au bout.
    var rechercheIncomplete: Bool = false

    var totalGlucides: Double { valeurs.reduce(0) { $0 + $1.glucides } }
    var estVide: Bool { valeurs.isEmpty }
}

/// Contrôle **dans le code** de la réponse du modèle : une valeur n'est gardée
/// que si son URL source figure parmi les pages réellement renvoyées par les
/// outils de recherche et de lecture web dans la même réponse. Le modèle peut
/// se tromper ou inventer une URL ; ce contrôle ne dépend pas de lui.
nonisolated enum ValidationValeursPubliees {

    /// Forme JSON demandée au modèle.
    struct ReponseBrute: Decodable, Sendable {
        struct Item: Decodable, Sendable {
            let nom: String
            let glucides: Double?
            let portion: String?
            let sourceURL: String?
            let extrait: String?
            let images: [String]

            enum CodingKeys: String, CodingKey {
                case nom, portion, extrait, images
                case glucides = "glucides_g"
                case sourceURL = "source_url"
            }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                nom = (try? c.decode(String.self, forKey: .nom)) ?? ""
                if let nombre = try? c.decode(Double.self, forKey: .glucides) {
                    glucides = nombre
                } else if let texte = try? c.decode(String.self, forKey: .glucides) {
                    glucides = Double(texte.replacingOccurrences(of: ",", with: "."))
                } else {
                    glucides = nil
                }
                portion = try? c.decodeIfPresent(String.self, forKey: .portion)
                sourceURL = try? c.decodeIfPresent(String.self, forKey: .sourceURL)
                extrait = try? c.decodeIfPresent(String.self, forKey: .extrait)
                images = ValidationValeursPubliees.decoderImages(c, cle: .images)
            }
        }

        /// `{"nom": "…", "raison": "…"}`, ou l'ancien format : une simple
        /// chaîne, prise pour le nom.
        struct Introuvable: Decodable, Sendable {
            let nom: String
            let raison: String?

            enum CodingKeys: String, CodingKey { case nom, raison }

            init(from decoder: Decoder) throws {
                if let texte = try? decoder.singleValueContainer().decode(String.self) {
                    nom = texte
                    raison = nil
                    return
                }
                let c = try decoder.container(keyedBy: CodingKeys.self)
                nom = (try? c.decode(String.self, forKey: .nom)) ?? ""
                raison = try? c.decodeIfPresent(String.self, forKey: .raison)
            }
        }

        let items: [Item]
        let introuvables: [Introuvable]

        enum CodingKeys: String, CodingKey { case items, introuvables }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            items = (try? c.decode([Item].self, forKey: .items)) ?? []
            introuvables = (try? c.decode([Introuvable].self, forKey: .introuvables)) ?? []
        }
    }

    // MARK: - URLs consultées

    /// Toutes les URL renvoyées par les blocs `web_search_tool_result`
    /// (chaque `web_search_result`) et `web_fetch_tool_result`
    /// (`web_fetch_result`) de la réponse, à n'importe quelle profondeur.
    /// Les URL citées par le modèle dans son texte ne comptent pas.
    static func urlsConsultees(blocs: [Any]) -> Set<String> {
        var urls: Set<String> = []
        func parcourir(_ valeur: Any, dansResultat: Bool) {
            if let dict = valeur as? [String: Any] {
                let type = dict["type"] as? String
                let estResultat = dansResultat
                    || type == "web_search_tool_result" || type == "web_fetch_tool_result"
                if estResultat, type == "web_search_result" || type == "web_fetch_result",
                   let url = dict["url"] as? String, let normalisee = normaliser(url) {
                    urls.insert(normalisee)
                }
                for (_, enfant) in dict { parcourir(enfant, dansResultat: estResultat) }
            } else if let liste = valeur as? [Any] {
                for enfant in liste { parcourir(enfant, dansResultat: dansResultat) }
            }
        }
        parcourir(blocs, dansResultat: false)
        return urls
    }

    // MARK: - Limite des outils

    /// Vrai si un résultat d'outil web signale `max_uses_exceeded`, à
    /// n'importe quelle profondeur.
    static func limiteOutilsAtteinte(blocs: [Any]) -> Bool {
        func parcourir(_ valeur: Any) -> Bool {
            if let dict = valeur as? [String: Any] {
                if dict["error_code"] as? String == "max_uses_exceeded" { return true }
                return dict.values.contains(where: parcourir)
            }
            if let liste = valeur as? [Any] { return liste.contains(where: parcourir) }
            return false
        }
        return parcourir(blocs)
    }

    /// Vrai si le modèle dit lui-même avoir atteint la limite de recherche.
    static func limiteMentionnee(_ introuvables: [ElementIntrouvable]) -> Bool {
        introuvables.contains { element in
            let texte = ((element.raison ?? "") + " " + element.nom).lowercased()
            return texte.contains("limite")
        }
    }

    // MARK: - Extraction du JSON

    /// Premier objet JSON `{ … }` trouvé dans le texte final du modèle
    /// (avec ou sans bloc de code Markdown autour).
    static func extraireReponse(texte: String) -> ReponseBrute? {
        guard let debut = texte.firstIndex(of: "{"), let fin = texte.lastIndex(of: "}"), debut < fin else {
            return nil
        }
        let json = String(texte[debut...fin])
        return try? JSONDecoder().decode(ReponseBrute.self, from: Data(json.utf8))
    }

    // MARK: - Contrôle

    static func valider(
        _ reponse: ReponseBrute, urlsConsultees: Set<String>, textesLus: String = ""
    ) -> ResultatValeursPubliees {
        func images(_ brutes: [String], base: String) -> [URL] {
            imagesRetenues(brutes, urlsConsultees: urlsConsultees, textesLus: textesLus, base: URL(string: base))
        }
        var valeurs: [ValeurPubliee] = []
        var rejetes: [ElementIntrouvable] = []
        for item in reponse.items {
            let nom = item.nom.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !nom.isEmpty else { continue }
            guard let glucides = item.glucides, glucides >= 0, glucides.isFinite,
                  let url = item.sourceURL, let normalisee = normaliser(url),
                  urlsConsultees.contains(normalisee) else {
                rejetes.append(ElementIntrouvable(nom: nom, raison: Self.raisonSourceNonConsultee))
                continue
            }
            // Contrôle de recopie : le chiffre doit figurer dans l'extrait cité.
            guard let extrait = item.extrait, Self.extraitContient(glucides, extrait) else {
                rejetes.append(ElementIntrouvable(nom: nom, raison: Self.raisonRecopieNonVerifiable))
                continue
            }
            valeurs.append(ValeurPubliee(
                nom: nom,
                glucides: glucides,
                portion: item.portion?.nonVide,
                sourceURL: url.trimmingCharacters(in: .whitespacesAndNewlines),
                extrait: item.extrait?.nonVide,
                images: images(item.images, base: url)
            ))
        }
        let introuvables = reponse.introuvables.compactMap { element -> ElementIntrouvable? in
            let nom = element.nom.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !nom.isEmpty else { return nil }
            return ElementIntrouvable(nom: nom, raison: element.raison?.nonVide)
        }
        return ResultatValeursPubliees(valeurs: valeurs, introuvables: introuvables, rejetes: rejetes)
    }

    // MARK: - Photos du produit

    /// Photos par élément au plus.
    static let imagesMaxParElement = 4

    /// `images` décodé avec tolérance : liste de chaînes, ou chaîne seule.
    static func decoderImages<K: CodingKey>(_ c: KeyedDecodingContainer<K>, cle: K) -> [String] {
        if let liste = try? c.decode([String].self, forKey: cle) { return liste }
        if let seule = try? c.decode(String.self, forKey: cle) { return [seule] }
        return []
    }

    /// Une photo n'est gardée que si elle est en `https` et qu'elle vient :
    /// - du même domaine enregistrable qu'une page réellement consultée ;
    /// - ou d'un hôte cité dans le texte d'une page lue (CDN d'images
    ///   référencé par la page officielle elle-même) ;
    /// - ou si son adresse figure telle quelle dans une page lue.
    /// Une adresse relative est résolue par rapport à `base` (page source).
    /// Jamais une image prise au hasard sur le web.
    static func imagesRetenues(
        _ brutes: [String], urlsConsultees: Set<String>, textesLus: String = "", base: URL? = nil
    ) -> [URL] {
        let domaines = Set(urlsConsultees.compactMap { domaine(hote: String($0.prefix { $0 != "/" && $0 != "?" })) })
        let texteLuMinuscule = textesLus.lowercased()
        var retenues: [URL] = []
        for brute in brutes {
            let texte = brute.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !texte.isEmpty, let url = URL(string: texte, relativeTo: base)?.absoluteURL,
                  url.scheme?.lowercased() == "https",
                  let hote = url.host()?.lowercased(), !retenues.contains(url) else { continue }
            let domaineConsulte = domaine(hote: hote).map { domaines.contains($0) } ?? false
            let citee = !textesLus.isEmpty
                && (textesLus.contains(texte) || texteLuMinuscule.contains("//" + hote + "/"))
            guard domaineConsulte || citee else { continue }
            retenues.append(url)
            if retenues.count == imagesMaxParElement { break }
        }
        return retenues
    }

    /// Suffixes publics à deux niveaux les plus courants : le domaine
    /// enregistrable garde alors trois libellés (`www.exemple.co.uk` →
    /// `exemple.co.uk`).
    private static let suffixesDoubles: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "gouv.fr", "asso.fr", "com.au", "net.au", "co.nz",
        "co.jp", "com.br", "com.mx", "co.za", "com.tr", "com.cn", "co.in", "com.sg",
    ]

    /// Domaine enregistrable de l'hôte (eTLD+1, approché) :
    /// `cdn.exemple.fr` → `exemple.fr`.
    static func domaine(hote: String) -> String? {
        let libelles = hote.lowercased().split(separator: ".").map(String.init)
        guard libelles.count >= 2 else { return nil }
        let deuxDerniers = libelles.suffix(2).joined(separator: ".")
        if suffixesDoubles.contains(deuxDerniers) {
            guard libelles.count >= 3 else { return nil }
            return libelles.suffix(3).joined(separator: ".")
        }
        return deuxDerniers
    }

    /// Texte des pages lues par l'outil de lecture web (`web_fetch_result`),
    /// pour reconnaître une adresse d'image citée dans une page consultée.
    static func textesLus(blocs: [Any]) -> String {
        var morceaux: [String] = []
        func collecter(_ valeur: Any) {
            if let texte = valeur as? String { morceaux.append(texte) }
            else if let dict = valeur as? [String: Any] { dict.values.forEach(collecter) }
            else if let liste = valeur as? [Any] { liste.forEach(collecter) }
        }
        func parcourir(_ valeur: Any) {
            if let dict = valeur as? [String: Any] {
                if dict["type"] as? String == "web_fetch_result" { collecter(dict["content"] ?? "") ; return }
                dict.values.forEach(parcourir)
            } else if let liste = valeur as? [Any] {
                liste.forEach(parcourir)
            }
        }
        parcourir(blocs)
        return morceaux.joined(separator: "\n")
    }

    /// Raison affichée pour un élément écarté par le contrôle des sources.
    static let raisonSourceNonConsultee = "Source non consultée"
    /// Raison affichée quand le chiffre annoncé n'apparaît pas dans l'extrait.
    static let raisonRecopieNonVerifiable = "Recopie non vérifiable"

    /// Vrai si un nombre de l'extrait vaut `glucides` (« 42,5 », « 42.5 »,
    /// « 42 g », « 42,0 »…), à 0,05 près.
    static func extraitContient(_ glucides: Double, _ extrait: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: "\\d+(?:[.,]\\d+)?") else { return false }
        let texte = extrait as NSString
        return regex.matches(in: extrait, range: NSRange(location: 0, length: texte.length)).contains { m in
            let nombre = texte.substring(with: m.range).replacingOccurrences(of: ",", with: ".")
            guard let valeur = Double(nombre) else { return false }
            return abs(valeur - glucides) < 0.05
        }
    }

    /// Longueurs au-delà desquelles un texte du modèle est coupé à
    /// l'affichage (le modèle peut ignorer la consigne).
    static let longueurMaxNom = 60
    static let longueurMaxRaison = 80

    /// Texte coupé à `longueur` caractères, terminé par « … ».
    static func tronquer(_ texte: String, a longueur: Int) -> String {
        guard texte.count > longueur else { return texte }
        return String(texte.prefix(longueur - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Forme comparable d'une URL : schéma et `www.` ignorés, hôte en
    /// minuscules, fragment et `/` final retirés, requête conservée.
    static func normaliser(_ brute: String) -> String? {
        let texte = brute.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var composants = URLComponents(string: texte),
              let hote = composants.host?.lowercased(), !hote.isEmpty else { return nil }
        composants.fragment = nil
        let hoteSansWWW = hote.hasPrefix("www.") ? String(hote.dropFirst(4)) : hote
        var chemin = composants.percentEncodedPath
        while chemin.hasSuffix("/") { chemin.removeLast() }
        let requete = composants.percentEncodedQuery.map { "?" + $0 } ?? ""
        return hoteSansWWW + chemin + requete
    }
}

nonisolated private extension String {
    var nonVide: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
