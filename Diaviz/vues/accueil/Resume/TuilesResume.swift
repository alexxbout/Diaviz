//
//  TuilesResume.swift
//  diaviz
//

import SwiftUI

/// Tuile du « Résumé » de l'accueil (grille de deux colonnes) : pastille,
/// nom du domaine et chevron en haut, la valeur et sa ligne de contexte
/// dessous, le mini graphique en bas. Grandit avec la taille du texte.
///
/// Les cartes pleine largeur d'origine (`CarteChargeActivite`,
/// `CarteGlucidesSemaine`, `SectionRepasARevoir`, `CarteAnalyseRatio`)
/// restent intactes : ces tuiles n'en reprennent que les données.
struct TuileResume<Accessoire: View>: View {

    let icone: String
    let teinte: Color
    let titre: String
    let valeur: String
    var unite: String? = nil
    let sousTexte: String
    var libelleAccessibilite: String? = nil
    var indiceAccessibilite: String = ""
    var action: (() -> Void)? = nil
    @ViewBuilder var accessoire: () -> Accessoire

    @ScaledMetric(relativeTo: .body) private var hauteurMin: CGFloat = 150

    var body: some View {
        if let action {
            Button(action: action) { contenu }
                .buttonStyle(.plain)
                .accessibilityHint(indiceAccessibilite)
        } else {
            contenu
        }
    }

    private var contenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Ligne 1 : pastille, nom du domaine, chevron.
            HStack(spacing: 8) {
                Image(systemName: icone)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(teinte))
                Text(titre)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(.tertiaryLabel))
                }
            }

            // Valeur, grande et grasse, puis la ligne de contexte.
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(valeur)
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unite {
                    Text(unite)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 10)

            Text(sousTexte)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)

            // Mini graphique en bas de tuile.
            Spacer(minLength: 10)
            accessoire()
                .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: hauteurMin, alignment: .topLeading)
        .surfaceCarte()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(libelleAccessibilite ?? "\(titre), \(valeur)\(unite.map { " \($0)" } ?? ""). \(sousTexte)")
    }
}

extension TuileResume where Accessoire == EmptyView {
    init(
        icone: String, teinte: Color, titre: String, valeur: String, unite: String? = nil,
        sousTexte: String, libelleAccessibilite: String? = nil, indiceAccessibilite: String = "",
        action: (() -> Void)? = nil
    ) {
        self.init(
            icone: icone, teinte: teinte, titre: titre, valeur: valeur, unite: unite,
            sousTexte: sousTexte, libelleAccessibilite: libelleAccessibilite,
            indiceAccessibilite: indiceAccessibilite, action: action, accessoire: { EmptyView() }
        )
    }
}

/// Mini-barres des 7 derniers jours d'une tuile — la dernière (aujourd'hui)
/// pleine, les autres atténuées, comme sur les cartes d'origine.
struct MiniBarresResume: View {
    let valeurs: [Double]
    let teinte: Color

    var body: some View {
        let maximum = max(valeurs.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(valeurs.enumerated()), id: \.offset) { index, valeur in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(teinte.opacity(index == valeurs.count - 1 ? 1 : 0.45))
                    .frame(width: 4, height: max(1.5, 28 * valeur / maximum))
            }
        }
        .frame(height: 28, alignment: .bottom)
    }
}

// MARK: - Tuiles du Résumé

/// Activité des 7 derniers jours : durée des séances, nombre de séances.
struct TuileActivite: View {
    /// `nil` pendant la lecture d'Apple Santé : tuile en attente.
    let jours: [JourChargeActive]?
    let onTap: () -> Void

    private var semaine: [JourChargeActive] { Array((jours ?? []).suffix(7)) }

