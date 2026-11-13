//
//  CorrelationChargeTIRService.swift
//  diaviz
//

import Foundation
import Observation
import SwiftData

/// Hypos et resucrages d'une semaine de la chronologie.
nonisolated struct BandeSemaine: Sendable, Equatable {
    let hypos: Int
    let resucragesParJour: Double
}

/// Tout ce que la page « Charge et glycémie » affiche en dehors du
/// graphique : transitions, nuits, repas jugés, ratios sport.
nonisolated struct SyntheseSuiviCharge: Sendable, Equatable {
    let transitions: SyntheseTransitions
    let nuits: [NuitLente]
    let points: [PointReglage]
    /// Valeurs actuelles (profil, dernière lente).
    let valeurs: [ReglageSuivi: Double]
    /// Lignes de « Au jour le jour », dans l'ordre d'affichage.
    let reglages: [ReglageSuivi]
    let ratiosSport: [SuiviRatioSport]
    /// Par début de semaine de la chronologie.
    let bandes: [Date: BandeSemaine]
    /// Début de « Au jour le jour » : début de la transition en cours, sinon
    /// les 7 derniers jours.
    let debutSuivi: Date

    static let vide = SyntheseSuiviCharge(
        transitions: .vide, nuits: [], points: [], valeurs: [:], reglages: [], ratiosSport: [], bandes: [:],
        debutSuivi: .distantPast
    )

    var lignes: [LigneSuivi] {
        CalculSuiviReglages.lignes(reglages: reglages, valeurs: valeurs, nuits: nuits, points: points, depuis: debutSuivi)
    }
}

/// Service de la page « Charge et glycémie » — lit le contexte partagé de
/// charge active (`ChargeActiveService`, à calculer avant), les glycémies,
/// les nuits, les repas et les réglages, puis délègue aux calculateurs
/// purs : la chronologie (`CalculCorrelationChargeTIR`), les transitions
/// (`CalculTransitionsCharge`) et le suivi des réglages
/// (`CalculSuiviReglages`).
///
/// Fait tourner `CalculAnalyseBasale` **une deuxième fois**, séparément du
/// service B1 partagé (`AnalyseBasaleService`, 14 nuits) : la page a besoin
/// des nuits de tout l'horizon de charge (90 jours).
@Observable
@MainActor
final class CorrelationChargeTIRService {

    private(set) var synthese: SyntheseCorrelationChargeTIR?

    /// Transitions et suivi des réglages — `nil` avant le premier calcul.
    private(set) var suivi: SyntheseSuiviCharge?

    /// `true` pendant le recalcul — pilote le spinner de la carte sommaire,
    /// qui reste affichée (jamais cachée) pendant ce temps.
    private(set) var enCalcul = false

    func demarrer(contexte: ModelContext) async {
        await recalculer(contexte: contexte)
    }

