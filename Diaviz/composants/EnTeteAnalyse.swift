//
//  EnTeteAnalyse.swift
//  diaviz
//

import SwiftUI

/// Carte de présentation posée en tête d'une page d'analyse : un dégradé
/// génératif fixe au grain léger, le nom de l'analyse et une phrase qui dit ce qu'elle
/// observe.
///
/// **Aucun asset.** Une image aurait dû être déclinée en @2x/@3x, refaite pour
/// le mode clair et retouchée à chaque évolution de palette ; le dégradé, lui,
/// suit le thème et s'adapte à toutes les tailles. C'est aussi la grammaire
/// que l'app parle déjà avec le mesh de la carte de score.
///
/// **Pas de Liquid Glass** : le verre est la couche de chrome qui flotte
/// au-dessus du contenu (pilules, barres). Cette carte *est* du contenu — du
/// verre ici n'aurait rien à échantillonner et se lirait terne.
///
/// L'accroche reste **descriptive**, jamais un verdict : elle dit ce que la
/// page regarde, la conclusion appartient aux cartes qui suivent.
struct EnTeteAnalyse: View {

    /// Ambiance d'une page d'analyse. Le **sujet** (icône, grain) est propre à
    /// la page ; la **couleur** vient de son domaine (`DomaineDiaviz`) : deux
    /// analyses du même domaine portent la même teinte, une page ne s'invente
    /// pas sa couleur. Les pages qui n'analysent rien (Mes données,
    /// Bibliothèque, liste des épisodes) n'ont pas de bandeau du tout.
    enum Ambiance {
        /// Tendance basale — domaine Nuit.
        case nuit
        /// Hypos au coucher — domaine Nuit.
        case coucher
        /// Détail du score — vert-jaune fixe. Exception à la règle des
        /// domaines, choisie par Alexandre le 6 décembre 2026 : le bandeau
        /// garde la teinte historique du score. Teinte **fixe** : elle ne
        /// suit pas la valeur du score, sinon la carte annoncerait le verdict
        /// avant qu'on l'ait lu.
        case score
        /// Écart de ratio (R1) — domaine Repas.
        case ratio
        /// Glucides de la semaine — domaine Repas.
        case glucides
        /// Repas à revoir — domaine Repas.
        case repasARevoir
        /// Charge d'activité — domaine Sport.
        case chargeActivite
        /// Détail d'un épisode déclaré — domaine Épisodes.
        case episodes

        /// Décale le motif de bruit d'une analyse à l'autre : deux cartes
        /// affichées l'une sous l'autre partageraient sinon exactement le même
        /// grain, ce que l'œil repère.
        var graineGrain: Float {
            switch self {
            case .nuit:         0
            case .coucher:      137
            case .score:        271
            case .ratio:        419
            case .glucides:     563
            case .repasARevoir: 853
            case .chargeActivite: 1129
            case .episodes:     1283
            }
        }

        /// SF Symbol du badge — le sujet de la page, pas sa conclusion.
        var icone: String {
            switch self {
            case .nuit:         "moon.stars.fill"
            case .coucher:      "moon.zzz.fill"
            case .score:        "target"
            case .ratio:        "chart.dots.scatter"
            case .glucides:     "chart.bar.xaxis"
            case .repasARevoir: "fork.knife"
            case .chargeActivite: "flame.fill"
            case .episodes:     "calendar.badge.clock"
            }
        }

        /// Domaine dont la page prend la couleur. Le score n'en a pas.
        var domaine: DomaineDiaviz {
            switch self {
            case .nuit, .coucher:                     .nuit
            case .ratio, .glucides, .repasARevoir:    .repas
            case .chargeActivite:                     .sport
            case .episodes:                           .episodes
            case .score:                              .neutre
            }
        }

