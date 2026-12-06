//
//  GraphiquePrisesFiche.swift
//  diaviz
//

import Charts
import SwiftUI

/// Toutes les prises d'une fiche, alignées sur l'instant du repas (0 → 4 h).
/// La dernière en bleu épais, les précédentes en gris, celles sorties de la
/// cible en orange pointillé, la plage cible en vert. Les prises dont la
/// courbe ne mesure pas que ce repas restent visibles, très atténuées.
struct GraphiquePrisesFiche: View {

    let lignes: [LignePriseFiche]
    let seuils: SeuilsGlycemiques

    private enum Style { case derniere, precedente, horsCible, polluee }

    private var derniereId: UUID? { lignes.first?.id }

    private func style(_ ligne: LignePriseFiche) -> Style {
        if ligne.id == derniereId { return .derniere }
        if ligne.prise.polluee { return .polluee }
        return ligne.horsCible ? .horsCible : .precedente
    }

    private var domaineY: ClosedRange<Double> {
        let valeurs = lignes.flatMap { $0.courbe.map(\.glycemie) }
        let mini = min(valeurs.min() ?? seuils.hypoglycemie, seuils.hypoglycemie) - 10
        let maxi = max(valeurs.max() ?? seuils.hyperglycemie, seuils.hyperglycemie) + 10
        return max(30, mini)...maxi
    }

    var body: some View {
        // Dernière prise dessinée en dernier, au-dessus des autres.
        let ordre = lignes.reversed()
        Chart {
            RectangleMark(
                xStart: .value("Début", 0),
                xEnd: .value("Fin", CalculFicheRepas.fenetreAffichageMinutes),
                yStart: .value("Cible basse", seuils.hypoglycemie),
                yEnd: .value("Cible haute", seuils.hyperglycemie)
            )
            .foregroundStyle(.green.opacity(0.12))

            ForEach(Array(ordre)) { ligne in
                let style = style(ligne)
                ForEach(ligne.courbe) { point in
                    LineMark(
                        x: .value("Minutes", point.minutes),
                        y: .value("Glycémie", point.glycemie),
                        series: .value("Prise", ligne.id.uuidString)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(couleur(style))
                    .lineStyle(trait(style))
                }
            }
        }
        .chartXScale(domain: 0...CalculFicheRepas.fenetreAffichageMinutes)
        .chartYScale(domain: domaineY)
        .chartXAxis {
            AxisMarks(values: [0, 60, 120, 180, 240]) { valeur in
                AxisGridLine()
                AxisValueLabel {
                    if let minutes = valeur.as(Int.self) {
                        Text(minutes == 0 ? "0" : "\(minutes / 60) h")
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4))
        }
        .chartLegend(.hidden)
        .frame(height: 200)
        .accessibilityElement()
        .accessibilityLabel("Courbes des \(lignes.count) prises, de l'instant du repas à 4 heures après")
    }

    private func couleur(_ style: Style) -> Color {
        switch style {
        case .derniere: .blue
        case .precedente: .gray.opacity(0.55)
        case .horsCible: .orange
        case .polluee: .gray.opacity(0.2)
        }
    }

    private func trait(_ style: Style) -> StrokeStyle {
        switch style {
        case .derniere: StrokeStyle(lineWidth: 3, lineCap: .round)
        case .precedente, .polluee: StrokeStyle(lineWidth: 1.5, lineCap: .round)
        case .horsCible: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 3])
        }
    }
}