    var body: some View {
        let nombre = semaine.reduce(0) { $0 + $1.nombreSeances }
        let minutes = semaine.reduce(0) { $0 + $1.minutesSeances }
        let tuile = TuileResume(
            icone: "flame.fill",
            teinte: DomaineDiaviz.sport.couleur,
            titre: "Activité",
            valeur: nombre > 0 ? DureeActivite.texte(minutes) : "—",
            sousTexte: nombre > 0
                ? "\(nombre) séance\(nombre > 1 ? "s" : "") · 7 jours"
                : "Aucune séance · 7 jours",
            indiceAccessibilite: "Ouvre le détail de l'activité sur 14 jours",
            action: jours == nil ? nil : onTap
        ) {
            MiniBarresResume(
                valeurs: semaine.map { $0.minutesSeances + $0.minutesMarche },
                teinte: DomaineDiaviz.sport.couleur
            )
        }
        if jours == nil {
            tuile
                .redacted(reason: .placeholder)
                .accessibilityLabel("Activité, chargement")
        } else {
            tuile
        }
    }
}

/// Glucides : moyenne par jour cette semaine, ou progression de la collecte
/// tant que la moyenne n'a pas assez de jours.
struct TuileGlucides: View {
    let synthese: SyntheseGlucidesHebdo?
    let progression: CartePlaceholderAccueil.Progression?
    let onTap: (SyntheseGlucidesHebdo) -> Void

    private static let teinte = DomaineDiaviz.repas.couleur

    var body: some View {
        if let synthese {
            TuileResume(
                icone: "chart.bar.xaxis",
                teinte: Self.teinte,
                titre: "Glucides",
                valeur: "\(Int(synthese.moyenneCetteSemaine.rounded()))",
                unite: "g/j",
                sousTexte: synthese.libelleDeltaCourt,
                libelleAccessibilite: "Glucides, \(Int(synthese.moyenneCetteSemaine.rounded())) grammes par jour en moyenne cette semaine, \(synthese.libelleDelta)",
                indiceAccessibilite: "Ouvre le détail des glucides sur 14 jours",
                action: { onTap(synthese) }
            ) {
                MiniBarresResume(
                    valeurs: synthese.serieJournaliere.suffix(7).map { Double($0.totalGlucides) },
                    teinte: Self.teinte
                )
            }
        } else {
            TuileResume(
                icone: "chart.bar.xaxis",
                teinte: Self.teinte,
                titre: "Glucides",
                valeur: "—",
                sousTexte: progression.map { "\($0.actuel) jour\($0.actuel > 1 ? "s" : "") avec repas sur \($0.requis)" }
                    ?? "Moyenne dès \(CalculGlucidesHebdo.joursMinimumParSemaine) jours avec repas",
                libelleAccessibilite: "Glucides, moyenne pas encore disponible. \(progression?.libelle ?? "")"
            ) {
                if let progression {
                    ProgressView(value: Double(progression.actuel), total: Double(progression.requis))
                        .tint(Self.teinte)
                        .frame(width: 52)
                }
            }
        }
    }
}

/// Repas à revoir : compteur et répartition par moment.
struct TuileRepasARevoir: View {
    let repas: [RepasARevoir]
    let onTap: () -> Void

    var body: some View {
        TuileResume(
            icone: "fork.knife",
            teinte: DomaineDiaviz.repas.couleur,
            titre: "Repas à revoir",
            valeur: "\(repas.count)",
            sousTexte: SectionRepasARevoir.repartition(repas),
            indiceAccessibilite: "Ouvre le détail des repas à revoir, groupés par moment",
            action: onTap
        )
    }
}

extension SyntheseGlucidesHebdo {
    /// « +12 g vs sem. dernière » — version courte de `libelleDelta` pour
    /// une tuile de demi-largeur.
    var libelleDeltaCourt: String {
        let delta = Int((moyenneCetteSemaine - moyenneSemaineDerniere).rounded())
        if delta == 0 { return "Stable vs semaine dernière" }
        let signe = delta > 0 ? "+" : "\u{2212}"
        return "\(signe)\(abs(delta)) g vs semaine dernière"
    }
}
