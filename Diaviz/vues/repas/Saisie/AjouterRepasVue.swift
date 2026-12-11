//
//  AjouterRepasVue.swift
//  diaviz
//
//  Created by Alexandre on 19/04/2026.
//

import SwiftUI
import SwiftData
import VisionKit

/// Catégories de filtrage disponibles dans la barre de segmentation.
/// `.bruts` → recherche CIQUAL locale (à la frappe), `.produits` → recherche
/// Open Food Facts (déclenchement explicite), `.mesFiches` → repas
/// personnalisés (`FicheRepas`), filtrés par la même barre de recherche.
enum FiltreAliment: String, CaseIterable {
    case bruts = "Bruts"
    case produits = "Produits"
    case mesFiches = "Mes fiches"
}

/// Vue principale de composition d'un repas.
///
/// Permet de rechercher des aliments dans CIQUAL et de les ajouter
/// progressivement à un repas en cours.
///
/// ## Présentation du repas
/// - Tant qu'aucun aliment n'est ajouté, rien n'est affiché en plus de la
///   liste de recherche.
/// - Dès qu'un aliment est ajouté, `BulleRepasEnCours` apparaît en
///   `.overlay(alignment: .bottom)` — capsule glass flottante avec le résumé
///   du repas (compteur d'aliments, total glucides).
/// - Tap ou drag-up sur la bulle → présente `RepasSheet` plein écran (`.large`)
///   avec toutes les sections (insuline, alertes, détails d'injection).
struct AjouterRepasVue: View {

    /// Service hub des repas, **partagé** via l'environnement (même instance que
    /// le journal) → un repas validé ici apparaît immédiatement dans la liste.
    /// La validation construit un `Repas` (mapping `EntreeAliment -> Aliment`)
    /// et l'enregistre via ce service.
    @Environment(RepasService.self) private var repasService

    /// Mining R1 (ratio observé) — recalculé après chaque repas validé, comme
    /// les autres services dérivés du hub (metriquesService, iobService…).
    @Environment(AnalyseRatioService.self) private var analyseRatioService
    @Environment(GlucidesHebdoService.self) private var glucidesHebdoService

    /// Contexte du hub — sert au mining R1, qui a besoin des séances
    /// sportives pour écarter les repas où un ratio post-sport faisait foi.
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Repas enregistré à modifier, `nil` pour une nouvelle saisie. Même écran
    /// dans les deux cas : la sheet s'ouvre préremplie, et « Ajouter un
    /// aliment » revient à la recherche.
    private let repasAModifier: Repas?

    /// Réglages en cours de modification — survivent à la fermeture de la
    /// sheet pendant l'ajout d'un aliment.
    @State private var valeursModification: ValeursRepasEnCours?

    /// Revient au détail du repas une fois la sheet refermée.
    @State private var modificationValidee = false

    init(repasAModifier: Repas? = nil) {
        self.repasAModifier = repasAModifier
        _alimentsRepas = State(initialValue: repasAModifier?.aliments.map(EntreeAliment.init(depuis:)) ?? [])
    }

    @State private var recherche: String = ""
    @State private var resultats: [AlimentCiqual] = []
    @State private var filtre: FiltreAliment = .bruts
    @State private var scannerCodeBarres = false

    /// État de la recherche Open Food Facts (onglet « Produits ») :
    /// résultats, chargement, erreur et cache session.
    @State private var rechercheProduits = RechercheProduitsService()

    /// Aliments du repas en cours. Tant que vide, la bulle ne s'affiche pas.
    @State private var alimentsRepas: [EntreeAliment]

    /// Aliment sélectionné depuis la liste de recherche — déclenche
    /// `DetailAlimentSheet` pour configurer la quantité, la dose, etc.
    @State private var alimentSelectionne: ResultatRechercheAliment? = nil

    /// Présentation de `RepasSheet` (déclenchée par tap/drag sur la bulle).
    @State private var repasSheetPresentee: Bool = false

    /// Présentation de la sheet listant les aliments CIQUAL masqués.
    @State private var alimentsCachesPresentee: Bool = false

    /// Présentation de la sheet listant les aliments CIQUAL renommés.
    @State private var alimentsRenommesPresentee: Bool = false

