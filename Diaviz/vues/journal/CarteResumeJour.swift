//
//  CarteResumeJour.swift
//  diaviz
//

import SwiftUI

/// Carte pleine largeur du Journal, façon app Santé : ce qui a été
/// enregistré aujourd'hui dans un domaine (Repas, Médications, Sport).
///
/// - **En-tête** : pastille ronde pleine de la couleur du domaine, nom du
///   domaine dans sa couleur, heure de la dernière saisie et chevron.
/// - **Corps** : le chiffre du jour en grand, suivi de son unité.
/// - **Frise 24 h** : un point par saisie du jour, la portion de journée
///   écoulée un peu plus foncée.
/// - **Journée vide** : « Rien aujourd'hui » et la dernière saisie, sans
///   frise.
///
/// Fond teinté à 6 % de la couleur du domaine, sans ombre colorée.
struct CarteResumeJour: View {
    let icone: String
    let titre: String
    let couleur: Color
    /// Chiffre du jour (« 122 g »). `nil` : journée vide.
    let valeur: String?
    /// Unité ou précision affichée après le chiffre (« de glucides · 2
    /// repas »), ou après « Rien aujourd'hui » pour une journée vide.
    let detail: String
    /// Heure de la dernière saisie du jour, ou jour relatif de la dernière
    /// saisie quand la journée est vide.
    let entete: String?
    /// Instants des saisies du jour, pour la frise.
    let saisies: [Date]
    /// Activités Apple Santé en attente d'import : remplace le détail et pose
    /// une pastille rouge sur celle du domaine.
    var badgeImport: Int? = nil
    /// Instant de référence de la frise (aperçus).
    var maintenant: Date = .now

    private var aImporter: Int? {
        guard let badgeImport, badgeImport > 0 else { return nil }
        return badgeImport
    }

