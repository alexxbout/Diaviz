//
//  SiteInjectionPicker.swift
//  diaviz
//
//  Created by Alexandre on 29/04/2026.
//

import SwiftUI

// MARK: - Modèle

/// Zones anatomiques classiques pour une injection sous-cutanée d'insuline.
nonisolated enum ZoneInjection: String, CaseIterable, Identifiable, Sendable {
    case ventre = "Ventre"
    case cuisse = "Cuisse"
    case bras = "Bras"
    case fesse = "Fesse"

    var id: String { rawValue }

    /// Emoji associé à la zone — utilisé par le sélecteur en cartes et
    /// réutilisable ailleurs (résumé de timeline, historique, notifications).
    var emoji: String {
        switch self {
        case .ventre: return "🫄"
        case .cuisse: return "🦵"
        case .bras:   return "💪"
        case .fesse:  return "🍑"
        }
    }
}

/// Côté ou position relative au sein de la zone.
nonisolated enum CoteInjection: String, CaseIterable, Identifiable, Sendable {
    case gauche = "Gauche"
    case centre = "Centre"
    case droite = "Droite"

    var id: String { rawValue }
}

/// Site d'injection complet (zone + côté), tel qu'affiché en résumé "Ventre gauche".
nonisolated struct SiteInjection: Equatable, Hashable {
    var zone: ZoneInjection
    var cote: CoteInjection
    /// Case repère au sein de la zone (ventre pour la rapide). `nil` pour
    /// les zones sans cases (bras) et les saisies antérieures.
    var caseInjection: CaseInjection? = nil

    /// Libellé concaténé pour affichage dans une row : « Ventre gauche »,
    /// « Ventre gauche · flanc ».
    var libelle: String {
        let base = "\(zone.rawValue) \(cote.rawValue.lowercased())"
        guard let caseInjection else { return base }
        return "\(base) · \(caseInjection.libelle)"
    }

    /// Site par défaut proposé à l'ouverture de la sheet.
    ///
    /// `nonisolated` : les valeurs par défaut de paramètre sont évaluées hors
    /// de l'isolation de la fonction appelante — sans ce marquage (projet en
    /// `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`), `.parDefaut` ne serait
    /// pas utilisable comme défaut d'un paramètre (ex. `RepasService`).
    nonisolated static let parDefaut = SiteInjection(zone: .ventre, cote: .gauche)
}

// MARK: - Sheet de sélection

/// Sheet de sélection du site d'une injection **rapide** (bolus repas,
/// correction). La lente a sa propre section (`SectionSiteLente`).
///
/// Ventre : grille 2 × 3 (gauche / droite × près du nombril, milieu, flanc)
/// avec le nombre d'injections de chaque case sur 7 jours. La case la moins
/// chargée est marquée d'une étoile ; rien n'est imposé. Autres zones :
/// simple choix du côté, sans cases.
struct SiteInjectionPicker: View {

    // MARK: Paramètres

    @Binding var site: SiteInjection
    /// Historique d'injections (au moins les 7 derniers jours) pour les
    /// compteurs. L'injection en cours d'édition doit en être exclue.
    let historique: [Injection]

    @Environment(\.dismiss) private var dismiss
    @State private var modeEvitement = false

    private var sitesService: SitesLenteService { SitesLenteService.shared }

    /// Zones proposées pour la rapide, dans l'ordre des chips.
    private static let zones: [ZoneInjection] = [.ventre, .bras, .cuisse, .fesse]

    // MARK: Corps

