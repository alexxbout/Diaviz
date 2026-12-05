//
//  StyleEpisodes.swift
//  diaviz
//

import SwiftUI

/// Teinte et formats partagés par les écrans des épisodes déclarés.
enum TeinteEpisode {
    /// Jaune ambré de la carte « Épisodes » du Journal, retenu le
    /// 2026-12-05 (bleu-vert puis violet écartés). Plus
    /// foncé en mode clair pour rester lisible en texte sur fond blanc.
    static let couleur = Color(uiColor: UIColor { @Sendable traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xF0 / 255, green: 0xB4 / 255, blue: 0x1E / 255, alpha: 1)
            : UIColor(red: 0xC8 / 255, green: 0x92 / 255, blue: 0x00 / 255, alpha: 1)
    })
}

extension CategorieEpisode {
    /// Teinte de l'icône de catégorie, comme les icônes des moments de la
    /// page « Écart de ratio ».
    var teinte: Color {
        switch self {
        case .medicament: .blue
        case .maladie:    .red
        case .voyage:     .cyan
        case .cycle:      .pink
        case .autre:      .gray
        }
    }
}

enum FormatEpisode {

    private static func formateur(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = format
        return f
    }

    private static let jourMois = formateur("d MMM")
    private static let jourMoisAnnee = formateur("d MMM yyyy")
    private static let jourMoisHeure = formateur("d MMM à HH:mm")
    private static let formatHeure = formateur("HH:mm")

    /// « 3 déc. » (année ajoutée si ce n'est pas l'année en cours).
    static func date(_ d: Date) -> String {
        Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year)
            ? jourMois.string(from: d) : jourMoisAnnee.string(from: d)
    }

    static func dateHeure(_ d: Date) -> String { jourMoisHeure.string(from: d) }

    static func heure(_ d: Date) -> String { formatHeure.string(from: d) }

    /// « 3 j », « 18 h », « 2 j 6 h ».
    static func duree(_ secondes: TimeInterval) -> String {
        let heures = Int((secondes / 3600).rounded())
        if heures < 24 { return "\(max(1, heures)) h" }
        let jours = heures / 24, reste = heures % 24
        return reste == 0 || jours >= 7 ? "\(jours) j" : "\(jours) j \(reste) h"
    }

    /// « 3 déc. → 8 déc. · 5 j » ou « Depuis le 3 déc. · 2 j ».
    static func bornes(_ b: BornesEpisode, maintenant: Date = Date()) -> String {
        let duree = duree(b.finEffective(maintenant).timeIntervalSince(b.debut))
        guard let fin = b.fin else { return "Depuis le \(date(b.debut)) · \(duree)" }
        return "\(date(b.debut)) → \(date(fin)) · \(duree)"
    }

    static func pourcent(_ v: Double?) -> String {
        v.map { "\(Int($0.rounded())) %" } ?? "—"
    }

    static func mgdl(_ v: Int?) -> String {
        v.map { "\($0) mg/dL" } ?? "—"
    }

    static func unitesParJour(_ v: Double?) -> String {
        guard let v else { return "—" }
        return "\(v.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR")))) U/j"
    }

    static func parJour(_ v: Double?) -> String {
        guard let v else { return "—" }
        return "\(v.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR"))))/j"
    }

    /// Écart en points de pourcentage, signé : « +12 pts ».
    static func ecartPoints(_ a: Double?, _ b: Double?) -> String? {
        guard let a, let b else { return nil }
        let e = Int((a - b).rounded())
        return e == 0 ? "comme d'habitude" : "\(e > 0 ? "+" : "−")\(abs(e)) pts"
    }

    // MARK: Réglages

    static func libelle(_ r: ReglageEpisodeDeclare) -> String {
        switch r {
        case .lente: return "Dose de lente"
        case .parametre(let c):
            switch c.parametre {
            case .ratioUnique:        return "Ratio"
            case .ratioPetitDejeuner: return "Ratio petit-déjeuner"
            case .ratioDejeuner:      return "Ratio déjeuner"
            case .ratioGouter:        return "Ratio goûter"
            case .ratioDiner:         return "Ratio dîner"
            case .facteurCorrection:  return "Facteur de correction"
            case .ratioSport:         return "Ratio après " + (c.typeSport?.lowercased() ?? "le sport")
            case .fenetreEffetSport:  return "Fenêtre d'effet du sport"
            }
        }
    }

    static func valeur(_ v: Double?, reglage r: ReglageEpisodeDeclare) -> String {
        guard let v else { return "—" }
        let n = v.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "fr_FR")))
        switch r {
        case .lente: return "\(n) U"
        case .parametre(let c):
            switch c.parametre {
            case .facteurCorrection: return "\(n) mg/dL/U"
            case .fenetreEffetSport: return "\(n) h"
            default:                 return "1 U / \(n) g"
            }
        }
    }
}

/// Barre bas / cible / haut d'une période (temps sous 70, 70–180, au-dessus
/// de 180), couleurs des capteurs : rouge, vert, orange.
struct BarreZonesEpisode: View {
    let sous70: Double?
    let cible: Double?
    let dessus: Double?
    var hauteur: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            if let sous70, let cible, let dessus {
                let total = max(1, sous70 + cible + dessus)
                HStack(spacing: 1) {
                    Rectangle().fill(Color.red).frame(width: geo.size.width * sous70 / total)
                    Rectangle().fill(Color.green).frame(width: geo.size.width * cible / total)
                    Rectangle().fill(Color.orange).frame(width: geo.size.width * dessus / total)
                }
                .clipShape(Capsule())
            } else {
                Capsule().fill(Color(.systemGray5))
            }
        }
        .frame(height: hauteur)
        .accessibilityElement()
        .accessibilityLabel(
            cible.map { "\(Int($0.rounded())) % dans la cible" } ?? "Pas de glycémie"
        )
    }
}

/// Pastille de catégorie (icône + libellé) pour les listes et le détail.
struct IconeCategorieEpisode: View {
    let categorie: CategorieEpisode
    var taille: CGFloat = 34

    var body: some View {
        Image(systemName: categorie.icone)
            .font(.system(size: taille * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: taille, height: taille)
            .background(categorie.teinte.gradient, in: Circle())
            .accessibilityLabel(categorie.libelle)
    }
}
