//
//  FonduSombre.metal
//  diaviz
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>

using namespace metal;

// Fondu du halo de l'accueil vers le fond noir, en mode sombre.
//
// Pourquoi un shader : rendre le halo transparent au-dessus du noir revient à
// multiplier ses couleurs par un facteur, en sRGB. Un jaune ainsi assombri
// devient olive (kaki sale), parce qu'un jaune sombre *est* de l'olive. Ici
// chaque pixel passe en OKLCH (espace perceptuel) : la clarté descend jusqu'à
// zéro, la saturation est en grande partie gardée, et les teintes jaunes et
// jaune-vert glissent vers l'ambre pendant la première moitié du fondu.
// Résultat : jaune → ambre profond → noir, jamais par l'olive. Les verts
// francs ne glissent pas : assombris, ils deviennent vert sapin.

static float3 versLineaire(float3 c) {
    c = saturate(c);
    return select(pow((c + 0.055) / 1.055, float3(2.4)), c / 12.92, c <= 0.04045);
}

static float3 versSRVB(float3 c) {
    c = max(c, float3(0.0));
    return select(1.055 * pow(c, float3(1.0 / 2.4)) - 0.055, c * 12.92, c <= 0.0031308);
}

static float3 versOklab(float3 c) {
    float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
    float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
    float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
    l = pow(max(l, 0.0), 1.0 / 3.0);
    m = pow(max(m, 0.0), 1.0 / 3.0);
    s = pow(max(s, 0.0), 1.0 / 3.0);
    return float3(
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    );
}

static float3 depuisOklab(float3 c) {
    float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
    float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
    float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
    l = l * l * l;
    m = m * m * m;
    s = s * s * s;
    return float3(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
       -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
       -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    );
}

/// - Parameters:
///   - position: coordonnée du pixel, en points de la vue.
///   - couleur: couleur déjà rendue (halo + grain).
///   - debut: ordonnée où le fondu commence (couleur intacte au-dessus).
///   - fin: ordonnée où le fondu se termine, sur du noir pur.
[[ stitchable ]] half4 fonduSombreHalo(float2 position, half4 couleur, float debut, float fin) {
    float x = saturate((position.y - debut) / max(fin - debut, 1.0));
    if (x <= 0.0 || couleur.a <= 0.0h) { return couleur; }

    // Courbe en S sans cassure de pente (smootherstep), comme le fondu clair.
    float s = x * x * x * (x * (x * 6.0 - 15.0) + 10.0);

    float alpha = float(couleur.a);
    float3 lab = versOklab(versLineaire(float3(couleur.rgb) / alpha));
    float clarte = lab.x;
    float chroma = length(lab.yz);
    float teinte = atan2(lab.z, lab.y) * 57.2957795;
    if (teinte < 0.0) { teinte += 360.0; }

    // Jaunes et jaunes-verts (≈ 70°–118° en OKLCH) → ambre (55°), pendant la
    // première partie du fondu. Rien au-delà de 135° (verts francs) ni en
    // deçà de 45° (rouges, oranges déjà chauds).
    float poids = smoothstep(45.0, 70.0, teinte) * (1.0 - smoothstep(118.0, 135.0, teinte));
    float glissement = smoothstep(0.0, 0.6, s);
    teinte += (55.0 - teinte) * poids * glissement;

    float reste = 1.0 - s;
    float clarte2 = clarte * reste;
    float chroma2 = chroma * pow(reste, 0.6);
    float radians = teinte / 57.2957795;
    float3 sortie = saturate(versSRVB(depuisOklab(float3(clarte2, chroma2 * cos(radians), chroma2 * sin(radians)))));
    return half4(half3(sortie * alpha), couleur.a);
}