    /// Présentation de la sheet listant les aliments aux glucides corrigés.
    @State private var alimentsCorrigesPresentee: Bool = false

    /// Trigger du retour haptique au masquage d'un aliment (swipe).
    @State private var triggerMasquage: Int = 0

    /// Message d'échec du scan (code introuvable sur OFF, erreur réseau) —
    /// affiché après fermeture de la sheet caméra, jamais par-dessus.
    @State private var erreurScan: String? = nil

    /// Produit scanné trouvé mais sans glucides renseignés : bascule vers une
    /// recherche par nom (voir `lancerRechercheSecours`) et explique pourquoi.
    @State private var infoGlucidesManquants: String? = nil

    /// Triggers de retour haptique du scan — succès (produit exploitable
    /// trouvé), attention (introuvable ou glucides manquants, pas bloquant),
    /// erreur (réseau/API).
    @State private var triggerScanTrouve: Int = 0
    @State private var triggerScanAttention: Int = 0
    @State private var triggerScanErreur: Int = 0

    /// Focus de la barre de recherche — réactivé quand l'utilisateur tape
    /// "Ajouter un aliment" depuis la `RepasSheet`.
    @FocusState private var rechercheActive: Bool

    /// Bascule liste/grille, persistée par appareil — voir `ModeAffichageRecherche`.
    @AppStorage("modeAffichageRecherche") private var modeAffichage: ModeAffichageRecherche = .liste

