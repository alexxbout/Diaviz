//
//  SheetNoticeScore.swift
//  diaviz
//

import SwiftUI

/// Notice du score du jour (GRI, Klonoff 2022) — format commun
/// `FeuilleNotice`. Coefficients lus dans `CalculScoreJournalier`, jamais
/// recopiés. Exemple chiffré fabriqué.
struct SheetNoticeScore: View {

    private typealias C = CalculScoreJournalier

    var body: some View {
        FeuilleNotice(titre: "Comment lire ce score", enBref: """
        Le score part de **100** et perd des points pour chaque moment passé \
        hors de la cible 70–180 mg/dL. **Une hypo coûte bien plus cher qu'une \
        hyper** : c'est l'indice de risque glycémique (GRI), une mesure \
        clinique publiée.
        """) {
            sectionMesure
            sectionPoids
            sectionExemple
            sectionLimites
        }
    }

    // MARK: - Ce qui est mesuré

    private var sectionMesure: some View {
        SectionNotice("Ce qui est mesuré", texte: """
        Toutes les mesures du capteur d'une journée, de **6 h à 6 h** le \
        lendemain. Chaque mesure tombe dans une des cinq zones de la barre \
        en haut de la page. Le score n'apparaît que si le capteur a couvert \
        **au moins 70 %** de la journée ; pour la journée en cours, à partir de \
        6 h de données.
        """)
    }

    // MARK: - Comment le score est rendu

    private var sectionPoids: some View {
        SectionNotice("Combien coûte chaque zone", texte: """
        Points perdus pour **1 % de la journée** (environ 15 min) passé dans \
        chaque zone. Le temps en cible ne coûte rien.
        """) {
            VStack(alignment: .leading, spacing: 10) {
                BarrePoids(zone: "Hypo sévère", plage: "< 54", poids: C.coeffTBR2,
                           couleur: Color(red: 0.60, green: 0.05, blue: 0.10))
                BarrePoids(zone: "Hypo", plage: "54–69", poids: C.coeffTBR1, couleur: .red)
                BarrePoids(zone: "Hyper sévère", plage: "> 250", poids: C.coeffTAR2,
                           couleur: Color(red: 0.95, green: 0.40, blue: 0.10))
                BarrePoids(zone: "Hyper", plage: "181–250", poids: C.coeffTAR1, couleur: .orange)
                BarrePoids(zone: "En cible", plage: "70–180", poids: 0, couleur: .green)
            }
            LegendeSchemaNotice("15 min d'hypo coûtent autant que \(Int((15 * C.coeffTBR1 / C.coeffTAR1).rounded())) min d'hyper modérée.")
        }
    }

    private var sectionExemple: some View {
        let hs = 0.5, h = 3.0, Hs = 3.5, H = 18.0
        let perte = C.coeffTBR2 * hs + C.coeffTBR1 * h + C.coeffTAR2 * Hs + C.coeffTAR1 * H
        let score = Int((100 - perte).rounded())
        return SectionNotice("Exemple de journée", texte: """
        **75 %** en cible, 18 % en hyper, 3,5 % en hyper sévère, 3 % en hypo, \
        0,5 % en hypo sévère.
        """) {
            VStack(alignment: .leading, spacing: 6) {
                ligneCalcul("Hypo sévère", "\(format(hs)) % × \(format(C.coeffTBR2))", C.coeffTBR2 * hs)
                ligneCalcul("Hypo", "\(format(h)) % × \(format(C.coeffTBR1))", C.coeffTBR1 * h)
                ligneCalcul("Hyper sévère", "\(format(Hs)) % × \(format(C.coeffTAR2))", C.coeffTAR2 * Hs)
                ligneCalcul("Hyper", "\(format(H)) % × \(format(C.coeffTAR1))", C.coeffTAR1 * H)
                Divider()
                HStack {
                    Text("Score")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("100 − \(format(perte)) = \(score)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
            LegendeSchemaNotice("Les hypos (\(format(h + hs)) % de la journée) coûtent \(format(C.coeffTBR2 * hs + C.coeffTBR1 * h)) points ; l'hyper modérée (\(format(H)) %), \(format(C.coeffTAR1 * H)).")
        }
    }

    private var sectionLimites: some View {
        SectionNotice("Ce que ce score ne dit pas") {
            VStack(alignment: .leading, spacing: 8) {
                PointNotice("Il ne dit pas **pourquoi** la journée a été bonne ou mauvaise : repas, sport, dose, maladie.")
                PointNotice("Il utilise les zones du consensus international (54, 70, 180, 250 mg/dL), pas les seuils réglés dans votre profil.")
                PointNotice("Il ne regarde pas les variations à l'intérieur de la cible : une journée en montagnes russes entre 70 et 180 garde 100.")
                PointNotice("Une journée ne fait pas une tendance : comparez sur plusieurs jours.")
            }
        }
    }

    // MARK: - Aides

    private func ligneCalcul(_ zone: String, _ operation: String, _ points: Double) -> some View {
        HStack {
            Text(zone)
                .font(.subheadline)
            Spacer()
            Text("\(operation) = \(format(points))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func format(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR")))
    }
}

// MARK: - Barre de poids

private struct BarrePoids: View {
    let zone: String
    let plage: String
    let poids: Double
    let couleur: Color

    /// Poids le plus fort (hypo sévère) = barre pleine.
    private static let poidsMax = CalculScoreJournalier.coeffTBR2

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(zone)
                    .font(.subheadline.weight(.medium))
                Text("\(plage) mg/dL")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 104, alignment: .leading)

            GeometryReader { geo in
                Capsule()
                    .fill(couleur.opacity(poids == 0 ? 0.25 : 1))
                    .frame(width: max(6, geo.size.width * poids / Self.poidsMax))
                    .frame(maxHeight: .infinity)
            }
            .frame(height: 12)

            Text(poids == 0 ? "0" : "−\(poids.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR"))))")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(zone), \(plage) milligrammes par décilitre : \(poids == 0 ? "aucun point" : "\(poids) points") perdus par pour cent du temps")
    }
}

#if DEBUG
#Preview {
    SheetNoticeScore()
}
#endif
