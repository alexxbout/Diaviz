//
//  RapportMedecinDonnees.swift
//  diaviz
//

import Foundation
import SwiftData
import UIKit

// MARK: - Période

/// Durées proposées pour le rapport médecin. Le rapport couvre les `jours`
/// derniers jours civils, aujourd'hui inclus (jusqu'à l'instant de génération).
nonisolated enum PeriodeRapport: Int, CaseIterable, Identifiable, Sendable {
    case troisJours = 3
    case uneSemaine = 7
    case deuxSemaines = 14
    case unMois = 30
    case troisMois = 90

    var id: Int { rawValue }
    var jours: Int { rawValue }

    var libelleCourt: String {
        switch self {
        case .troisJours:   "3 j"
        case .uneSemaine:   "7 j"
        case .deuxSemaines: "14 j"
        case .unMois:       "1 mois"
        case .troisMois:    "3 mois"
        }
    }

    /// Le détail jour par jour fait une page par jour : on le propose par
    /// défaut jusqu'à 2 semaines, au-delà il reste activable à la main.
    var detailParDefaut: Bool { jours <= 14 }
}

/// Pages « journée » du rapport : aucune, seulement les jours marquants
/// (hypo sévère, hypo de nuit ou après le sport, changement de réglage,
/// scores extrêmes), ou toutes. Un résumé d'une ligne par jour est toujours
/// inclus.
nonisolated enum ModeDetailRapport: String, CaseIterable, Identifiable, Sendable {
    case aucun, marquants, tous

    var id: String { rawValue }

    var libelle: String {
        switch self {
        case .aucun:     "Aucun"
        case .marquants: "Jours marquants"
        case .tous:      "Tous les jours"
        }
    }

    static func parDefaut(pour periode: PeriodeRapport) -> ModeDetailRapport {
        periode.jours <= 14 ? .tous : .marquants
    }
}

/// Analyses de nuit de l'app, lues depuis les services déjà calculés
/// (B1 tendance basale, B2/B3 hypos au coucher) au moment de la génération.
struct AnalysesNuitsApp {
    let timeline: [NuitTimeline]
    let soirs: [SoirCoucher]
    let verdict: ConstatVerdictBasale?
}

// MARK: - Format échangé avec le gabarit HTML

