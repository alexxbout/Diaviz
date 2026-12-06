//
//  CalculFicheRepas.swift
//  diaviz
//

import Foundation

/// Une prise d'une fiche repas — un `Repas` portant `idFiche`, vu en value
/// type avec sa courbe CGM (T−1 h → T+4 h) calculée à la demande, sans la
/// borne des 45 jours de `RepasService`.
nonisolated struct PriseFiche: Identifiable, Sendable {
    /// Id du `Repas`.
    let id: UUID
    let heure: Date
    let glucides: Int
    /// Insuline réellement injectée pour ce repas (ajustements et correction
    /// compris) : c'est le fait historique, pas une dose de référence.
    let dose: Double
    /// Mesures CGM relatives à T0 (vide si aucune courbe exploitable).
    let points: [PointCgm]
    /// Verdict de la réponse si la couverture CGM suffit, `nil` sinon.
    let verdict: VerdictGlycemique?
    /// Pourquoi la courbe ne mesure pas que ce repas (`CalculExclusionsFenetre`).
    let raisonsExclusion: Set<RaisonExclusionFenetre>
    /// Repas exclu des analyses à la main, ou pendant une période exclue.
    let exclueManuellement: Bool

    init(
        id: UUID, heure: Date, glucides: Int, dose: Double, points: [PointCgm],
        verdict: VerdictGlycemique?, raisonsExclusion: Set<RaisonExclusionFenetre> = [],
        exclueManuellement: Bool = false
    ) {
        self.id = id
        self.heure = heure
        self.glucides = glucides
        self.dose = dose
        self.points = points
        self.verdict = verdict
        self.raisonsExclusion = raisonsExclusion
        self.exclueManuellement = exclueManuellement
    }

    /// Prise grisée et sortie des statistiques : mêmes exclusions que
    /// « Repas à revoir ».
    var polluee: Bool { exclueManuellement || !raisonsExclusion.isEmpty }
}

/// Une ligne du tableau des prises.
nonisolated struct LignePriseFiche: Identifiable, Sendable {
    let prise: PriseFiche
    /// Mesure la plus proche de T0 (de T−15 min à T+5 min).
    let glycemieAvant: Double?
    /// Maximum observé entre T0 et T+4 h.
    let pic: Double?
    /// Mesure la plus proche de T+3 h (± 15 min).
    let aTroisHeures: Double?
    /// Verdict `mauvais`, même lecture que les occurrences de « Repas à revoir ».
    let horsCible: Bool
    /// Courbe d'affichage, 0 → 240 min.
    let courbe: [PointCourbeRepas]

    var id: UUID { prise.id }
}

/// Synthèse d'une fiche. Médianes et plages seulement, jamais une phrase de
/// recommandation : l'écran montre ce qui s'est passé.
nonisolated struct ResumeFicheRepas: Sendable, Equatable {
    let nombrePrises: Int
    /// Prises qui entrent dans les statistiques (non polluées).
    let nombreRetenues: Int
    /// Plage des doses injectées sur les prises retenues — historique, pas
    /// une consigne. `nil` sans prise retenue avec dose.
    let doseMin: Double?
    let doseMax: Double?
    let medianeAvant: Double?
    let medianePic: Double?
    let medianeTroisHeures: Double?
    let glucidesMin: Int?
    let glucidesMax: Int?
}

nonisolated enum CalculFicheRepas {

    static let fenetreAffichageMinutes = 240

    /// Lignes triées de la plus récente à la plus ancienne.
    static func lignes(_ prises: [PriseFiche]) -> [LignePriseFiche] {
        prises.sorted { $0.heure > $1.heure }.map(ligne)
    }

    static func ligne(_ prise: PriseFiche) -> LignePriseFiche {
        let points = prise.points
        let postRepas = points.filter {
            $0.secondesDepuisRepas >= 0 && $0.secondesDepuisRepas <= Double(fenetreAffichageMinutes) * 60
        }
        return LignePriseFiche(
            prise: prise,
            glycemieAvant: plusProche(de: 0, dans: points, avant: 15 * 60, apres: 5 * 60),
            pic: postRepas.map(\.valeur).max(),
            aTroisHeures: plusProche(de: 3 * 3600, dans: points, avant: 15 * 60, apres: 15 * 60),
            horsCible: prise.verdict == .mauvais,
            courbe: postRepas.map {
                PointCourbeRepas(minutes: Int($0.secondesDepuisRepas / 60), glycemie: $0.valeur)
            }
        )
    }

    static func resume(_ prises: [PriseFiche]) -> ResumeFicheRepas {
        let lignesRetenues = prises.filter { !$0.polluee }.map(ligne)
        let doses = lignesRetenues.map(\.prise.dose).filter { $0 > 0 }
        let glucides = lignesRetenues.map(\.prise.glucides)
        return ResumeFicheRepas(
            nombrePrises: prises.count,
            nombreRetenues: lignesRetenues.count,
            doseMin: doses.min(),
            doseMax: doses.max(),
            medianeAvant: mediane(lignesRetenues.compactMap(\.glycemieAvant)),
            medianePic: mediane(lignesRetenues.compactMap(\.pic)),
            medianeTroisHeures: mediane(lignesRetenues.compactMap(\.aTroisHeures)),
            glucidesMin: glucides.min(),
            glucidesMax: glucides.max()
        )
    }

    static func mediane(_ valeurs: [Double]) -> Double? {
        guard !valeurs.isEmpty else { return nil }
        let triees = valeurs.sorted()
        let milieu = triees.count / 2
        return triees.count.isMultiple(of: 2) ? (triees[milieu - 1] + triees[milieu]) / 2 : triees[milieu]
    }

    /// Mesure la plus proche de `cible` (secondes depuis T0) dans
    /// [cible − avant, cible + apres], `nil` si aucune.
    static func plusProche(
        de cible: TimeInterval, dans points: [PointCgm], avant: TimeInterval, apres: TimeInterval
    ) -> Double? {
        points
            .filter { $0.secondesDepuisRepas >= cible - avant && $0.secondesDepuisRepas <= cible + apres }
            .min { abs($0.secondesDepuisRepas - cible) < abs($1.secondesDepuisRepas - cible) }?
            .valeur
    }
}
