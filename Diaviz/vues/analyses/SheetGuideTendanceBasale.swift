//
//  SheetGuideTendanceBasale.swift
//  diaviz
//

import SwiftUI
import Charts

/// Notice de l'analyse « Tendance basale » (B1) — ouverte depuis le bouton
/// en pied de la page. Premier client du format commun `FeuilleNotice`.
///
/// Chaque règle décrite ici est celle de `CalculAnalyseBasale` /
/// `ConstatVerdictBasale` : les seuils sont lus dans `ConfigBasale` plutôt
/// que recopiés, pour que la notice ne puisse pas dériver du calcul.
/// Courbes d'exemple fabriquées — aucune donnée personnelle n'est lue.
struct SheetGuideTendanceBasale: View {

    private let config = ConfigBasale()
    private var seuilsProfil: (hypo: Int, hyper: Int) {
        let s = ProfilService.shared.profil.seuilsGlycemiques
        return (Int(s.hypoglycemie), Int(s.hyperglycemie))
    }

    var body: some View {
        FeuilleNotice(enBref: """
        L'analyse regarde votre glycémie **la nuit, quand seule la lente agit**. \
        Sur vos \(config.nuitsRecence) dernières nuits exploitables, elle dit si la courbe \
        reste stable, descend vers l'hypo ou monte vers l'hyper.
        """) {
            sectionFenetre
            sectionNuit
            sectionVerdict
            sectionExclusions
            sectionLimites
        }
    }

    // MARK: - 1. Ce qui est mesuré

    private var sectionFenetre: some View {
        SectionNotice("Ce qui est mesuré : la nuit profonde", texte: """
        La basale ne se lit que quand **rien d'autre n'agit** : dîner digéré, \
        plus d'insuline rapide active, pas encore de montée d'aube. Cette \
        fenêtre, la **nuit profonde**, démarre **2 h après votre lente** et \
        s'arrête à **\(config.dawnHeure) h**. Si la courbe reste plate, elle est \
        prolongée jusqu'à \(Int(config.extensionDawnMaxH)) h de plus, et coupée dès que \
        la montée d'aube commence.
        """) {
            SchemaNuitBasale()
            LegendeZonesNuit()
            LegendeSchemaNotice("Exemple fabriqué, lente à 22 h. Seule la nuit profonde (teinte indigo) est mesurée ; le reste sert de contexte. La droite pointillée résume la courbe sur la fenêtre : c'est elle qu'on mesure.")
        }
    }

    // MARK: - 2. Classement d'une nuit

    private var sectionNuit: some View {
        let s = seuilsProfil
        let seuil = Int(config.seuilDeriveStable)
        return SectionNotice("Comment une nuit est classée", texte: """
        On trace la droite qui résume la courbe de la nuit profonde (pas la \
        simple différence entre deux mesures). Sa variation sur la fenêtre est \
        la **dérive**. Chaque nuit reçoit un des trois statuts de la frise.
        """) {
            CasNuit(
                etiquette: EtiquetteNotice(titre: "Concluante", icone: "checkmark", couleur: .green),
                points: CourbeGuide.stable, tendance: (126, 118), seuilAffiche: nil,
                couleur: .green,
                texte: "Dérive de moins de \(seuil) mg/dL, aucune hypo. Une baisse plus forte qui reste loin de votre seuil hypo (\(s.hypo) mg/dL) compte aussi comme concluante."
            )
            CasNuit(
                etiquette: EtiquetteNotice(titre: "Dérive descendante", icone: "arrow.down.right", couleur: .orange),
                points: CourbeGuide.descendante, tendance: (142, 80), seuilAffiche: s.hypo,
                couleur: .orange,
                texte: "La glycémie perd plus de \(seuil) mg/dL **et** s'approche de votre seuil hypo (à \(Int(CalculAnalyseBasale.margeProcheSeuilParDefaut)) mg/dL près)."
            )
            CasNuit(
                etiquette: EtiquetteNotice(titre: "Dérive montante", icone: "arrow.up.right", couleur: .orange),
                points: CourbeGuide.ascendante, tendance: (122, 180), seuilAffiche: s.hyper,
                couleur: .orange,
                texte: "La glycémie gagne plus de \(seuil) mg/dL **et** s'approche de votre seuil hyper (\(s.hyper) mg/dL). Une hyper en pleine nuit, sans dîner copieux ni rebond d'hypo pour l'expliquer, suffit aussi, même corrigée."
            )
            CasNuit(
                etiquette: EtiquetteNotice(titre: "Hypo", icone: "arrow.down.right", couleur: .red),
                points: CourbeGuide.hypo, tendance: nil, seuilAffiche: s.hypo,
                couleur: .red,
                texte: "Au moins \(Int(config.dureeMinEpisodeHypoMin)) min sous \(s.hypo) mg/dL (dès la première mesure sous \(config.seuilSevere)) entre l'endormissement et le réveil, sans insuline rapide encore active pour l'expliquer. Compte même si la courbe paraît plate ensuite : la stabilité venait du resucrage. Un passage plus bref reste visible sur la courbe mais ne compte pas."
            )
        }
    }

