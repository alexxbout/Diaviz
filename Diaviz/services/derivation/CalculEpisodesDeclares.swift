//
//  CalculEpisodesDeclares.swift
//  diaviz
//

import Foundation

// MARK: - Entrées (value types, sans SwiftData)

/// Bornes d'un épisode déclaré, telles que les calculs les voient.
nonisolated struct BornesEpisode: Sendable, Equatable, Identifiable {
    let id: UUID
    let debut: Date
    /// `nil` = en cours.
    let fin: Date?
    /// `nil` = durée indéterminée.
    let finPrevue: Date?
    var titre: String = ""
    var exclureDesAnalyses: Bool = true

    /// Fin réelle, ou `maintenant` tant que l'épisode tourne.
    func finEffective(_ maintenant: Date) -> Date {
        max(debut, fin ?? maintenant)
    }

    func intervalle(_ maintenant: Date) -> DateInterval {
        DateInterval(start: debut, end: finEffective(maintenant))
    }

    func contient(_ instant: Date) -> Bool {
        instant >= debut && (fin.map { instant <= $0 } ?? true)
    }
}

nonisolated struct InjectionEpisode: Sendable, Equatable {
    let heure: Date
    let dose: Double
    let estLente: Bool
    let estCorrection: Bool
}

nonisolated struct RepasEpisode: Sendable, Equatable {
    let id: UUID
    let heure: Date
    /// Moment du repas (« Déjeuner »…) ou aliment principal.
    let libelle: String
    let glucides: Int
}

nonisolated struct ChangementReglageEpisode: Sendable, Equatable {
    let date: Date
    let cle: CleParametre
    let ancienne: Double?
    let nouvelle: Double?
}

/// Faits du hub lus autour d'un épisode. Les glycémies sont triées et
/// dédoublonnées à la minute par le chargeur ; les lentes couvrent aussi
/// l'historique d'avant (pour connaître la dose « avant »).
nonisolated struct FaitsEpisodes: Sendable, Equatable {
    var glycemies: [MesureGlycemie] = []
    var injections: [InjectionEpisode] = []
    var resucrages: [Date] = []
    var repas: [RepasEpisode] = []
    var changements: [ChangementReglageEpisode] = []
}

// MARK: - Résultats

/// Ce qu'une période (épisode, habituel, 48 h après) a donné. Tous les
/// pourcentages sont en %, les taux par jour rapportés à la durée.
nonisolated struct MesuresPeriode: Sendable, Equatable {
    var dureeJours: Double = 0
    /// Mesures présentes / attendues (une toutes les 5 min), bornée à 1.
    var couverture: Double = 0
    var mesures: Int = 0
    var tir: Double?
    var sous70: Double?
    var dessus180: Double?
    var dessus250: Double?
    var moyenne: Int?
    var scoreMoyen: Int?
    var rapideParJour: Double?
    var correctionsParJour: Double?
    var resucragesParJour: Double?
    var repas: Int = 0

    static let vide = MesuresPeriode()
}

/// Épisode face à l'habituel (les 14 jours avant, hors autres épisodes).
nonisolated struct ComparaisonEpisode: Sendable, Equatable {
    let episode: MesuresPeriode
    let habituel: MesuresPeriode
    /// Les 48 h qui suivent la fin, suivies à part : l'effet d'un traitement
    /// déborde des bornes déclarées. `nil` tant que l'épisode tourne.
    let apres: MesuresPeriode?
    /// Moins de 48 h ou couverture capteur sous 70 % : pas de comparaison
    /// chiffrée.
    let tropCourt: Bool
    /// L'habituel lui-même est trop pauvre pour servir de référence.
    let habituelDisponible: Bool

    /// Comparaison chiffrée affichable.
    var comparable: Bool { !tropCourt && habituelDisponible }
}

nonisolated enum PhaseJourEpisode: Sendable, Equatable {
    case avant, episode, apres
}

/// Un jour (06 h → 06 h) de « Jour par jour ».
nonisolated struct JourEpisode: Sendable, Equatable, Identifiable {
    let jour: Date
    /// Score du jour (100 − GRI), `nil` sous 70 % de couverture.
    let score: Int?
    let phase: PhaseJourEpisode
    var id: Date { jour }
}