    /// Lecture (`LecteurHub`) et assemblage (calculateurs purs) tournent hors
    /// du thread principal : avec 90 jours de CGM, la seule lecture gelait
    /// l'onglet près d'une demi-seconde.
    func recalculer(contexte: ModelContext) async {
        enCalcul = true
        let maintenant = Date()
        let cal = Calendar.current
        let borne = cal.date(
            byAdding: .day, value: -7 * CalculCorrelationChargeTIR.nombreSemaines, to: maintenant
        ) ?? maintenant
        let borneHorizon = cal.date(
            byAdding: .day, value: -CalculChargeActive.horizonJours, to: cal.startOfDay(for: maintenant)
        ) ?? borne

        let charge = ChargeActiveService.shared.contexte ?? .vide
        let profil = ProfilService.shared.profil
        let config = configB1(borne: borneHorizon)
        let reglagesRepas = ChargeurEpisodesCharge.reglagesRepas(profil: profil)
        var valeurs = ChargeurEpisodesCharge.valeursActuelles(profil: profil)
        let ordreRatios: [MomentRatio] = profil.modeRatio == .unique ? [.unique] : [.matin, .midi, .gouter, .soir]

        let faits = await LecteurHub.lire(container: contexte.container) {
            Self.lireFaits(contexte: $0, borne: borneHorizon, reglagesRepas: reglagesRepas, config: config)
        }
        if let lente = faits.entrees.lentes.max(by: { $0.heure < $1.heure }) {
            valeurs[.lente] = lente.dose
        }
        let valeursActuelles = valeurs

        let (correlation, suivi) = await Task.detached(priority: .userInitiated) {
            let detail = CalculAnalyseBasale.analyser(entrees: faits.entrees, config: config, maintenant: maintenant)
            let glucoses = faits.glycemies.filter { $0.date >= borne }.map { (date: $0.date, valeur: $0.valeur) }
            let correlation = CalculCorrelationChargeTIR.analyser(charge: charge, glucoses: glucoses, maintenant: maintenant)
            let transitions = CalculTransitionsCharge.analyser(
                charge: charge,
                historique: faits.historique,
                seances: faits.seances,
                resucrages: faits.resucrages,
                hypos: faits.hypos,
                glycemies: faits.glycemies,
                maintenant: maintenant
            )
            let aujourdhui = cal.startOfDay(for: maintenant)
            let debutSuivi = transitions.enCours?.debut
                ?? cal.date(byAdding: .day, value: -(CalculTransitionsCharge.joursRecentsStable - 1), to: aujourdhui)
                ?? aujourdhui
            var reglages: [ReglageSuivi] = [.lente] + ordreRatios.compactMap { m in
                let r = ReglageSuivi.ratio(m)
                let utilise = valeursActuelles[r] != nil || faits.points.contains { $0.reglage == r && $0.date >= debutSuivi }
                return utilise ? r : nil
            }
            reglages += valeursActuelles.keys.compactMap { r -> String? in
                if case .ratioSport(let t) = r { return t }
                return nil
            }.sorted().map { ReglageSuivi.ratioSport($0) }
            let suivi = SyntheseSuiviCharge(
                transitions: transitions,
                nuits: ChargeurSuiviCharge.nuitsLente(detail.nightChartData),
                points: faits.points,
                valeurs: valeursActuelles,
                reglages: reglages,
                ratiosSport: CalculSuiviReglages.ratiosSport(points: faits.points, valeurs: valeursActuelles),
                bandes: Self.bandes(
                    semaines: correlation.semaines.map(\.debutSemaine), hypos: faits.hypos,
                    resucrages: faits.resucrages, maintenant: maintenant, cal: cal
                ),
                debutSuivi: debutSuivi
            )
            return (correlation, suivi)
        }.value
        synthese = correlation
        self.suivi = suivi
        enCalcul = false
    }

    nonisolated private static func bandes(
        semaines: [Date], hypos: [HypoDatee], resucrages: [Date], maintenant: Date, cal: Calendar
    ) -> [Date: BandeSemaine] {
        semaines.reduce(into: [:]) { acc, debut in
            guard let fin = cal.date(byAdding: .day, value: 7, to: debut) else { return }
            let finEffective = min(fin, maintenant)
            let jours = max(finEffective.timeIntervalSince(debut) / 86_400, 1)
            acc[debut] = BandeSemaine(
                hypos: hypos.filter { $0.date >= debut && $0.date < fin }.count,
                resucragesParJour: Double(resucrages.filter { $0 >= debut && $0 < fin }.count) / min(jours, 7)
            )
        }
    }

    // MARK: - Faits B1 (fenêtre élargie)

    private struct Faits: Sendable {
        let glycemies: [MesureGlycemie]
        let entrees: EntreesBasale
        let historique: HistoriqueReglages
        let points: [PointReglage]
        let seances: [SeanceResumee]
        let resucrages: [Date]
        let hypos: [HypoDatee]
    }

    /// Une seule lecture CGM : glycémies de l'horizon, hypos et nuits B1 sont
    /// trois vues de la même tranche, les nuits avec un jour de marge.
    nonisolated private static func lireFaits(
        contexte: ModelContext, borne: Date, reglagesRepas: ChargeurEpisodesCharge.ReglagesRepas, config: ConfigBasale
    ) -> Faits {
        let entrees = chargerEntreesB1(contexte: contexte, borne: borne)
        let lectures = entrees.lectures.filter { $0.date >= borne }
        let historique = ChargeurSuiviCharge.historique(
            lentes: entrees.lentes,
            changements: ChargeurSuiviCharge.changements(contexte),
            reglages: reglagesRepas
        )
        // La période d'avant d'une transition du début de l'horizon déborde
        // de 3 semaines.
        let borneLarge = Calendar.current.date(byAdding: .day, value: -CalculTransitionsCharge.fenetreAvantJours, to: borne) ?? borne
        return Faits(
            glycemies: lectures.map { MesureGlycemie(date: $0.date, valeur: $0.valeur) },
            entrees: entrees,
            historique: historique,
            points: ChargeurSuiviCharge.pointsRepas(contexte, depuis: borne, reglages: reglagesRepas, historique: historique),
            seances: ChargeurSuiviCharge.seances(contexte, depuis: borneLarge),
            resucrages: ChargeurFaitsCoucher.resucrages(contexte, depuis: borneLarge).map(\.heure),
            hypos: ChargeurSuiviCharge.hypos(lectures, config: config)
        )
    }