    // MARK: - 3. Verdict

    private var sectionVerdict: some View {
        let k = config.nuitsRecence
        return SectionNotice("Comment le verdict est rendu", texte: """
        Le verdict porte sur vos **\(k) dernières nuits exploitables**, jamais \
        sur toute la période : une alerte ne reste pas figée quand la \
        situation change.
        """) {
            VStack(alignment: .leading, spacing: 14) {
                ExempleVerdict(
                    nuits: [.concluante, .concluante, .descendante, .concluante, .concluante],
                    etiquette: EtiquetteNotice(titre: "Stable", icone: "checkmark.circle.fill", couleur: .green),
                    texte: "Une dérive isolée ne suffit pas."
                )
                ExempleVerdict(
                    nuits: [.concluante, .descendante, .descendante, .concluante, .descendante],
                    etiquette: EtiquetteNotice(titre: "Tendance basse observée", icone: "arrow.down.right", couleur: .red),
                    texte: "3 dérives descendantes sur \(k)."
                )
                ExempleVerdict(
                    nuits: [.concluante, .concluante, .hypo, .concluante, .concluante],
                    etiquette: EtiquetteNotice(titre: "Tendance basse observée", icone: "arrow.down.right", couleur: .red),
                    texte: "**Une seule nuit avec hypo suffit**, comme une hypo qui rechute après resucrage. Le risque n'est pas symétrique : c'est voulu."
                )
                ExempleVerdict(
                    nuits: [.montante, .concluante, .montante, .montante, .concluante],
                    etiquette: EtiquetteNotice(titre: "Tendance haute observée", icone: "arrow.up.right", couleur: .orange),
                    texte: "3 dérives montantes sur \(k)."
                )
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                RegleNotice(
                    icone: "arrow.up.forward.circle.fill", couleur: .green,
                    titre: "En amélioration",
                    detail: "Sur les \(config.fenetreNuits) dernières nuits, au moins 3 dérivaient dans le même sens, mais les \(k) plus récentes n'en montrent plus."
                )
                RegleNotice(
                    icone: "hourglass", couleur: .secondary,
                    titre: "Pas encore de verdict",
                    detail: "Moins de \(ConstatVerdictBasale.nuitsMinimales) nuits exploitables."
                )
                RegleNotice(
                    icone: "circle.dashed", couleur: .cyan,
                    titre: "Nouvelle dose en observation",
                    detail: "Après un changement de dose de lente, les nuits d'avant ne comptent plus et les \(config.nuitsObservationApresChangement) premières nuits à la nouvelle dose sont en observation, le temps qu'elle s'installe."
                )
            }
        }
    }

    // MARK: - 4. Exclusions

