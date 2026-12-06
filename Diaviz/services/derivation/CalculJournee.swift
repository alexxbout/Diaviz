//
//  CalculJournee.swift
//  diaviz
//

import Foundation

/// Assemble une `Journee` (minuit à minuit) à partir de faits déjà lus.
///
/// Pur : aucune lecture SwiftData ici (voir `ChargeurJournee`), d'où les
/// tests unitaires. Les règles sont celles du rapport médecin, qui appelle
/// les mêmes fonctions partagées (`verdictsResucrages`, `libelle`, `valeur`)
/// pour que l'écran et le PDF disent la même chose.
nonisolated enum CalculJournee {

    /// Fenêtre d'observation après une séance, alignée sur le rapport.
    static let fenetreApresSeance: TimeInterval = 6 * 3600
    /// Marge avant une séance pour rattacher un resucrage préventif.
    static let margeAvantSeance: TimeInterval = 60 * 60
    /// Au-delà, deux glycémies consécutives ne sont pas reliées.
    static let trouCapteur: TimeInterval = 20 * 60

    // MARK: Entrées

    nonisolated struct Sources: Sendable {
        /// Lectures brutes, ordre indifférent, doublons possibles.
        var lectures: [(date: Date, valeur: Int)] = []
        var injections: [InjectionSource] = []
        var repas: [RepasSource] = []
        var resucrages: [ResucrageSource] = []
        var seances: [Journee.SeanceJ] = []
        var changements: [ChangementSource] = []
        var episodes: [EpisodeSource] = []
        var diaHeures: Double = 4
        var picMinutes: Double = 75
        var bornes = BornesVerdict(hypoglycemie: 70, hyperglycemie: 180)
    }

    nonisolated struct InjectionSource: Sendable {
        let id: UUID
        let date: Date
        let type: TypeInsuline
        let dose: Double
        let repasId: UUID?
    }

    nonisolated struct RepasSource: Sendable {
        let id: UUID
        let date: Date
        let libelle: String
        let glucides: Int
        /// Insuline saisie avec le repas (repli si aucun bolus rattaché).
        let insulineSaisie: Double
    }

    nonisolated struct ResucrageSource: Sendable {
        let id: UUID
        let date: Date
        let glucides: Int
        let intention: IntentionResucrage
    }

    nonisolated struct ChangementSource: Sendable {
        let id: UUID
        let date: Date
        let parametre: ParametreSuivi
        let typeSport: String?
        let avant: Double?
        let apres: Double?
    }

    nonisolated struct EpisodeSource: Sendable {
        let id: UUID
        let titre: String
        let categorie: CategorieEpisode
        let debut: Date
        let fin: Date?
        let finPrevue: Date?
    }

    // MARK: Assemblage

    /// - Parameters:
    ///   - jour: n'importe quel instant du jour voulu.
    ///   - sources: faits lus de `jour − max(DIA, 6 h)` à `jour + 24 h`, pour
    ///     l'IOB du matin et le jugement des resucrages du soir.
    static func construire(
        jour: Date,
        sources s: Sources,
        maintenant: Date = Date(),
        calendrier: Calendar = .current
    ) -> Journee {
        let debut = calendrier.startOfDay(for: jour)
        let minuit = calendrier.date(byAdding: .day, value: 1, to: debut) ?? debut.addingTimeInterval(86_400)
        let fin = max(debut, min(minuit, maintenant))
        func dansLeJour(_ d: Date) -> Bool { d >= debut && d < minuit }

        // Glycémies dédoublonnées à la minute.
        let toutes = dedoublonner(s.lectures)
        let duJour = toutes.filter { dansLeJour($0.date) }
        let points = duJour.map { Journee.Point(date: $0.date, valeur: Double($0.valeur)) }

        var trous: [DateInterval] = []
        for (a, b) in zip(points, points.dropFirst()) where b.date.timeIntervalSince(a.date) > trouCapteur {
            trous.append(DateInterval(start: a.date, end: b.date))
        }

        // Score sur la journée calendaire (le Journal et le PDF sont en
        // minuit-minuit ; le score de l'accueil reste en 6 h-6 h).
        let score = fin > debut
            ? CalculScoreJournalier.faits(depuis: duJour, fenetre: debut...fin)
            : nil

        // Injections et IOB.
        let rapides = s.injections
            .filter { $0.type != .lente && $0.date <= maintenant }
            .map { InjectionPourIOB(heure: $0.date, dose: $0.dose) }
        var iob: [Journee.Point] = []
        var instant = debut
        while instant <= fin {
            let depuis = instant.addingTimeInterval(-s.diaHeures * 3600)
            let actives = rapides.filter { $0.heure >= depuis && $0.heure < instant }
            let v = IOBCalculateur.iob(a: instant, injections: actives, diaHeures: s.diaHeures, picMinutes: s.picMinutes)
            iob.append(.init(date: instant, valeur: (v * 100).rounded() / 100))
            instant = instant.addingTimeInterval(15 * 60)
        }

        let injections: [Journee.InjectionJ] = s.injections
            .filter { dansLeJour($0.date) }
            .sorted { $0.date < $1.date }
            .map { i in
                let type: Journee.TypeInjection
                switch i.type {
                case .lente: type = .lente
                case .rapideRepas: type = .bolus
                case .rapideCorrection: type = .correction
                }
                return .init(id: i.id, date: i.date, type: type, dose: i.dose,
                             rattacheARepas: i.type == .rapideRepas && i.repasId != nil)
            }

        // Repas, avec la somme des bolus rattachés.
        var bolusParRepas: [UUID: Double] = [:]
        for i in s.injections where i.type == .rapideRepas {
            if let id = i.repasId { bolusParRepas[id, default: 0] += i.dose }
        }
        let repas: [Journee.RepasJ] = s.repas
            .filter { dansLeJour($0.date) }
            .sorted { $0.date < $1.date }
            .map { r in
                .init(id: r.id, date: r.date, libelle: r.libelle, glucides: r.glucides,
                      bolus: bolusParRepas[r.id] ?? (r.insulineSaisie > 0 ? r.insulineSaisie : nil))
            }

        // Resucrages jugés comme dans le rapport.
        let verdicts = verdictsResucrages(
            prises: s.resucrages.map { PriseAJuger(id: $0.id.uuidString, date: $0.date, intention: $0.intention, glucides: $0.glucides) },
            seances: s.seances.map { DateInterval(start: $0.debut, end: max($0.debut, $0.fin)) },
            points: toutes.map { PointGlycemie(date: $0.date, valeur: Double($0.valeur)) },
            bornes: s.bornes,
            corrections: s.injections.filter { $0.type != .lente }.map(\.date),
            repas: s.repas.map(\.date)
        )
        let resucrages: [Journee.ResucrageJ] = s.resucrages
            .filter { dansLeJour($0.date) }
            .sorted { $0.date < $1.date }
            .map { .init(id: $0.id, date: $0.date, glucides: $0.glucides, intention: $0.intention,
                         verdict: verdicts[$0.id.uuidString]) }

        let seances = s.seances.filter { dansLeJour($0.debut) }.sorted { $0.debut < $1.debut }

        let reglages: [Journee.ReglageJ] = s.changements
            .filter { dansLeJour($0.date) }
            .sorted { $0.date < $1.date }
            .map { .init(id: $0.id, date: $0.date, libelle: libelle($0.parametre, typeSport: $0.typeSport),
                         avant: valeur($0.avant, parametre: $0.parametre),
                         apres: valeur($0.apres, parametre: $0.parametre)) }

        let episodes: [Journee.EpisodeJ] = s.episodes
            .filter { $0.debut < minuit && ($0.fin ?? maintenant) >= debut }
            .sorted { $0.debut < $1.debut }
            .map { e in
                let numero = (calendrier.dateComponents([.day], from: calendrier.startOfDay(for: e.debut), to: debut).day ?? 0) + 1
                var libelle = "Jour \(max(1, numero))"
                if let prevue = e.finPrevue, prevue > e.debut {
                    let total = max(1, Int((prevue.timeIntervalSince(e.debut) / 86_400).rounded()))
                    libelle += " sur \(total)"
                }
                return .init(id: e.id, titre: e.titre, categorie: e.categorie, debut: e.debut, fin: e.fin, jourLibelle: libelle)
            }

        return Journee(
            debut: debut, fin: fin, glycemies: points, trous: trous,
            injections: injections, repas: repas, resucrages: resucrages,
            seances: seances, reglages: reglages, episodes: episodes,
            iob: iob, score: score
        )
    }

    // MARK: Partagé avec le rapport médecin

    /// Une glycémie par minute au plus, triées.
    static func dedoublonner(_ lectures: [(date: Date, valeur: Int)]) -> [(date: Date, valeur: Int)] {
        var vues = Set<Int>()
        return lectures
            .sorted { $0.date < $1.date }
            .filter { vues.insert(Int($0.date.timeIntervalSince1970 / 60)).inserted }
    }

    /// Juge les resucrages. Le jugement d'une prise faite avant ou pendant
    /// l'effort tient compte de la fin de séance : on juge donc par groupe de
    /// même fin d'effort. Clé : `PriseAJuger.id`.
    static func verdictsResucrages(
        prises: [PriseAJuger],
        seances: [DateInterval],
        points: [PointGlycemie],
        bornes: BornesVerdict,
        corrections: [Date],
        repas: [Date]
    ) -> [String: VerdictResucrage] {
        var groupes: [Date?: [PriseAJuger]] = [:]
        for prise in prises {
            let pendant = seances.last { s in
                prise.date >= s.start.addingTimeInterval(-margeAvantSeance) && prise.date <= s.end
            }
            groupes[pendant?.end, default: []].append(prise)
        }
        var verdicts: [String: VerdictResucrage] = [:]
        for (finEffort, groupe) in groupes {
            let resultats = CalculVerdictsResucrage.juger(
                prises: groupe, points: points, bornes: bornes, finEffort: finEffort,
                correctionsInsuline: corrections, repas: repas
            )
            for r in resultats { verdicts[r.id] = r.verdict }
        }
        return verdicts
    }

    static func libelle(_ parametre: ParametreSuivi, typeSport: String?) -> String {
        switch parametre {
        case .ratioUnique:        "Ratio"
        case .ratioPetitDejeuner: "Ratio petit-déjeuner"
        case .ratioDejeuner:      "Ratio déjeuner"
        case .ratioGouter:        "Ratio goûter"
        case .ratioDiner:         "Ratio dîner"
        case .facteurCorrection:  "Facteur de correction"
        case .ratioSport:         "Ratio sport" + (typeSport.map { " (\($0))" } ?? "")
        case .fenetreEffetSport:  "Fenêtre d'effet du sport"
        }
    }

    static func valeur(_ v: Double?, parametre: ParametreSuivi) -> String {
        guard let v else { return "–" }
        let nombre = v.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
        switch parametre {
        case .facteurCorrection: return "\(nombre) mg/dL/U"
        case .fenetreEffetSport: return "\(nombre) h"
        default:                 return "1 U / \(nombre) g"
        }
    }
}