        /// Cinq teintes, du fond le plus profond au halo le plus vif. Un
        /// dégradé linéaire à deux couleurs se lit comme un aplat ; ces cinq
        /// nuances réparties sur une grille donnent des courants de couleur
        /// qui ne se répètent pas, comme le mesh de la carte de score.
        ///
        /// Chaque teinte porte sa variante claire : en mode clair le dégradé
        /// ne s'éclaircit pas — il resterait sous le texte blanc — il change
        /// de valeur en gardant sa densité.
        var palette: (profond: Color, fond: Color, milieu: Color, halo: Color, second: Color) {
            if self == .score { return Self.paletteScore }
            return Self.palette(du: domaine)
        }

        /// Vert-jaune du détail du score, hors règle des domaines.
        private static let paletteScore: (profond: Color, fond: Color, milieu: Color, halo: Color, second: Color) = (
            Color(sombre: (0x0D, 0x2A, 0x18), clair: (0x18, 0x45, 0x2A)),
            Color(sombre: (0x14, 0x40, 0x20), clair: (0x22, 0x5E, 0x33)),
            Color(sombre: (0x33, 0x76, 0x2C), clair: (0x44, 0x88, 0x3A)),
            Color(sombre: (0x8C, 0xD4, 0x40), clair: (0x88, 0xBC, 0x46)),
            Color(sombre: (0xD2, 0xDE, 0x3E), clair: (0xC2, 0xCC, 0x4A))
        )

        /// Une palette par domaine, déclinée de sa couleur (`DomaineDiaviz`).
        private static func palette(du domaine: DomaineDiaviz) -> (profond: Color, fond: Color, milieu: Color, halo: Color, second: Color) {
            switch domaine {
            case .nuit:
                (
                    Color(sombre: (0x0C, 0x12, 0x28), clair: (0x39, 0x40, 0x94)),
                    Color(sombre: (0x13, 0x1E, 0x3F), clair: (0x5B, 0x66, 0xC2)),
                    Color(sombre: (0x1D, 0x30, 0x65), clair: (0x7A, 0x84, 0xD4)),
                    Color(sombre: (0x68, 0x59, 0xCD), clair: (0x99, 0x91, 0xE8)),
                    Color(sombre: (0x35, 0x77, 0xC2), clair: (0x5F, 0x97, 0xDB))
                )
            case .repas:
                (
                    Color(sombre: (0x03, 0x1C, 0x38), clair: (0x07, 0x3C, 0x78)),
                    Color(sombre: (0x05, 0x2E, 0x5C), clair: (0x0A, 0x56, 0xA8)),
                    Color(sombre: (0x08, 0x4A, 0x94), clair: (0x0E, 0x74, 0xD4)),
                    Color(sombre: (0x0C, 0x6C, 0xCC), clair: (0x2A, 0x94, 0xF0)),
                    Color(sombre: (0x24, 0x94, 0xF2), clair: (0x62, 0xB8, 0xFA))
                )
            case .sport:
                (
                    Color(sombre: (0x28, 0x16, 0x04), clair: (0x6E, 0x3F, 0x0A)),
                    Color(sombre: (0x45, 0x25, 0x06), clair: (0x8F, 0x54, 0x0C)),
                    Color(sombre: (0x7A, 0x42, 0x0A), clair: (0xB8, 0x71, 0x18)),
                    Color(sombre: (0xE8, 0x8A, 0x1E), clair: (0xE0, 0x91, 0x2E)),
                    Color(sombre: (0xD9, 0x52, 0x1E), clair: (0xD1, 0x5C, 0x2A))
                )
            case .episodes:
                (
                    Color(sombre: (0x24, 0x1B, 0x02), clair: (0x6A, 0x4E, 0x04)),
                    Color(sombre: (0x3E, 0x2E, 0x04), clair: (0x86, 0x64, 0x06)),
                    Color(sombre: (0x6E, 0x52, 0x06), clair: (0xA8, 0x80, 0x0A)),
                    Color(sombre: (0xE0, 0xA8, 0x00), clair: (0xD6, 0xA4, 0x14)),
                    Color(sombre: (0x9A, 0x7A, 0x2A), clair: (0xB0, 0x8E, 0x3A))
                )
            case .medications:
                (
                    // Violet de Médications.
                    Color(sombre: (0x1C, 0x0A, 0x28), clair: (0x46, 0x16, 0x62)),
                    Color(sombre: (0x2E, 0x10, 0x44), clair: (0x62, 0x22, 0x88)),
                    Color(sombre: (0x52, 0x1C, 0x78), clair: (0x84, 0x30, 0xB2)),
                    Color(sombre: (0xB8, 0x48, 0xE6), clair: (0xC0, 0x5C, 0xE8)),
                    Color(sombre: (0x6E, 0x44, 0xD8), clair: (0x86, 0x62, 0xE0))
                )
            case .resucrage:
                (
                    Color(sombre: (0x28, 0x08, 0x0C), clair: (0x6B, 0x1C, 0x1A)),
                    Color(sombre: (0x45, 0x0E, 0x12), clair: (0x8E, 0x2C, 0x22)),
                    Color(sombre: (0x78, 0x1C, 0x16), clair: (0xB6, 0x44, 0x2A)),
                    Color(sombre: (0xE0, 0x3A, 0x3A), clair: (0xD8, 0x4A, 0x46)),
                    Color(sombre: (0xCE, 0x2E, 0x3E), clair: (0xC8, 0x44, 0x4A))
                )
            case .neutre:
                // Graphite légèrement bleuté : neutre sans être mort, et le
                // texte blanc garde son contraste dans les deux thèmes.
                (
                    Color(sombre: (0x12, 0x14, 0x18), clair: (0x2E, 0x32, 0x3A)),
                    Color(sombre: (0x1E, 0x21, 0x27), clair: (0x40, 0x45, 0x4F)),
                    Color(sombre: (0x30, 0x34, 0x3D), clair: (0x58, 0x5E, 0x6A)),
                    Color(sombre: (0x6A, 0x72, 0x80), clair: (0x7E, 0x86, 0x94)),
                    Color(sombre: (0x4A, 0x55, 0x6A), clair: (0x62, 0x6E, 0x84))
                )
            }
        }
    }