    private var sectionExclusions: some View {
        SectionNotice("Pourquoi une nuit est écartée", texte: """
        Une nuit dont la glycémie bouge pour une autre raison que la basale ne \
        dit rien de la basale : elle est écartée, avec son motif. **Exception** : \
        une hypo ou une hyper non expliquée compte quand même dans le verdict, \
        même si la dérive n'est pas mesurable.
        """) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(motifs) { motif in
                    RegleNotice(icone: motif.icone, couleur: .orange, titre: motif.titre, detail: motif.detail)
                }
            }
        }
    }

    private var motifs: [MotifGuide] {
        let iob = config.seuilIOBResiduel.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR")))
        let repas = ProfilService.shared.profil.preferencesAvancees.seuilRepasCopieuxNuit
            ?? ConfigBasale.seuilRepasCopieuxParDefaut
        let rebond = Int(config.fenetreRebondMin)
        return [
            MotifGuide(RaisonExclusion.pasDeLente, "Pas de lente saisie ce soir-là : aucun repère pour placer la fenêtre.", "syringe"),
            MotifGuide(RaisonExclusion.bolusCorrection, "Une rapide de correction a été prise dans la fenêtre.", "syringe.fill"),
            MotifGuide(RaisonExclusion.iobResiduel, "Plus de \(iob) u de rapide encore active au début de la nuit profonde.", "drop.fill"),
            MotifGuide(RaisonExclusion.bolusNonCorrectif, "Une rapide de repas ou de collation dans la fenêtre.", "cross.vial"),
            MotifGuide(RaisonExclusion.repasCopieux, "Plus de \(repas) g de glucides dans les \(Int(config.fenetreDigestionH)) h avant ou pendant la fenêtre : la digestion fait monter en pleine nuit. Seuil réglable dans Profil.", "fork.knife"),
            MotifGuide(RaisonExclusion.resucrage, "Des glucides pris dans la fenêtre, même en prévention.", "cross.case.fill"),
            MotifGuide(RaisonExclusion.rebondPostHypo, "La fenêtre démarre moins de \(rebond / 60) h \(rebond % 60) après une hypo : la glycémie redescend de son rebond.", "arrow.uturn.down"),
            MotifGuide(RaisonExclusion.chaotique, "Courbe trop irrégulière pour qu'une tendance veuille dire quelque chose.", "waveform.path"),
            MotifGuide(RaisonExclusion.cgmIncomplet, "Moins de 80 % des mesures attendues sur la fenêtre.", "wifi.slash"),
            MotifGuide(RaisonExclusion.dureeInsuffisante, "Fenêtre de moins de 1 h 30, par exemple avec une lente très tardive.", "timer"),
            MotifGuide(RaisonExclusion.modePause, "Nuit en pause ou couverte par un épisode déclaré exclu des analyses.", "pause.circle"),
            MotifGuide(RaisonExclusion.classementManuel, "Vous avez écarté cette nuit vous-même.", "hand.raised"),
        ]
    }

    // MARK: - 5. Limites

    private var sectionLimites: some View {
        SectionNotice("Ce que cette analyse ne dit pas") {
            VStack(alignment: .leading, spacing: 8) {
                PointNotice("Elle ne propose jamais de dose. Elle décrit ce qui s'est passé.")
                PointNotice("Elle n'explique pas **pourquoi** une nuit dérive. Elle constate la dérive et écarte les causes qu'elle sait identifier.")
                PointNotice("Elle ne regarde pas l'endormissement ni les corrections du soir : c'est le sujet de « Hypos au coucher ».")
                PointNotice("Elle ne mesure pas la montée d'aube : la fenêtre s'arrête avant, exprès.")
                PointNotice("Sa qualité dépend de la saisie : une lente, une rapide ou un resucrage oublié peut fausser une nuit.")
            }
        }
    }
}

// MARK: - Motifs d'exclusion

private struct MotifGuide: Identifiable {
    let titre: String
    let detail: String
    let icone: String
    var id: String { titre }

