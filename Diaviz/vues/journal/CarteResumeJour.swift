//
//  CarteResumeJour.swift
//  diaviz
//

import SwiftUI

/// Ce qu'une carte du Journal affiche pour un domaine.
struct ResumeDomaine {
    enum Etat {
        /// Saisie aujourd'hui : valeur en couleur de texte principale.
        case aujourdhui
        /// Rien aujourd'hui, la dernière saisie est plus ancienne : même
        /// typographie, valeur en secondaire.
        case passe
        /// Aucune saisie : « — » en tertiaire.
        case aucun
    }

    var valeur: String
    var etat: Etat
    var detail: String
    /// Ligne secondaire dans la couleur du domaine (invitation à agir).
    var detailEnCouleur = false
    /// Heure de la dernière saisie, seulement si elle date d'aujourd'hui.
    var heure: String? = nil
    /// Instants des saisies du jour, pour la frise.
    var saisies: [Date] = []

    static let vide = ResumeDomaine(valeur: "—", etat: .aucun, detail: "Aucune saisie")
}

/// Carte pleine largeur du Journal, façon app Santé (Repas, Médications,
/// Sport) : en-tête, valeur, ligne secondaire et, pour une journée
/// commencée, la frise 24 h.
///
/// **Une seule échelle de texte** pour toutes les cartes du Journal :
/// nom du domaine en `subheadline` semibold, valeur en `title2` bold, ligne
/// secondaire en `subheadline`. Fond de carte opaque standard, sans teinte :
/// la couleur du domaine ne vit que dans la pastille et le nom.
///
/// Les trois cartes pleine largeur ont la même hauteur minimale, celle d'une
/// carte avec sa frise : avec ou sans saisie du jour, elles s'alignent.
struct CarteResumeJour: View {
    let icone: String
    let titre: String
    let couleur: Color
    let resume: ResumeDomaine
    /// Activités Apple Santé en attente d'import : pastille rouge et ligne
    /// secondaire dédiée, prioritaire.
    var badgeImport: Int? = nil
    /// Instant de référence de la frise (aperçus).
    var maintenant: Date = .now

    /// Hauteur d'une carte avec frise ; suit la taille de texte.
    @ScaledMetric(relativeTo: .body) private var hauteurMinimale: CGFloat = 168

    private var aImporter: Int? {
        guard let badgeImport, badgeImport > 0 else { return nil }
        return badgeImport
    }

    private var resumeEffectif: ResumeDomaine {
        guard let n = aImporter else { return resume }
        var r = resume
        r.detail = "\(n) activité\(n > 1 ? "s" : "") à importer"
        r.detailEnCouleur = true
        return r
    }

    var body: some View {
        let r = resumeEffectif
        VStack(alignment: .leading, spacing: 0) {
            EnTeteResumeDomaine(icone: icone, titre: titre, couleur: couleur, heure: r.heure, badgeImport: aImporter)
            // Valeur posée en bas de la carte, comme dans Santé : sans frise,
            // l'espace libre reste entre l'en-tête et la valeur plutôt
            // qu'un vide sous le texte.
            Spacer(minLength: 0)
            CorpsResume(resume: r, couleur: couleur)
            if r.etat == .aujourdhui, !r.saisies.isEmpty {
                FriseJour(saisies: r.saisies, couleur: couleur, maintenant: maintenant)
                    .padding(.top, 12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 17)
        .frame(maxWidth: .infinity, minHeight: hauteurMinimale, alignment: .topLeading)
        .surfaceCarte()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.libelle(titre: titre, resume: r))
        .accessibilityAddTraits(.isButton)
    }

    static func libelle(titre: String, resume r: ResumeDomaine) -> String {
        var parties = [titre]
        switch r.etat {
        case .aujourdhui: parties.append("aujourd'hui \(r.valeur)")
        case .passe:      parties.append("dernière saisie \(r.valeur)")
        case .aucun:      break
        }
        parties.append(r.detail)
        if let heure = r.heure { parties.append("à \(heure)") }
        return parties.joined(separator: ", ")
    }
}

/// Carte demi-largeur du Journal (Resucrage, Épisodes) : même en-tête et
/// même échelle de texte que les cartes pleine largeur.
struct CarteResumeCompacte: View {
    let icone: String
    let titre: String
    let couleur: Color
    let resume: ResumeDomaine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EnTeteResumeDomaine(icone: icone, titre: titre, couleur: couleur, heure: nil, badgeImport: nil, avecChevron: false)
            CorpsResume(resume: resume, couleur: couleur)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 17)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .surfaceCarte()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CarteResumeJour.libelle(titre: titre, resume: resume))
        .accessibilityAddTraits(.isButton)
    }
}

