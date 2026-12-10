//
//  ValidationValeursPubliees.swift
//  diaviz
//

import Foundation

/// Une valeur publiée par l'enseigne, retenue parce que sa source a bien été
/// consultée pendant la recherche. Glucides **pour 100 g** et **par portion**
/// sont deux faits distincts : chacun n'est présent que si la source le donne
/// (et que l'extrait cité le contient).
nonisolated struct ValeurPubliee: Identifiable, Sendable, Equatable {
    var id: String { nom + sourceURL }
    let nom: String
    /// Glucides pour 100 g, tels que publiés.
    var glucides100g: Double?
    /// Glucides pour une portion (le produit tel que servi).
    var glucidesPortion: Double?
    /// Vrai si `glucidesPortion` a été calculé dans le code à partir des
    /// glucides pour 100 g et du poids de portion, tous deux publiés.
    var portionCalculee = false
    /// Libellé de la portion publié (« 1 sandwich », « moyenne »).
    var portionLibelle: String?
    /// Poids de la portion publié (g).
    var portionGrammes: Double?
    let sourceURL: String
    /// Extraits cités mot pour mot ; chaque nombre retenu figure dans l'un d'eux.
    var extraits: [String] = []
    /// Photos du produit retenues (voir `imagesRetenues`).
    var images: [URL] = []

    /// Extraits réunis, pour l'affichage et la fiche.
    var extrait: String? { extraits.isEmpty ? nil : extraits.joined(separator: " … ") }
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

    /// Total des glucides **par portion** : seule base d'un total pour un repas.
    var totalGlucides: Double { valeurs.reduce(0) { $0 + ($1.glucidesPortion ?? 0) } }
    /// Éléments retenus sans valeur par portion (seulement pour 100 g) : non
    /// comptés dans le total.
    var sansPortion: [ValeurPubliee] { valeurs.filter { $0.glucidesPortion == nil } }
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
            let glucides100g: Double?
            let glucidesPortion: Double?
            let portionLibelle: String?
            let portionGrammes: Double?
            let portionCalculee: Bool
            let sourceURL: String?
            let extraits: [String]
            let images: [String]

            enum CodingKeys: String, CodingKey {
                case nom, extrait, extraits, images
                case glucides100g = "glucides_100g"
                case glucidesPortion = "glucides_portion"
                case portionLibelle = "portion_libelle"
                case portionGrammes = "portion_g"
                case portionCalculee = "portion_calculee"
                case sourceURL = "source_url"
                // Ancien format : un seul chiffre, sans dire s'il valait pour
                // 100 g ou pour la portion. Lu comme la valeur par portion
                // (« les glucides de l'élément »), comme il était affiché.
                case glucidesAncien = "glucides_g"
                case portionAncienne = "portion"
            }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                nom = (try? c.decode(String.self, forKey: .nom)) ?? ""
                glucides100g = Self.nombre(c, .glucides100g)
                portionGrammes = Self.nombre(c, .portionGrammes)
                portionCalculee = (try? c.decode(Bool.self, forKey: .portionCalculee)) ?? false
                let portion = Self.nombre(c, .glucidesPortion)
                if portion == nil, glucides100g == nil {
                    glucidesPortion = Self.nombre(c, .glucidesAncien)
                } else {
                    glucidesPortion = portion
                }
                portionLibelle = (try? c.decodeIfPresent(String.self, forKey: .portionLibelle))
                    ?? (try? c.decodeIfPresent(String.self, forKey: .portionAncienne))
                sourceURL = try? c.decodeIfPresent(String.self, forKey: .sourceURL)
                var extraits = ValidationValeursPubliees.decoderImages(c, cle: .extraits)
                if let seul = try? c.decodeIfPresent(String.self, forKey: .extrait) { extraits.append(seul) }
                self.extraits = extraits
                images = ValidationValeursPubliees.decoderImages(c, cle: .images)
            }

            /// Nombre JSON, ou chaîne (« 42,5 »).
            private static func nombre(_ c: KeyedDecodingContainer<CodingKeys>, _ cle: CodingKeys) -> Double? {
                if let nombre = try? c.decode(Double.self, forKey: cle) { return nombre }
                if let texte = try? c.decode(String.self, forKey: cle) {
                    return Double(texte.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
                }
                return nil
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
            let annonceUnChiffre = item.glucides100g != nil || item.glucidesPortion != nil
                || (item.portionCalculee && item.portionGrammes != nil)
            guard annonceUnChiffre,
                  let url = item.sourceURL, let normalisee = normaliser(url),
                  urlsConsultees.contains(normalisee) else {
                rejetes.append(ElementIntrouvable(nom: nom, raison: Self.raisonSourceNonConsultee))
                continue
            }
            // Contrôle de recopie : chaque nombre gardé doit figurer dans un
            // extrait cité. Un nombre absent des extraits est écarté seul.
            let extraits = item.extraits.compactMap(\.nonVide)
            func recopie(_ valeur: Double?) -> Double? {
                guard let valeur, valeur >= 0, valeur.isFinite,
                      extraits.contains(where: { Self.extraitContient(valeur, $0) }) else { return nil }
                return valeur
            }
            let pour100g = recopie(item.glucides100g).flatMap { $0 <= 100 ? $0 : nil }
            let poids = recopie(item.portionGrammes).flatMap { $0 > 0 ? $0 : nil }
            // Une valeur par portion annoncée « calculée » n'est jamais reprise
            // du modèle : le calcul est refait ici, depuis deux chiffres publiés.
            var parPortion = item.portionCalculee ? nil : recopie(item.glucidesPortion)
            var calculee = false
            if parPortion == nil, let pour100g, let poids {
                parPortion = (pour100g * poids / 100 * 10).rounded() / 10
                calculee = true
            }
            guard pour100g != nil || parPortion != nil else {
                rejetes.append(ElementIntrouvable(nom: nom, raison: Self.raisonRecopieNonVerifiable))
                continue
            }
            valeurs.append(ValeurPubliee(
                nom: nom,
                glucides100g: pour100g,
                glucidesPortion: parPortion,
                portionCalculee: calculee,
                portionLibelle: item.portionLibelle?.nonVide,
                portionGrammes: poids,
                sourceURL: url.trimmingCharacters(in: .whitespacesAndNewlines),
                extraits: extraits,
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
