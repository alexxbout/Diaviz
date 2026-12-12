//
//  SheetInsulineLente.swift
//  diaviz
//
//  Created by Alexandre on 01/05/2026.
//

import SwiftUI

/// Marques d'insuline lente couramment prescrites en France.
/// Liste finie pour limiter les fautes de frappe ; l'option "Autre"
/// laisse la porte ouverte aux cas non prévus.
enum MarqueInsulineLente: String, CaseIterable, Identifiable {
    case lantus   = "Lantus"
    case tresiba  = "Tresiba"
    case toujeo   = "Toujeo"
    case levemir  = "Levemir"
    case autre    = "Autre"

    var id: String { rawValue }
}

/// Sheet d'enregistrement d'une injection d'insuline lente.
///
/// Plein écran (`.large`) avec dragIndicator. Le formulaire suit le
/// pattern grouped-form du reste de l'app. Le site d'injection passe par la
/// rotation fine des sites (`SectionSiteLente`) : 4 sites (cuisses, fesses),
/// des cases repères par site, une proposition pré-remplie et un bouton
/// « Passer ».
struct SheetInsulineLente: View {

    // MARK: - Paramètres

    /// Injection existante en mode édition, ou `nil` en mode création.
    let injectionExistante: Injection?

    /// Usages passés de la rotation (lentes sur cuisses et fesses), hors
    /// injection en cours d'édition.
    private let usages: [UsageSiteLente]

    /// Site et case proposés par la rotation — `nil` en mode édition.
    private let proposition: PropositionSiteLente?

    /// Callback de validation. Le parent persiste l'injection et ferme
    /// la sheet.
    let onValider: (Injection) -> Void

    // MARK: - Init

    init(
        injectionExistante: Injection? = nil,
        historique: [Injection] = [],
        doseParDefaut: Double? = nil,
        nomMedicamentParDefaut: String? = nil,
        onValider: @escaping (Injection) -> Void
    ) {
        self.injectionExistante = injectionExistante
        let usages = CalculRotationLente.usages(
            depuis: historique.filter { $0.id != injectionExistante?.id }
        )
        self.usages = usages
        self.onValider = onValider

        // Pré-remplissage : en édition on reprend l'injection ; en création
        // on prérempli la dose avec la **dernière dose enregistrée**
        // (`doseParDefaut`, fallback 18) et la marque avec le **type du
        // profil** (`nomMedicamentParDefaut`) — l'utilisateur n'a plus à les
        // ressaisir à chaque fois.
        _dose = State(initialValue: injectionExistante?.dose ?? doseParDefaut ?? 18)
        _heure = State(initialValue: injectionExistante?.heure ?? Date())
        _marque = State(initialValue: Self.marquePour(injectionExistante?.nomMedicament ?? nomMedicamentParDefaut))
        _marqueAutre = State(initialValue: injectionExistante?.nomMedicament ?? "")
        if let injectionExistante {
            proposition = nil
            _site = State(initialValue: SiteInjection(
                zone: injectionExistante.zoneInjection,
                cote: injectionExistante.coteInjection
            ))
            _caseChoisie = State(initialValue: injectionExistante.caseInjection)
        } else {
            let service = SitesLenteService.shared
            let p = CalculRotationLente.proposer(usages: usages, sauts: service.sauts, evitees: service.evitees)
            proposition = p
            _site = State(initialValue: SiteInjection(zone: p.site.zone, cote: p.site.cote))
            _caseChoisie = State(initialValue: p.caseInjection)
        }
        _note = State(initialValue: injectionExistante?.note ?? "")
    }

    private static func marquePour(_ nom: String?) -> MarqueInsulineLente {
        guard let nom else { return .lantus }
        return MarqueInsulineLente(rawValue: nom) ?? .autre
    }

    // MARK: - Environnement

    @Environment(\.dismiss) private var dismiss

    // MARK: - État local

