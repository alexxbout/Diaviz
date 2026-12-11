//
//  DetailRepasVue.swift
//  diaviz
//
//  Created by Alexandre on 02/05/2026.
//

import SwiftUI
import SwiftData

// MARK: - DetailRepasVue
//
// Page de détail d'un repas, pushée depuis la `LigneRepas` via un
// `NavigationLink`. Architecture en 5 sections empilées dans un `ScrollView` :
//
// 1. **En-tête contextuel** — nom du repas + date relative
// 2. **Graphique élargi** — `GraphiqueGlycemiqueRepas` (220pt, dans une card)
// 3. **Métriques** — pic, retour en cible, TIR post-prandial
// 4. **Aliments** — liste en lecture seule
// 5. **Récap injection** — total insuline, glucides, ratio, site
//
// Le menu ⋯ en topBarTrailing ouvre Modifier (sheet d'édition) ou Supprimer
// (alerte de confirmation puis pop du `NavigationStack`).
struct DetailRepasVue: View {

    // MARK: - Paramètres

    let repas: Repas
    /// Titre de la section parente (« Petit-déjeuner », « Déjeuner »…) —
    /// le `Repas` lui-même ne porte pas de libellé, on le reçoit du
    /// contexte d'origine pour pouvoir le présenter en nav bar et en
    /// en-tête de page.
    let titreSection: String

    /// Callback de suppression — appelé après confirmation de l'alerte.
    /// Optionnel : si `nil`, on se contente de pop le `NavigationStack`
    /// (pratique pour les previews qui n'ont pas de service à invoquer).
    var onSupprimer: (() -> Void)? = nil

    // MARK: - Environnement

    @Environment(\.dismiss) private var dismiss

    /// Service hub des repas — sert à rapatrier le site d'injection du bolus
    /// lié à ce repas (le `Repas` lui-même ne stocke pas le site).
    @Environment(RepasService.self) private var repasService

    // MARK: - État local

    @State private var afficherConfirmationSuppression = false
    @State private var afficherEvenements = false
    @State private var afficherModification = false

    /// Fiches repas, pour retrouver celle de ce repas (peu nombreuses).
    @Environment(\.modelContext) private var modelContext
    @Query private var fiches: [FicheRepas]
    @State private var creationFichePresentee = false
    @State private var ficheCreee: FicheRepas?
    @State private var rattachement: RattachementFiche?

    /// Repas semblables proposés au rattachement après création d'une fiche.
    private struct RattachementFiche: Identifiable {
        let fiche: FicheRepas
        let repas: [Repas]
        var id: UUID { fiche.id }
    }

    private var ficheDuRepas: FicheRepas? {
        guard let id = repas.idFiche else { return nil }
        return fiches.first { $0.id == id && $0.estEncoreDansLeHub }
    }

    // MARK: - Corps

    var body: some View {
        // Après « Supprimer », la page peut se redessiner une fois avant de
        // se refermer : ne plus lire le repas à ce moment-là.
        if repas.estEncoreDansLeHub {
            contenu
        }
    }