    /// Le titre est le libellé affiché sur la page (`RaisonExclusion.rawValue`).
    init(_ raison: RaisonExclusion, _ detail: String, _ icone: String) {
        self.titre = raison.rawValue
        self.detail = detail
        self.icone = icone
    }
}

// MARK: - Schéma de la nuit

/// Nuit d'exemple, grille 21 h → 07 h (x en heures depuis 21 h). Les zones
/// reprennent les couleurs du graphique de la page (`NightZone`).
private struct SchemaNuitBasale: View {

    // Lente à 22 h (x = 1) → endormissement 22 h–00 h, nuit profonde
    // 00 h–04 h, aube 04 h–06 h.
    private static let lente = 1.0
    private static let debutProfonde = 3.0
    private static let finProfonde = 7.0
    private static let finAube = 9.0

    /// Une mesure toutes les 30 min, de 21 h à 07 h — valeurs choisies pour
    /// illustrer, pas mesurées.
    private static let valeurs: [Double] = [
        165, 172, 168, 158, 148, 140, 134, 130, 128, 126, 125,
        123, 122, 121, 120, 124, 132, 140, 148, 155, 160,
    ]

    var body: some View {
        Chart {
            RectangleMark(xStart: .value("d", Self.lente), xEnd: .value("f", Self.debutProfonde))
                .foregroundStyle(NightZone.endormissement.couleur.opacity(0.18))
            RectangleMark(xStart: .value("d", Self.debutProfonde), xEnd: .value("f", Self.finProfonde))
                .foregroundStyle(NightZone.nuitProfonde.couleur.opacity(0.28))
            RectangleMark(xStart: .value("d", Self.finProfonde), xEnd: .value("f", Self.finAube))
                .foregroundStyle(NightZone.dawnPhenomenon.couleur.opacity(0.18))

            ForEach(Array(Self.valeurs.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("h", Double(i) * 0.5), y: .value("mg/dL", v), series: .value("s", "courbe"))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Color(.systemGray))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            }

            // Droite de tendance sur la nuit profonde.
            LineMark(x: .value("h", Self.debutProfonde), y: .value("mg/dL", 131.0), series: .value("s", "tendance"))
                .foregroundStyle(NightZone.nuitProfonde.couleur)
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
            LineMark(x: .value("h", Self.finProfonde), y: .value("mg/dL", 119.0), series: .value("s", "tendance"))
                .foregroundStyle(NightZone.nuitProfonde.couleur)
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))

            RuleMark(x: .value("lente", Self.lente))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                .annotation(position: .top, alignment: .center) {
                    Label("Lente", systemImage: "syringe")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
        }
        .chartXScale(domain: 0...10)
        .chartYScale(domain: 90...190)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [Self.lente, Self.debutProfonde, Self.finProfonde, Self.finAube]) { valeur in
                AxisGridLine()
                AxisValueLabel {
                    if let x = valeur.as(Double.self) {
                        Text(Self.heure(x))
                    }
                }
            }
        }
        .frame(height: 140)
        .accessibilityElement()
        .accessibilityLabel("Schéma d'une nuit : lente à 22 heures, endormissement jusqu'à minuit, nuit profonde de minuit à 4 heures, aube ensuite.")
    }

    private static func heure(_ x: Double) -> String {
        let h = (21 + Int(x.rounded())) % 24
        return String(format: "%02dh", h)
    }
}

/// Légende des zones, mêmes icônes et couleurs que la barre de la page.
private struct LegendeZonesNuit: View {
    private let zones: [NightZone] = [.endormissement, .nuitProfonde, .dawnPhenomenon]