    var body: some View {
        // Lu ici et non dans la closure de la sheet : un `@State` lu seulement
        // dans cette closure n'est pas suivi par SwiftUI, et la sheet s'ouvrait
        // avec sa valeur périmée (`nil`, donc un repas prérempli à moitié).
        let valeursRepas = valeursModification
        VStack(spacing: 0) {
            barreRecherche
            filtreSegmente
            contenuPrincipal
                .sensoryFeedback(.success, trigger: triggerMasquage)
                .sensoryFeedback(.success, trigger: triggerScanTrouve)
                .sensoryFeedback(.warning, trigger: triggerScanAttention)
                .sensoryFeedback(.error, trigger: triggerScanErreur)
        }
        .background(Color(.systemGroupedBackground), ignoresSafeAreaEdges: .all)
        // Bulle en overlay : composant SwiftUI normal (pas dans une sheet),
        // d'où le hit-testing fiable et le centrage propre.
        .overlay(alignment: .bottom) {
            if !alimentsRepas.isEmpty {
                BulleRepasEnCours(aliments: $alimentsRepas) {
                    repasSheetPresentee = true
                }
                .transition(.opacity.combined(with: .offset(y: 80)))
            }
        }
        // Anime UNIQUEMENT la transition d'apparition/disparition de la bulle
        // (le passage `aliments vide` ↔ `aliments non vide`), pas chaque
        // ajout d'aliment individuel.
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: alimentsRepas.isEmpty)
        .toolbar { menuToolbar }
        .navigationTitle(repasAModifier == nil ? "Nouveau repas" : "Modifier le repas")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scannerCodeBarres) {
            scannerContenu
        }
        // Message d'échec du scan (introuvable sur OFF, réseau) — affiché
        // sur l'écran principal, une fois la sheet caméra refermée.
        .alert(
            "Scan impossible",
            isPresented: Binding(
                get: { erreurScan != nil },
                set: { present in if !present { erreurScan = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(erreurScan ?? "")
        }
        // Produit scanné trouvé mais sans glucides renseignés — bascule déjà
        // faite vers l'onglet Produits avec une recherche par nom au moment
        // où l'alerte s'affiche (voir `lancerRechercheSecours`).
        .alert(
            "Glucides non renseignés",
            isPresented: Binding(
                get: { infoGlucidesManquants != nil },
                set: { present in if !present { infoGlucidesManquants = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(infoGlucidesManquants ?? "")
        }
        // Sheet de détail d'un aliment — déclenchée à chaque sélection
        // depuis la barre de recherche. Plus besoin de filtre conditionnel
        // (la sheet `RepasSheet` est plein écran et bloque l'interaction
        // avec la barre de recherche → pas de conflit possible).
        .sheet(item: $alimentSelectionne) { aliment in
            // Pas de `marquerUtilise` ici : l'aliment n'est encore
            // qu'ajouté au repas EN COURS, pas persisté. Le flag "récemment
            // ajouté" n'a de sens qu'après validation réelle du repas
            // (`validerRepas`), sinon un aliment configuré puis abandonné
            // (repas jamais validé) resterait marqué à tort.
            DetailAlimentSheet(aliment: aliment) { entree in
                alimentsRepas.append(entree)
            }
        }
        // RepasSheet — plein écran (`.large` only). L'utilisateur peut
        // dismiss par swipe-down et revenir à la bulle en overlay.
        .task {
            guard let repasAModifier, valeursModification == nil else { return }
            valeursModification = ValeursRepasEnCours(
                depuis: repasAModifier,
                site: repasService.siteBolus(repasId: repasAModifier.id) ?? .parDefaut
            )
            repasSheetPresentee = true
        }
        .sheet(isPresented: $repasSheetPresentee, onDismiss: {
            if modificationValidee { dismiss() }
        }) {
            RepasSheet(
                aliments: $alimentsRepas,
                valeursInitiales: valeursRepas,
                idRepasModifie: repasAModifier?.id,
                libelleValidation: repasAModifier == nil ? nil : "Enregistrer les modifications",
                onFermeture: repasAModifier == nil ? nil : { valeursModification = $0 },
                onAjouterUnAliment: tapperAjouterAliment,
                onValiderRepas: { dose, site, heure, doseGlobale, doseCorrection, ajustements, evenements, exclureDesAnalyses, momentChoisi, pronostic in
                    validerRepas(
                        doseInjectee: dose,
                        site: site,
                        heure: heure,
                        doseGlobale: doseGlobale,
                        doseCorrection: doseCorrection,
                        ajustements: ajustements,
                        evenements: evenements,
                        exclureDesAnalyses: exclureDesAnalyses,
                        momentChoisi: momentChoisi,
                        pronostic: pronostic
                    )
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Color(.systemGroupedBackground))
        }
        .sheet(isPresented: $alimentsCachesPresentee) {
            AlimentsCachesSheet()
        }
        .sheet(isPresented: $alimentsRenommesPresentee) {
            AlimentsRenommesSheet()
        }
        .sheet(isPresented: $alimentsCorrigesPresentee) {
            AlimentsCorrigesSheet()
        }
    }

    // MARK: - Actions

    /// Tap sur "Ajouter un aliment" depuis la `RepasSheet` :
    /// ferme la sheet et focus la barre de recherche.
    private func tapperAjouterAliment() {
        repasSheetPresentee = false
        rechercheActive = true
    }

    /// Validation finale du repas : persiste le repas dans le hub puis reset
    /// l'état de saisie. L'horodatage du repas est l'**heure choisie dans la
    /// sheet** (préremplie à l'instant courant, réglable pour une saisie
    /// rétroactive) — c'est le fait brut horodaté attendu par le hub. La
    /// réponse glycémique (`etatAnalyse`) reste une dérivation non calculée ici.
    private func validerRepas(
        doseInjectee: Double,
        site: SiteInjection,
        heure: Date,
        doseGlobale: Double?,
        doseCorrection: Double = 0,
        ajustements: [Ajustement] = [],
        evenements: [EvenementRepas] = [],
        exclureDesAnalyses: Bool = false,
        momentChoisi: SectionRepas? = nil,
        pronostic: PronosticSaisi? = nil
    ) {
        if let repasAModifier {
            repasService.modifier(
                repasAModifier,
                entrees: alimentsRepas,
                heure: heure,
                doseInjectee: doseInjectee,
                site: site,
                doseGlobale: doseGlobale,
                doseCorrection: doseCorrection,
                ajustements: ajustements,
                evenements: evenements,
                exclureDesAnalyses: exclureDesAnalyses,
                momentChoisi: momentChoisi,
                pronostic: pronostic
            )
            analyseRatioService.recalculer(depuis: repasService.repas, contexte: modelContext)
            glucidesHebdoService.recalculer(depuis: repasService.repas)
            modificationValidee = true
            repasSheetPresentee = false
            return
        }
        repasService.enregistrerDepuisSaisie(
            entrees: alimentsRepas,
            heure: heure,
            doseInjectee: doseInjectee,
            site: site,
            doseGlobale: doseGlobale,
            doseCorrection: doseCorrection,
            ajustements: ajustements,
            evenements: evenements,
            exclureDesAnalyses: exclureDesAnalyses,
            momentChoisi: momentChoisi,
            // Repas pris depuis une fiche : rattaché à elle (première
            // fiche du repas s'il y en a plusieurs).
            idFiche: alimentsRepas.lazy.compactMap(\.idFiche).first,
            pronostic: pronostic
        )
        // Le verdict de ce repas n'est pas encore connu (CGM pas encore
        // rempli), mais un repas plus ancien a pu changer de statut entre
        // deux ouvertures — remine par précaution, coût négligeable.
        analyseRatioService.recalculer(depuis: repasService.repas, contexte: modelContext)
        // Un repas de plus (ou de moins) change la moyenne hebdomadaire de
        // glucides — même remine par précaution que la ligne au-dessus.
        glucidesHebdoService.recalculer(depuis: repasService.repas)
        // Marqué "récemment ajouté" seulement maintenant, à la persistance
        // réelle du repas — pas à la simple composition en cours.
        // La quantité est mémorisée en même temps : elle prérempli la
        // prochaine saisie du même aliment (`DetailAlimentSheet`).
        // Une prise de fiche n'est pas un aliment : rien à mémoriser.
        for entree in alimentsRepas where entree.idFiche == nil {
            AlimentsRecentsService.shared.marquerUtilise(
                entree.aliment, quantite: entree.quantiteGrammes, modeQuantite: entree.modeQuantite
            )
        }
        alimentsRepas.removeAll()
        recherche = ""
        rechercheProduits.reinitialiserAffichage()
        repasSheetPresentee = false
    }

    /// Code-barres détecté par `ScannerCodeBarresVue` : ferme la sheet caméra
    /// immédiatement (scan unique) puis lance le lookup OFF en tâche de fond.
    ///
    /// Trois issues :
    /// - Trouvé avec glucides renseignés → même flux que la recherche texte
    ///   (`alimentSelectionne`, `DetailAlimentSheet`).
    /// - Trouvé **sans** glucides renseignés → `lancerRechercheSecours` : le
    ///   même produit existe souvent sous une autre fiche (emballage
    ///   différent) mieux renseignée, plutôt qu'ouvrir un détail inexploitable.
    /// - Introuvable ou erreur réseau/API → alerte sur l'écran principal,
    ///   jamais superposée à la caméra (déjà fermée).
    private func traiterCodeScanne(_ code: String) {
        scannerCodeBarres = false
        Task {
            do {
                if let produit = try await OpenFoodFactsAPIClient.shared.produit(codeBarres: code) {
                    if produit.glucidesRenseignes {
                        triggerScanTrouve += 1
                        alimentSelectionne = .off(produit)
                    } else {
                        triggerScanAttention += 1
                        lancerRechercheSecours(nom: produit.nom, marque: produit.marque)
                    }
                } else {
                    triggerScanAttention += 1
                    erreurScan = "Ce code-barres n'est pas dans la base Open Food Facts. Essaie la recherche par nom dans l'onglet « Produits »."
                }
            } catch let e as OFFError {
                triggerScanErreur += 1
                erreurScan = e.messageUtilisateur
            } catch {
                triggerScanErreur += 1
                erreurScan = "La recherche du produit a échoué. Réessaie plus tard."
            }
        }
    }

    /// Bascule vers l'onglet Produits avec une recherche par nom (+ marque si
    /// connue, pour affiner) : un produit scanné sans glucides renseignés
    /// (donnée vitale de l'app) n'est pas exploitable tel quel, mais le même
    /// produit apparaît souvent sous une autre fiche OFF (emballage
    /// différent, contribution communautaire plus complète) qui a les
    /// nutriments.
    private func lancerRechercheSecours(nom: String, marque: String?) {
        let terme = [nom, marque].compactMap { $0 }.joined(separator: " ")
        filtre = .produits
        recherche = terme
        rechercheProduits.rechercher(terme)
        infoGlucidesManquants = "Le produit scanné n'a pas ses glucides renseignés sur Open Food Facts. Voici des résultats pour « \(terme) » — choisis la fiche la mieux renseignée."
    }

    // MARK: - Barre de recherche

    /// Barre de recherche custom + bouton scanner code-barres côte à côte.
    private var barreRecherche: some View {
        HStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 17, weight: .regular))

                TextField("Rechercher un aliment...", text: $recherche)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .submitLabel(.search)
                    .focused($rechercheActive)
                    // Recherche OFF déclenchée explicitement (bouton
                    // « rechercher » du clavier) — jamais à la frappe,
                    // l'API externe est sous quota (10 req/min).
                    .onSubmit {
                        if filtre == .produits {
                            rechercheProduits.rechercher(recherche)
                        }
                    }

                if !recherche.isEmpty {
                    Button {
                        recherche = ""
                        // Texte effacé → l'affichage OFF repart de zéro
                        // (le cache session, lui, est conservé).
                        rechercheProduits.reinitialiserAffichage()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 17))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            // `secondarySystemGroupedBackground` plutôt que `systemBackground` :
            // en mode sombre les deux valent noir sur ce fond groupé
            // (`systemGroupedBackground`), la capsule devenait invisible.
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(Capsule())

            Button {
                scannerCodeBarres = true
            } label: {
                Image(systemName: "barcode.viewfinder")
                    .font(.system(size: 20))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.accentColor)
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    /// Contenu de la sheet caméra : scanner réel si l'appareil le permet
    /// (`DataScannerViewController` indisponible sur simulateur ou device
    /// trop ancien), sinon état de repli explicite plutôt qu'un écran noir.
    @ViewBuilder
    private var scannerContenu: some View {
        if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
            ScannerCodeBarresVue(onCodeDetecte: traiterCodeScanne)
                .ignoresSafeArea()
        } else {
            ScannerIndisponibleVue(
                raison: "Le scan de code-barres nécessite un iPhone récent avec caméra. Utilise la recherche par nom dans l'onglet « Produits »."
            )
        }
    }

    /// Filtre par catégorie d'aliment (non encore branché sur les résultats).
    private var filtreSegmente: some View {
        Picker("Filtre", selection: $filtre) {
            ForEach(FiltreAliment.allCases, id: \.self) { f in
                Text(f.rawValue).tag(f)
            }
        }
        .controlSize(.large)
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: filtre)
        .padding(.horizontal)
        .padding(.bottom, 12)
        // Bascule vers « Produits » avec un texte déjà saisi → recherche OFF.
        // Le cache session du service évite tout appel réseau si le terme n'a
        // pas changé entre deux bascules (Produits → Bruts → Produits).
        .onChange(of: filtre) { _, nouveau in
            if nouveau == .produits && !recherche.isEmpty {
                rechercheProduits.rechercher(recherche)
            }
        }
    }

    /// Contenu principal : résultats de recherche, aliments récents,
    /// ou état vide selon le contexte et l'onglet.
    @ViewBuilder
    private var contenuPrincipal: some View {
        if filtre == .mesFiches {
            ListeFichesSaisie(
                recherche: recherche,
                margeBasse: alimentsRepas.isEmpty ? 0 : 100
            ) { entree in
                alimentsRepas.append(entree)
            }
        } else if recherche.isEmpty {
            vueRecents
        } else if filtre == .produits {
            vueResultatsProduits
        } else {
            vueResultatsRecherche
        }
    }

    /// Affiche les aliments récemment utilisés, ou un état vide informatif.
    ///
    /// Plus de troncature à 10 : la liste est déjà triée du plus récent au
    /// plus ancien et défilante, donc en montrer davantage ne dégrade pas la
    /// lecture des premiers — c'est le stockage
    /// (`AlimentsRecentsService.limiteRecents`) qui borne la profondeur.
    @ViewBuilder
    private var vueRecents: some View {
        let recents = AlimentsRecentsService.shared.alimentsRecents

        if recents.isEmpty {
            ContentUnavailableView(
                "Aucun aliment récent",
                systemImage: "clock",
                description: Text("Vos aliments récents apparaîtront ici")
            )
        } else if modeAffichage == .grille {
            VueGrilleAliments(aliments: Array(recents)) { aliment in
                alimentSelectionne = aliment
            } onMasquer: { alimentCiqual in
                AlimentsCachesService.shared.cacher(alimentCiqual.id)
                triggerMasquage += 1
            }
            .safeAreaPadding(.bottom, alimentsRepas.isEmpty ? 0 : 100)
        } else {
            List(Array(recents)) { aliment in
                ligneAvecMasquage(aliment) { alimentSelectionne = aliment }
            }
            .scrollDismissesKeyboard(.immediately)
            // Padding en bas pour ne pas que la bulle cache le dernier
            // aliment de la liste. 100pt = ~80pt de bulle + 20pt de marge.
            .safeAreaPadding(.bottom, alimentsRepas.isEmpty ? 0 : 100)
            // Désactive l'animation du padding pour éviter un flash de fond
            // système gris pendant la transition d'apparition de la bulle.
            .transaction(value: alimentsRepas.isEmpty) { transaction in
                transaction.animation = nil
            }
        }
    }

    /// Liste des résultats de recherche CIQUAL, filtrés en temps réel
    /// (recherche locale — pas de contrainte de quota).
    @ViewBuilder
    private var vueResultatsRecherche: some View {
        if modeAffichage == .grille {
            VueGrilleAliments(aliments: resultats.map { .ciqual($0) }) { aliment in
                alimentSelectionne = aliment
            } onMasquer: { alimentCiqual in
                AlimentsCachesService.shared.cacher(alimentCiqual.id)
                triggerMasquage += 1
                resultats.removeAll { $0.id == alimentCiqual.id }
            }
            .safeAreaPadding(.bottom, alimentsRepas.isEmpty ? 0 : 100)
            .onChange(of: recherche) { _, nouveau in
                resultats = CiqualService.shared.rechercher(nouveau)
            }
        } else {
            List(resultats) { aliment in
                ligneAvecMasquage(.ciqual(aliment)) {
                    alimentSelectionne = .ciqual(aliment)
                } onMasque: {
                    resultats.removeAll { $0.id == aliment.id }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .safeAreaPadding(.bottom, alimentsRepas.isEmpty ? 0 : 100)
            .transaction(value: alimentsRepas.isEmpty) { transaction in
                transaction.animation = nil
            }
            .onChange(of: recherche) { _, nouveau in
                resultats = CiqualService.shared.rechercher(nouveau)
            }
        }
    }

    /// Résultats de l'onglet « Produits » (Open Food Facts) : chargement,
    /// erreur, invite à lancer la recherche, ou liste de produits.
    @ViewBuilder
    private var vueResultatsProduits: some View {
        if rechercheProduits.enChargement {
            ProgressView("Recherche des produits…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let erreur = rechercheProduits.erreur {
            ContentUnavailableView(
                "Recherche impossible",
                systemImage: "wifi.exclamationmark",
                description: Text(erreur.messageUtilisateur)
            )
        } else if rechercheProduits.termeAffiche.isEmpty {
            ContentUnavailableView(
                "Rechercher un produit",
                systemImage: "magnifyingglass",
                description: Text("Appuyez sur « rechercher » sur le clavier pour interroger Open Food Facts")
            )
        } else if rechercheProduits.resultats.isEmpty {
            ContentUnavailableView.search(text: rechercheProduits.termeAffiche)
        } else if modeAffichage == .grille {
            VueGrilleAliments(aliments: rechercheProduits.resultats.map { .off($0) }) { aliment in
                alimentSelectionne = aliment
            }
            // +84pt : place pour le bouton glass prominent (control large),
            // en plus de la bulle repas en cours — sinon il cache les
            // dernières cartes.
            .safeAreaPadding(.bottom, (alimentsRepas.isEmpty ? 0 : 100) + (rechercheProduits.peutChargerPlus ? 84 : 0))
            .overlay(alignment: .bottom) {
                if rechercheProduits.peutChargerPlus {
                    Button {
                        rechercheProduits.chargerPlus()
                    } label: {
                        if rechercheProduits.chargementPagePlus {
                            ProgressView()
                        } else {
                            Text("Afficher plus de produits")
                        }
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(rechercheProduits.chargementPagePlus)
                    .padding(.bottom, 16)
                }
            }
        } else {
            List {
                ForEach(rechercheProduits.resultats) { produit in
                    LigneResultatRecherche(aliment: .off(produit))
                        .simultaneousGesture(
                            TapGesture().onEnded {
                                alimentSelectionne = .off(produit)
                            }
                        )
                }
                // Pagination : une page de plus à chaque tap (10 produits).
                if rechercheProduits.peutChargerPlus {
                    Button {
                        rechercheProduits.chargerPlus()
                    } label: {
                        HStack {
                            Spacer()
                            if rechercheProduits.chargementPagePlus {
                                ProgressView()
                            } else {
                                Text("Afficher plus de produits")
                                    .foregroundStyle(.tint)
                            }
                            Spacer()
                        }
                    }
                    .disabled(rechercheProduits.chargementPagePlus)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .safeAreaPadding(.bottom, alimentsRepas.isEmpty ? 0 : 100)
            .transaction(value: alimentsRepas.isEmpty) { transaction in
                transaction.animation = nil
            }
        }
    }

    /// Ligne de résultat avec, pour les aliments **CIQUAL uniquement**, un
    /// swipe pour masquer l'aliment des suggestions (recherche + récents).
    /// Les produits Open Food Facts n'ont pas ce geste — l'utilisateur les a
    /// déjà choisis explicitement via une recherche, pas de bruit à filtrer.
    @ViewBuilder
    private func ligneAvecMasquage(
        _ aliment: ResultatRechercheAliment,
        onTap: @escaping () -> Void,
        onMasque: (() -> Void)? = nil
    ) -> some View {
        let ligne = LigneResultatRecherche(aliment: aliment)
            .simultaneousGesture(TapGesture().onEnded(onTap))

        if case .ciqual(let a) = aliment {
            ligne.swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    AlimentsCachesService.shared.cacher(a.id)
                    triggerMasquage += 1
                    onMasque?()
                } label: {
                    Label("Masquer", systemImage: "eye.slash")
                }
            }
        } else {
            ligne
        }
    }

    /// Menu toolbar : toujours accessible (accès permanent aux aliments
    /// masqués), avec des entrées additionnelles selon le contexte.
    @ToolbarContentBuilder
    private var menuToolbar: some ToolbarContent {
        let aUnRepas = !alimentsRepas.isEmpty
        let peutEffacerRecents = recherche.isEmpty && !AlimentsRecentsService.shared.clesRecentes.isEmpty

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                modeAffichage = modeAffichage == .liste ? .grille : .liste
            } label: {
                Image(systemName: modeAffichage == .liste ? "square.grid.2x2" : "list.bullet")
            }
            .accessibilityLabel(modeAffichage == .liste ? "Afficher en grille" : "Afficher en liste")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if aUnRepas {
                    Button(role: .destructive) {
                        alimentsRepas.removeAll()
                    } label: {
                        Label("Supprimer le repas en cours", systemImage: "trash")
                    }
                }
                if peutEffacerRecents {
                    Button(role: .destructive) {
                        AlimentsRecentsService.shared.effacer()
                    } label: {
                        Label("Effacer les suggestions", systemImage: "clock.arrow.circlepath")
                    }
                }
                Button {
                    alimentsCachesPresentee = true
                } label: {
                    Label("Aliments masqués", systemImage: "eye.slash")
                }
                Button {
                    alimentsRenommesPresentee = true
                } label: {
                    Label("Aliments renommés", systemImage: "pencil")
                }
                Button {
                    alimentsCorrigesPresentee = true
                } label: {
                    Label("Glucides corrigés", systemImage: "number")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AjouterRepasVue()
    }
    .environment(RepasService.apercu())
    .environment(AnalyseRatioService())
    .environment(GlucidesHebdoService())
}
#endif
