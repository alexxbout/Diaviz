//
//  CalculPronostics.swift
//  diaviz
//

import Foundation

/// Pronostics glycémiques saisis avec les repas : issue réelle, justesse,
/// synthèse pour la page Analyses. Dérivation pure, testable.
///
/// Descriptif strict : compare la prédiction de l'utilisateur à ce qui s'est
/// passé, ne prédit rien et ne touche jamais à la dose.
nonisolated enum CalculPronostics {

    /// Après ce délai suivant l'heure du repas, le pronostic n'est plus
    /// modifiable : au-delà, on le corrigerait en connaissant la courbe.
    static let delaiVerrouillage: TimeInterval = 30 * 60

    /// Nombre de pronostics jugés en dessous duquel la page n'affiche pas de
    /// chiffres : trop peu de points, tout écart serait du bruit.
    static let minimumPourStats = 30

    /// Une correction juste après le repas fait partie du bolus : seules
    /// celles faites au-delà comptent comme réponse à une hyper.
    static let delaiCorrectionIgnoree: TimeInterval = 15 * 60

    /// Pic (mg/dL) qui fait une hyper, même revenue en cible — le même que
    /// le verdict « Pic élevé » du repas.
    static var picHyper: Double { AssembleurReponseRepas.picTresHautMgDl }

    static func estModifiable(heureRepas: Date, maintenant: Date) -> Bool {
        maintenant <= heureRepas.addingTimeInterval(delaiVerrouillage)
    }

    // MARK: - Issue réelle

    /// - hypo : passage sous le seuil hypo du profil, **ou** resucrage
    ///   dans la fenêtre (une hypo évitée de justesse reste une hypo vue venir) ;
    /// - hyper : pic ≥ 250, ou sortie de cible jamais revenue, **ou**
    ///   correction dans la fenêtre.
    static func issue(
        reponse: ReponseGlycemique,
        seuils: SeuilsGlycemiques,
        resucrageDansFenetre: Bool,
        correctionDansFenetre: Bool
    ) -> IssueGlycemique {
        let postRepas = reponse.pointsCgm.filter { $0.secondesDepuisRepas >= 0 }
        let minimum = postRepas.map(\.valeur).min() ?? .greatestFiniteMagnitude
        let hypo = minimum < seuils.hypoglycemie || resucrageDansFenetre
        let jamaisRevenu = reponse.valeurPic > seuils.hyperglycemie && reponse.tempsRetourCible == nil
        let hyper = reponse.valeurPic >= picHyper || jamaisRevenu || correctionDansFenetre
        switch (hypo, hyper) {
        case (true, true): return .hypoEtHyper
        case (true, false): return .hypo
        case (false, true): return .hyper
        case (false, false): return .stable
        }
    }

    /// Le pronostic est juste s'il annonçait ce qui est arrivé. Une issue
    /// « hypo et hyper » donne raison à qui annonçait l'un ou l'autre.
    static func estJuste(_ direction: DirectionPronostic, issue: IssueGlycemique) -> Bool {
        switch direction {
        case .hypo: issue.aEuHypo
        case .hyper: issue.aEuHyper
        case .stable: issue == .stable
        }
    }

    // MARK: - Synthèse

    struct Entree: Sendable {
        let id: UUID
        let heure: Date
        let direction: DirectionPronostic
        let confiance: ConfiancePronostic?
        /// `nil` tant que la fenêtre n'est pas connue (ou sans données).
        let issue: IssueGlycemique?
    }

    struct LigneDirection: Sendable, Equatable {
        let direction: DirectionPronostic
        let justes: Int
        let total: Int
    }

    struct Synthese: Sendable, Equatable {
        /// Pronostics dont l'issue est connue.
        let juges: Int
        let justes: Int
        /// Pronostics saisis dont l'issue n'est pas encore connue.
        let enAttente: Int
        /// Annoncés « stable » ou « hyper », finis en hypo — du plus récent
        /// au plus ancien.
        let hyposNonVues: [UUID]
        let parDirection: [LigneDirection]

        var assezPourStats: Bool { juges >= CalculPronostics.minimumPourStats }

        static let vide = Synthese(juges: 0, justes: 0, enAttente: 0, hyposNonVues: [], parDirection: [])
    }

    static func synthese(_ entrees: [Entree]) -> Synthese {
        let jugees = entrees.compactMap { e in e.issue.map { (e, $0) } }
        let justes = jugees.filter { estJuste($0.0.direction, issue: $0.1) }.count
        let hyposNonVues = jugees
            .filter { $0.0.direction != .hypo && $0.1.aEuHypo }
            .sorted { $0.0.heure > $1.0.heure }
            .map { $0.0.id }
        let parDirection = DirectionPronostic.allCases.map { d in
            let lignes = jugees.filter { $0.0.direction == d }
            return LigneDirection(
                direction: d,
                justes: lignes.filter { estJuste(d, issue: $0.1) }.count,
                total: lignes.count
            )
        }
        return Synthese(
            juges: jugees.count,
            justes: justes,
            enAttente: entrees.count - jugees.count,
            hyposNonVues: hyposNonVues,
            parDirection: parDirection
        )
    }
}
