//
//  MeshOrganique.swift
//  diaviz
//

import SwiftUI

/// Mouvement « organique » du dégradé de la carte du score (accueil).
///
/// L'ancien mouvement (`MeshScore.points`, `colors`) repose sur des orbites
/// de Lissajous et un motif de teintes en table, en signes alternés : la
/// boucle se reconnaît, et deux rangées voisines de signes opposés
/// dessinaient un pli de couleur sur une carte peu haute.
///
/// Ici, rien n'est périodique :
/// - chaque point bouge selon une somme de trois sinus dont les fréquences
///   sont en rapport de nombre d'or (incommensurables : la figure ne se
///   referme jamais), avec des fréquences et des phases propres à chaque
///   point et à chaque axe ;
/// - les teintes sont un **champ continu** de la position (trois ondes qui
///   traversent la carte dans des directions et à des vitesses différentes),
///   jamais une table : aucun saut entre deux points voisins ;
/// - l'amplitude est bornée pour qu'aucun point ne croise un voisin (pas de
///   pli du mesh), l'écart de teinte reste dans ± 24,5° autour du score, et
///   la couleur moyenne ne bouge pas.
///
/// Tous les calculs se font en Double (la phase vaut ~10⁹ rad).
extension MeshScore {

    private static let phi = (1 + 5.0.squareRoot()) / 2

    /// Amplitude maximale du déplacement d'un point intérieur (en part de la
    /// carte), par axe. Écart entre deux points voisins : 1/3, donc aucun
    /// croisement possible (2 × 0,08 + glissement commun < 1/3).
    static let amplitudeOrganiqueX: Double = 0.08
    static let amplitudeOrganiqueY: Double = 0.07
    /// Glissement des points de bord le long de leur bord.
    static let amplitudeOrganiqueBord: Double = 0.06

    /// Bruit lisse dans [-1, 1] : trois sinus à fréquences f, f·φ, f·φ².
    private static func bruit(_ t: Double, frequence f: Double, graine g: Double) -> Double {
        0.55 * sin(f * t + g)
            + 0.30 * sin(f * phi * t + 2.1 * g + 1.3)
            + 0.15 * sin(f * phi * phi * t + 3.7 * g + 2.9)
    }

    /// Les 16 points du mesh. Coins fixes, bords glissant le long de leur
    /// bord, intérieurs libres.
    /// - Parameter agitation: 1 = habituelle ; plus ample pendant l'ouverture
    ///   (glissement **commun**, qui ne change pas l'ordre des points).
    static func pointsOrganiques(phase t: Double, agitation: Float = 1) -> [SIMD2<Float>] {
        let surplus = Double(max(0, agitation - 1)) / 1.5
        let communX = 0.13 * surplus * sin(0.7 * t)
        let communY = 0.10 * surplus * cos(0.55 * t)
        return (0..<16).map { i in
            let ligne = i / 4, colonne = i % 4
            var x = Double(colonne) / 3, y = Double(ligne) / 3
            let coin = (ligne == 0 || ligne == 3) && (colonne == 0 || colonne == 3)
            guard !coin else { return SIMD2(Float(x), Float(y)) }
            let g = Double(i) * 1.618
            let f = 0.29 + 0.05 * Double(i % 5)
            let bordH = ligne == 0 || ligne == 3
            let bordV = colonne == 0 || colonne == 3
            if bordH {
                x += amplitudeOrganiqueBord * bruit(t, frequence: f, graine: g) + communX
            } else if bordV {
                y += amplitudeOrganiqueBord * bruit(t, frequence: f, graine: g) + communY
            } else {
                x += amplitudeOrganiqueX * bruit(t, frequence: f, graine: g) + communX
                y += amplitudeOrganiqueY * bruit(t, frequence: f * 1.13, graine: g + 0.77) + communY
            }
            return SIMD2(Float(x), Float(y))
        }
    }

    /// Les 16 couleurs, champ continu de la position et du temps.
    static func couleursOrganiques(
        hue h: Double, phase t: Double, amplitude: Double = amplitudeHalo, luminosite facteur: Double = luminositeHalo
    ) -> [CouleurRVB] {
        let ecart = ecartTeinteMax(amplitude: amplitude)
        let contraste = min(amplitude, 1.5)
        let deuxPi = 2 * Double.pi
        return (0..<16).map { i in
            let x = Double(i % 4) / 3, y = Double(i / 4) / 3
            let s = 0.60 * sin(deuxPi * (0.55 * x + 0.35 * y) - 0.45 * t)
                + 0.45 * sin(deuxPi * (-0.40 * x + 0.60 * y) - 0.45 * phi * t + 1.7)
                + 0.25 * sin(deuxPi * (0.30 * x - 0.20 * y) + 0.45 / phi * t + 4.1)
            // Somme bornée à ±1,3, adoucie par tanh : reste dans ± écart.
            let dh = ecart * tanh(1.5 * s) / tanh(1.95)
            let lum = 0.85 + 0.025 * contraste * sin(deuxPi * (0.45 * x - 0.50 * y) + 0.30 * phi * t + 0.8)
            let sat = 0.86 + 0.02 * sin(deuxPi * (0.20 * x + 0.50 * y) - 0.21 * t + 2.3)
            let teinte = h + dh
            return CouleurRVB.depuisTSL(teinte: teinte - floor(teinte), saturation: sat, luminosite: lum * facteur)
        }
    }

    /// Couleurs de la carte pour un score (`nil` = bleu sans score).
    static func composantesOrganiques(pour score: Int?, phase: Double) -> [CouleurRVB] {
        couleursOrganiques(hue: score.map(CouleurScore.hue(pour:)) ?? teinteSansScore, phase: phase)
    }

    /// Mesh de la carte, avec transition perceptuelle `depart` → `arrivee`.
    static func gradientOrganique(
        depart: Int?, arrivee: Int?, progres: Double, phase: Double, agitation: Float = 1
    ) -> MeshGradient {
        let fin = composantesOrganiques(pour: arrivee, phase: phase)
        let couleurs: [CouleurRVB]
        if progres < 1 {
            let debut = composantesOrganiques(pour: depart, phase: phase)
            couleurs = zip(debut, fin).map { MelangeCouleur.melanger($0, $1, progres: progres) }
        } else {
            couleurs = fin
        }
        return MeshGradient(
            width: 4, height: 4,
            points: pointsOrganiques(phase: phase, agitation: agitation),
            colors: couleurs.map(\.couleur),
            smoothsColors: true,
            colorSpace: .perceptual
        )
    }
}
