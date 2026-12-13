//
//  MeshOrganique.swift
//  diaviz
//

import SwiftUI

/// Fond animé de la carte du score (accueil) : un dégradé maillé 3×3 dont
/// les points de contrôle se déplacent lentement et loin, pour que les
/// couleurs se mélangent et se redessinent en continu.
///
/// Historique (13 décembre 2026) :
/// - mesh 4×4 à petits décalages : trop rapide, « linéaire », rien ne
///   voyageait ;
/// - taches floues superposées : les couleurs voyageaient, mais on voyait
///   « des points qui se déplacent », pas un dégradé qui se mélange.
///
/// Ici :
/// - **Points** : le point central parcourt presque toute la carte (0,2 à
///   0,8), les milieux de bord glissent le long de leur bord (0,22 à 0,78),
///   les coins restent fixes. Aucun croisement possible, donc aucun pli.
///   Trajets lisses non périodiques (trois sinus en rapport de nombre d'or),
///   vitesse variable, traversée en ~10 à 16 s.
/// - **Couleurs** : chaque point a sa nuance (dans ± 24,5° autour de la
///   teinte du score), sa profondeur (plus saturé et sombre) ou sa clarté,
///   et cette nuance dérive lentement : les mélanges changent sans cesse.
/// - **Contraste** : le pire cas se calcule sur les couleurs réellement
///   prises par le mesh (échantillonnées sur un long mouvement) ; un voile très léger s'applique si
///   le texte retenu descendait sous 3:1.
///
/// Calculs en Double (le temps vaut ~10⁹ s depuis 2001).
enum BlobsScore {

    private static let phi = (1 + 5.0.squareRoot()) / 2

    /// Bruit lisse dans [-1, 1] : trois sinus à fréquences f, f·φ, f·φ².
    static func bruit(_ t: Double, frequence f: Double, graine g: Double) -> Double {
        0.55 * sin(f * t + g)
            + 0.30 * sin(f * phi * t + 2.1 * g + 1.3)
            + 0.15 * sin(f * phi * phi * t + 3.7 * g + 2.9)
    }

    // MARK: Points

    /// Les 9 points du mesh 3×3 à l'instant `s` (secondes).
    /// - Parameter agitation: 1 = habituelle ; plus ample à l'ouverture.
    static func points(temps s: Double, agitation: Double = 1) -> [SIMD2<Float>] {
        let ample = min(1, 0.85 + 0.15 * agitation)
        func milieuBord(_ g: Double) -> Double { 0.5 + 0.28 * ample * bruit(s, frequence: 0.21, graine: g) }
        let centre = SIMD2(
            0.5 + 0.30 * ample * bruit(s, frequence: 0.19, graine: 0.4),
            0.5 + 0.30 * ample * bruit(s, frequence: 0.16, graine: 3.3)
        )
        let p: [SIMD2<Double>] = [
            SIMD2(0, 0), SIMD2(milieuBord(1.1), 0), SIMD2(1, 0),
            SIMD2(0, milieuBord(2.7)), centre, SIMD2(1, milieuBord(4.2)),
            SIMD2(0, 1), SIMD2(milieuBord(5.6), 1), SIMD2(1, 1),
        ]
        return p.map { SIMD2(Float($0.x), Float($0.y)) }
    }

    // MARK: Couleurs

    /// Caractère de chaque point : nuance de base (part de l'écart maximal),
    /// profondeur (−1 = profond : saturé, sombre ; +1 = clair).
    private static let nuances: [Double] = [+0.6, -0.2, -0.7, +0.1, -0.3, +0.8, -0.6, +0.5, +0.2]
    private static let profondeurs: [Double] = [+0.8, -0.2, -0.9, +0.3, -1.0, +0.6, -0.5, +0.9, -0.1]

    static let luminosite = (base: 0.843, ecart: 0.032)
    static let saturation = (base: 0.865, ecart: 0.055)

    private static func couleur(teinte h: Double, nuance: Double, profondeur: Double) -> CouleurRVB {
        let t = h + nuance
        return CouleurRVB.depuisTSL(
            teinte: t - floor(t),
            saturation: saturation.base - saturation.ecart * profondeur,
            luminosite: (luminosite.base + luminosite.ecart * profondeur) * MeshScore.luminositeHalo
        )
    }

    private static func teinte(_ score: Int?) -> Double {
        score.map(CouleurScore.hue(pour:)) ?? MeshScore.teinteSansScore
    }