    private var contenu: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Graphique en vedette : pleine largeur, sans carte, tout
                // en haut. Le contexte (nom, date) descend juste en dessous.
                sectionGraphique
                sectionEntete
                // Section IOB juste sous le graphique : pour un repas
                // pris alors qu'un bolus précédent est encore en train
                // d'agir, le risque de surdosage est immédiat — l'info
                // doit être lue avant les métriques détaillées.
                sectionInsulineActive
                sectionMetriques
                sectionPronostic
                sectionAliments
                sectionInjection
                sectionFiche
                BoutonNotice("Comment ce repas est jugé") {
                    SheetNoticeVerdictRepas()
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(titreSection)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { menuActions }
        .alert(
            "Supprimer ce repas ?",
            isPresented: $afficherConfirmationSuppression
        ) {
            Button("Supprimer", role: .destructive) { confirmerSuppression() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Cette action est irréversible.")
        }
        .navigationDestination(isPresented: $afficherModification) {
            AjouterRepasVue(repasAModifier: repas)
        }
        .sheet(isPresented: $creationFichePresentee, onDismiss: proposerRattachement) {
            EditionFicheVue(fiche: nil, brouillon: brouillonFiche) { fiche in
                FichesRepasService.rattacher([repas], a: fiche, contexte: modelContext)
                ficheCreee = fiche
            }
        }
        .sheet(item: $rattachement) { item in
            SheetRattacherRepas(fiche: item.fiche, repas: item.repas)
        }
        .sheet(isPresented: $afficherEvenements) {
            SheetEvenementsRepas(evenements: repas.evenementsAffiches) { nouveaux in
                repasService.mettreAJourEvenements(nouveaux, sur: repas)
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var menuActions: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                // « Modifier » rouvre le flow de saisie prérempli. Les événements
                // restent éditables seuls : ils sont indépendants de la
                // composition et de la dose.
                Button {
                    afficherModification = true
                } label: {
                    Label("Modifier", systemImage: "pencil")
                }
                Button {
                    afficherEvenements = true
                } label: {
                    Label("Événements", systemImage: "tag")
                }
                Button(role: .destructive) {
                    afficherConfirmationSuppression = true
                } label: {
                    Label("Supprimer", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .accessibilityLabel("Actions sur le repas")
            }
        }
    }

    // MARK: - Section 1 — En-tête contextuel
    //
    // Titre du repas en `.title2.bold()` + date relative française
    // (« Aujourd'hui à 7h30 ») sur deux lignes. Aligné à gauche avec
    // le même padding horizontal que les autres sections.

    private var sectionEntete: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titreSection)
                .font(.title2.bold())
                .foregroundStyle(.primary)
            Text(dateRelativeFormatee)
                .font(.body)
                .foregroundStyle(.secondary)
            if let modifie = repas.dateModification {
                Text("Modifié le \(modifie.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }

    /// Date au format « Aujourd'hui à 7h30 » / « Hier à 12h15 » /
    /// « Jeudi 30 avr. à 19h00 » selon la proximité avec aujourd'hui.
    /// Utilise systématiquement la locale `fr_FR` — sinon le formatter
    /// par défaut suit la locale système et peut produire « Thursday
    /// 30 Apr at 7:30 AM ». L'heure est forcée au format « 7h30 »
    /// (notation française usuelle, plus lisible que « 07:30 »).
    private var dateRelativeFormatee: String {
        let cal = Calendar.current
        let jourTexte: String
        if cal.isDateInToday(repas.heure) {
            jourTexte = "Aujourd'hui"
        } else if cal.isDateInYesterday(repas.heure) {
            jourTexte = "Hier"
        } else {
            // « jeudi 30 avr. » → on capitalise la première lettre pour
            // une lecture en début de phrase : « Jeudi 30 avr. à 18h45 ».
            jourTexte = Self.formatterDateLongue
                .string(from: repas.heure)
                .capitalizedFirstLetter
        }
        let heureTexte = Self.formatterHeure.string(from: repas.heure)
        return "\(jourTexte) à \(heureTexte)"
    }

    /// Formatter du jour long — « jeudi 30 avr. » en français. Locale
    /// française fixe pour ne pas dépendre du device.
    private static let formatterDateLongue: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE d MMM"
        return f
    }()

    /// Formatter de l'heure — « 7h30 », « 18h45 ». Pattern `H'h'mm` :
    /// `H` (heure 0-23), `'h'` littéral, `mm` (minutes zéro-paddées).
    private static let formatterHeure: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "H'h'mm"
        return f
    }()

    // MARK: - Section 2 — Graphique (pleine largeur, sans carte)
    //
    // Graph pleine largeur posé directement sur le fond de page (plus de
    // carte), en tête de la page pour en faire la vedette. Le composant
    // `GraphiqueGlycemique` gère lui-même les états dégradés.

    private var sectionGraphique: some View {
        GraphiqueGlycemique.pourRepas(etat: etatAnalyseEffectif)
            .padding(.horizontal, 16)
    }

    /// Étatde l'analyse — fallback sur `donneesManquantes` si le repas
    /// n'a pas de réponse pré-calculée (cas legacy).
    private var etatAnalyseEffectif: EtatAnalyse {
        repas.etatAnalyse ?? .donneesManquantes
    }

    // MARK: - Section 2bis — Insuline active au démarrage du repas
    //
    // Card de mise en évidence de l'IOB. Délégué à `BadgeIOB` —
    // composant partagé avec `DetailActiviteVue` pour qu'une évolution
    // des seuils ou du visuel se propage automatiquement aux deux
    // pages.
    //
    // `sectionOptionnelle` s'efface complètement quand l'IOB est nul
    // ou inconnu — pas de placeholder, on n'occupe pas l'écran avec
    // une info non actionnable.

    private var sectionInsulineActive: some View {
        BadgeIOB.sectionOptionnelle(iob: repas.iobAuDebut)
    }

    // MARK: - Section 3 — Métriques glycémiques
    //
    // Affichée uniquement si une réponse glycémique est disponible.
    // Trois lignes (pic, retour en cible, TIR) au format « libellé à
    // gauche, valeur à droite en bold ». Style `Form.grouped` sans header
    // pour la cohérence visuelle avec les autres sections.

    @ViewBuilder
    private var sectionMetriques: some View {
        if case .disponible(let reponse) = etatAnalyseEffectif {
            CarteRegroupee {
                LigneMetrique(
                    libelle: "Pic glycémique",
                    valeur: "\(Int(reponse.valeurPic)) mg/dL",
                    sousValeur: "À \(formaterTemps(reponse.tempsPic))"
                )
                Divider().padding(.leading, 16)
                LigneMetrique(
                    libelle: "Retour en cible",
                    valeur: reponse.tempsRetourCible.map { formaterTemps($0) } ?? "—",
                    sousValeur: nil
                )
                Divider().padding(.leading, 16)
                LigneMetrique(
                    libelle: "TIR post-prandial",
                    valeur: tirPostPrandial(reponse: reponse),
                    sousValeur: nil
                )
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Section 4 — Aliments
    //
    // Header « ALIMENTS » en `.caption.bold()` aligné iOS Form. Liste des
    // aliments du repas via `CarteAliment` (composant existant utilisé
    // déjà dans `ListeRepasParSection`). En lecture seule — pas de swipe ici,
    // l'édition se fait via le menu ⋯ → Modifier.

    private var sectionAliments: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ALIMENTS")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)

            CarteRegroupee {
                ForEach(Array(repas.aliments.enumerated()), id: \.element.id) { index, aliment in
                    CarteAlimentEnregistre(
                        emoji: aliment.emojiAffiche,
                        nom: aliment.nomAffiche,
                        quantite: aliment.quantite,
                        glucides: aliment.glucides,
                        insuline: aliment.insuline,
                        imageURL: aliment.imageURL,
                        idFiche: repas.idFiche(de: aliment)
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    if index < repas.aliments.count - 1 {
                        Divider().padding(.leading, 16)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Section 3bis — Pronostic de l'utilisateur
    //
    // Ce qu'il avait annoncé à la saisie, face au réel. C'est le retour qui
    // donne envie de continuer à noter : absent sans pronostic.

    @ViewBuilder
    private var sectionPronostic: some View {
        if let direction = repas.pronostic {
            CartePronosticRepas(
                direction: direction,
                confiance: repas.confiancePronostic,
                datePronostic: repas.datePronostic,
                issue: repas.issuePronosticPersistee,
                indisponible: pronosticIndisponible
            )
            .padding(.horizontal, 16)
        }
    }

    private var pronosticIndisponible: Bool {
        switch etatAnalyseEffectif {
        case .donneesManquantes, .sansInjection: true
        case .disponible, .enAttente: false
        }
    }

    // MARK: - Section 6 — Fiche repas
    //
    // Un repas pris depuis une fiche y mène ; un autre peut en devenir une
    // (titre et glucides repris du repas). Pas de carte d'accueil : la fiche
    // se consulte d'ici ou depuis « Mes fiches » à la saisie.

    @ViewBuilder
    private var sectionFiche: some View {
        CarteRegroupee {
            if let fiche = ficheDuRepas {
                NavigationLink {
                    PageFicheRepas(fiche: fiche)
                } label: {
                    HStack(spacing: 12) {
                        VignetteFiche(fiche: fiche, taille: 36)
                        Text("Voir la fiche")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                    .padding(16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    creationFichePresentee = true
                } label: {
                    Label("Créer une fiche depuis ce repas", systemImage: "menucard")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var brouillonFiche: BrouillonFiche {
        BrouillonFiche(
            titre: repas.aliments.map(\.nomAffiche).joined(separator: " + "),
            emoji: repas.aliments.max(by: { $0.glucides < $1.glucides })?.emojiAffiche,
            glucides: repas.totalGlucides,
            source: .aliments
        )
    }

    private func proposerRattachement() {
        guard let fiche = ficheCreee else { return }
        ficheCreee = nil
        let semblables = FichesRepasService.repasSemblables(a: repas, parmi: repasService.repas)
        if !semblables.isEmpty {
            rattachement = RattachementFiche(fiche: fiche, repas: semblables)
        }
    }

    // MARK: - Section 5 — Récap injection
    //
    // Lignes : insuline injectée, glucides totaux, ratio appliqué, heure,
    // site (placeholder pour l'instant — `Repas` ne stocke pas le site).
    // Affichée même quand `aUneInjection == false` pour rester structurée,
    // mais avec « — » sur les valeurs absentes.
    //
    // Dès qu'un ajustement ou une correction s'ajoute à la dose de base, les
    // termes de la somme précèdent le total en rows atténuées. La page
    // affichait auparavant `repas.totalInsuline` sous le libellé « Insuline
    // totale » : la dose de base seule, donc un chiffre inférieur au « Total
    // injecté » montré dans la liste pour le même repas — deux écrans, deux
    // totaux.
    //
    // Rows natives et non le bloc encadré du journal (`RecapDosesRepas`) :
    // celui-ci est dessiné pour vivre en row sœur sur le fond de la liste,
    // posé dans cette carte il formait un cadre dans un cadre, avec sa propre
    // typographie et ses propres marges. Ici, seuls les chiffres doivent être
    // les mêmes — pas le contenant.

    private var sectionInjection: some View {
        CarteRegroupee {
            ventilationDoses
            Divider().padding(.leading, 16)
            LigneMetrique(
                libelle: "Glucides totaux",
                valeur: "\(repas.totalGlucides) g",
                sousValeur: nil
            )
            Divider().padding(.leading, 16)
            LigneMetrique(
                libelle: "Ratio appliqué",
                valeur: ratioFormate,
                // Le ratio ne se mesure que sur la dose couvrant les glucides :
                // sans cette mention, il paraîtrait contredire le total
                // injecté affiché juste au-dessus.
                sousValeur: RecapDosesRepas.aUneVentilation(repas) ? "sur la dose repas" : nil
            )
            Divider().padding(.leading, 16)
            LigneMetrique(
                libelle: "Heure d'injection",
                valeur: repas.heure.formatted(date: .omitted, time: .shortened),
                sousValeur: nil
            )
            Divider().padding(.leading, 16)
            LigneMetrique(
                libelle: "Site d'injection",
                valeur: siteInjectionFormate,
                sousValeur: nil
            )
            if repas.exclureDesAnalyses {
                Divider().padding(.leading, 16)
                LigneMetrique(libelle: "Analyses", valeur: "Exclu", sousValeur: nil)
            }
        }
        .padding(.horizontal, 16)
    }

    /// Termes de la dose puis total injecté. Sans ajustement ni correction,
    /// une seule row : ventiler une somme à un seul terme n'apprendrait rien.
    @ViewBuilder
    private var ventilationDoses: some View {
        if RecapDosesRepas.aUneVentilation(repas) {
            LigneMetrique(
                libelle: "Repas",
                valeur: repas.totalInsuline.doseInsulineFormatee,
                sousValeur: repas.doseGlobale != nil ? "Dose globale" : nil
            )
            ForEach(repas.ajustements) { ajustement in
                Divider().padding(.leading, 16)
                LigneMetrique(
                    libelle: libelleAjustement(ajustement),
                    valeur: ajustement.valeur.ecartDoseFormate,
                    couleur: .blue
                )
            }
            if let correction = repas.doseCorrection, correction > 0 {
                Divider().padding(.leading, 16)
                LigneMetrique(
                    libelle: "Correction",
                    valeur: correction.ecartDoseFormate,
                    couleur: .orange
                )
            }
            Divider().padding(.leading, 16)
            LigneMetrique(
                libelle: "Total injecté",
                valeur: formaterInsuline(repas.totalInjecte)
            )
        } else {
            LigneMetrique(
                libelle: "Insuline injectée",
                valeur: formaterInsuline(repas.totalInjecte),
                // Repas saisi en mode « dose globale » : signale que la dose
                // n'est pas ventilée par aliment (les rows aliments affichent
                // 0u, c'est normal).
                sousValeur: repas.doseGlobale != nil ? "Dose globale" : nil
            )
        }
    }

    /// « Sport récent · Course à pied » — même libellé que la ventilation du
    /// journal, le type de sport détecté qualifiant la raison quand il est
    /// connu.
    private func libelleAjustement(_ ajustement: Ajustement) -> String {
        ajustement.typeSportDetecte.map { "\(ajustement.raison.libelle) · \($0)" }
            ?? ajustement.raison.libelle
    }

    // MARK: - Helpers

    /// Format compact pour un délai en secondes : « T+1h15 » / « T+45min ».
    /// Préfixé par « T+ » pour rappeler le référentiel post-prandial.
    private func formaterTemps(_ secondes: TimeInterval) -> String {
        let minutes = Int(secondes / 60)
        if minutes < 60 { return "T+\(minutes)min" }
        let h = minutes / 60
        let m = minutes % 60
        return m == 0 ? "T+\(h)h" : "T+\(h)h\(m)"
    }

    /// Insuline formatée : « 5u » / « 3.5u », ou « — » si nulle. Le format
    /// compact est mutualisé via `Double.doseInsulineFormatee`.
    private func formaterInsuline(_ dose: Double) -> String {
        dose == 0 ? "—" : dose.doseInsulineFormatee
    }

    /// Site d'injection du bolus lié à ce repas, lu depuis le hub via le
    /// `RepasService` (« Ventre gauche »). « — » si le repas n'a pas de bolus
    /// associé (repas logué sans dose) ou si le service n'est pas démarré.
    private var siteInjectionFormate: String {
        guard let site = repasService.siteBolus(repasId: repas.id) else { return "—" }
        return site.libelle.capitalizedFirstLetter
    }

    /// Ratio insuline-glucides « 1u/18g » — dérivé de glucides / **dose de
    /// base** : ni la correction (qui répond à la glycémie du moment) ni les
    /// ajustements (déviations volontaires) ne prétendent couvrir des
    /// glucides. Même définition que la dose confrontée au ratio à la saisie
    /// (`RepasSheet.doseCouvrantGlucides`) et que celle du mining R1.
    /// `—` si la dose est nulle (division par zéro impossible et le
    /// calcul n'a pas de sens sans bolus).
    private var ratioFormate: String {
        guard repas.totalInsuline > 0 else { return "—" }
        let gParUnite = Double(repas.totalGlucides) / repas.totalInsuline
        return String(format: "1u/%.0fg", gParUnite)
    }

    /// TIR (Time In Range) post-prandial : pourcentage des échantillons
    /// CGM compris entre 70 et 180 mg/dL sur la fenêtre T0 → T+4h. Calculé
    /// localement parce qu'il n'est pas pré-stocké dans `ReponseGlycemique`.
    private func tirPostPrandial(reponse: ReponseGlycemique) -> String {
        let postRepas = reponse.pointsCgm.filter { $0.secondesDepuisRepas >= 0 }
        guard !postRepas.isEmpty else { return "—" }
        let dansCible = postRepas.filter { $0.valeur >= 70 && $0.valeur <= 180 }
        let pct = Int(round(Double(dansCible.count) / Double(postRepas.count) * 100))
        return "\(pct)%"
    }

    // MARK: - Actions

    private func confirmerSuppression() {
        if let onSupprimer {
            onSupprimer()
        }
        dismiss()
    }
}

// MARK: - String helper
//
// Capitalise uniquement la première lettre — `String.capitalized`
// capitalise CHAQUE mot et transformerait « jeudi 30 avr. » en
// « Jeudi 30 Avr. ». Ici on veut juste la majuscule en tête de phrase.
private extension String {
    var capitalizedFirstLetter: String {
        guard let premiere = first else { return self }
        return String(premiere).uppercased() + dropFirst()
    }
}

#if DEBUG

// MARK: - Mocks pour previews
//
// Le modèle `Repas` n'a pas d'helper de mock dédié — on crée ici quelques
// instances pré-cuisinées pour exercer les trois variantes principales
// de la page (analyse OK, en attente, sans injection).

@MainActor
extension Repas {

    /// Repas standard avec analyse glycémique disponible — courbe verte
    /// (verdict « bon »). Utilisé comme cas nominal des previews. IOB
    /// nul : c'est un petit-déjeuner, premier repas de la journée.
    static var mockAvecAnalyseBonne: Repas {
        let heure = Calendar.current.date(bySettingHour: 7, minute: 30, second: 0, of: Date()) ?? Date()
        return Repas(
            heure: heure,
            aliments: [
                Aliment(emoji: "🥣", nom: "Flocons d'avoine", quantite: 80, glucides: 54, insuline: 3.0),
                Aliment(emoji: "🍌", nom: "Banane", quantite: 120, glucides: 27, insuline: 1.5),
                Aliment(emoji: "🥛", nom: "Lait demi-écrémé", quantite: 200, glucides: 10, insuline: 0.5),
            ],
            etatAnalyse: ReponseGlycemiqueServiceMock.cas(.bon),
            iobAuDebut: nil
        )
    }

    /// Repas trop récent — la fenêtre T+4h n'est pas encore complète.
    /// Affiche le rendu « clock.fill » à la place du graphique. IOB
    /// modéré (0.8u) : déjeuner pris alors que le bolus de la
    /// collation matinale est encore actif → exerce le rendu orange
    /// « Modéré » de la card IOB.
    static var mockEnAttente: Repas {
        let heure = Calendar.current.date(byAdding: .minute, value: -90, to: Date()) ?? Date()
        return Repas(
            heure: heure,
            aliments: [
                Aliment(emoji: "🍝", nom: "Pâtes complètes", quantite: 90, glucides: 60, insuline: 3.5),
            ],
            etatAnalyse: ReponseGlycemiqueServiceMock.cas(.enAttente),
            iobAuDebut: 0.8
        )
    }

    /// Repas dont la dose de base est complétée par un ajustement et une
    /// correction — le cas où la page affichait un total inférieur à celui du
    /// journal (11u au lieu de 12u).
    static var mockAvecVentilation: Repas {
        let heure = Calendar.current.date(bySettingHour: 19, minute: 45, second: 0, of: Date()) ?? Date()
        return Repas(
            heure: heure,
            aliments: [
                Aliment(emoji: "🍚", nom: "Riz basmati", quantite: 70, glucides: 56, insuline: 5.0),
                Aliment(emoji: "🐟", nom: "Saumon grillé", quantite: 130, glucides: 0, insuline: 0.0),
            ],
            etatAnalyse: ReponseGlycemiqueServiceMock.cas(.bon),
            doseCorrection: 1,
            ajustements: [Ajustement(raison: .sportRecent, valeur: -1.5, typeSportDetecte: "Musculation")]
        )
    }

    /// Repas sans bolus — pas d'analyse glycémique légitime à proposer.
    /// IOB élevé (2.2u) : prendre un en-cas sans dose alors qu'il
    /// reste 2u d'insuline active explique pourquoi le repas a été
    /// log « sans insuline » → exerce le rendu rouge « Très élevé ».
    static var mockSansInjection: Repas {
        let heure = Calendar.current.date(bySettingHour: 16, minute: 0, second: 0, of: Date()) ?? Date()
        return Repas(
            heure: heure,
            aliments: [
                Aliment(emoji: "🍪", nom: "Cookie", quantite: 30, glucides: 18, insuline: 0.0),
                Aliment(emoji: "🍎", nom: "Pomme", quantite: 150, glucides: 19, insuline: 0.0),
            ],
            etatAnalyse: ReponseGlycemiqueServiceMock.cas(.sansInjection),
            iobAuDebut: 2.2
        )
    }
}

// MARK: - Aperçu

#Preview("Repas avec analyse") {
    NavigationStack {
        DetailRepasVue(
            repas: .mockAvecAnalyseBonne,
            titreSection: "Petit-déjeuner"
        )
    }
    .environment(RepasService.apercu())
}

#Preview("Repas en attente") {
    NavigationStack {
        DetailRepasVue(
            repas: .mockEnAttente,
            titreSection: "Déjeuner"
        )
    }
    .environment(RepasService.apercu())
}

/// Correction + ajustement : la page doit montrer la **même** ventilation que
/// la row du journal, et le même « Total injecté ».
#Preview("Repas avec correction et ajustement") {
    NavigationStack {
        DetailRepasVue(
            repas: .mockAvecVentilation,
            titreSection: "Dîner"
        )
    }
    .environment(RepasService.apercu())
}

#Preview("Repas sans injection") {
    NavigationStack {
        DetailRepasVue(
            repas: .mockSansInjection,
            titreSection: "En-cas"
        )
    }
    .environment(RepasService.apercu())
}
#endif
