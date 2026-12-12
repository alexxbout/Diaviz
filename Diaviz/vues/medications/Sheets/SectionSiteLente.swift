//
//  SectionSiteLente.swift
//  diaviz
//
//  Sélection du site de la lente : 4 sites en rotation, grille de cases
//  repères par site, proposition automatique, bouton « Passer ».
//

import SwiftUI

/// Section de formulaire « Site d'injection » de la fiche lente.
///
/// Affiche le site proposé par `CalculRotationLente`, les 4 sites en chips,
/// et la grille des cases du site courant (ancienneté de la dernière
/// injection, cases à éviter hachurées, cases en pause). Le bouton
/// « Modifier les zones à éviter » passe la grille en mode modification :
/// un tap marque ou réactive une case.
///
/// Pas d'appui long (`contextMenu`) : dans un `Form`, le menu s'applique à
/// toute la ligne et visait toujours la première case de la grille.
struct SectionSiteLente: View {

    @Binding var site: SiteInjection
    @Binding var caseChoisie: CaseInjection?

    let usages: [UsageSiteLente]
    let sauts: [SautSiteLente]
    let evitees: Set<CaseSite>
    /// Proposition de la rotation — `nil` en mode édition.
    let proposition: PropositionSiteLente?
    let maintenant: Date
    /// `nil` masque le bouton « Passer » (mode édition).
    let onPasser: (() -> Void)?
    let onBasculerAEviter: (CaseSite) -> Void

    /// Mode modification des zones à éviter : un tap bascule la case.
    @State private var modeEvitement = false

    private var siteLente: SiteLente? {
        SiteLente.lente(zone: site.zone, cote: site.cote)
    }

    var body: some View {
        Section {
            if let proposition {
                ligneProposition(proposition)
            }
            chipsSites
            if let siteLente {
                grille(siteLente)
                resumeAEviter(siteLente)
                Button {
                    withAnimation(.snappy) { modeEvitement.toggle() }
                } label: {
                    Label(
                        modeEvitement ? "Terminer" : "Modifier les zones à éviter",
                        systemImage: modeEvitement ? "checkmark" : "hand.raised"
                    )
                    .frame(maxWidth: .infinity)
                }
            } else {
                // Saisie ancienne hors rotation (ventre, bras…) : conservée
                // telle quelle tant qu'aucun site n'est choisi.
                Text("Site enregistré : \(site.libelle)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let onPasser, siteLente != nil, !modeEvitement {
                Button {
                    onPasser()
                } label: {
                    Label("Passer ce site", systemImage: "arrow.uturn.right")
                        .frame(maxWidth: .infinity)
                }
                .accessibilityHint("Propose un autre site pour ce soir")
            }
        } header: {
            Text("Site d'injection")
        } footer: {
            if siteLente != nil, modeEvitement {
                Text("Touchez une case pour la marquer à éviter, ou pour la réactiver.")
            }
        }
        .sensoryFeedback(.selection, trigger: caseChoisie)
        .sensoryFeedback(.selection, trigger: site)
    }

    // MARK: - Proposition

    private func ligneProposition(_ proposition: PropositionSiteLente) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "star.fill")
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("Proposé ce soir")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(libelle(proposition))
                    .font(.callout.weight(.semibold))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func libelle(_ p: PropositionSiteLente) -> String {
        guard let c = p.caseInjection else { return p.site.libelle }
        return "\(p.site.libelle) · \(c.libelle)"
    }

    // MARK: - Chips des sites