    /// Couleurs brutes des 9 points à l'instant `s`.
    static func couleursBrutes(pour score: Int?, temps s: Double) -> [CouleurRVB] {
        let h = teinte(score)
        let ecart = MeshScore.ecartTeinteMax(amplitude: MeshScore.amplitudeHalo)
        return (0..<9).map { i in
            let g = Double(i) * 1.618
            // Dérive lente : la nuance glisse de ± 0,45 autour de sa base,
            // bornée à ± 1 (± 24,5°).
            let n = max(-1, min(1, nuances[i] + 0.45 * bruit(s, frequence: 0.11, graine: g)))
            let p = max(-1, min(1, profondeurs[i] + 0.25 * bruit(s, frequence: 0.09, graine: g + 2.2)))
            return couleur(teinte: h, nuance: ecart * n, profondeur: p)
        }
    }

    /// Couleurs que le mesh prend réellement, échantillonnées sur ~13 min
    /// de mouvement (les trajets ne se répètent pas, mais restent dans les
    /// mêmes bornes) : sert au pire contraste. Mémorisé par score.
    static func paletteBrute(pour score: Int?) -> [CouleurRVB] {
        let cle = score ?? -1
        if let connue = cachePalette[cle] { return connue }
        let couleurs = (0..<800).flatMap { couleursBrutes(pour: score, temps: Double($0) * 0.97) }
        cachePalette[cle] = couleurs
        return couleurs
    }

    private static var cachePalette: [Int: [CouleurRVB]] = [:]
    private static var cacheVoile: [Int: (valeur: Double, cible: Double)] = [:]

    // MARK: Voile de lisibilité

    /// Contraste visé pour le grand chiffre, avec une petite marge.
    static let contrasteVise = 3.1

    private static func voiler(_ c: CouleurRVB, _ v: Double, vers cible: Double) -> CouleurRVB {
        CouleurRVB(r: c.r * (1 - v) + cible * v, g: c.g * (1 - v) + cible * v, b: c.b * (1 - v) + cible * v)
    }

    /// Voile le plus léger (vers le noir sous un texte blanc, vers le blanc
    /// sous un texte sombre) qui atteint `contrasteVise`, 0,3 au plus.
    static func voile(_ brute: [CouleurRVB], texte: TexteSurHalo) -> Double {
        let cible = texte == .clair ? 0.0 : 1.0
        for pas in 0...30 {
            let v = Double(pas) / 100
            let pire = brute.map { ContrasteWCAG.rapport(texte.couleurRVB, voiler($0, v, vers: cible)) }.min() ?? 1
            if pire >= contrasteVise { return v }
        }
        return 0.3
    }

    /// Voile du score pour un texte (calculé sur les extrêmes).
    static func voile(pour score: Int?, texte: TexteSurHalo? = nil) -> (valeur: Double, cible: Double) {
        let t = texte ?? MeshScore.texteSurHalo(score: score)
        let cle = (score ?? -1) * 2 + (t == .clair ? 0 : 1)
        if let connu = cacheVoile[cle] { return connu }
        let v = (valeur: voile(paletteBrute(pour: score), texte: t), cible: t == .clair ? 0.0 : 1.0)
        cacheVoile[cle] = v
        return v
    }

    /// Extrêmes voilés : toute couleur affichée est dans leur enveloppe.
    static func palette(pour score: Int?, texte: TexteSurHalo? = nil) -> [CouleurRVB] {
        let v = voile(pour: score, texte: texte)
        return paletteBrute(pour: score).map { voiler($0, v.valeur, vers: v.cible) }
    }

    /// Couleurs affichées des 9 points (voilées).
    static func couleurs(pour score: Int?, temps s: Double) -> [CouleurRVB] {
        let v = voile(pour: score)
        return couleursBrutes(pour: score, temps: s).map { voiler($0, v.valeur, vers: v.cible) }
    }

    /// Mesh de la carte, avec transition perceptuelle `depart` → `arrivee`.
    static func gradient(depart: Int?, arrivee: Int?, progres: Double, temps s: Double, agitation: Double = 1) -> MeshGradient {
        let fin = couleurs(pour: arrivee, temps: s)
        let c = progres < 1
            ? zip(couleurs(pour: depart, temps: s), fin).map { MelangeCouleur.melanger($0, $1, progres: progres) }
            : fin
        return MeshGradient(
            width: 3, height: 3,
            points: points(temps: s, agitation: agitation),
            colors: c.map(\.couleur),
            smoothsColors: true,
            colorSpace: .perceptual
        )
    }
}

extension MeshScore {
    /// Couleurs sur lesquelles le texte peut tomber : les extrêmes voilés.
    static func composantesOrganiques(pour score: Int?, phase: Double) -> [CouleurRVB] {
        BlobsScore.palette(pour: score)
    }
}