    var surtitre: String? = nil
    let titre: String
    let accroche: String
    let ambiance: Ambiance
    /// Hauteur laissée libre en bas du bandeau, pour des contrôles posés
    /// dessus par la page (pilules de l'analyse du coucher).
    var reserveBas: CGFloat = 0

    /// Hauteur minimale — le contenu peut la dépasser en gros corps de texte,
    /// jamais l'inverse : une carte qui rétrécit casserait le rythme des pages
    /// entre elles.
    private static let hauteurMinimale: CGFloat = 148

    /// Présent quand la page a demandé le bandeau bord à bord
    /// (`pageAvecBandeau`) ; absent, l'en-tête reste une carte arrondie.
    @Environment(EtatBandeau.self) private var bandeau: EtatBandeau?
    @Environment(\.accessibilityReduceMotion) private var reduireAnimations
    /// Le grain est plus discret en mode clair : sur un fond lumineux, la
    /// même amplitude se lit comme de la saleté plutôt que comme une matière.
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let bandeau {
                enBandeau(bandeau)
            } else {
                ZStack(alignment: .bottomLeading) {
                    fond
                    contenu
                }
                .frame(maxWidth: .infinity, minHeight: Self.hauteurMinimale, alignment: .bottomLeading)
                .clipShape(NiveauCarte.carte.forme)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel([surtitre, titre, accroche].compactMap { $0 }.joined(separator: ". "))
    }