    @State private var dose: Double
    @State private var heure: Date
    @State private var marque: MarqueInsulineLente
    @State private var marqueAutre: String
    @State private var site: SiteInjection
    @State private var caseChoisie: CaseInjection?
    @State private var note: String

    /// Saut demandé via « Passer », persisté seulement à l'enregistrement
    /// (une fiche annulée ne laisse pas de trace).
    @State private var sautEnAttente: (site: SiteLente, caseInjection: CaseInjection?, motif: MotifSautSite?)?
    @State private var afficherPasser: Bool = false

    private var sitesService: SitesLenteService { SitesLenteService.shared }

    @State private var afficherSaisieDose: Bool = false
    @State private var saisieDoseTexte: String = ""

    /// Trigger du retour haptique de succès à l'enregistrement.
    @State private var triggerHaptique: Int = 0

    // MARK: - Corps

    var body: some View {
        NavigationStack {
            Form {
                sectionDose
                SectionDateHeure(date: $heure)
                sectionSite
                sectionNote
            }
            .formStyle(.grouped)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Insuline lente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Annuler", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Enregistrer") { confirmer() }
                        .disabled(dose <= 0)
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(.systemGroupedBackground))
        .sensoryFeedback(.success, trigger: triggerHaptique)
        // Feuille « Passer » — hostée à la racine pour éviter que le
        // rebuild du Form la démonte au premier tap (bug connu des `.sheet`
        // posés sur une `Section`).
        .sheet(isPresented: $afficherPasser) {
            if let courant = siteLenteCourant {
                FeuillePasserSiteLente(
                    sitePasse: PropositionSiteLente(site: courant, caseInjection: caseChoisie),
                    secours: CalculRotationLente.secours(
                        enPassant: courant,
                        usages: usages,
                        sauts: sitesService.sauts,
                        evitees: sitesService.evitees
                    ),
                    onChoisir: { motif, secours in appliquerSaut(motif: motif, vers: secours) }
                )
            }
        }
        .alert("Dose d'insuline", isPresented: $afficherSaisieDose) {
            TextField("ex : 18", text: $saisieDoseTexte)
                .keyboardType(.decimalPad)
            Button("OK") { appliquerSaisieDose() }
            Button("Annuler", role: .cancel) { saisieDoseTexte = "" }
        } message: {
            Text("Entrez la dose en unités (0–100)")
        }
    }

    // MARK: - Sections

    private var sectionDose: some View {
        Section("Dose") {
            HStack {
                BoutonStepper(systemImage: "minus") {
                    if dose >= 0.5 { dose -= 0.5 }
                }
                .disabled(dose < 0.5)

                Spacer()

                Button {
                    saisieDoseTexte = formate(dose)
                    afficherSaisieDose = true
                } label: {
                    HStack(alignment: .lastTextBaseline, spacing: 2) {
                        Text(formate(dose))
                            .font(.title2.bold())
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.2), value: dose)
                        Text("u")
                            .font(.body.bold())
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                BoutonStepper(systemImage: "plus") {
                    if dose < 100 { dose += 0.5 }
                }
                .disabled(dose >= 100)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Dose : \(formate(dose)) unités")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: if dose < 100 { dose += 0.5 }
                case .decrement: if dose > 0 { dose -= 0.5 }
                @unknown default: break
                }
            }
        }
    }

    private var sectionSite: some View {
        SectionSiteLente(
            site: $site,
            caseChoisie: $caseChoisie,
            usages: usages,
            sauts: sitesService.sauts,
            evitees: sitesService.evitees,
            proposition: proposition,
            maintenant: heure,
            onPasser: proposition == nil ? nil : { afficherPasser = true },
            onBasculerAEviter: basculerAEviter
        )
    }

    private var sectionNote: some View {
        Section("Note") {
            TextField("Optionnel", text: $note, axis: .vertical)
                .lineLimit(2...5)
        }
    }

    // MARK: - Calculs

    private var siteLenteCourant: SiteLente? {
        SiteLente.lente(zone: site.zone, cote: site.cote)
    }

    /// Case effectivement enregistrée : seulement si le site est un site de
    /// la rotation et que la case lui appartient.
    private var caseEffective: CaseInjection? {
        guard let siteLenteCourant, let caseChoisie,
              siteLenteCourant.cases.contains(caseChoisie) else { return nil }
        return caseChoisie
    }

    private var nomMedicamentEffectif: String? {
        switch marque {
        case .autre:
            let trim = marqueAutre.trimmingCharacters(in: .whitespacesAndNewlines)
            return trim.isEmpty ? nil : trim
        default:
            return marque.rawValue
        }
    }

    // MARK: - Actions

    private func confirmer() {
        let injection = Injection(
            id: injectionExistante?.id ?? UUID(),
            type: .lente,
            dose: dose,
            heure: heure,
            zoneInjection: site.zone,
            coteInjection: site.cote,
            caseInjection: caseEffective,
            note: note.isEmpty ? nil : note,
            glycemieAuMoment: nil,
            repasAssocieId: nil,
            nomMedicament: nomMedicamentEffectif,
            labelRepas: nil,
            emojiRepas: nil
        )
        // Le saut n'est retenu que si l'utilisateur n'est pas revenu au site
        // passé entre-temps.
        if let saut = sautEnAttente, saut.site != siteLenteCourant {
            sitesService.enregistrerSaut(
                site: saut.site, caseInjection: saut.caseInjection,
                motif: saut.motif, date: heure
            )
        }
        triggerHaptique += 1
        onValider(injection)
        dismiss()
    }

    private func appliquerSaut(motif: MotifSautSite?, vers secours: PropositionSiteLente) {
        guard let courant = siteLenteCourant else { return }
        sautEnAttente = (courant, caseChoisie, motif)
        // Plaque sentie : la case passe directement « à éviter » (réversible
        // par appui long dans la grille).
        if motif == .plaque, let c = caseChoisie {
            sitesService.marquerAEviter(CaseSite(site: courant, caseInjection: c))
        }
        site = SiteInjection(zone: secours.site.zone, cote: secours.site.cote)
        caseChoisie = secours.caseInjection
    }

    private func basculerAEviter(_ caseSite: CaseSite) {
        sitesService.basculerAEviter(caseSite)
        // La case choisie vient d'être marquée : on bascule sur la meilleure
        // case restante du même site.
        if caseSite.caseInjection == caseChoisie, sitesService.estAEviter(caseSite) {
            caseChoisie = CalculRotationLente.proposition(
                pour: caseSite.site, usages: usages,
                sauts: sitesService.sauts, evitees: sitesService.evitees
            ).caseInjection
        }
    }

    private func appliquerSaisieDose() {
        let texte = saisieDoseTexte.replacingOccurrences(of: ",", with: ".")
        if let valeur = Double(texte), valeur >= 0 {
            withAnimation(.easeOut(duration: 0.2)) {
                dose = min(100, valeur)
            }
        }
        saisieDoseTexte = ""
    }

    // MARK: - Helpers

    private func formate(_ valeur: Double) -> String {
        valeur == floor(valeur)
            ? String(format: "%.0f", valeur)
            : String(format: "%.1f", valeur)
    }
}

// MARK: - Aperçu

#if DEBUG
#Preview("Création") {
    SheetInsulineLente(
        onValider: { _ in }
    )
}

#Preview("Édition") {
    let inj = Injection(
        type: .lente, dose: 22,
        heure: Date(),
        zoneInjection: .cuisse, coteInjection: .gauche,
        caseInjection: .milieuExterne,
        note: "Stylo neuf",
        nomMedicament: "Lantus"
    )
    return SheetInsulineLente(
        injectionExistante: inj,
        onValider: { _ in }
    )
}
#endif