/// Ligne simple façon cellule de liste groupée (Mes données).
struct LigneResumeJournal: View {
    let icone: String
    let titre: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icone)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(DomaineDiaviz.neutre.couleur, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(titre)
                .font(.body)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Éléments partagés

extension Color {
    /// Couleur d'un domaine employée **en texte** : telle quelle en mode
    /// sombre (variante claire du système, déjà au-dessus de 4,5:1 sur le
    /// fond de carte), et en mode clair assombrie **juste assez** pour
    /// atteindre 4,5:1 sur le blanc. Le dosage est calculé par couleur : un
    /// noir fixe ternissait le bleu et l'ambre pour sauver l'orange.
    func texteDomaine(_ env: EnvironmentValues) -> Color {
        guard env.colorScheme == .light else { return self }
        let c = resolve(in: env)
        // Composantes linéaires : luminance relative directe (WCAG).
        let l = 0.2126 * Double(c.linearRed) + 0.7152 * Double(c.linearGreen) + 0.0722 * Double(c.linearBlue)
        // Contraste visé 4,5:1 sur blanc : luminance ≤ 1,05 / 4,5 − 0,05.
        let cible = 1.05 / 4.5 - 0.05
        guard l > cible else { return self }
        // Assombrir en linéaire multiplie la luminance : un seul facteur.
        let k = max(0.4, cible / l - 0.01)
        return Color(.sRGBLinear,
                     red: Double(c.linearRed) * k,
                     green: Double(c.linearGreen) * k,
                     blue: Double(c.linearBlue) * k,
                     opacity: Double(c.opacity))
    }
}

/// En-tête commun : pastille, nom du domaine en couleur, heure de la
/// dernière saisie du jour, chevron.
private struct EnTeteResumeDomaine: View {
    let icone: String
    let titre: String
    let couleur: Color
    let heure: String?
    let badgeImport: Int?
    var avecChevron = true

    @Environment(\.self) private var env

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icone)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(couleur.gradient, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if let badgeImport {
                        Text("\(badgeImport)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .frame(minWidth: 17, minHeight: 17)
                            .background(Color.red, in: Circle())
                            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
                            .offset(x: 7, y: -7)
                    }
                }
            Text(titre)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(couleur.texteDomaine(env))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if let heure {
                Text(heure)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            // Pas de chevron sur une demi-carte : la place manque au nom
            // (« Resucrage » était tronqué), et la carte entière reste
            // touchable.
            if avecChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

/// Corps commun : valeur en `title2` bold, ligne secondaire en
/// `subheadline`. Seule la couleur de la valeur change selon l'état.
private struct CorpsResume: View {
    let resume: ResumeDomaine
    let couleur: Color

    @Environment(\.self) private var env

    private var styleValeur: HierarchicalShapeStyle {
        switch resume.etat {
        case .aujourdhui: .primary
        case .passe:      .secondary
        case .aucun:      .tertiary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(resume.valeur)
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(styleValeur)
                .lineLimit(1)
            Text(resume.detail)
                .font(.subheadline)
                .foregroundStyle(resume.detailEnCouleur ? AnyShapeStyle(couleur.texteDomaine(env)) : AnyShapeStyle(.secondary))
                .lineLimit(2)
        }
        .padding(.top, 10)
    }
}

/// Frise de la journée, de 0 h à 24 h : un point par saisie, la portion
/// écoulée un peu plus foncée.
private struct FriseJour: View {
    let saisies: [Date]
    let couleur: Color
    let maintenant: Date

    var body: some View {
        let debut = Calendar.current.startOfDay(for: maintenant)
        let fraction: (Date) -> CGFloat = { min(1, max(0, CGFloat($0.timeIntervalSince(debut) / 86_400))) }

        VStack(spacing: 2) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.systemGray5))
                        .frame(height: 2)
                    Capsule()
                        .fill(Color(.systemGray3))
                        .frame(width: w * fraction(maintenant), height: 2)
                    ForEach(Array(saisies.enumerated()), id: \.offset) { _, date in
                        Circle()
                            .fill(couleur)
                            .frame(width: 12, height: 12)
                            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 2))
                            .position(x: min(max(6, w * fraction(date)), w - 6), y: geo.size.height / 2)
                    }
                }
                .frame(height: geo.size.height)
            }
            .frame(height: 22)

            HStack {
                ForEach([0, 6, 12, 18, 24], id: \.self) { h in
                    Text("\(h) h")
                    if h != 24 { Spacer(minLength: 0) }
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }
}