    /// En-tête d'une page à bandeau : une carte comme les autres, dans les
    /// marges de la page et à la hauteur de son contenu, avec une typographie
    /// plus ample et une ombre légère.
    ///
    /// La page ignore la zone sûre du haut (`pageAvecBandeau`) : la carte
    /// réserve elle-même la hauteur des barres au-dessus d'elle.
    private func enBandeau(_ etat: EtatBandeau) -> some View {
        contenu
            .padding(.bottom, reserveBas)
            .frame(maxWidth: .infinity, alignment: .bottomLeading)
            .background {
                let parallaxe = !reduireAnimations
                let repos = etat.margeHaute + Self.ecartSousBarre
                fond
                    // Au défilement, le dégradé remonte moins vite que le
                    // texte : effet de profondeur, coupé par Réduire les
                    // animations. Décalé *dans* la carte, qui reste en place.
                    .visualEffect { vue, proxy in
                        let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
                        return vue.offset(y: parallaxe ? max(0, repos - y) * 0.4 : 0)
                    }
                    .clipShape(NiveauCarte.carte.forme)
                    .shadow(color: .black.opacity(0.14), radius: 12, x: 0, y: 6)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .scrollView(axis: .vertical)).maxY
            } action: { bas in
                etat.basBandeau = bas
                // Replié dès que le bas de la carte passe sous la barre de
                // navigation : la barre reprend alors le titre en petit.
                etat.replie = bas - reserveBas < etat.margeHaute + 24
            }
            // Même écart sous la barre sur toutes les pages, égal à la marge
            // latérale des cartes, quelle que soit la marge haute de la page.
            .padding(.top, etat.margeHaute + Self.ecartSousBarre - etat.debordHaut)
    }

    /// Écart entre la barre de navigation et la carte : la marge latérale
    /// des pages.
    private static let ecartSousBarre: CGFloat = 16

    private var fond: some View {
        let p = ambiance.palette
        let couleurs: [Color] = [
            p.halo,    p.milieu, p.second,
            p.milieu,  p.fond,   p.milieu,
            p.fond,    p.profond, p.fond,
        ]
        // Dégradé fixe, sans animation d'arrivée : il s'affiche directement
        // dans sa position finale.
        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                // Grille volontairement irrégulière : une grille droite
                // produit des bandes horizontales, un point décalé suffit à
                // faire couler la couleur en diagonale.
                SIMD2<Float>(0, 0), SIMD2<Float>(0.55, 0), SIMD2<Float>(1, 0),
                SIMD2<Float>(0, 0.45), SIMD2<Float>(0.38, 0.58), SIMD2<Float>(1, 0.38),
                SIMD2<Float>(0, 1), SIMD2<Float>(0.62, 1), SIMD2<Float>(1, 1),
            ],
            colors: couleurs,
            colorSpace: .perceptual
        )
        // Grain appliqué **au dégradé**, pas en calque au-dessus : le shader
        // reçoit la couleur déjà rendue et la fait varier pixel par pixel.
        // Volontairement léger (environ la moitié de l'ancienne amplitude,
        // choix du 6 décembre 2026) : une texture qu'on devine, pas une
        // matière qui s'impose. Le bruit reste centré sur zéro, donc le texte
        // blanc garde son contraste.
        .colorEffect(
            ShaderLibrary.grainDiaviz(
                .float(colorScheme == .dark ? 0.09 : 0.06),
                .float(ambiance.graineGrain)
            )
        )
    }

    /// Badge en haut, titre et accroche en bas — le `Spacer` les repousse
    /// chacun vers son bord. Les trois étaient auparavant collés au bas de la
    /// carte, ce qui laissait la moitié haute du dégradé vide et resserrait
    /// tout le texte sur quelques points de hauteur.
    private var contenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let surtitre {
                badge(surtitre)
            }

            Spacer(minLength: 12)

            // En bandeau, la place gagnée va au titre — grand titre gras,
            // légèrement resserré comme ceux d'iOS — et à une accroche plus
            // lisible, interlignée. En carte, la hiérarchie reste compacte.
            VStack(alignment: .leading, spacing: bandeau == nil ? 4 : 6) {
                Text(titre)
                    .font(bandeau == nil ? .title.weight(.semibold) : .largeTitle.weight(.bold))
                    .tracking(bandeau == nil ? 0 : -0.4)
                    .foregroundStyle(.white)
                Text(accroche)
                    .font(bandeau == nil ? .footnote : .subheadline)
                    .lineSpacing(bandeau == nil ? 0 : 2)
                    .foregroundStyle(.white.opacity(bandeau == nil ? 0.72 : 0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
    }

    /// Capsule en **Liquid Glass**, seul élément de la carte qui s'y prête :
    /// elle flotte au-dessus du dégradé — donc au-dessus de contenu, l'usage
    /// exact du matériau — et va y échantillonner ses couleurs, ce qu'un voile
    /// blanc à opacité fixe ne sait pas faire. Le reste de la carte reste du
    /// contenu, et le contenu ne se pose pas sur du verre.
    private func badge(_ libelle: String) -> some View {
        // Plus grand en bandeau, à l'échelle du grand titre.
        let grand = bandeau != nil
        return HStack(spacing: grand ? 6 : 5) {
            Image(systemName: ambiance.icone)
                .font(grand ? .footnote.weight(.semibold) : .caption2.weight(.semibold))
            Text(libelle)
                .font(grand ? .subheadline.weight(.semibold) : .caption.weight(.medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, grand ? 12 : 10)
        .padding(.vertical, grand ? 7 : 5)
        .glassEffect(.regular, in: .capsule)
    }
}

// MARK: - Couleur adaptative

private extension Color {

    /// Couleur définie par ses composantes sombres **et** claires — le texte
    /// posé dessus reste blanc dans les deux thèmes, le dégradé doit donc
    /// garder sa densité en mode clair plutôt que de s'éclaircir.
    init(sombre: (Int, Int, Int), clair: (Int, Int, Int)) {
        // `@Sendable` : UIKit résout la couleur sur le fil de rendu de SwiftUI.
        // Héritée du MainActor, la fermeture arrêtait l'app pendant une
        // animation de couleur (changement d'onglet du coucher).
        self.init(uiColor: UIColor { @Sendable traits in
            let c = traits.userInterfaceStyle == .dark ? sombre : clair
            return UIColor(
                red: CGFloat(c.0) / 255,
                green: CGFloat(c.1) / 255,
                blue: CGFloat(c.2) / 255,
                alpha: 1
            )
        })
    }
}

// MARK: - Aperçus

#if DEBUG
#Preview("Les deux analyses") {
    ScrollView {
        VStack(spacing: 12) {
            EnTeteAnalyse(
                surtitre: "Analyse du coucher",
                titre: "Tendance basale",
                accroche: "La pente de vos nuits profondes, mesurée depuis votre prise de lente.",
                ambiance: .nuit
            )
            EnTeteAnalyse(
                surtitre: "Analyse du coucher",
                titre: "Hypos au coucher",
                accroche: "Ce qui suit vos soirées, selon la façon dont elles commencent.",
                ambiance: .coucher
            )
        }
        .padding(16)
    }
    .background(Color(.systemGroupedBackground))
}

#Preview("Mode clair") {
    ScrollView {
        VStack(spacing: 12) {
            EnTeteAnalyse(titre: "Tendance basale", accroche: "14 nuits analysées, zone 3 ancrée sur votre lente.", ambiance: .nuit)
            EnTeteAnalyse(titre: "Hypos au coucher", accroche: "Ce qui suit vos soirées, selon la façon dont elles commencent.", ambiance: .coucher)
        }
        .padding(16)
    }
    .background(Color(.systemGroupedBackground))
    .preferredColorScheme(.light)
}

#Preview("Texte agrandi") {
    ScrollView {
        EnTeteAnalyse(
            surtitre: "Analyse du coucher",
            titre: "Tendance basale",
            accroche: "La pente de vos nuits profondes, mesurée depuis votre prise de lente.",
            ambiance: .nuit
        )
        .padding(16)
    }
    .background(Color(.systemGroupedBackground))
    .environment(\.dynamicTypeSize, .accessibility2)
}
#endif
