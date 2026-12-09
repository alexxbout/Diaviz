//
//  SheetNoticeRatio.swift
//  diaviz
//

import SwiftUI

/// Notice de la page « Écart de ratio » (R1) — format commun
/// `FeuilleNotice`. Seuils lus dans `CalculRatioObserve`,
/// `CalculExclusionsFenetre` et `ColonneRatio`. Schéma fabriqué.
struct SheetNoticeRatio: View {

    private typealias R = CalculRatioObserve

    var body: some View {
        let tol = Int(R.toleranceGrammesParUnite)
        let mini = R.effectifMinimalBucket
        let ecart = Int(R.ecartMinimal * 100)
        let iob = CalculExclusionsFenetre.seuilInsulineActive
            .formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR")))

        FeuilleNotice(enBref: """
        Pour chaque moment de la journée, Diaviz range vos repas selon le \
        **ratio que vous avez réellement appliqué** et compte combien ont fini \
        **en cible**. On voit ainsi si les repas dosés autrement que votre \
        ratio actuel s'en sortent mieux ou moins bien.
        """) {
            SectionNotice("Ce qui est mesuré", texte: """
            Pour chaque repas : **glucides ÷ dose du repas** (correction \
            exclue), arrondi au gramme. Un repas de 60 g avec 5 u a été dosé à \
            **1u/12g**. Chaque gélule regroupe les repas d'un même ratio ; \
            sa couleur empilée vient du verdict de chaque repas (voir « Comment \
            ce repas est jugé » dans le détail d'un repas).
            """) {
                SchemaGelules()
                LegendeSchemaNotice("Exemple fabriqué, ratio actuel 1u/12g. À gauche, moins d'insuline ; à droite, plus. Le grand pourcentage en haut de la page est la part de repas en cible dans la gélule touchée.")
            }

            SectionNotice("Comment la comparaison est faite", texte: """
            Les repas sont répartis en trois groupes autour de votre ratio actuel.
            """) {
                VStack(alignment: .leading, spacing: 10) {
                    RegleNotice(icone: "minus.circle", couleur: .secondary, titre: "Dose nettement plus faible",
                                detail: "Ratio appliqué d'au moins \(tol) g/u au-dessus du vôtre (plus de grammes par unité, donc moins d'insuline).")
                    RegleNotice(icone: "equal.circle", couleur: .accentColor, titre: "Votre ratio actuel",
                                detail: "À moins de \(tol) g/u de votre ratio.")
                    RegleNotice(icone: "plus.circle", couleur: .secondary, titre: "Dose nettement plus forte",
                                detail: "Ratio appliqué d'au moins \(tol) g/u en dessous du vôtre.")
                }
                Divider()
                RegleNotice(icone: "exclamationmark.triangle", couleur: .orange, titre: "Écart signalé",
                            detail: "Quand un autre groupe a au moins **\(ecart) points** de repas en cible de plus que votre ratio actuel, avec au moins **\(mini) repas** de chaque côté.")
            }

            SectionNotice("Pourquoi un repas est écarté", texte: """
            Seuls comptent les repas dont la courbe ne mesure **que ce repas et \
            sa dose**. Le décompte des repas écartés et leur motif sont sur la page.
            """) {
                VStack(alignment: .leading, spacing: 10) {
                    RegleNotice(icone: "fork.knife", couleur: .orange, titre: "Autre repas",
                                detail: "Un autre repas entre 1 h avant et 4 h après.")
                    RegleNotice(icone: "drop.fill", couleur: .orange, titre: "Insuline encore active",
                                detail: "Au moins \(iob) u d'une rapide précédente encore active au début du repas.")
                    RegleNotice(icone: "syringe.fill", couleur: .orange, titre: "Correction",
                                detail: "Une correction dans la fenêtre, y compris avec le repas : la courbe part d'une glycémie haute.")
                    RegleNotice(icone: "cross.case.fill", couleur: .orange, titre: "Resucrage ou sport",
                                detail: "Un resucrage ou une séance dans la fenêtre.")
                    RegleNotice(icone: "slider.horizontal.3", couleur: .orange, titre: "Dose volontairement différente",
                                detail: "Repas ajusté, contexte libre, ratio sport en vigueur ou exclu à la main.")
                    RegleNotice(icone: "calendar", couleur: .orange, titre: "Avant le dernier changement de ratio",
                                detail: "Masqué par défaut ; la vue « Tout » le réintègre.")
                }
                LegendeSchemaNotice("Le mode avancé permet de réintégrer les cinq premiers motifs pour voir leur effet.")
            }

            SectionNotice("Ce que cette analyse ne dit pas") {
                VStack(alignment: .leading, spacing: 8) {
                    PointNotice("Elle ne propose pas de ratio. Elle montre ce qui s'est passé à chaque dose.")
                    PointNotice("Elle constate une coïncidence, pas une cause : les repas dosés autrement l'étaient souvent pour une raison.")
                    PointNotice("Sur peu de repas, un pourcentage bouge beaucoup : le nombre de repas est toujours affiché à côté.")
                }
            }
        }
    }
}

// MARK: - Schéma

private struct SchemaGelules: View {

    private struct Colonne: Identifiable {
        let ratio, enCible, picRevenu, picEleve, hypo: Int
        var id: Int { ratio }
    }

    /// Valeurs fabriquées.
    private let colonnes: [Colonne] = [
        Colonne(ratio: 14, enCible: 1, picRevenu: 1, picEleve: 2, hypo: 0),
        Colonne(ratio: 13, enCible: 3, picRevenu: 1, picEleve: 1, hypo: 0),
        Colonne(ratio: 12, enCible: 5, picRevenu: 2, picEleve: 1, hypo: 0),
        Colonne(ratio: 11, enCible: 4, picRevenu: 1, picEleve: 0, hypo: 1),
        Colonne(ratio: 10, enCible: 1, picRevenu: 0, picEleve: 0, hypo: 2),
    ]
    private let actuel = 12

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(colonnes) { c in
                VStack(spacing: 3) {
                    ForEach(0..<c.hypo, id: \.self) { _ in gelule(RaisonMauvaisVerdict.hypoglycemie.couleur) }
                    ForEach(0..<c.picEleve, id: \.self) { _ in gelule(RaisonMauvaisVerdict.hyperglycemie.couleur) }
                    ForEach(0..<c.picRevenu, id: \.self) { _ in gelule(.yellow) }
                    ForEach(0..<c.enCible, id: \.self) { _ in gelule(.green) }
                    Text("\(c.ratio)g")
                        .font(.caption2.weight(c.ratio == actuel ? .bold : .regular))
                        .foregroundStyle(c.ratio == actuel ? .primary : .secondary)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 4)
        .accessibilityHidden(true)
    }

    private func gelule(_ couleur: Color) -> some View {
        Capsule()
            .fill(couleur)
            .frame(width: 22, height: 10)
    }
}

#if DEBUG
#Preview {
    SheetNoticeRatio()
}
#endif
