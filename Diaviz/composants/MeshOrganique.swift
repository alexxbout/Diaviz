//
//  MeshOrganique.swift
//  diaviz
//

import SwiftUI

/// Fond animé de la carte du score (accueil) : des taches de couleur floues
/// (« blobs ») qui voyagent lentement à travers la carte, en trois plans.
///
/// Le mesh 4×4 animé par petits décalages de points a été abandonné le
/// 13 décembre 2026 : trop rapide, mouvement « linéaire », les taches ne se
/// déplaçaient pas et rien ne donnait de profondeur.
///
/// - **Plans** : arrière = grandes taches (1,4× la largeur), plus profondes
///   (saturées, un peu plus sombres), les plus lentes ; milieu ; avant =
///   petites taches (0,6×), plus lumineuses, un peu plus rapides.
/// - **Trajets** : chaque centre va d'un bord à l'autre et déborde, sur une
///   courbe lisse faite de trois sinus en rapport de nombre d'or : vitesse
///   variable, jamais deux fois le même trajet. Traversée en 12 à 20 s.
/// - **Respiration** : rayon ± 8 %, opacité légèrement variable.
/// - **Couleurs** : toutes dans ± 24,5° autour de la teinte du score, teintes
///   symétriques (la couleur d'ensemble reste celle du score). Fusion en
///   mode normal : chaque pixel est un mélange des couleurs de la palette,
///   donc le pire contraste du texte se calcule sur la palette seule.
///
/// Calculs en Double (le temps vaut ~10⁹ s depuis 2001).
enum BlobsScore {

    private static let phi = (1 + 5.0.squareRoot()) / 2

    /// Une tache : plan, teinte (en part de l'écart maximal), saturation,
    /// luminosité, rayon (en largeur de carte), fréquence et graine du trajet.
    struct Tache {
        let teinte: Double, saturation: Double, luminosite: Double
        let rayon: Double, frequence: Double, graine: Double
    }

    /// Couleur du fond, sous les taches.
    static let fond = (saturation: 0.86, luminosite: 0.85)

    /// Dans l'ordre de dessin : arrière, milieu, avant.
    static let taches: [Tache] = [
        Tache(teinte: -1.0, saturation: 0.92, luminosite: 0.82, rayon: 0.70, frequence: 0.15, graine: 0.0),
        Tache(teinte: +0.7, saturation: 0.90, luminosite: 0.83, rayon: 0.66, frequence: 0.17, graine: 2.4),
        Tache(teinte: +0.8, saturation: 0.85, luminosite: 0.86, rayon: 0.48, frequence: 0.20, graine: 4.1),
        Tache(teinte: -0.6, saturation: 0.81, luminosite: 0.865, rayon: 0.32, frequence: 0.25, graine: 5.9),
        Tache(teinte: +0.1, saturation: 0.80, luminosite: 0.865, rayon: 0.28, frequence: 0.27, graine: 7.3),
    ]

    /// Bruit lisse dans [-1, 1] : trois sinus à fréquences f, f·φ, f·φ².
    static func bruit(_ t: Double, frequence f: Double, graine g: Double) -> Double {
        0.55 * sin(f * t + g)
            + 0.30 * sin(f * phi * t + 2.1 * g + 1.3)
            + 0.15 * sin(f * phi * phi * t + 3.7 * g + 2.9)
    }

    /// Centre d'une tache à l'instant `s` (secondes), en part de la carte :
    /// de −0,2 à 1,2 en largeur (déborde des deux côtés).
    static func centre(_ tache: Tache, _ s: Double) -> SIMD2<Double> {
        SIMD2(
            0.5 + 0.70 * bruit(s, frequence: tache.frequence, graine: tache.graine),
            0.5 + 0.60 * bruit(s, frequence: tache.frequence * 0.83, graine: tache.graine + 1.9)
        )
    }

    /// Respiration du rayon (± 8 %).
    static func echelle(_ tache: Tache, _ s: Double) -> Double {
        1 + 0.08 * sin(0.37 * s + 1.7 * tache.graine)
    }

    /// Opacité centrale de la tache (0,80 à 0,95).
    static func opacite(_ tache: Tache, _ s: Double) -> Double {
        0.875 + 0.075 * sin(0.29 * s + 2.3 * tache.graine)
    }