    private var detailEffectif: String {
        guard let n = aImporter else { return detail }
        return "\(n) activité\(n > 1 ? "s" : "") à importer"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EnTeteResumeDomaine(icone: icone, titre: titre, couleur: couleur, droite: entete, badgeImport: aImporter)

            if let valeur, aImporter == nil {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(valeur)
                        .font(.title.weight(.bold))
                        .monospacedDigit()
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .padding(.top, 10)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if aImporter == nil {
                        Text("Rien aujourd'hui")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    Text(detailEffectif)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .padding(.top, 10)
            }

            if valeur != nil, !saisies.isEmpty {
                FriseJour(saisies: saisies, couleur: couleur, maintenant: maintenant)
                    .padding(.top, 12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte(fond: couleur.opacity(0.06))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(libelleAccessibilite)
        .accessibilityAddTraits(.isButton)
    }

    private var libelleAccessibilite: String {
        var parties = [titre]
        if aImporter != nil {
            parties.append(detailEffectif)
        } else if let valeur {
            parties.append("\(valeur) \(detail)")
        } else {
            parties.append("Rien aujourd'hui \(detail)")
        }
        if let entete { parties.append("dernière saisie \(entete)") }
        return parties.joined(separator: ", ")
    }
}

/// Carte demi-largeur du Journal (Resucrage, Épisodes) : même en-tête sans
/// heure, un chiffre en grand et une ligne de précision.
struct CarteResumeCompacte: View {
    let icone: String
    let titre: String
    let couleur: Color
    let valeur: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EnTeteResumeDomaine(icone: icone, titre: titre, couleur: couleur, droite: nil, badgeImport: nil)
            Text(valeur)
                .font(.title.weight(.bold))
                .monospacedDigit()
                .padding(.top, 10)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .surfaceCarte(fond: couleur.opacity(0.06))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(titre), \(valeur), \(detail)")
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
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(DomaineDiaviz.neutre.couleur, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(titre)
                .font(.body)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte(.imbriquee)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Éléments partagés

/// En-tête commun : pastille, nom du domaine en couleur, information à
/// droite et chevron.
private struct EnTeteResumeDomaine: View {
    let icone: String
    let titre: String
    let couleur: Color
    let droite: String?
    let badgeImport: Int?

    @Environment(\.colorScheme) private var colorScheme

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
                            .overlay(Circle().strokeBorder(.background, lineWidth: 1.5))
                            .offset(x: 7, y: -7)
                    }
                }
            Text(titre)
                .font(.subheadline.weight(.semibold))
                // Plus foncée en mode clair : l'orange ou la sarcelle pleine
                // ne se lisent pas assez en texte sur fond clair.
                .foregroundStyle(colorScheme == .light ? couleur.mix(with: .black, by: 0.22) : couleur)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let droite {
                Text(droite)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
    }
}

/// Frise de la journée, de 0 h à 24 h : un point par saisie.
private struct FriseJour: View {
    let saisies: [Date]
    let couleur: Color
    let maintenant: Date

    var body: some View {
        let cal = Calendar.current
        let debut = cal.startOfDay(for: maintenant)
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

#Preview("Journée normale") {
    ScrollView {
        VStack(spacing: 12) {
            CarteResumeJour(icone: "fork.knife", titre: "Repas", couleur: DomaineDiaviz.repas.couleur,
                            valeur: "122 g", detail: "de glucides · 2 repas", entete: "12:40",
                            saisies: [aujourdhui(8, 5), aujourdhui(12, 40)], maintenant: aujourdhui(16, 0))
            CarteResumeJour(icone: "syringe", titre: "Médications", couleur: DomaineDiaviz.medications.couleur,
                            valeur: "29,5 U", detail: "4 injections", entete: "15:10",
                            saisies: [aujourdhui(7, 30), aujourdhui(8, 5), aujourdhui(12, 40), aujourdhui(15, 10)],
                            maintenant: aujourdhui(16, 0))
            CarteResumeJour(icone: "figure.run", titre: "Activités sportives", couleur: DomaineDiaviz.sport.couleur,
                            valeur: "42 min", detail: "1 séance", entete: "10:15",
                            saisies: [aujourdhui(10, 15)], maintenant: aujourdhui(16, 0))
            HStack(alignment: .top, spacing: 12) {
                CarteResumeCompacte(icone: "cross.case", titre: "Resucrage", couleur: DomaineDiaviz.resucrage.couleur,
                                    valeur: "0", detail: "Dernier : jeudi")
                CarteResumeCompacte(icone: "calendar.badge.clock", titre: "Épisodes", couleur: DomaineDiaviz.episodes.couleur,
                                    valeur: "Aucun", detail: "Démarrer un épisode")
            }
            .fixedSize(horizontal: false, vertical: true)
            LigneResumeJournal(icone: "externaldrive", titre: "Mes données")
        }
        .padding()
    }
    .background(Color(.systemGroupedBackground))
}

#Preview("Journée vide") {
    VStack(spacing: 12) {
        CarteResumeJour(icone: "fork.knife", titre: "Repas", couleur: DomaineDiaviz.repas.couleur,
                        valeur: nil, detail: "· hier : 65 g", entete: "Hier", saisies: [])
        CarteResumeJour(icone: "syringe", titre: "Médications", couleur: DomaineDiaviz.medications.couleur,
                        valeur: nil, detail: "", entete: nil, saisies: [])
        CarteResumeJour(icone: "figure.run", titre: "Activités sportives", couleur: DomaineDiaviz.sport.couleur,
                        valeur: nil, detail: "· hier : course, 42 min", entete: "Hier", saisies: [], badgeImport: 2)
    }
    .padding()
    .background(Color(.systemGroupedBackground))
}

#Preview("Épisode en cours") {
    HStack(alignment: .top, spacing: 12) {
        CarteResumeCompacte(icone: "cross.case", titre: "Resucrage", couleur: DomaineDiaviz.resucrage.couleur,
                            valeur: "1", detail: "Dernier : 03:20")
        CarteResumeCompacte(icone: "calendar.badge.clock", titre: "Épisodes", couleur: DomaineDiaviz.episodes.couleur,
                            valeur: "J3", detail: "Corticoïdes, en cours")
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding()
    .background(Color(.systemGroupedBackground))
}
#endif
