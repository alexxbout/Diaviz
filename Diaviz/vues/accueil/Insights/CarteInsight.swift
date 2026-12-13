//
//  CarteInsight.swift
//  diaviz
//
//  Created by Alexandre on 15/05/2026.
//

import SwiftUI

/// Carte d'observation individuelle affichée dans
/// `PileVerticaleInsights`. Surface en **Liquid Glass** (iOS 26,
/// `.glassEffect`) : le verre laisse transparaître les cartes empilées
/// dessous, ce qui matérialise la profondeur de la pile au lieu d'un
/// simple fond plat. Radius `large` (carte hero) aligné sur le
/// `contentShape` de `PileVerticaleInsights`.
///
/// La couleur de catégorie est **réservée aux éléments clés** : icône
/// d'en-tête, donnée centrale (`MicroVisuelInsight`) et lien « Voir
/// l'analyse → ». Le titre passe en `.primary` et le message reste en
/// `.secondary` — la palette neutre laisse la couleur signaler ce qui
/// mérite l'attention, plutôt que de wash la surface entière.
///
/// **Hiérarchie visuelle** (du plus discret au plus visible) :
///   1. Barre de titre — icône (catégorie) + libellé `.primary`
///      15pt semibold à gauche (aligné sur `CarteScoreQuotidien`),
///      lien « Voir l'analyse → » `.subheadline.bold()` à droite,
///      teinté à la couleur de catégorie.
///   2. Donnée clé — **dominante** (40pt), centrée, couleur de la catégorie
///   3. Message — moyen (`.callout .secondary`), 2 lignes max
///
/// La carte n'est volontairement pas un `Button` pour l'instant : la
/// page Analyses cible n'a pas encore d'identifiant routable. Le lien
/// reste un indicateur visuel.
struct CarteInsight: View {

    let insight: Insight

    /// Fond de carte opaque standard au lieu du verre : carrousel « À
    /// regarder » de l'accueil, où les cartes ne s'empilent plus (le verre
    /// ne servait qu'à laisser voir la pile).
    var opaque: Bool = false

    /// Présentation en une ligne des cartes d'état sans graphique
    /// (`estEtatSimple`) : icône, titre, valeur en couleur de statut, chevron.
    var compacte: Bool = false

    /// Carte d'état : la donnée clé n'est qu'une conclusion en toutes lettres
    /// (« Stable »), sans chiffre ni graphique — une ligne lui suffit.
    static func estEtatSimple(_ insight: Insight) -> Bool {
        if case .iconeEtTexte = insight.microVisuel { return true }
        return false
    }

    var body: some View {
        if compacte, case let .iconeEtTexte(_, valeur) = insight.microVisuel {
            ligneCompacte(valeur: valeur)
        } else {
            carteComplete
        }
    }

    /// Une ligne : icône de catégorie, titre, valeur colorée et chevron ; le
    /// message éventuel en seconde ligne.
    private func ligneCompacte(valeur: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: insight.icone ?? insight.categorie.icone)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(insight.couleur)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(insight.titre)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if !insight.message.isEmpty {
                    Text(insight.message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(valeur)
                .font(.body.weight(.bold))
                .foregroundStyle(insight.couleur)
                .lineLimit(1)
            if insight.destination != nil {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: NiveauCarte.carte.forme)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(insight.titre) : \(valeur)\(insight.message.isEmpty ? "" : ". \(insight.message)")")
        .accessibilityHint(insight.destination == nil ? "" : "Voir le détail")
    }

    private var carteComplete: some View {
        VStack(alignment: .leading, spacing: 6) {

            // MARK: 1. Barre de titre — icône et titre sur une ligne,
            // chevron gris à droite (toute la carte est touchable). Le lien
            // texte « Voir l'analyse → » prenait la moitié de la largeur et
            // repliait le titre sur deux lignes (retour du 13 déc. 2026).
            HStack(spacing: 6) {
                Image(systemName: insight.icone ?? insight.categorie.icone)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(insight.couleur)
                    .accessibilityHidden(true)
                Text(insight.titre)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                // Pas de destination = pas de chevron trompeur (l'alerte
                // porte déjà tout : chiffre, jours, seuil).
                if insight.destination != nil {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }

            if case let .iconeEtTexte(_, valeur) = insight.microVisuel {
                // MARK: Carte d'état — la conclusion en grand, à gauche sous
                // le titre, sans seconde icône ; puis la ligne secondaire.
                Text(valeur)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(insight.couleur)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 4)
                if !insight.message.isEmpty {
                    Text(insight.message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            } else {
                // Pousse la donnée clé au centre vertical de la carte.
                Spacer(minLength: 0)

                // MARK: 2. Donnée clé — dominante, centrée horizontalement
                MicroVisuelInsight(
                    type: insight.microVisuel,
                    couleur: insight.couleur
                )

                Spacer(minLength: 0)

                // MARK: 3. Message — explication courte, 2 lignes max
                if !insight.message.isEmpty {
                    Text(insight.message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Surface en Liquid Glass (iOS 26) plutôt que le fond opaque des
        // cartes standard : empilées, les cartes du dessous transparaissent
        // à travers le verre et donnent de la profondeur à la pile. Radius
        // `large` (hero) aligné sur le `contentShape` de la pile.
        // Verre `.regular` + `.interactive()` (réagit au toucher pendant
        // le drag/tap de la pile).
        .glassEffect(opaque ? .identity : .regular.interactive(), in: NiveauCarte.carte.forme)
        .background {
            if opaque {
                NiveauCarte.carte.forme.fill(Color(.secondarySystemGroupedBackground))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(texteAccessible.isEmpty ? insight.titre : "\(insight.titre). \(texteAccessible)")
        .accessibilityHint(insight.destination == nil ? "" : "Voir le détail")
    }
}

private extension CarteInsight {
    /// Sans message, c'est la conclusion du micro-visuel qui se lit.
    var texteAccessible: String {
        if insight.message.isEmpty, case let .iconeEtTexte(_, texte) = insight.microVisuel { return texte }
        return insight.message
    }
}

// MARK: - Aperçus

#if DEBUG
#Preview("Carte - Informatif bleu") {
    CarteInsight(insight: .mockImpactSport)
        .padding()
        .frame(height: 180)
        .background(Color(.systemGroupedBackground))
}

#Preview("Carte - Attention orange") {
    CarteInsight(insight: .mockRatioMidi)
        .padding()
        .frame(height: 180)
        .background(Color(.systemGroupedBackground))
}

#Preview("Carte - Action violet") {
    CarteInsight(insight: .mockAnalyseCardio)
        .padding()
        .frame(height: 180)
        .background(Color(.systemGroupedBackground))
}

#Preview("Carte - Basale orange") {
    CarteInsight(insight: .mockBasale)
        .padding()
        .frame(height: 180)
        .background(Color(.systemGroupedBackground))
}

#Preview("Carte - Sombre") {
    CarteInsight(insight: .mockImpactSport)
        .padding()
        .frame(height: 180)
        .background(Color(.systemGroupedBackground))
        .preferredColorScheme(.dark)
}
#endif