    var body: some View {
        NavigationStack {
            Form {
                sectionZone
                if site.zone == .ventre {
                    sectionVentre
                    sectionAlerte
                } else {
                    sectionCote
                }
            }
            .sensoryFeedback(.selection, trigger: site)
            .navigationTitle("Site d'injection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("OK") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        // Pas de Liquid Glass sur les sheets internes.
        .presentationBackground(Color(.systemGroupedBackground))
    }

    // MARK: Données

    private var maintenant: Date { Date() }

    private var usages: [UsageSiteRapide] {
        CalculSitesRapide.usages(depuis: historique)
    }

    private var comptes: [CaseSite: Int] {
        CalculSitesRapide.comptes(usages: usages, maintenant: maintenant)
    }

    private var proposee: CaseSite? {
        CalculSitesRapide.proposer(usages: usages, evitees: sitesService.evitees, maintenant: maintenant)
    }

    // MARK: Sous-vues

    private var sectionZone: some View {
        Section("Zone") {
            HStack(spacing: 6) {
                ForEach(Self.zones) { zone in
                    let selectionnee = site.zone == zone
                    Button {
                        choisir(zone)
                    } label: {
                        Text(zone.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(selectionnee ? Color.white : .primary)
                            .background(
                                selectionnee ? Color.accentColor : Color(.tertiarySystemFill),
                                in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectionnee ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var sectionVentre: some View {
        Section {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text("Gauche").frame(maxWidth: .infinity)
                    Text("Droite").frame(maxWidth: .infinity)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                ForEach([CaseInjection.nombril, .milieuVentre, .flanc], id: \.self) { c in
                    HStack(spacing: 8) {
                        cellule(CaseSite(site: .ventreGauche, caseInjection: c))
                        cellule(CaseSite(site: .ventreDroite, caseInjection: c))
                    }
                }
            }
            .padding(.vertical, 4)

            Button {
                withAnimation(.snappy) { modeEvitement.toggle() }
            } label: {
                Label(
                    modeEvitement ? "Terminer" : "Modifier les zones à éviter",
                    systemImage: modeEvitement ? "checkmark" : "hand.raised"
                )
                .frame(maxWidth: .infinity)
            }
        } header: {
            Text("Ventre")
        } footer: {
            if modeEvitement {
                Text("Touchez une case pour la marquer à éviter, ou pour la réactiver.")
            } else {
                Text("Nombre d'injections sur 7 jours. ★ case la moins chargée. « Près du nombril » commence à 5 cm minimum du nombril.")
            }
        }
    }

    private func cellule(_ caseSite: CaseSite) -> some View {
        CelluleVentre(
            libelle: caseSite.caseInjection.libelleCase,
            compte: comptes[caseSite] ?? 0,
            aEviter: sitesService.estAEviter(caseSite),
            selectionnee: site.zone == .ventre && site.cote == caseSite.site.cote
                && site.caseInjection == caseSite.caseInjection,
            proposee: proposee == caseSite,
            modeEvitement: modeEvitement
        ) {
            if modeEvitement {
                sitesService.basculerAEviter(caseSite)
            } else if !sitesService.estAEviter(caseSite) {
                site = SiteInjection(zone: .ventre, cote: caseSite.site.cote, caseInjection: caseSite.caseInjection)
            }
        }
    }

    @ViewBuilder
    private var sectionAlerte: some View {
        if let alerte = CalculSitesRapide.caseSurchargee(comptes: comptes, evitees: sitesService.evitees) {
            let caseSite = alerte.0
            let n = alerte.1
            Section {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("\(caseSite.site.libelleCourt) · \(caseSite.caseInjection.libelle) : \(n) injections en 7 jours, au moins deux fois plus que la moyenne des autres cases.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var sectionCote: some View {
        Section("Côté") {
            Picker("Côté", selection: $site.cote) {
                Text(CoteInjection.gauche.rawValue).tag(CoteInjection.gauche)
                Text(CoteInjection.droite.rawValue).tag(CoteInjection.droite)
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
        }
    }

    // MARK: Actions

    private func choisir(_ zone: ZoneInjection) {
        guard site.zone != zone else { return }
        if zone == .ventre, let proposee {
            site = SiteInjection(zone: .ventre, cote: proposee.site.cote, caseInjection: proposee.caseInjection)
        } else {
            let cote: CoteInjection = site.cote == .droite ? .droite : .gauche
            site = SiteInjection(zone: zone, cote: cote)
        }
    }
}

// MARK: - Cellule du ventre

private struct CelluleVentre: View {
    let libelle: String
    let compte: Int
    let aEviter: Bool
    let selectionnee: Bool
    let proposee: Bool
    let modeEvitement: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 3) {
                Text(libelle)
                    .font(.subheadline.weight(selectionnee ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(sousTitre)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(aEviter ? Color.secondary : Color.primary)
            .background(fond, in: forme)
            .overlay {
                if aEviter { HachuresCase().clipShape(forme) }
            }
            .overlay {
                if modeEvitement {
                    forme.strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(.secondary)
                } else if selectionnee {
                    forme.strokeBorder(Color.accentColor, lineWidth: 3)
                }
            }
            .overlay(alignment: .topLeading) {
                if proposee && !modeEvitement {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(6)
                }
            }
            .contentShape(forme)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(libelle), \(sousTitre)\(proposee ? ", la moins chargée" : "")")
        .accessibilityAddTraits(selectionnee ? [.isButton, .isSelected] : .isButton)
    }

    private var forme: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
    }

    private var sousTitre: String {
        if aEviter { return "à éviter" }
        return compte == 0 ? "aucune cette semaine" : "\(compte) cette semaine"
    }

    /// Charge relative : vert ≤ 2, orange ≤ 5, rouge au-delà (sur 7 jours).
    private var fond: Color {
        if selectionnee { return Color.accentColor.opacity(0.18) }
        if aEviter { return Color(.tertiarySystemFill) }
        if compte <= 2 { return Color.green.opacity(0.16) }
        if compte <= 5 { return Color.orange.opacity(0.18) }
        return Color.red.opacity(0.16)
    }
}

// MARK: - Aperçu

#if DEBUG
#Preview {
    @Previewable @State var site = SiteInjection(zone: .ventre, cote: .droite, caseInjection: .nombril)
    Color.gray.opacity(0.2)
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SiteInjectionPicker(site: $site, historique: [])
        }
}
#endif
