//
//  MelangeCouleur.swift
//  diaviz
//
//  Mélange de deux couleurs dans un espace perceptuel (OKLab), pour la
//  transition du halo de l'accueil : bleu « pas encore de score » → teinte
//  du score.
//

import SwiftUI

/// Couleur sRGB, composantes dans [0, 1]. Valeur pure, comparable en test.
nonisolated struct CouleurRVB: Equatable, Sendable {
    var r: Double
    var g: Double
    var b: Double

    /// Conversion depuis teinte / saturation / luminosité, mêmes conventions
    /// que `Color(hue:saturation:brightness:)` (sRGB).
    static func depuisTSL(teinte h: Double, saturation s: Double, luminosite v: Double) -> CouleurRVB {
        let h6 = (h - floor(h)) * 6
        let i = Int(h6) % 6
        let f = h6 - floor(h6)
        let p = v * (1 - s)
        let q = v * (1 - s * f)
        let t = v * (1 - s * (1 - f))
        switch i {
        case 0:  return CouleurRVB(r: v, g: t, b: p)
        case 1:  return CouleurRVB(r: q, g: v, b: p)
        case 2:  return CouleurRVB(r: p, g: v, b: t)
        case 3:  return CouleurRVB(r: p, g: q, b: v)
        case 4:  return CouleurRVB(r: t, g: p, b: v)
        default: return CouleurRVB(r: v, g: p, b: q)
        }
    }

    var couleur: Color { Color(red: r, green: g, blue: b) }
}

/// Mélange perceptuel de deux couleurs.
///
/// **Pourquoi pas une interpolation de teinte** : du bleu (teinte ≈ 0,6) au
/// rouge (teinte 0), la teinte passe par le vert. Le halo afficherait une
/// fraction de seconde la couleur d'une « bonne journée » avant de tomber
/// sur un mauvais score. Mélanger les couleurs dans OKLab passe par le
/// violet, jamais par le vert.
nonisolated enum MelangeCouleur {

    /// Couleur à `progres` (0 = `depart`, 1 = `arrivee`, borné) entre deux
    /// couleurs, mélangées dans OKLab.
    static func melanger(_ depart: CouleurRVB, _ arrivee: CouleurRVB, progres: Double) -> CouleurRVB {
        let t = min(1, max(0, progres))
        let a = versOKLab(depart)
        let b = versOKLab(arrivee)
        return depuisOKLab((
            l: a.l + (b.l - a.l) * t,
            a: a.a + (b.a - a.a) * t,
            b: a.b + (b.b - a.b) * t
        ))
    }

    // MARK: OKLab (Björn Ottosson, 2020)

    private static func versLineaire(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func depuisLineaire(_ c: Double) -> Double {
        let v = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
        return min(1, max(0, v))
    }

    private static func versOKLab(_ c: CouleurRVB) -> (l: Double, a: Double, b: Double) {
        let r = versLineaire(c.r), g = versLineaire(c.g), b = versLineaire(c.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (
            l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }

    private static func depuisOKLab(_ lab: (l: Double, a: Double, b: Double)) -> CouleurRVB {
        let l = pow(lab.l + 0.3963377774 * lab.a + 0.2158037573 * lab.b, 3)
        let m = pow(lab.l - 0.1055613458 * lab.a - 0.0638541728 * lab.b, 3)
        let s = pow(lab.l - 0.0894841775 * lab.a - 1.2914855480 * lab.b, 3)
        return CouleurRVB(
            r: depuisLineaire(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            g: depuisLineaire(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            b: depuisLineaire(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
        )
    }
}

/// Contraste WCAG 2.x entre deux couleurs sRGB.
nonisolated enum ContrasteWCAG {

    /// Luminance relative (sRGB linéarisé, coefficients Rec. 709).
    static func luminance(_ c: CouleurRVB) -> Double {
        func lineaire(_ v: Double) -> Double {
            v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lineaire(c.r) + 0.7152 * lineaire(c.g) + 0.0722 * lineaire(c.b)
    }

    /// Rapport de contraste, de 1:1 à 21:1.
    static func rapport(_ a: CouleurRVB, _ b: CouleurRVB) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

extension TexteSurHalo {
    /// Couleur du texte en sRGB, pour le calcul de contraste (blanc ou #1D1D1F).
    nonisolated var couleurRVB: CouleurRVB {
        switch self {
        case .clair:  CouleurRVB(r: 1, g: 1, b: 1)
        case .sombre: CouleurRVB(r: 0x1D / 255, g: 0x1D / 255, b: 0x1F / 255)
        }
    }
}