/// Avancement d'un épisode en cours, pour l'accueil.
nonisolated struct AvancementEpisode: Sendable, Equatable {
    /// Jour courant, 1 le jour du début.
    let jour: Int
    /// Durée prévue en jours, `nil` si indéterminée.
    let sur: Int?
    /// 0…1, `nil` si indéterminée.
    let progression: Double?
    /// Durée prévue dépassée.
    let depasse: Bool
}

/// Plage de 3 h où l'épisode s'écarte le plus de l'habituel (médianes).
nonisolated struct PlageHoraireTouchee: Sendable, Equatable {
    let heureDebut: Int
    /// Écart moyen épisode − habituel (mg/dL).
    let ecart: Int
}

nonisolated enum ReglageEpisodeDeclare: Hashable, Sendable {
    case lente
    case parametre(CleParametre)

    var rang: Int {
        switch self {
        case .lente: return 0
        case .parametre(let c):
            switch c.parametre {
            case .ratioUnique:        return 1
            case .ratioPetitDejeuner: return 2
            case .ratioDejeuner:      return 3
            case .ratioGouter:        return 4
            case .ratioDiner:         return 5
            case .facteurCorrection:  return 6
            case .ratioSport:         return 7
            case .fenetreEffetSport:  return 8
            }
        }
    }
}

nonisolated enum EtatReglageEpisode: Sendable, Equatable {
    /// Aucun changement pendant l'épisode et les 48 h qui suivent.
    case inchange
    /// Changé, épisode toujours en cours.
    case pendantEpisode
    /// Changé et toujours à la nouvelle valeur, N jours après la fin.
    case toujoursEnPlace(jours: Int)
    /// Revenu à la valeur d'avant l'épisode.
    case revenu
}

nonisolated struct LigneReglageEpisode: Sendable, Equatable, Identifiable {
    let reglage: ReglageEpisodeDeclare
    let avant: Double?
    let apres: Double?
    /// Premier changement dans la fenêtre.
    let date: Date?
    /// Jour de l'épisode du premier changement (1 = jour du début).
    let jourEpisode: Int?
    let actuelle: Double?
    let etat: EtatReglageEpisode

    var id: ReglageEpisodeDeclare { reglage }
    var estChange: Bool { etat != .inchange }
}

nonisolated struct RepasTouche: Sendable, Equatable, Identifiable {
    let id: UUID
    let heure: Date
    let libelle: String
    let glucides: Int
    /// Plus haute glycémie dans les 4 h qui suivent.
    let pic: Int
}

// MARK: - Calculs