    private func libelle(_ zone: NightZone) -> String {
        switch zone {
        case .endormissement: "Endormissement · 2 h, non mesuré"
        case .nuitProfonde:   "Nuit profonde · mesurée"
        default:              "Aube · non mesurée"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(zones, id: \.self) { zone in
                HStack(spacing: 8) {
                    Image(systemName: zone.icone)
                        .font(.caption2)
                        .foregroundStyle(zone.couleur)
                        .frame(width: 16)
                    Text(libelle(zone))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Cas d'une nuit

private struct CasNuit: View {
    let etiquette: EtiquetteNotice
    let points: [Double]
    /// Début / fin de la droite de tendance sur la zone mesurée.
    let tendance: (Double, Double)?
    /// Seuil hypo ou hyper à tracer, s'il éclaire le cas.
    let seuilAffiche: Int?
    let couleur: Color
    let texte: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            etiquette
            CourbeGuide(points: points, tendance: tendance, seuil: seuilAffiche, teinte: couleur)
            Text(markdownNotice: texte)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }
}

/// Mini-courbe fabriquée pour illustrer un cas — **aucune donnée réelle**.
/// La zone mesurée (nuit profonde) est teintée.
private struct CourbeGuide: View {

    let points: [Double]
    let tendance: (Double, Double)?
    let seuil: Int?
    let teinte: Color

    private static let zone = 0.3...0.75

    var body: some View {
        Chart {
            RectangleMark(xStart: .value("d", Self.zone.lowerBound), xEnd: .value("f", Self.zone.upperBound))
                .foregroundStyle(teinte.opacity(0.12))

            if let seuil {
                RuleMark(y: .value("seuil", Double(seuil)))
                    .foregroundStyle(teinte.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("\(seuil)")
                            .font(.caption2)
                            .foregroundStyle(teinte)
                    }
            }

            ForEach(Array(points.enumerated()), id: \.offset) { i, v in
                LineMark(
                    x: .value("t", Double(i) / Double(points.count - 1)),
                    y: .value("mg/dL", v),
                    series: .value("s", "courbe")
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(Color(.systemGray2))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            }

            if let tendance {
                LineMark(x: .value("t", Self.zone.lowerBound), y: .value("mg/dL", tendance.0), series: .value("s", "tendance"))
                    .foregroundStyle(teinte)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                LineMark(x: .value("t", Self.zone.upperBound), y: .value("mg/dL", tendance.1), series: .value("s", "tendance"))
                    .foregroundStyle(teinte)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
        }
        .chartXScale(domain: 0...1)
        .chartYScale(domain: 50...220)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 78)
        .accessibilityHidden(true)
    }

    // Séries d'exemple — valeurs choisies pour illustrer, pas mesurées.
    static let stable: [Double] = [150, 138, 130, 126, 123, 121, 119, 118, 121, 124, 138]
    static let descendante: [Double] = [165, 155, 150, 142, 130, 116, 100, 88, 80, 84, 95]
    static let ascendante: [Double] = [118, 120, 121, 124, 136, 150, 164, 176, 182, 186, 195]
    static let hypo: [Double] = [150, 140, 128, 112, 90, 64, 58, 85, 112, 115, 118]
}

// MARK: - Exemples de verdict

private enum NuitExemple {
    case concluante, descendante, montante, hypo

    var couleur: Color {
        switch self {
        case .concluante:             .green
        case .descendante, .montante: .orange
        case .hypo:                   .red
        }
    }

    var icone: String {
        switch self {
        case .concluante:          "checkmark"
        case .montante:            "arrow.up.right"
        case .descendante, .hypo:  "arrow.down.right"
        }
    }
}

/// Une rangée de 5 pastilles (même codage que la frise de la carte Verdict)
/// et le verdict qu'elle donne.
private struct ExempleVerdict: View {
    let nuits: [NuitExemple]
    let etiquette: EtiquetteNotice
    let texte: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(Array(nuits.enumerated()), id: \.offset) { _, nuit in
                    Circle()
                        .fill(nuit.couleur)
                        .frame(width: 24, height: 24)
                        .overlay {
                            Image(systemName: nuit.icone)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                        }
                }
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 2)
            }
            .accessibilityHidden(true)
            etiquette
            Text(markdownNotice: texte)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Aperçus

#if DEBUG
#Preview {
    SheetGuideTendanceBasale()
}
#endif