    nonisolated private static func chargerEntreesB1(contexte: ModelContext, borne: Date) -> EntreesBasale {
        let cal = Calendar.current
        // Marge zone 1 (pré-endormissement) + historique de dose, même esprit
        // que `AnalyseBasaleService.chargerEntrees` mais sur l'horizon élargi.
        let borneFaits = cal.date(byAdding: .day, value: -1, to: borne) ?? borne
        let borneDose = cal.date(byAdding: .day, value: -60, to: borne) ?? borne

        var cgmDescriptor = FetchDescriptor<GlucoseReading>(
            predicate: #Predicate { $0.date >= borneFaits },
            sortBy: [SortDescriptor(\.date, order: .forward)]
        )
        cgmDescriptor.propertiesToFetch = [\.date, \.valeur]
        let cgm = ((try? contexte.fetch(cgmDescriptor)) ?? []).map { (date: $0.date, valeur: $0.valeur) }

        let injections = (try? contexte.fetch(
            FetchDescriptor<Injection>(predicate: #Predicate { $0.heure >= borneDose })
        )) ?? []
        let lentes = injections.filter { $0.type == .lente }.map { (heure: $0.heure, dose: $0.dose) }
        let rapides = injections.filter { $0.type != .lente }.map {
            (heure: $0.heure, dose: $0.dose, correction: $0.type == .rapideCorrection || $0.motif == .correction)
        }

        let repas = ChargeurFaitsCoucher.repas(contexte, depuis: borneFaits)
        let resucrages = ChargeurFaitsCoucher.resucrages(contexte, depuis: borneFaits)

        let sports = (try? contexte.fetch(
            FetchDescriptor<ActiviteSportive>(predicate: #Predicate { $0.dateDebut >= borneFaits })
        )).map { $0.map { (debut: $0.dateDebut, dureeMin: $0.dureeMinutes) } } ?? []

        let pauses = ((try? contexte.fetch(FetchDescriptor<PeriodePause>())) ?? [])
            .filter { ($0.fin ?? Date()) >= borneFaits }
            .map { (debut: $0.debut, fin: $0.fin) }

        return EntreesBasale(
            lectures: cgm, lentes: lentes, rapides: rapides,
            repas: repas, resucrages: resucrages, sports: sports, pauses: pauses
        )
    }

    private func configB1(borne: Date) -> ConfigBasale {
        let cal = Calendar.current
        let nombreNuits = cal.dateComponents([.day], from: cal.startOfDay(for: borne), to: cal.startOfDay(for: Date())).day.map { $0 + 1 } ?? CalculChargeActive.horizonJours
        let profil = ProfilService.shared.profil
        var config = ConfigBasale(
            diaHeures: profil.dureeActionInsulineHeures,
            picMinutes: profil.insulineRapide.picActionMinutes
        )
        config.seuilHypo = Int(profil.seuilsGlycemiques.hypoglycemie)
        config.seuilHyper = Int(profil.seuilsGlycemiques.hyperglycemie)
        config.classementsManuels = profil.preferencesAvancees.classementsNuits ?? [:]
        config.fenetreNuits = nombreNuits
        return config
    }
}

#if DEBUG
extension CorrelationChargeTIRService {

    @MainActor
    static func apercu(synthese: SyntheseCorrelationChargeTIR = .mock) -> CorrelationChargeTIRService {
        let service = CorrelationChargeTIRService()
        service.synthese = synthese
        return service
    }
}

extension SyntheseCorrelationChargeTIR {

    static var mock: SyntheseCorrelationChargeTIR {
        let cal = Calendar.current
        let debut = cal.date(byAdding: .day, value: -7 * (CalculCorrelationChargeTIR.nombreSemaines - 1), to: Date()) ?? Date()
        let charges: [Double?] = [0.6, 0.9, 1.3, 1.5, 0.5, 0.4, 0.35, 1.2, 1.4, 1.0]
        let tirs: [Double?] = [62, 68, 74, 77, 58, 54, 51, 72, 76, 65]
        let scores: [Double?] = [70, 74, 80, 83, 66, 60, 58, 78, 82, 72]
        let semaines = (0..<CalculCorrelationChargeTIR.nombreSemaines).map { i in
            PointSemaineCorrelation(
                debutSemaine: cal.date(byAdding: .day, value: 7 * i, to: debut) ?? debut,
                indiceCharge: charges[i],
                tir: tirs[i],
                score: scores[i]
            )
        }
        return SyntheseCorrelationChargeTIR(semaines: semaines)
    }
}
#endif