    private var chipsSites: some View {
        HStack(spacing: 6) {
            ForEach(SiteLente.rotationLente) { s in
                let selectionne = siteLente == s
                Button {
                    choisir(s)
                } label: {
                    Text(s.libelleCourt)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .foregroundStyle(selectionne ? Color.white : .primary)
                        .background(
                            selectionne ? Color.accentColor : Color(.tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(s.libelle)
                .accessibilityAddTraits(selectionne ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.vertical, 2)
    }

    /// Changer de site sélectionne d'office sa meilleure case.
    private func choisir(_ s: SiteLente) {
        guard siteLente != s else { return }
        site = SiteInjection(zone: s.zone, cote: s.cote)
        caseChoisie = CalculRotationLente
            .proposition(pour: s, usages: usages, sauts: sauts, evitees: evitees)
            .caseInjection
    }

    // MARK: - Grille

    @ViewBuilder
    private func grille(_ s: SiteLente) -> some View {
        let etats = Dictionary(
            uniqueKeysWithValues: CalculRotationLente
                .etatsCases(site: s, usages: usages, sauts: sauts, evitees: evitees)
                .map { ($0.caseInjection, $0) }
        )
        VStack(alignment: .leading, spacing: 6) {
            // En-têtes de colonnes (avant / externe) : utiles seulement sur
            // la cuisse, où chaque case porte aussi sa rangée.
            if s.grille.count > 1 {
                HStack(spacing: 6) {
                    ForEach(s.grille.first ?? [], id: \.self) { c in
                        Text(c.face.capitalized)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            ForEach(Array(s.grille.enumerated()), id: \.offset) { _, rangee in
                HStack(spacing: 6) {
                    ForEach(rangee, id: \.self) { c in
                        if let etat = etats[c] {
                            CelluleCaseLente(
                                etat: etat,
                                selectionnee: caseChoisie == c,
                                proposee: proposition?.site == s && proposition?.caseInjection == c,
                                maintenant: maintenant,
                                modeEvitement: modeEvitement,
                                onTap: { caseChoisie = c },
                                onBasculerAEviter: { onBasculerAEviter(CaseSite(site: s, caseInjection: c)) }
                            )
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func resumeAEviter(_ s: SiteLente) -> some View {
        let nombre = s.cases.filter { evitees.contains(CaseSite(site: s, caseInjection: $0)) }.count
        if nombre > 0 {
            Label(
                "\(s.libelleCourt) : \(nombre) case\(nombre > 1 ? "s" : "") sur \(s.cases.count) à éviter",
                systemImage: "hand.raised"
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Cellule

private struct CelluleCaseLente: View {
    let etat: EtatCaseLente
    let selectionnee: Bool
    let proposee: Bool
    let maintenant: Date
    let modeEvitement: Bool
    let onTap: () -> Void
    let onBasculerAEviter: () -> Void

    var body: some View {
        Button {
            if modeEvitement {
                onBasculerAEviter()
            } else if !etat.aEviter {
                onTap()
            }
        } label: {
            VStack(spacing: 2) {
                Text(etat.caseInjection.libelleCase)
                    .font(.caption.weight(selectionnee ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(sousTitre)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(etat.aEviter ? Color.secondary : Color.primary)
            .background(fond, in: forme)
            .overlay {
                if etat.aEviter {
                    HachuresCase().clipShape(forme)
                }
            }
            .overlay {
                if modeEvitement {
                    forme.strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(.secondary)
                } else if selectionnee {
                    forme.strokeBorder(Color.accentColor, lineWidth: 3)
                }
            }
            .overlay(alignment: .topTrailing) {
                if proposee && !modeEvitement {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(5)
                }
            }
            .contentShape(forme)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(etat.caseInjection.libelleCase), \(sousTitre)\(proposee ? ", proposée" : "")")
        .accessibilityHint(modeEvitement ? (etat.aEviter ? "Touchez deux fois pour réactiver" : "Touchez deux fois pour marquer à éviter") : "")
        .accessibilityAddTraits(selectionnee ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text(etat.aEviter ? "Réactiver" : "Marquer à éviter"), onBasculerAEviter)
    }

    private var forme: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
    }

    private var jours: Int? {
        etat.derniereUtilisation.map { CalculRotationLente.joursDepuis($0, maintenant: maintenant) }
    }

    private var sousTitre: String {
        if etat.aEviter { return "à éviter" }
        if etat.enPause { return "passée récemment" }
        guard let jours else { return "jamais" }
        switch jours {
        case 0: return "aujourd'hui"
        case 1: return "hier"
        default: return "il y a \(jours) j"
        }
    }

    /// Ancienneté : rouge < 7 j, orange < 14 j, vert au-delà (ou jamais).
    private var fond: Color {
        if selectionnee { return Color.accentColor.opacity(0.18) }
        if etat.aEviter { return Color(.tertiarySystemFill) }
        if etat.enPause { return Color(.secondarySystemFill) }
        guard let jours else { return Color.green.opacity(0.16) }
        if jours < 7 { return Color.red.opacity(0.16) }
        if jours < 14 { return Color.orange.opacity(0.18) }
        return Color.green.opacity(0.16)
    }
}

/// Hachures diagonales des cases à éviter.
struct HachuresCase: View {
    var body: some View {
        Canvas { contexte, taille in
            var chemin = Path()
            let pas: CGFloat = 8
            var x: CGFloat = -taille.height
            while x < taille.width {
                chemin.move(to: CGPoint(x: x, y: taille.height))
                chemin.addLine(to: CGPoint(x: x + taille.height, y: 0))
                x += pas
            }
            contexte.stroke(chemin, with: .color(.secondary.opacity(0.25)), lineWidth: 1.5)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Feuille « Passer »

/// Feuille ouverte par « Passer ce site » : motif facultatif, puis choix
/// d'un site de secours (cuisses et fesses uniquement).
struct FeuillePasserSiteLente: View {

    let sitePasse: PropositionSiteLente
    let secours: [PropositionSiteLente]
    /// Appelé avec le motif choisi (ou `nil`) et le site de secours retenu.
    let onChoisir: (MotifSautSite?, PropositionSiteLente) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var motif: MotifSautSite?
    @State private var choix: PropositionSiteLente?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(MotifSautSite.allCases) { m in
                        Button {
                            motif = (motif == m) ? nil : m
                        } label: {
                            HStack {
                                Label(m.libelle, systemImage: m.symbole)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if motif == m {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                        .fontWeight(.semibold)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(motif == m ? [.isButton, .isSelected] : .isButton)
                    }
                } header: {
                    Text("Pourquoi passer ? (facultatif)")
                } footer: {
                    if motif == .plaque, let c = sitePasse.caseInjection {
                        Text("La case \(sitePasse.site.libelleCourt) · \(c.libelle) sera marquée à éviter.")
                    }
                }

                Section {
                    ForEach(secours, id: \.site) { p in
                        Button {
                            choix = p
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.site.libelle).foregroundStyle(.primary)
                                    if let c = p.caseInjection {
                                        Text(c.libelle).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if choixEffectif == p {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Site de secours")
                } footer: {
                    Text("La case passée ne sera pas reproposée avant le prochain passage sur \(sitePasse.site.libelleCourt).")
                }
            }
            .navigationTitle("Passer \(sitePasse.site.libelleCourt)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Annuler", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Utiliser") {
                        if let choixEffectif { onChoisir(motif, choixEffectif) }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(choixEffectif == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(.systemGroupedBackground))
    }

    /// Premier secours présélectionné tant que l'utilisateur n'a rien touché.
    private var choixEffectif: PropositionSiteLente? {
        choix ?? secours.first
    }
}

// MARK: - Aperçu

#if DEBUG
#Preview("Section") {
    @Previewable @State var site = SiteInjection(zone: .cuisse, cote: .droite)
    @Previewable @State var c: CaseInjection? = .hautExterne
    let maintenant = Date()
    let usages = [
        UsageSiteLente(date: maintenant.addingTimeInterval(-4 * 86_400), site: .cuisseDroite, caseInjection: .hautAvant),
        UsageSiteLente(date: maintenant.addingTimeInterval(-20 * 86_400), site: .cuisseDroite, caseInjection: .milieuExterne),
        UsageSiteLente(date: maintenant.addingTimeInterval(-10 * 86_400), site: .cuisseDroite, caseInjection: .basExterne),
    ]
    let evitees: Set<CaseSite> = [
        CaseSite(site: .cuisseDroite, caseInjection: .milieuAvant),
        CaseSite(site: .cuisseDroite, caseInjection: .basAvant),
    ]
    Form {
        SectionSiteLente(
            site: $site, caseChoisie: $c,
            usages: usages, sauts: [], evitees: evitees,
            proposition: PropositionSiteLente(site: .cuisseDroite, caseInjection: .hautExterne),
            maintenant: maintenant,
            onPasser: {}, onBasculerAEviter: { _ in }
        )
    }
}
#endif
