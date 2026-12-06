//
//  GraphiquesEpisode.swift
//  diaviz
//

import Charts
import SwiftUI

/// « Jour par jour » : score du jour en barres colorées (échelle du score),
/// deux jours avant en gris, 48 h après en hachuré, repères bleus
/// pointillés « Réglage modifié » comme sur « Charge et glycémie ».
struct GraphiqueJoursEpisode: View {
    let jours: [JourEpisode]
    let reperes: [Date]
    /// Toucher une barre ouvre la journée correspondante.
    var ouvrirJour: ((Date) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduireAnimations
    @State private var apparu = false

    private let hauteur: CGFloat = 140

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                let n = max(1, jours.count)
                let pas = geo.size.width / CGFloat(n)
                let largeur = max(3, min(22, pas * 0.68))
                ZStack(alignment: .bottomLeading) {
                    ForEach([0, 50, 100], id: \.self) { v in
                        Rectangle()
                            .fill(Color(.separator).opacity(0.5))
                            .frame(height: 0.5)
                            .offset(y: -hauteur * CGFloat(v) / 100)
                    }
                    ForEach(Array(jours.enumerated()), id: \.element.id) { i, jour in
                        barre(jour, largeur: largeur)
                            .frame(width: pas)
                            .contentShape(Rectangle())
                            .onTapGesture { ouvrirJour?(jour.jour) }
                            .offset(x: CGFloat(i) * pas)
                            .scaleEffect(x: 1, y: apparu || reduireAnimations ? 1 : 0.02, anchor: .bottom)
                            .animation(
                                reduireAnimations ? nil : .spring(duration: 0.5, bounce: 0.25).delay(Double(i) * 0.03),
                                value: apparu
                            )
                    }
                    ForEach(reperes, id: \.self) { date in
                        if let x = position(date, pas: pas) {
                            TraitPointille()
                                .stroke(TeintesCharge.reglage, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                                .frame(width: 2, height: hauteur)
                                .offset(x: x - 1)
                        }
                    }
                }
                .frame(height: hauteur, alignment: .bottom)
            }
            .frame(height: hauteur)
            .onAppear { apparu = true }

            HStack {
                if let premier = jours.first { Text(FormatEpisode.date(premier.jour)) }
                Spacer()
                if let dernier = jours.last { Text(FormatEpisode.date(dernier.jour)) }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            legende
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(resumeAccessibilite)
    }

    @ViewBuilder
    private func barre(_ jour: JourEpisode, largeur: CGFloat) -> some View {
        let h = hauteur * CGFloat(jour.score ?? 0) / 100
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if let score = jour.score {
                let forme = UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                Group {
                    switch jour.phase {
                    case .avant:
                        forme.fill(Color(.systemGray3))
                    case .episode:
                        forme.fill(CouleurScore.couleur(pour: score))
                    case .apres:
                        forme.fill(CouleurScore.couleur(pour: score).opacity(0.25))
                            .overlay(Hachures().stroke(CouleurScore.couleur(pour: score), lineWidth: 1.2).clipShape(forme))
                    }
                }
                .frame(width: largeur, height: max(2, h))
            } else {
                // Couverture capteur insuffisante : pas de score ce jour-là.
                Circle()
                    .strokeBorder(Color(.systemGray3), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    .frame(width: min(largeur, 8), height: min(largeur, 8))
            }
        }
        .frame(height: hauteur)
    }

    private func position(_ date: Date, pas: CGFloat) -> CGFloat? {
        guard let premier = jours.first?.jour else { return nil }
        let x = CGFloat(date.timeIntervalSince(premier) / 86_400) * pas
        return x >= 0 && x <= pas * CGFloat(jours.count) ? x : nil
    }

    private var legende: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { elementsLegende }
            VStack(alignment: .leading, spacing: 4) { elementsLegende }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var elementsLegende: some View {
        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(Color(.systemGray3)).frame(width: 9, height: 9); Text("Avant") }
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(Color.green.opacity(0.25))
                .overlay(Hachures().stroke(Color.green, lineWidth: 1).clipShape(RoundedRectangle(cornerRadius: 2)))
                .frame(width: 9, height: 9)
            Text("48 h après")
        }
        if !reperes.isEmpty {
            HStack(spacing: 5) {
                TraitPointille().stroke(TeintesCharge.reglage, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: 2, height: 11)
                Text("Réglage modifié")
            }
        }
    }

    private var resumeAccessibilite: String {
        let episode = jours.filter { $0.phase == .episode }.compactMap(\.score)
        guard !episode.isEmpty else { return "Score du jour indisponible pendant l'épisode" }
        let moyen = episode.reduce(0, +) / episode.count
        return "Score du jour pendant l'épisode : \(moyen) en moyenne sur \(episode.count) jours"
    }
}

/// Hachures diagonales.
nonisolated private struct Hachures: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let ecart: CGFloat = 4
        var x = -rect.height
        while x < rect.width {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += ecart
        }
        return p
    }
}

/// « Journée type » : médiane heure par heure, épisode face à l'habituel,
/// avec la bande cible 70–180.
struct GraphiqueJourneeType: View {
    let episode: [Int?]
    let habituel: [Int?]
    let plage: PlageHoraireTouchee?

    private struct Point: Identifiable {
        let heure: Int
        let valeur: Int
        let serie: String
        var id: String { "\(serie)\(heure)" }
    }

    private var points: [Point] {
        let e = episode.enumerated().compactMap { h, v in v.map { Point(heure: h, valeur: $0, serie: "Épisode") } }
        let u = habituel.enumerated().compactMap { h, v in v.map { Point(heure: h, valeur: $0, serie: "Habituel") } }
        return u + e
    }

    var body: some View {
        Chart {
            RectangleMark(xStart: .value("Début", 0), xEnd: .value("Fin", 23), yStart: .value("Bas", 70), yEnd: .value("Haut", 180))
                .foregroundStyle(Color.green.opacity(0.08))
            if let plage {
                RectangleMark(
                    xStart: .value("Début", plage.heureDebut),
                    xEnd: .value("Fin", min(23, plage.heureDebut + 2))
                )
                .foregroundStyle(TeinteEpisode.couleur.opacity(0.10))
            }
            ForEach(points) { p in
                LineMark(x: .value("Heure", p.heure), y: .value("Glycémie", p.valeur))
                    .foregroundStyle(by: .value("Série", p.serie))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: p.serie == "Épisode" ? 2.5 : 1.8, dash: p.serie == "Épisode" ? [] : [4, 3]))
            }
        }
        .chartForegroundStyleScale(["Épisode": TeinteEpisode.couleur, "Habituel": Color.gray])
        .chartXScale(domain: 0...23)
        .chartYScale(domain: 40...max(260, (points.map(\.valeur).max() ?? 0) + 20))
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18, 23]) { v in
                AxisGridLine()
                AxisValueLabel { if let h = v.as(Int.self) { Text(h == 23 ? "24 h" : "\(h) h") } }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [70, 180, 250]) { _ in
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .chartLegend(position: .top, alignment: .leading)
        .frame(height: 190)
        .accessibilityLabel("Journée type, médiane heure par heure, épisode face à l'habituel")
    }
}
