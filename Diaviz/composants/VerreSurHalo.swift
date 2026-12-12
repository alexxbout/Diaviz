//
//  VerreSurHalo.swift
//  diaviz
//

import SwiftUI

/// Règle de surface de l'accueil : ce qui est posé sur le halo est en verre,
/// ce qui est sur le fond de page est opaque.
///
/// Le halo transmet aux cartes « Maintenant » (rappel de lente, dernier
/// resucrage, épisode en cours) la couleur de texte qu'il a calculée et le
/// voile du verre qui garantit la lisibilité. `nil` hors du halo, ou avec
/// « Réduire la transparence » : surface opaque habituelle.
nonisolated struct VerreSurHalo: Equatable, Sendable {
    /// Couleur du texte, calculée sur les vraies couleurs du halo.
    let texte: TexteSurHalo
    /// Opacité du voile posé dans le verre : noir sous du texte blanc, blanc
    /// sous du texte sombre (`MeshScore.voileVerre`).
    let voile: Double

    var teinte: Color {
        texte == .clair ? .black.opacity(voile) : .white.opacity(voile)
    }
}

/// Couleurs de texte d'une carte « Maintenant » : celles du halo sur le
/// verre, celles du système sur une carte opaque. Explicites : les niveaux
/// hiérarchiques (`.primary`, `.secondary`) ne suivent pas le style du halo
/// de façon fiable à travers les boutons et les éléments d'accessibilité.
extension Optional where Wrapped == VerreSurHalo {
    var principal: Color { self?.texte.couleur ?? Color(.label) }
    var secondaire: Color { self?.texte.secondaire ?? Color(.secondaryLabel) }
    var tertiaire: Color { self.map { $0.texte.couleur.opacity(0.5) } ?? Color(.tertiaryLabel) }
}

extension EnvironmentValues {
    @Entry var verreSurHalo: VerreSurHalo? = nil
}

extension View {
    /// Surface d'une carte « Maintenant » : verre teinté sur le halo, carte
    /// opaque ailleurs.
    func surfaceMaintenant() -> some View {
        modifier(SurfaceMaintenant())
    }
}

private struct SurfaceMaintenant: ViewModifier {
    @Environment(\.verreSurHalo) private var verre

    func body(content: Content) -> some View {
        let forme = NiveauCarte.carte.forme
        if let verre {
            // Verre en arrière-plan, pas autour du contenu : posé autour, il
            // rend le contenu « vibrant » (en sombre, l'icône et le bouton +
            // devenaient pâles et translucides). L'urgence doit rester pleine.
            content
                .background { forme.fill(.clear).glassEffect(.regular.tint(verre.teinte), in: forme) }
                .contentShape(forme)
        } else {
            content
                .surfaceCarte()
                .shadow(color: .black.opacity(0.08), radius: 10, x: 0, y: 3)
        }
    }
}

// MARK: - Lisibilité du texte sur le verre

extension MeshScore {

    /// Voile minimal du verre des cartes : plus couvrant que celui des
    /// pastilles (0,14 / 0,22), pour que le rappel de lente se lise au
    /// premier coup d'œil.
    static let voileVerreMinimal: Double = 0.26
    static let voileVerreMaximal: Double = 0.72

    /// Contraste visé pour le texte courant des cartes en verre, **texte
    /// secondaire compris** (WCAG AA : 4,5:1), avec une marge de 10 % : le
    /// verre réel n'est qu'approché par un mélange.
    static let contrasteVerreVise: Double = 4.5 * 1.1

    /// Couleur derrière le texte d'une carte en verre, approchée : la couleur
    /// du halo mélangée au voile (noir sous du texte blanc, blanc sous du
    /// texte sombre).
    static func couleurSousVerre(_ halo: CouleurRVB, texte: TexteSurHalo, voile: Double) -> CouleurRVB {
        let cible: Double = texte == .clair ? 0 : 1
        return CouleurRVB(
            r: halo.r * (1 - voile) + cible * voile,
            g: halo.g * (1 - voile) + cible * voile,
            b: halo.b * (1 - voile) + cible * voile
        )
    }

    /// Pire contraste d'un texte (principal ou secondaire) sur le verre, sur
    /// toutes les zones du halo et toutes les phases de son animation.
    static func contrasteSurVerre(_ texte: TexteSurHalo, secondaire: Bool, score: Int?, voile: Double) -> Double {
        let opaciteTexte = secondaire ? texte.opaciteSecondaire : 1
        return phasesEchantillonVerre.flatMap { phase in
            composantes(pour: score, phase: phase, amplitude: amplitudeHalo, luminosite: luminositeHalo).map { halo in
                let fond = couleurSousVerre(halo, texte: texte, voile: voile)
                let t = texte.couleurRVB
                let lettre = CouleurRVB(
                    r: t.r * opaciteTexte + fond.r * (1 - opaciteTexte),
                    g: t.g * opaciteTexte + fond.g * (1 - opaciteTexte),
                    b: t.b * opaciteTexte + fond.b * (1 - opaciteTexte)
                )
                return ContrasteWCAG.rapport(lettre, fond)
            }
        }.min() ?? 1
    }

    /// Voile du verre : le plus léger qui donne au texte secondaire le
    /// contraste visé sur toute la surface du halo, jamais sous le minimum.
    static func voileVerre(_ texte: TexteSurHalo, score: Int?) -> Double {
        var voile = voileVerreMinimal
        while voile < voileVerreMaximal,
              contrasteSurVerre(texte, secondaire: true, score: score, voile: voile) < contrasteVerreVise {
            voile += 0.02
        }
        return min(voile, voileVerreMaximal)
    }

    private static let phasesEchantillonVerre: [Double] = stride(from: 0, to: 4 * .pi, by: .pi / 4).map { $0 }
}