/// Données injectées dans `RapportMedecin.html` sous `window.DONNEES`.
///
/// Le format est volontairement plat et « déjà localisé » : jours repérés
/// par leur index `j` dans la période, heures en minutes depuis minuit `m`,
/// libellés de dates déjà en français. Le gabarit n'a ainsi aucune logique
/// de fuseau horaire ni de calendrier : il met en page.
///
/// Les clés optionnelles à `nil` sont omises par `JSONEncoder` : le gabarit
/// les traite comme absentes.
nonisolated struct DonneesRapport: Encodable, Sendable {
    let meta: Meta
    let jours: [Jour]
    let repas: [RepasR]
    let injections: [InjectionR]
    let resucrages: [ResucrageR]
    let sports: [SportR]
    let parametres: [ParametreR]
    let nuits: [NuitR]
    let soirs: [SoirR]
    let verdictBasale: VerdictBasaleR?
    /// Paramètres configurés dans le profil au moment de la génération.
    let reglages: [ReglageR]
    /// Épisodes déclarés cochés « Inclure au rapport médecin » qui recoupent
    /// la période.
    let episodes: [EpisodeR]
    /// Icônes SF Symbols rendues en PNG (data URI), par clé :
    /// `repas`, `rapide`, `lente`, `correction`, `param`,
    /// `resuc:<intention>`, `sport:<type>`. Absentes → le gabarit n'affiche rien.
    let icones: [String: String]

    nonisolated struct ReglageR: Encodable, Sendable {
        let groupe: String
        let libelle: String
        let valeur: String
        /// Date du dernier changement, quand l'app la connaît.
        let depuis: String?
    }

    nonisolated struct Meta: Encodable, Sendable {
        let prenom: String
        let infos: String?
        let periode: String
        let genereLe: String
        let avecDetail: Bool
        /// `aucun`, `marquants` ou `tous`.
        let detail: String
        let bandeau: String?
    }

    nonisolated struct Score: Encodable, Sendable {
        let score: Int
        let tir: Double
        let tbr1: Double
        let tbr2: Double
        let tar1: Double
        let tar2: Double
    }

    nonisolated struct Jour: Encodable, Sendable {
        let court: String
        let long: String
        /// Glycémies du jour : `[minutes depuis minuit, mg/dL]`.
        let g: [[Int]]
        /// Score du jour tel que l'app le calcule (`CalculScoreJournalier`),
        /// `nil` si la couverture capteur est insuffisante.
        let score: Score?
        /// IOB toutes les 15 min, 96 valeurs (U).
        let iob: [Double]
        /// Niveau de charge d'activité du jour (`basse`, `normale`, `haute`).
        let charge: String?
        /// Indice de charge du jour (1 = référence personnelle).
        let chargeIndice: Double?
    }

    nonisolated struct RepasR: Encodable, Sendable {
        let j: Int
        let m: Int
        let glucides: Int
        let dose: Double?
        let libelle: String
        let contexte: String?
        /// Verdict de réponse glycémique de l'app (`bon`, `moyen`, `mauvais`).
        let verdict: String?
        /// Repas exclu des analyses par l'utilisateur.
        let exclu: Bool?
    }

    nonisolated struct InjectionR: Encodable, Sendable {
        let j: Int
        let m: Int
        /// `lente`, `repas` ou `correction`.
        let type: String
        let dose: Double
        /// `true` si le bolus est rattaché à un repas (déjà affiché avec lui).
        let repas: Bool?
        let nom: String?
    }

    nonisolated struct ResucrageR: Encodable, Sendable {
        let j: Int
        let m: Int
        let g: Int
        let intention: String
        let intentionCourte: String
        let verdict: String?
        /// Identifiant de la séance autour de laquelle la prise a eu lieu.
        let seance: String?
        /// Minutes depuis le début de cette séance (négatif = avant).
        let tSeance: Int?
    }

    nonisolated struct SportR: Encodable, Sendable {
        let id: String
        let j: Int
        let m: Int
        /// Durée d'effort déclarée (min).
        let duree: Int
        /// Durée début → fin, pauses comprises (min).
        let dureeEffective: Int
        let type: String
        let intensite: String
        /// `cardio`, `renforcement` ou `autre`.
        let categorie: String
        let iob: Double?
        let source: String?
        /// Glycémies de −30 min à fin + 6 h : `[minutes depuis le début, mg/dL]`.
        let courbe: [[Int]]
    }

    /// Nuit de la timeline B1. `j` = jour du soir (la nuit va de j à j + 1).
    nonisolated struct NuitR: Encodable, Sendable {
        let j: Int
        /// `stable`, `basse`, `haute`, `exclue` ou `sansDonnees`.
        let etat: String
        let raison: String?
        let avantChangement: Bool?
    }

    /// Soir analysé par « Hypos au coucher ». `j` = jour du soir.
    nonisolated struct SoirR: Encodable, Sendable {
        let j: Int
        let glycemie: Int
        let iob: Double?
        let correction: Double?
        let glucides: Double?
        let sport: String?
        let enHypo: Bool
        let hypoEvitee: Bool
        let rechute: Bool
        let delai: Int?
    }

    nonisolated struct VerdictBasaleR: Encodable, Sendable {
        let verdict: String
        let raison: String
    }

    /// Épisode déclaré. `jDebut` / `jFin` = jours de la période recoupés
    /// (bornés à la période), pour la bande sur la frise des jours.
    nonisolated struct EpisodeR: Encodable, Sendable {
        let titre: String
        let categorie: String
        let dates: String
        let jDebut: Int
        let jFin: Int
        let enCours: Bool
        /// Moins de 48 h ou couverture capteur sous 70 % : pas de comparaison.
        let tropCourt: Bool
        let tir: Double?
        let tirHabituel: Double?
        let rapideJour: Double?
        let rapideJourHabituel: Double?
        /// Réglages modifiés pendant l'épisode et les 48 h d'après, déjà
        /// rédigés (« Ratio dîner : 1 U / 10 g → 1 U / 8 g, le 04/12 »).
        let reglages: [String]
        let bilan: String?
    }

    nonisolated struct ParametreR: Encodable, Sendable {
        let j: Int
        let m: Int
        let libelle: String
        let avant: String
        let apres: String
    }
}