#if DEBUG
private func aujourdhui(_ h: Int, _ m: Int) -> Date {
    Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: .now)!
}

/// Page du Journal en aperçu, données fictives.
struct ApercuJournalResume: View {
    let repas: ResumeDomaine
    let medications: ResumeDomaine
    let sport: ResumeDomaine
    let resucrage: ResumeDomaine
    let episodes: ResumeDomaine

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
                Text("Aujourd'hui · samedi 5 décembre")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                CarteResumeJour(icone: "fork.knife", titre: "Repas", couleur: DomaineDiaviz.repas.couleur,
                                resume: repas, maintenant: aujourdhui(16, 0))
                CarteResumeJour(icone: "syringe", titre: "Médications", couleur: DomaineDiaviz.medications.couleur,
                                resume: medications, maintenant: aujourdhui(16, 0))
                CarteResumeJour(icone: "figure.run", titre: "Activités sportives", couleur: DomaineDiaviz.sport.couleur,
                                resume: sport, maintenant: aujourdhui(16, 0))
                HStack(alignment: .top, spacing: 12) {
                    CarteResumeCompacte(icone: "cross.case", titre: "Resucrage", couleur: DomaineDiaviz.resucrage.couleur, resume: resucrage)
                    CarteResumeCompacte(icone: "calendar.badge.clock", titre: "Épisodes", couleur: DomaineDiaviz.episodes.couleur, resume: episodes)
                }
                .fixedSize(horizontal: false, vertical: true)
                LigneResumeJournal(icone: "externaldrive", titre: "Mes données")
                    .padding(.top, 8)
        }
        .padding()
        .background(Color(.systemGroupedBackground))
    }

    static let normale = ApercuJournalResume(
        repas: .init(valeur: "122 g", etat: .aujourdhui, detail: "Glucides · 2 repas", heure: "12:40",
                     saisies: [aujourdhui(8, 5), aujourdhui(12, 40)]),
        medications: .init(valeur: "29,5 U", etat: .aujourdhui, detail: "4 injections", heure: "15:10",
                           saisies: [aujourdhui(7, 30), aujourdhui(8, 5), aujourdhui(12, 40), aujourdhui(15, 10)]),
        sport: .init(valeur: "1 h 30", etat: .passe, detail: "Vendredi · tennis"),
        resucrage: .init(valeur: "1", etat: .aujourdhui, detail: "à 03:20"),
        episodes: .init(valeur: "J3", etat: .aujourdhui, detail: "Corticoïdes, en cours")
    )

    static let vide = ApercuJournalResume(
        repas: .init(valeur: "38 g", etat: .passe, detail: "Hier à 21:40 · 1 repas"),
        medications: .init(valeur: "1 U", etat: .passe, detail: "Hier à 23:10"),
        sport: .vide,
        resucrage: .init(valeur: "0", etat: .passe, detail: "Dernier : jeudi"),
        episodes: .init(valeur: "—", etat: .aucun, detail: "Démarrer un épisode", detailEnCouleur: true)
    )
}

#Preview("Journée normale") { ApercuJournalResume.normale }
#Preview("Journée vide, sombre") { ApercuJournalResume.vide.preferredColorScheme(.dark) }
#endif
