//
//  SheetNoticeVerdictRepas.swift
//  diaviz
//

import SwiftUI
import Charts

/// Notice du verdict de réponse glycémique d'un repas — format commun
/// `FeuilleNotice`. Règles et seuils lus dans `AssembleurReponseRepas` et le
/// profil. Courbes d'exemple fabriquées.
struct SheetNoticeVerdictRepas: View {

    private typealias A = AssembleurReponseRepas

    private var seuils: (hypo: Int, hyper: Int) {
        let s = ProfilService.shared.profil.seuilsGlycemiques
        return (Int(s.hypoglycemie), Int(s.hyperglycemie))
    }

    var body: some View {
        let s = seuils
        let picHaut = Int(A.picTresHautMgDl)
        let picRapide = Int(A.picRetourRapideMgDl)
        let rapideH = Int(A.retourRapideMax / 3600)
        let finH = Int(A.finFenetre / 3600)

        FeuilleNotice(titre: "Comment ce repas est jugé", enBref: """
        Diaviz regarde votre glycémie pendant les **\(finH) h qui suivent le repas** \
        et la classe selon deux questions : **est-elle descendue en hypo ?** \
        **Est-elle revenue vite dans la cible \(s.hypo)–\(s.hyper) mg/dL ?**
        """) {
            SectionNotice("Ce qui est mesuré", texte: """
            La courbe du capteur de l'heure du repas à **+\(finH) h** (l'heure \
            d'avant sert de contexte sur le graphique). On relève le **pic**, \
            l'heure du **retour en cible** (premier passage sous \(s.hyper) après \
            le pic) et le **point le plus bas**. Seuls les repas avec une dose \
            d'insuline sont jugés, et seulement si le capteur a couvert au moins \
            \(Int(A.couvertureMinimale * 100)) % de la fenêtre.
            """)

            SectionNotice("Les quatre verdicts", texte: "Testés dans cet ordre : le premier qui s'applique l'emporte.") {
                CasRepas(
                    etiquette: EtiquetteNotice(titre: RaisonMauvaisVerdict.hypoglycemie.libelle, icone: "arrow.down", couleur: RaisonMauvaisVerdict.hypoglycemie.couleur),
                    points: CourbeRepas.hypo, seuils: s, couleur: RaisonMauvaisVerdict.hypoglycemie.couleur,
                    texte: "Au moins une mesure sous \(s.hypo) mg/dL dans les \(finH) h. Prime sur tout le reste, même si un pic suit (souvent le resucrage)."
                )
                CasRepas(
                    etiquette: EtiquetteNotice(titre: RaisonMauvaisVerdict.hyperglycemie.libelle, icone: "arrow.up", couleur: RaisonMauvaisVerdict.hyperglycemie.couleur),
                    points: CourbeRepas.picEleve, seuils: s, couleur: RaisonMauvaisVerdict.hyperglycemie.couleur,
                    texte: "Pic à \(picHaut) mg/dL ou plus, **ou** glycémie jamais redescendue sous \(s.hyper) avant +\(finH) h."
                )
                CasRepas(
                    etiquette: EtiquetteNotice(titre: VerdictGlycemique.bon.libelle, icone: "checkmark", couleur: VerdictGlycemique.bon.couleur),
                    points: CourbeRepas.enCible, seuils: s, couleur: VerdictGlycemique.bon.couleur,
                    texte: "Pic resté sous \(s.hyper), **ou** pic sous \(picRapide) revenu sous \(s.hyper) en moins de \(rapideH) h."
                )
                CasRepas(
                    etiquette: EtiquetteNotice(titre: VerdictGlycemique.moyen.libelle, icone: "arrow.uturn.down", couleur: VerdictGlycemique.moyen.couleur),
                    points: CourbeRepas.revenu, seuils: s, couleur: VerdictGlycemique.moyen.couleur,
                    texte: "Le reste : la glycémie est sortie par le haut et revenue en cible avant +\(finH) h, mais en plus de \(rapideH) h, ou avec un pic entre \(picRapide) et \(picHaut - 1)."
                )
            }

            SectionNotice("Quand il n'y a pas de verdict") {
                VStack(alignment: .leading, spacing: 10) {
                    RegleNotice(icone: "hourglass", couleur: .secondary, titre: "En attente d'analyse",
                                detail: "Les données du capteur arrivent avec environ 3 h de retard : le verdict tombe vers +\(finH + 3) h après le repas.")
                    RegleNotice(icone: "syringe", couleur: .secondary, titre: "Repas sans insuline",
                                detail: "Pas de dose, pas de verdict : rien à évaluer.")
                    RegleNotice(icone: "wifi.slash", couleur: .secondary, titre: "Données manquantes",
                                detail: "Le capteur a couvert moins de \(Int(A.couvertureMinimale * 100)) % des \(finH) h.")
                }
            }

            SectionNotice("Ce que ce verdict ne dit pas") {
                VStack(alignment: .leading, spacing: 8) {
                    PointNotice("Il ne dit pas si la dose était la bonne : un autre repas, du sport ou une correction dans les \(finH) h changent la courbe. C'est l'analyse des ratios qui écarte ces repas avant de comparer.")
                    PointNotice("Les seuils \(s.hypo) et \(s.hyper) viennent de votre profil ; \(picRapide) et \(picHaut) mg/dL sont fixes.")
                    PointNotice("Un seul repas ne fait pas une tendance.")
                }
            }
        }
    }
}

// MARK: - Cas

private struct CasRepas: View {
    let etiquette: EtiquetteNotice
    let points: [Double]
    let seuils: (hypo: Int, hyper: Int)
    let couleur: Color
    let texte: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            etiquette
            CourbeRepas(points: points, seuils: seuils, teinte: couleur)
            Text(markdownNotice: texte)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }
}

/// Courbe d'exemple de T0 à +4 h (une valeur toutes les 20 min) sur la
/// bande cible du profil — **aucune donnée réelle**.
private struct CourbeRepas: View {
    let points: [Double]
    let seuils: (hypo: Int, hyper: Int)
    let teinte: Color

    var body: some View {
        Chart {
            RectangleMark(yStart: .value("bas", Double(seuils.hypo)), yEnd: .value("haut", Double(seuils.hyper)))
                .foregroundStyle(Color.green.opacity(0.08))
            ForEach(Array(points.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("h", Double(i) * 4 / Double(points.count - 1)), y: .value("mg/dL", v))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(teinte)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        .chartXScale(domain: 0...4)
        .chartYScale(domain: 40...300)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [0.0, 2.0, 4.0]) { valeur in
                AxisValueLabel {
                    if let h = valeur.as(Double.self) {
                        Text(h == 0 ? "repas" : "+\(Int(h)) h")
                    }
                }
            }
        }
        .frame(height: 84)
        .accessibilityHidden(true)
    }

    // Séries d'exemple — valeurs choisies pour illustrer, pas mesurées.
    static let enCible: [Double]  = [120, 150, 190, 205, 185, 165, 150, 140, 135, 130, 128, 126, 125]
    static let revenu: [Double]   = [120, 160, 210, 235, 230, 215, 200, 188, 176, 165, 155, 148, 142]
    static let picEleve: [Double] = [130, 180, 230, 262, 270, 258, 245, 232, 220, 210, 202, 196, 190]
    static let hypo: [Double]     = [140, 160, 170, 150, 120, 92, 68, 62, 80, 120, 160, 175, 165]
}

#if DEBUG
#Preview {
    SheetNoticeVerdictRepas()
}
#endif