// MARK: - Assemblage depuis le hub

/// Lit le hub SwiftData et assemble les données du rapport médecin.
///
/// Réutilise les calculs de l'app plutôt que de les refaire :
/// score du jour (`CalculScoreJournalier`), verdicts de resucrage
/// (`CalculVerdictsResucrage`), IOB (`IOBCalculateur`), charge d'activité
/// (`ChargeActiveService`). Rien n'est écrit dans le hub.
enum RapportMedecinDonnees {

    /// Fenêtre d'observation après une séance, alignée sur le rapport.
    static let fenetreApresSeance: TimeInterval = 6 * 3600
    /// Marge avant une séance pour rattacher un resucrage préventif.
    static let margeAvantSeance: TimeInterval = 60 * 60

    static func construire(
        contexte: ModelContext,
        periode: PeriodeRapport,
        detail: ModeDetailRapport,
        nuitsApp: AnalysesNuitsApp? = nil,
        maintenant: Date = Date(),
        calendrier: Calendar = .current
    ) -> DonneesRapport {
        let profil = ProfilService.shared.profil
        let aujourdhui = calendrier.startOfDay(for: maintenant)
        let debut = calendrier.date(byAdding: .day, value: -(periode.jours - 1), to: aujourdhui) ?? aujourdhui
        let fin = maintenant
        let debutsJours: [Date] = (0..<periode.jours).compactMap {
            calendrier.date(byAdding: .day, value: $0, to: debut)
        }

        // Index du jour et minute dans le jour pour un instant donné.
        func position(_ date: Date) -> (j: Int, m: Int)? {
            let jourDate = calendrier.startOfDay(for: date)
            guard let j = calendrier.dateComponents([.day], from: debut, to: jourDate).day,
                  j >= 0, j < debutsJours.count else { return nil }
            return (j, Int(date.timeIntervalSince(jourDate) / 60))
        }

        // --- Lectures du hub
        let dia = profil.dureeActionInsulineHeures
        let pic = profil.insulineRapide.picActionMinutes
        let debutLecture = debut.addingTimeInterval(-max(dia, 6) * 3600)
        let finLecture = fin.addingTimeInterval(fenetreApresSeance)

        let glycemiesBrutes = (try? contexte.fetch(FetchDescriptor<GlucoseReading>(
            predicate: #Predicate { $0.date >= debutLecture && $0.date < finLecture },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        let injections = (try? contexte.fetch(FetchDescriptor<Injection>(
            predicate: #Predicate { $0.heure >= debutLecture && $0.heure < finLecture },
            sortBy: [SortDescriptor(\.heure)]
        ))) ?? []
        let repas = (try? contexte.fetch(FetchDescriptor<Repas>(
            predicate: #Predicate { $0.heure >= debutLecture && $0.heure < finLecture },
            sortBy: [SortDescriptor(\.heure)]
        ))) ?? []
        let resucrages = (try? contexte.fetch(FetchDescriptor<Resucrage>(
            predicate: #Predicate { $0.date >= debutLecture && $0.date < finLecture },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        let activites = (try? contexte.fetch(FetchDescriptor<ActiviteSportive>(
            predicate: #Predicate { $0.dateDebut >= debutLecture && $0.dateDebut < finLecture },
            sortBy: [SortDescriptor(\.dateDebut)]
        ))) ?? []
        let changements = (try? contexte.fetch(FetchDescriptor<ChangementParametre>(
            predicate: #Predicate { $0.date >= debut && $0.date < fin },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []

        // Une seule glycémie par minute : Dexcom et Apple Santé peuvent
        // livrer le même échantillon deux fois.
        var vues = Set<Int>()
        let glycemies: [(date: Date, valeur: Int)] = glycemiesBrutes.compactMap { lecture in
            let cle = Int(lecture.date.timeIntervalSince1970 / 60)
            guard vues.insert(cle).inserted else { return nil }
            return (lecture.date, lecture.valeur)
        }

        // --- Jours : glycémies, score, IOB, charge
        let rapides = injections
            .filter { $0.type != .lente }
            .map { InjectionPourIOB(heure: $0.heure, dose: $0.dose) }
        // `IOBCalculateur.iob` compte une injection future comme pleine
        // (fraction restante = 1 pour t ≤ 0) : comme `IOBService`, on ne lui
        // passe que les injections déjà faites et encore actives.
        func iobA(_ instant: Date) -> Double {
            let depuis = instant.addingTimeInterval(-dia * 3600)
            let actives = rapides.filter { $0.heure >= depuis && $0.heure < instant }
            return IOBCalculateur.iob(a: instant, injections: actives, diaHeures: dia, picMinutes: pic)
        }
        let formatCourt = formateur("EEE dd/MM")
        let formatLong = formateur("EEEE d MMMM yyyy")
        let contexteCharge = ChargeActiveService.shared.contexte

        let jours: [DonneesRapport.Jour] = debutsJours.map { debutJour in
            let finJour = min(calendrier.date(byAdding: .day, value: 1, to: debutJour) ?? debutJour, fin)
            let duJour = glycemies.filter { $0.date >= debutJour && $0.date < finJour }
            let points = duJour.map { [Int($0.date.timeIntervalSince(debutJour) / 60), $0.valeur] }
            let faits = finJour > debutJour
                ? CalculScoreJournalier.faits(depuis: duJour, fenetre: debutJour...finJour)
                : nil
            let iob: [Double] = (0..<96).map { quart in
                let instant = debutJour.addingTimeInterval(Double(quart) * 15 * 60)
                guard instant <= fin else { return 0 }
                let valeur = iobA(instant)
                return (valeur * 100).rounded() / 100
            }
            let jourCharge = contexteCharge?.jour(contenant: debutJour)
            return DonneesRapport.Jour(
                court: formatCourt.string(from: debutJour),
                long: formatLong.string(from: debutJour),
                g: points,
                score: faits.map {
                    DonneesRapport.Score(score: $0.score, tir: $0.tir, tbr1: $0.tbrLevel1, tbr2: $0.tbrLevel2,
                                         tar1: $0.tarLevel1, tar2: $0.tarLevel2)
                },
                iob: iob,
                charge: jourCharge?.niveau?.rawValue,
                chargeIndice: jourCharge?.indice.map { ($0 * 100).rounded() / 100 }
            )
        }

        // --- Repas (avec la somme des bolus qui leur sont rattachés)
        var bolusParRepas: [UUID: Double] = [:]
        for injection in injections where injection.type == .rapideRepas {
            if let id = injection.repasAssocieId { bolusParRepas[id, default: 0] += injection.dose }
        }
        let horaires = profil.horairesRepas
        let repasR: [DonneesRapport.RepasR] = repas.compactMap { unRepas in
            guard let p = position(unRepas.heure) else { return nil }
            let dose = bolusParRepas[unRepas.id] ?? (unRepas.totalInsuline > 0 ? unRepas.totalInsuline : nil)
            let contexteRepas = unRepas.evenementsAffiches.map { $0.affichage }.joined(separator: ", ")
            let verdict: String?
            switch unRepas.verdictPersiste {
            case .bon:     verdict = "bon"
            case .moyen:   verdict = "moyen"
            case .mauvais: verdict = "mauvais"
            default:       verdict = nil
            }
            return DonneesRapport.RepasR(
                j: p.j, m: p.m,
                glucides: unRepas.totalGlucides,
                dose: dose,
                libelle: unRepas.section(horaires: horaires).titre,
                contexte: contexteRepas.isEmpty ? nil : contexteRepas,
                verdict: verdict,
                exclu: unRepas.exclureDesAnalyses ? true : nil
            )
        }

        // --- Injections
        let injectionsR: [DonneesRapport.InjectionR] = injections.compactMap { injection in
            guard let p = position(injection.heure) else { return nil }
            let type: String
            switch injection.type {
            case .lente:            type = "lente"
            case .rapideRepas:      type = "repas"
            case .rapideCorrection: type = "correction"
            }
            return DonneesRapport.InjectionR(
                j: p.j, m: p.m, type: type, dose: injection.dose,
                repas: injection.repasAssocieId != nil ? true : nil,
                nom: injection.nomMedicament
            )
        }

        // --- Séances et resucrages
        let pointsVerdict = glycemies.map { PointGlycemie(date: $0.date, valeur: Double($0.valeur)) }
        let bornes = BornesVerdict(
            hypoglycemie: profil.seuilsGlycemiques.hypoglycemie,
            hyperglycemie: profil.seuilsGlycemiques.hyperglycemie
        )
        let datesCorrections = injections.filter { $0.type != .lente }.map { $0.heure }
        let datesRepas = repas.map { $0.heure }

        // Séance rattachée à une prise : de 1 h avant le début à 6 h après la fin.
        func seanceAutour(_ date: Date) -> ActiviteSportive? {
            activites.last { a in
                date >= a.dateDebut.addingTimeInterval(-margeAvantSeance)
                    && date <= a.dateFin.addingTimeInterval(fenetreApresSeance)
            }
        }

        // Le jugement d'une prise faite avant ou pendant l'effort tient compte
        // de la fin de séance : on juge donc par groupe de même fin d'effort.
        var groupes: [Date?: [PriseAJuger]] = [:]
        for resucrage in resucrages {
            let prise = PriseAJuger(id: resucrage.id.uuidString, date: resucrage.date,
                                    intention: resucrage.intention, glucides: resucrage.glucidesTotal)
            let pendant = activites.last { a in
                resucrage.date >= a.dateDebut.addingTimeInterval(-margeAvantSeance) && resucrage.date <= a.dateFin
            }
            groupes[pendant?.dateFin, default: []].append(prise)
        }
        var verdicts: [String: VerdictResucrage] = [:]
        for (finEffort, prises) in groupes {
            let resultats = CalculVerdictsResucrage.juger(
                prises: prises, points: pointsVerdict, bornes: bornes, finEffort: finEffort,
                correctionsInsuline: datesCorrections, repas: datesRepas
            )
            for resultat in resultats { verdicts[resultat.id] = resultat.verdict }
        }

        let resucragesR: [DonneesRapport.ResucrageR] = resucrages.compactMap { resucrage in
            guard let p = position(resucrage.date) else { return nil }
            let seance = seanceAutour(resucrage.date)
            return DonneesRapport.ResucrageR(
                j: p.j, m: p.m,
                g: resucrage.glucidesTotal,
                intention: resucrage.intention.rawValue,
                intentionCourte: resucrage.intention == .correctifHypo ? "correctif" : "préventif",
                verdict: verdicts[resucrage.id.uuidString]?.libelle,
                seance: seance?.id.uuidString,
                tSeance: seance.map { Int(resucrage.date.timeIntervalSince($0.dateDebut) / 60) }
            )
        }

        let sportsR: [DonneesRapport.SportR] = activites.compactMap { activite in
            guard let p = position(activite.dateDebut) else { return nil }
            let debutCourbe = activite.dateDebut.addingTimeInterval(-30 * 60)
            let finCourbe = activite.dateFin.addingTimeInterval(fenetreApresSeance)
            let courbe = glycemies
                .filter { $0.date >= debutCourbe && $0.date <= finCourbe }
                .map { [Int($0.date.timeIntervalSince(activite.dateDebut) / 60), $0.valeur] }
            let categorie: String
            switch activite.type.categorie {
            case .cardio:      categorie = "cardio"
            case .musculation: categorie = "renforcement"
            case .autre:       categorie = "autre"
            }
            let iob = activite.iobAuDebut
                ?? iobA(activite.dateDebut)
            return DonneesRapport.SportR(
                id: activite.id.uuidString,
                j: p.j, m: p.m,
                duree: activite.dureeMinutes,
                dureeEffective: max(activite.dureeMinutes, Int(activite.dateFin.timeIntervalSince(activite.dateDebut) / 60)),
                type: activite.type.rawValue,
                intensite: activite.intensite.rawValue,
                categorie: categorie,
                iob: (iob * 10).rounded() / 10,
                source: activite.source == .healthKit ? "Apple Santé" : nil,
                courbe: courbe
            )
        }

        // --- Changements de paramètres (ratios, ISF, sport)
        let parametresR: [DonneesRapport.ParametreR] = changements.compactMap { changement in
            guard let p = position(changement.date), let parametre = changement.parametre else { return nil }
            return DonneesRapport.ParametreR(
                j: p.j, m: p.m,
                libelle: libelle(parametre, typeSport: changement.typeSport),
                avant: valeur(changement.ancienneValeur, parametre: parametre),
                apres: valeur(changement.nouvelleValeur, parametre: parametre)
            )
        }

        // --- Nuits : analyses de l'app (B1 tendance basale, hypos au coucher)
        let nuitsR: [DonneesRapport.NuitR] = (nuitsApp?.timeline ?? []).compactMap { nuit in
            guard let p = position(nuit.date) else { return nil }
            let etat: String
            var raison: String?
            switch nuit.etat {
            case .valide(let categorie):
                switch categorie {
                case .stable:        etat = "stable"
                case .tendanceBasse: etat = "basse"
                case .tendanceHaute: etat = "haute"
                }
            case .exclue(let motif):
                etat = "exclue"
                raison = motif.rawValue
            case .sansDonnees:
                etat = "sansDonnees"
            case .enCours:
                return nil
            }
            return DonneesRapport.NuitR(j: p.j, etat: etat, raison: raison,
                                        avantChangement: nuit.avantChangementDose ? true : nil)
        }
        let soirsR: [DonneesRapport.SoirR] = (nuitsApp?.soirs ?? []).compactMap { soir in
            guard let p = position(soir.dateNuit) else { return nil }
            return DonneesRapport.SoirR(
                j: p.j,
                glycemie: soir.glycemie,
                iob: soir.iob.map { ($0 * 10).rounded() / 10 },
                correction: soir.correction,
                glucides: soir.glucides,
                sport: soir.sport.map { "\($0.type) \($0.dureeMinutes) min" },
                enHypo: soir.enHypo,
                hypoEvitee: soir.hypoEvitee,
                rechute: soir.rechute,
                delai: soir.delaiHypoMinutes
            )
        }
        let verdictBasale = nuitsApp?.verdict.map {
            DonneesRapport.VerdictBasaleR(verdict: $0.verdict, raison: $0.raison)
        }

        let formatJour = formateur("dd/MM/yyyy")
        let formatGeneration = formateur("dd/MM/yyyy HH:mm")
        let prenom = profil.prenom.trimmingCharacters(in: .whitespacesAndNewlines)

        #if DEMO
        let bandeau: String? = "MODE DÉMO — DONNÉES FICTIVES"
        #else
        let bandeau: String? = nil
        #endif

        return DonneesRapport(
            meta: .init(
                prenom: prenom.isEmpty ? "Patient" : prenom,
                infos: nil,
                periode: "\(formatJour.string(from: debut)) – \(formatJour.string(from: fin))",
                genereLe: formatGeneration.string(from: maintenant),
                avecDetail: detail != .aucun,
                detail: detail.rawValue,
                bandeau: bandeau
            ),
            jours: jours,
            repas: repasR,
            injections: injectionsR,
            resucrages: resucragesR,
            sports: sportsR,
            parametres: parametresR,
            nuits: nuitsR,
            soirs: soirsR,
            verdictBasale: verdictBasale,
            reglages: reglages(profil),
            episodes: episodes(contexte: contexte, debut: debut, nombreJours: debutsJours.count,
                               maintenant: maintenant, calendrier: calendrier),
            icones: icones()
        )
    }

    // MARK: - Épisodes déclarés

    private static func episodes(
        contexte: ModelContext, debut: Date, nombreJours: Int, maintenant: Date, calendrier: Calendar
    ) -> [DonneesRapport.EpisodeR] {
        let tous = (try? contexte.fetch(FetchDescriptor<EpisodeDeclare>(sortBy: [SortDescriptor(\.debut)]))) ?? []
        let bornesTous = tous.map(\.bornes)
        let actuelles = ChargeurEpisodesDeclares.reglagesActuels(ProfilService.shared.profil)
        let jour = formateur("dd/MM")
        let annee = formateur("dd/MM/yyyy")
        func index(_ d: Date) -> Int {
            calendrier.dateComponents([.day], from: debut, to: calendrier.startOfDay(for: d)).day ?? 0
        }
        return tous.compactMap { e -> DonneesRapport.EpisodeR? in
            guard e.inclureAuRapport else { return nil }
            let fin = e.fin ?? maintenant
            guard e.debut < maintenant, fin >= debut else { return nil }
            let s = ChargeurEpisodesDeclares.synthese(
                contexte, episode: e.bornes, autres: bornesTous.filter { $0.id != e.id },
                actuelles: actuelles, horaires: nil, maintenant: maintenant
            )
            let c = s.comparaison
            let reglages = s.reglages.filter(\.estChange).map { l in
                "\(FormatEpisode.libelle(l.reglage)) : \(FormatEpisode.valeur(l.avant, reglage: l.reglage)) → "
                    + "\(FormatEpisode.valeur(l.apres, reglage: l.reglage))"
                    + (l.date.map { ", le \(jour.string(from: $0))" } ?? "")
            }
            let duree = FormatEpisode.duree(fin.timeIntervalSince(e.debut))
            return DonneesRapport.EpisodeR(
                titre: e.titreAffiche,
                categorie: e.categorie.libelle,
                dates: e.fin == nil
                    ? "depuis le \(annee.string(from: e.debut)) (en cours, \(duree))"
                    : "\(annee.string(from: e.debut)) → \(annee.string(from: fin)) (\(duree))",
                jDebut: min(max(0, index(e.debut)), nombreJours - 1),
                jFin: min(max(0, index(fin)), nombreJours - 1),
                enCours: e.fin == nil,
                tropCourt: !c.comparable,
                tir: c.episode.tir.map { ($0 * 10).rounded() / 10 },
                tirHabituel: c.habituelDisponible ? c.habituel.tir.map { ($0 * 10).rounded() / 10 } : nil,
                rapideJour: c.episode.rapideParJour.map { ($0 * 10).rounded() / 10 },
                rapideJourHabituel: c.habituelDisponible ? c.habituel.rapideParJour.map { ($0 * 10).rounded() / 10 } : nil,
                reglages: reglages,
                bilan: e.bilan
            )
        }
    }

    // MARK: - Icônes

    /// Rend chaque symbole en PNG @3x, teinté, à insérer comme image.
    private static func icones() -> [String: String] {
        func uri(_ nom: String, _ couleur: UIColor) -> String? {
            let config = UIImage.SymbolConfiguration(pointSize: 30, weight: .semibold)
            guard let image = UIImage(systemName: nom, withConfiguration: config)?
                .withTintColor(couleur, renderingMode: .alwaysOriginal) else { return nil }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let rendu = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
                image.draw(at: .zero)
            }
            return rendu.pngData().map { "data:image/png;base64,\($0.base64EncodedString())" }
        }
        func hex(_ v: UInt32) -> UIColor {
            UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                    blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        }
        var d: [String: String] = [:]
        let fixes: [(String, String, UInt32)] = [
            ("repas", "fork.knife", 0x7F56D9),
            ("rapide", "syringe.fill", 0x7F56D9),
            ("correction", "syringe.fill", 0xEA580C),
            ("lente", "syringe.fill", 0x2563EB),
            ("param", "gearshape.fill", 0x111111),
        ]
        for (cle, nom, couleur) in fixes { d[cle] = uri(nom, hex(couleur)) }
        for intention in IntentionResucrage.allCases { d["resuc:" + intention.rawValue] = uri(intention.icone, hex(0xDC2626)) }
        for type in TypeSport.allCases { d["sport:" + type.rawValue] = uri(type.icone, hex(0x0369A1)) }
        return d
    }

    // MARK: - Paramètres configurés

    private static func reglages(_ profil: ProfilUtilisateur) -> [DonneesRapport.ReglageR] {
        let jour = formateur("dd/MM/yyyy")
        let heure = formateur("HH:mm")
        func nombre(_ v: Double) -> String {
            v.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
        }
        func ratio(_ v: Double?) -> String { v.map { "1 U / \(nombre($0)) g" } ?? "Non défini" }
        var l: [DonneesRapport.ReglageR] = []
        func ajoute(_ groupe: String, _ libelle: String, _ valeur: String, depuis: Date? = nil) {
            l.append(DonneesRapport.ReglageR(groupe: groupe, libelle: libelle, valeur: valeur, depuis: depuis.map { jour.string(from: $0) }))
        }

        let insuline = "Insuline"
        ajoute(insuline, "Insuline rapide", profil.insulineRapide.rawValue)
        ajoute(insuline, "Insuline lente", profil.insulineLente.rawValue)
        ajoute(insuline, "Durée d'action de la rapide", "\(nombre(profil.dureeActionInsulineHeures)) h")
        ajoute(insuline, "Intervalle minimum entre deux lentes", "\(nombre(profil.intervalleMinimumLenteEffectif)) h")

        let ratios = "Ratios et correction"
        let dates = profil.datesChangementRatioEffectives
        switch profil.modeRatio {
        case .unique:
            ajoute(ratios, "Ratio glucidique (unique)", ratio(profil.ratioUnique), depuis: dates.unique)
        case .parMoment:
            let r = profil.ratiosParMoment
            ajoute(ratios, "Ratio petit-déjeuner", ratio(r.petitDejeuner), depuis: dates.petitDejeuner)
            ajoute(ratios, "Ratio déjeuner", ratio(r.dejeuner), depuis: dates.dejeuner)
            ajoute(ratios, "Ratio goûter", ratio(r.gouter), depuis: dates.gouter)
            ajoute(ratios, "Ratio dîner", ratio(r.diner), depuis: dates.diner)
        }
        ajoute(ratios, "Facteur de correction", profil.ratioCorrection.map { "\(nombre($0)) mg/dL/U" } ?? "Non défini")

        let sport = "Sport"
        let rs = profil.ratiosSportEffectifs
        for type in TypeSport.allCases {
            if let v = rs.ratio(pour: type) { ajoute(sport, "Ratio après \(type.rawValue.lowercased())", ratio(v)) }
        }
        if !rs.aAuMoinsUnRatio { ajoute(sport, "Ratios sport", "Aucun") }
        ajoute(sport, "Fenêtre d'effet du sport", "\(nombre(rs.fenetreEffetHeures)) h")

        let reperes = "Repères"
        let s = profil.seuilsGlycemiques
        ajoute(reperes, "Seuil d'hypoglycémie", "\(nombre(s.hypoglycemie)) mg/dL")
        ajoute(reperes, "Seuil d'hyperglycémie", "\(nombre(s.hyperglycemie)) mg/dL")
        let h = profil.horairesRepas
        ajoute(reperes, "Horaires des repas",
               [h.petitDejeuner, h.dejeuner, h.gouter, h.diner].map { heure.string(from: $0) }.joined(separator: " · "))
        if let poids = profil.poidsKg { ajoute(reperes, "Poids", "\(nombre(poids)) kg") }
        if let g = profil.preferencesAvancees.glucidesResucrageRapideParDefaut {
            ajoute(reperes, "Resucrage rapide par défaut", "\(g) g")
        }
        return l
    }

    // MARK: - Libellés

    private static func formateur(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = format
        return f
    }

    private static func libelle(_ parametre: ParametreSuivi, typeSport: String?) -> String {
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

    private static func valeur(_ v: Double?, parametre: ParametreSuivi) -> String {
        guard let v else { return "–" }
        let nombre = v.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
        switch parametre {
        case .facteurCorrection: return "\(nombre) mg/dL/U"
        case .fenetreEffetSport: return "\(nombre) h"
        default:                 return "1 U / \(nombre) g"
        }
    }

    // MARK: - Page HTML

    /// Gabarit embarqué dans l'app, complété par les données.
    static func html(_ donnees: DonneesRapport) throws -> String {
        guard let url = Bundle.main.url(forResource: "RapportMedecin", withExtension: "html") else {
            throw ErreurRapport.gabaritIntrouvable
        }
        let gabarit = try String(contentsOf: url, encoding: .utf8)
        let json = try JSONEncoder().encode(donnees)
        // `</` dans une chaîne saisie (contexte de repas…) fermerait la balise
        // <script> : on l'échappe, ce qui reste du JSON valide.
        let texte = (String(data: json, encoding: .utf8) ?? "{}").replacingOccurrences(of: "</", with: "<\\/")
        return gabarit.replacingOccurrences(of: "<!--DONNEES-->", with: "<script>window.DONNEES = \(texte);</script>")
    }
}

nonisolated enum ErreurRapport: LocalizedError {
    case gabaritIntrouvable
    case rendu(String)

    var errorDescription: String? {
        switch self {
        case .gabaritIntrouvable: "Le gabarit du rapport est absent de l'app."
        case .rendu(let detail):  "La mise en page du rapport a échoué (\(detail))."
        }
    }
}