/// Calculs **purs** des épisodes déclarés : comparaison à l'habituel,
/// score jour par jour, journée type, réglages, repas. Descriptif strict,
/// aucune suggestion. Doc : `docs/Épisodes déclarés — Cadrage.md`.
nonisolated enum CalculEpisodesDeclares {

    /// Fenêtre de l'habituel, avant le début.
    static let joursHabituel = 14
    /// Suivi après l'arrêt, et fenêtre des réglages au-delà de la fin.
    static let apresFin: TimeInterval = 48 * 3600
    /// Sous cette durée, pas de comparaison chiffrée.
    static let dureeMinimale: TimeInterval = 48 * 3600
    /// Sous cette couverture capteur, pas de comparaison chiffrée.
    static let couvertureMinimale = 0.70
    /// Jours affichés avant l'épisode dans « Jour par jour ».
    static let joursAvant = 2
    /// Fenêtre d'un repas pour son pic.
    static let fenetreRepas: TimeInterval = 4 * 3600

    private static let jour: TimeInterval = 86_400
    private static let intervalleCGM: TimeInterval = 5 * 60

    // MARK: Fenêtres

    /// Les 14 jours avant le début, moins les autres épisodes (et leurs 48 h
    /// d'après, qui débordent eux aussi).
    static func intervallesHabituels(
        _ episode: BornesEpisode, autres: [BornesEpisode], maintenant: Date
    ) -> [DateInterval] {
        let base = DateInterval(start: episode.debut.addingTimeInterval(-Double(joursHabituel) * jour), end: episode.debut)
        let retraits = autres
            .filter { $0.id != episode.id }
            .map { a -> DateInterval in
                let fin = a.fin.map { $0.addingTimeInterval(apresFin) } ?? maintenant
                return DateInterval(start: a.debut, end: max(a.debut, fin))
            }
        return soustraire(retraits, de: [base])
    }

    /// `intervalles` privés de `retraits`. Les morceaux vides disparaissent.
    static func soustraire(_ retraits: [DateInterval], de intervalles: [DateInterval]) -> [DateInterval] {
        var reste = intervalles
        for r in retraits {
            reste = reste.flatMap { i -> [DateInterval] in
                guard r.start < i.end, r.end > i.start else { return [i] }
                var morceaux: [DateInterval] = []
                if r.start > i.start { morceaux.append(DateInterval(start: i.start, end: r.start)) }
                if r.end < i.end { morceaux.append(DateInterval(start: r.end, end: i.end)) }
                return morceaux
            }
        }
        return reste.filter { $0.duration > 0 }
    }

    /// 48 h après la fin, bornées à maintenant. `nil` tant que l'épisode
    /// tourne ou si la fin vient d'avoir lieu.
    static func intervalleApres(_ episode: BornesEpisode, maintenant: Date) -> DateInterval? {
        guard let fin = episode.fin else { return nil }
        let borne = min(fin.addingTimeInterval(apresFin), maintenant)
        guard borne > fin else { return nil }
        return DateInterval(start: fin, end: borne)
    }

    // MARK: Mesures

    static func mesurer(_ faits: FaitsEpisodes, sur intervalles: [DateInterval]) -> MesuresPeriode {
        let duree = intervalles.reduce(0) { $0 + $1.duration }
        guard duree > 0 else { return .vide }
        func dedans(_ d: Date) -> Bool { intervalles.contains { d >= $0.start && d < $0.end } }

        var m = MesuresPeriode()
        m.dureeJours = duree / jour

        let valeurs = faits.glycemies.filter { dedans($0.date) }.map(\.valeur)
        m.mesures = valeurs.count
        m.couverture = min(1, Double(valeurs.count) / max(1, duree / intervalleCGM))
        if !valeurs.isEmpty {
            let n = Double(valeurs.count)
            m.tir = Double(valeurs.count { $0 >= 70 && $0 <= 180 }) / n * 100
            m.sous70 = Double(valeurs.count { $0 < 70 }) / n * 100
            m.dessus180 = Double(valeurs.count { $0 > 180 }) / n * 100
            m.dessus250 = Double(valeurs.count { $0 > 250 }) / n * 100
            m.moyenne = Int((Double(valeurs.reduce(0, +)) / n).rounded())
        }

        let scores = intervalles.flatMap { scoresJours(faits.glycemies, sur: $0) }.compactMap { $0 }
        if !scores.isEmpty {
            m.scoreMoyen = Int((Double(scores.reduce(0, +)) / Double(scores.count)).rounded())
        }

        let jours = m.dureeJours
        let rapides = faits.injections.filter { !$0.estLente && dedans($0.heure) }
        m.rapideParJour = rapides.reduce(0) { $0 + $1.dose } / jours
        m.correctionsParJour = Double(rapides.count { $0.estCorrection }) / jours
        m.resucragesParJour = Double(faits.resucrages.count { dedans($0) }) / jours
        m.repas = faits.repas.count { dedans($0.heure) }
        return m
    }

    /// Scores des jours métaboliques (06 h → 06 h) recoupés par `intervalle`,
    /// chacun calculé sur la partie recoupée si elle dure au moins 12 h.
    private static func scoresJours(_ glycemies: [MesureGlycemie], sur intervalle: DateInterval) -> [Int?] {
        let lectures = glycemies
            .filter { $0.date >= intervalle.start && $0.date < intervalle.end }
            .map { (date: $0.date, valeur: $0.valeur) }
        var resultat: [Int?] = []
        var debutJour = ScoreService.debutJourMetabolique(pour: intervalle.start)
        while debutJour < intervalle.end {
            let finJour = debutJour.addingTimeInterval(jour)
            let debut = max(debutJour, intervalle.start), fin = min(finJour, intervalle.end)
            if fin.timeIntervalSince(debut) >= 12 * 3600 {
                resultat.append(CalculScoreJournalier.faits(depuis: lectures, fenetre: debut...fin)?.score)
            }
            debutJour = finJour
        }
        return resultat
    }

    static func estTropCourt(_ m: MesuresPeriode) -> Bool {
        m.dureeJours * jour < dureeMinimale || m.couverture < couvertureMinimale
    }

    static func comparer(
        _ episode: BornesEpisode, autres: [BornesEpisode], faits: FaitsEpisodes, maintenant: Date
    ) -> ComparaisonEpisode {
        let mesuresEpisode = mesurer(faits, sur: [episode.intervalle(maintenant)])
        let habituel = mesurer(faits, sur: intervallesHabituels(episode, autres: autres, maintenant: maintenant))
        let apres = intervalleApres(episode, maintenant: maintenant).map { mesurer(faits, sur: [$0]) }
        return ComparaisonEpisode(
            episode: mesuresEpisode,
            habituel: habituel,
            apres: apres,
            tropCourt: estTropCourt(mesuresEpisode),
            habituelDisponible: !estTropCourt(habituel)
        )
    }

    // MARK: Avancement

    static func avancement(
        _ episode: BornesEpisode, maintenant: Date, calendrier: Calendar = .current
    ) -> AvancementEpisode {
        let jours = calendrier.dateComponents(
            [.day], from: calendrier.startOfDay(for: episode.debut), to: calendrier.startOfDay(for: maintenant)
        ).day ?? 0
        guard let prevue = episode.finPrevue, prevue > episode.debut else {
            return AvancementEpisode(jour: max(1, jours + 1), sur: nil, progression: nil, depasse: false)
        }
        let total = prevue.timeIntervalSince(episode.debut)
        return AvancementEpisode(
            jour: max(1, jours + 1),
            sur: max(1, Int((total / jour).rounded())),
            progression: min(1, max(0, maintenant.timeIntervalSince(episode.debut) / total)),
            depasse: maintenant > prevue
        )
    }

    // MARK: Jour par jour

    /// Deux jours avant, les jours de l'épisode, puis les 48 h d'après (une
    /// fois l'épisode terminé). Jour métabolique 06 h → 06 h, comme le score
    /// de l'accueil.
    static func joursParJour(
        _ faits: FaitsEpisodes, episode: BornesEpisode, maintenant: Date
    ) -> [JourEpisode] {
        let lectures = faits.glycemies.map { (date: $0.date, valeur: $0.valeur) }
        let premierEpisode = ScoreService.debutJourMetabolique(pour: episode.debut)
        let dernierEpisode = ScoreService.debutJourMetabolique(pour: episode.finEffective(maintenant))
        let dernier = episode.fin.map {
            ScoreService.debutJourMetabolique(pour: $0.addingTimeInterval(apresFin - 1))
        } ?? dernierEpisode
        var resultat: [JourEpisode] = []
        var d = premierEpisode.addingTimeInterval(-Double(joursAvant) * jour)
        while d <= dernier, d <= maintenant {
            let phase: PhaseJourEpisode = d < premierEpisode ? .avant : (d <= dernierEpisode ? .episode : .apres)
            let fin = min(d.addingTimeInterval(jour), maintenant)
            let score = fin.timeIntervalSince(d) >= 3600
                ? CalculScoreJournalier.faits(depuis: lectures, fenetre: d...fin)?.score
                : nil
            resultat.append(JourEpisode(jour: d, score: score, phase: phase))
            d = d.addingTimeInterval(jour)
        }
        return resultat
    }

    /// Dates des changements de réglage (paramètres et dose de lente) dans
    /// `intervalle` — repères « Réglage modifié ».
    static func datesReglagesModifies(_ faits: FaitsEpisodes, dans intervalle: DateInterval) -> [Date] {
        let parametres = faits.changements.map(\.date)
        let lentes = paliersLente(faits.injections).dropFirst().map(\.debut)
        return (parametres + lentes).filter { intervalle.contains($0) }.sorted()
    }

    // MARK: Journée type

    /// Médiane horaire (24 valeurs, `nil` sans mesure à cette heure).
    static func journeeType(
        _ glycemies: [MesureGlycemie], sur intervalles: [DateInterval], calendrier: Calendar = .current
    ) -> [Int?] {
        var parHeure = Array(repeating: [Int](), count: 24)
        for g in glycemies where intervalles.contains(where: { g.date >= $0.start && g.date < $0.end }) {
            parHeure[calendrier.component(.hour, from: g.date)].append(g.valeur)
        }
        return parHeure.map { valeurs in
            guard !valeurs.isEmpty else { return nil }
            let triees = valeurs.sorted()
            let milieu = triees.count / 2
            return triees.count % 2 == 0 ? (triees[milieu - 1] + triees[milieu]) / 2 : triees[milieu]
        }
    }

    /// Plage de 3 h (circulaire) où l'écart moyen des médianes est le plus
    /// grand en valeur absolue. `nil` sous 15 mg/dL : pas de plage à signaler.
    static func plageLaPlusTouchee(episode: [Int?], habituel: [Int?]) -> PlageHoraireTouchee? {
        guard episode.count == 24, habituel.count == 24 else { return nil }
        var meilleure: PlageHoraireTouchee?
        for debut in 0..<24 {
            let ecarts = (0..<3).compactMap { k -> Int? in
                let h = (debut + k) % 24
                guard let e = episode[h], let u = habituel[h] else { return nil }
                return e - u
            }
            guard ecarts.count == 3 else { continue }
            let moyen = Int((Double(ecarts.reduce(0, +)) / 3).rounded())
            if abs(moyen) > abs(meilleure?.ecart ?? 0) { meilleure = PlageHoraireTouchee(heureDebut: debut, ecart: moyen) }
        }
        guard let meilleure, abs(meilleure.ecart) >= 15 else { return nil }
        return meilleure
    }

    // MARK: Réglages

    /// Paliers de dose de lente reconstitués depuis les injections (même
    /// règle que `CalculAnalyseBasale.doseHistory`).
    static func paliersLente(_ injections: [InjectionEpisode]) -> [(dose: Double, debut: Date)] {
        var paliers: [(dose: Double, debut: Date)] = []
        for l in injections.filter(\.estLente).sorted(by: { $0.heure < $1.heure }) {
            if let dernier = paliers.last, dernier.dose == l.dose { continue }
            paliers.append((dose: l.dose, debut: l.heure))
        }
        return paliers
    }

    /// Une ligne par réglage : changé pendant l'épisode ou les 48 h d'après
    /// (avant → après, date, valeur actuelle, état), puis les réglages
    /// inchangés connus de `actuelles`.
    static func reglages(
        _ faits: FaitsEpisodes,
        episode: BornesEpisode,
        actuelles: [ReglageEpisodeDeclare: Double],
        maintenant: Date,
        calendrier: Calendar = .current
    ) -> [LigneReglageEpisode] {
        let finFenetre = episode.fin.map { $0.addingTimeInterval(apresFin) } ?? maintenant
        let fenetre = DateInterval(start: episode.debut, end: max(episode.debut, finFenetre))
        var lignes: [LigneReglageEpisode] = []
        var actuellesConnues = actuelles

        func jourEpisode(_ d: Date) -> Int {
            (calendrier.dateComponents([.day], from: calendrier.startOfDay(for: episode.debut),
                                       to: calendrier.startOfDay(for: d)).day ?? 0) + 1
        }
        func etat(avant: Double?, actuelle: Double?) -> EtatReglageEpisode {
            guard let fin = episode.fin else { return .pendantEpisode }
            if let a = avant, let c = actuelle, abs(a - c) < 0.001 { return .revenu }
            let jours = calendrier.dateComponents([.day], from: calendrier.startOfDay(for: fin),
                                                  to: calendrier.startOfDay(for: maintenant)).day ?? 0
            return .toujoursEnPlace(jours: max(0, jours))
        }

        // Paramètres du profil
        let parCle = Dictionary(grouping: faits.changements.filter { fenetre.contains($0.date) }, by: \.cle)
        for (cle, changements) in parCle {
            let tries = changements.sorted { $0.date < $1.date }
            guard let premier = tries.first, let dernier = tries.last else { continue }
            let reglage = ReglageEpisodeDeclare.parametre(cle)
            let actuelle = actuelles[reglage]
                ?? faits.changements.filter { $0.cle == cle }.max(by: { $0.date < $1.date })?.nouvelle
            actuellesConnues[reglage] = actuelle
            lignes.append(LigneReglageEpisode(
                reglage: reglage, avant: premier.ancienne, apres: dernier.nouvelle,
                date: premier.date, jourEpisode: jourEpisode(premier.date),
                actuelle: actuelle, etat: etat(avant: premier.ancienne, actuelle: actuelle)
            ))
        }

        // Dose de lente
        let paliers = paliersLente(faits.injections)
        let indices = paliers.indices.filter { $0 > 0 && fenetre.contains(paliers[$0].debut) }
        if let i0 = indices.first, let i1 = indices.last {
            let avant = paliers[i0 - 1].dose
            let actuelle = actuelles[.lente] ?? paliers.last?.dose
            actuellesConnues[.lente] = actuelle
            lignes.append(LigneReglageEpisode(
                reglage: .lente, avant: avant, apres: paliers[i1].dose,
                date: paliers[i0].debut, jourEpisode: jourEpisode(paliers[i0].debut),
                actuelle: actuelle, etat: etat(avant: avant, actuelle: actuelle)
            ))
        } else if actuellesConnues[.lente] == nil, let derniere = paliers.last {
            actuellesConnues[.lente] = derniere.dose
        }

        let changes = Set(lignes.map(\.reglage))
        for (reglage, valeur) in actuellesConnues where !changes.contains(reglage) {
            lignes.append(LigneReglageEpisode(
                reglage: reglage, avant: nil, apres: nil, date: nil, jourEpisode: nil,
                actuelle: valeur, etat: .inchange
            ))
        }
        return lignes.sorted {
            if $0.estChange != $1.estChange { return $0.estChange }
            if $0.reglage.rang != $1.reglage.rang { return $0.reglage.rang < $1.reglage.rang }
            return ($0.reglage.typeSport ?? "") < ($1.reglage.typeSport ?? "")
        }
    }

    // MARK: Repas

    /// Les `nombre` repas de l'intervalle au pic le plus haut (4 h après).
    static func repasPlusTouches(
        _ faits: FaitsEpisodes, dans intervalle: DateInterval, nombre: Int = 3
    ) -> [RepasTouche] {
        faits.repas
            .filter { intervalle.contains($0.heure) }
            .compactMap { r -> RepasTouche? in
                let fin = r.heure.addingTimeInterval(fenetreRepas)
                guard let pic = faits.glycemies.filter({ $0.date >= r.heure && $0.date <= fin }).map(\.valeur).max()
                else { return nil }
                return RepasTouche(id: r.id, heure: r.heure, libelle: r.libelle, glucides: r.glucides, pic: pic)
            }
            .sorted { $0.pic > $1.pic }
            .prefix(nombre)
            .map { $0 }
    }

    // MARK: Chevauchements

    static func chevauchements(
        _ episode: BornesEpisode, autres: [BornesEpisode], maintenant: Date
    ) -> [BornesEpisode] {
        let i = episode.intervalle(maintenant)
        return autres.filter {
            $0.id != episode.id && $0.debut < i.end && $0.finEffective(maintenant) > i.start
        }
        .sorted { $0.debut < $1.debut }
    }
}

private extension ReglageEpisodeDeclare {
    nonisolated var typeSport: String? {
        if case .parametre(let c) = self { return c.typeSport }
        return nil
    }
}