    /// Palette affichée : la palette brute, voilée juste assez pour que le
    /// texte retenu garde 3:1 sur la couleur la moins contrastée (les teintes
    /// décalées vers le jaune des scores bas sont très lumineuses).
    static func palette(pour score: Int?, texte: TexteSurHalo? = nil) -> [CouleurRVB] {
        let brute = paletteBrute(pour: score)
        let t = texte ?? MeshScore.texteSurHalo(score: score)
        let v = voile(brute, texte: t)
        guard v > 0 else { return brute }
        let cible = t == .clair ? 0.0 : 1.0
        return brute.map { CouleurRVB(r: $0.r * (1 - v) + cible * v, g: $0.g * (1 - v) + cible * v, b: $0.b * (1 - v) + cible * v) }
    }

    /// Contraste visé pour le grand chiffre, avec une petite marge.
    static let contrasteVise = 3.1

    /// Voile le plus léger (vers le noir sous un texte blanc, vers le blanc
    /// sous un texte sombre) qui atteint `contrasteVise`, 0,3 au plus.
    static func voile(_ brute: [CouleurRVB], texte: TexteSurHalo) -> Double {
        let cible = texte == .clair ? 0.0 : 1.0
        for pas in 0...30 {
            let v = Double(pas) / 100
            let pire = brute.map {
                ContrasteWCAG.rapport(texte.couleurRVB, CouleurRVB(r: $0.r * (1 - v) + cible * v, g: $0.g * (1 - v) + cible * v, b: $0.b * (1 - v) + cible * v))
            }.min() ?? 1
            if pire >= contrasteVise { return v }
        }
        return 0.3
    }

    /// Palette brute d'un score : le fond puis chaque tache.
    static func paletteBrute(pour score: Int?, amplitude: Double = MeshScore.amplitudeHalo) -> [CouleurRVB] {
        let h = score.map(CouleurScore.hue(pour:)) ?? MeshScore.teinteSansScore
        let ecart = MeshScore.ecartTeinteMax(amplitude: amplitude)
        func couleur(_ dh: Double, _ s: Double, _ l: Double) -> CouleurRVB {
            let t = h + ecart * dh
            return CouleurRVB.depuisTSL(teinte: t - floor(t), saturation: s, luminosite: l * MeshScore.luminositeHalo)
        }
        return [couleur(0, fond.saturation, fond.luminosite)]
            + taches.map { couleur($0.teinte, $0.saturation, $0.luminosite) }
    }
}

/// Dessin des taches dans la carte.
struct FondBlobs: View {
    /// Palette (fond puis taches), déjà mélangée pendant une transition.
    let palette: [CouleurRVB]
    /// Temps du mouvement, en secondes.
    let temps: Double

    var body: some View {
        Canvas { contexte, taille in
            let rect = CGRect(origin: .zero, size: taille)
            contexte.fill(Path(rect), with: .color(palette[0].couleur))
            for (i, tache) in BlobsScore.taches.enumerated() {
                let c = BlobsScore.centre(tache, temps)
                let rayon = tache.rayon * BlobsScore.echelle(tache, temps) * taille.width
                let centre = CGPoint(x: c.x * taille.width, y: c.y * taille.height)
                let couleur = palette[i + 1].couleur
                let a = BlobsScore.opacite(tache, temps)
                let degrade = Gradient(stops: [
                    .init(color: couleur.opacity(a), location: 0),
                    .init(color: couleur.opacity(a * 0.75), location: 0.35),
                    .init(color: couleur.opacity(a * 0.30), location: 0.70),
                    .init(color: couleur.opacity(0), location: 1),
                ])
                let cadre = CGRect(x: centre.x - rayon, y: centre.y - rayon, width: 2 * rayon, height: 2 * rayon)
                contexte.fill(
                    Path(ellipseIn: cadre),
                    with: .radialGradient(degrade, center: centre, startRadius: 0, endRadius: rayon)
                )
            }
        }
    }
}

extension MeshScore {
    /// Couleurs sur lesquelles le texte peut tomber : la palette des taches.
    /// La phase n'y change rien (fusion normale : tout pixel est un mélange
    /// de ces couleurs), elle reste pour les appelants existants.
    static func composantesOrganiques(pour score: Int?, phase: Double) -> [CouleurRVB] {
        BlobsScore.palette(pour: score)
    }
}
