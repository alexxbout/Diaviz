//
//  AjouterRepasVue.swift
//  diaviz
//
//  Created by Alexandre on 19/04/2026.
//

import SwiftUI
import SwiftData
import VisionKit

/// Vue principale de composition d'un repas.
///
/// Permet de rechercher des aliments et de les ajouter progressivement à un
/// repas en cours.
///
/// ## Recherche unifiée
/// Une seule barre, sans onglets :
/// - barre vide → « Mes fiches » (les plus reprises, accès à toutes, création)
///   puis les aliments récents ;
/// - à la frappe → fiches qui correspondent puis aliments bruts CIQUAL, tout
///   en local ;
/// - Open Food Facts n'est interrogé **que** sur le bouton « Rechercher dans
///   les produits » placé sous la barre (API sous quota, réseau) — jamais à la
///   frappe ni à la touche « rechercher » du clavier.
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
    /// Résultats Open Food Facts affichés à la place des résultats locaux,
    /// après un tap sur « Rechercher dans les produits ». Revient au local dès
    /// que le texte change (voir `termeProduits`).
    @State private var modeProduits = false

    /// Terme envoyé à Open Food Facts : un texte différent dans la barre
    /// ramène aux résultats locaux, sans nouvel appel.
    @State private var termeProduits = ""
    @State private var scannerCodeBarres = false

    /// État de la recherche Open Food Facts (bouton « Produits ») :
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

    /// Fiches repas actives, cherchées par la même barre que les aliments.
    /// Lues à la main (`chargerFiches`), pas par `@Query` : une `@Query` sur
    /// cet écran se relançait à chaque lecture du hub faite par la
    /// `RepasSheet` ouverte par-dessus, qui se redessinait à son tour, sans
    /// fin (app figée à « Modifier » un repas).
    @State private var fiches: [FicheRepas] = []

    /// Fiche touchée dans les résultats → page d'aliment préremplie.
    @State private var ficheChoisie: FicheRepas?
    /// Fiche ouverte par appui long / swipe.
    @State private var ficheOuverte: FicheRepas?
    @State private var creationFichePresentee = false
    /// « Toutes mes fiches », ouverte en sheet : la poussée dans la pile de
    /// navigation figeait l'app.
    @State private var toutesFichesPresentees = false
    /// Nombre de repas pris depuis chaque fiche, compté hors de `body`. Lu
    /// dans `body`, `idFiche` de chaque repas du hub était observé : la
    /// moindre lecture du hub par la `RepasSheet` redessinait cet écran, qui
    /// redessinait la sheet, sans fin (app figée à « Modifier » un repas).
    @State private var prisesFiches: [UUID: Int] = [:]

    /// Bascule liste/grille, persistée par appareil — voir `ModeAffichageRecherche`.
    @AppStorage("modeAffichageRecherche") private var modeAffichage: ModeAffichageRecherche = .liste

    var body: some View {
        // Lu ici et non dans la closure de la sheet : un `@State` lu seulement
        // dans cette closure n'est pas suivi par SwiftUI, et la sheet s'ouvrait
        // avec sa valeur périmée (`nil`, donc un repas prérempli à moitié).
        let valeursRepas = valeursModification
        VStack(spacing: 0) {
            barreRecherche
            barreProduits
            contenuPrincipal
                .sensoryFeedback(.success, trigger: triggerMasquage)
                .sensoryFeedback(.success, trigger: triggerScanTrouve)
                .sensoryFeedback(.warning, trigger: triggerScanAttention)
                .sensoryFeedback(.error, trigger: triggerScanErreur)
        }
        .background(Color(.systemGroupedBackground), ignoresSafeAreaEdges: .all)
        // Recherche locale à la frappe (CIQUAL, sans quota). Un texte qui ne
        // correspond plus au terme envoyé à Open Food Facts ramène au local.
        .onChange(of: recherche) { _, nouveau in
            resultats = CiqualService.shared.rechercher(nouveau)
            if modeProduits && nouveau != termeProduits {
                modeProduits = false
            }
        }
        .animation(.snappy(duration: 0.2), value: afficheBoutonProduits)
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
        .task(id: repasService.repas.count) {
            prisesFiches = RechercheFiches.prisesParFiche(repasService.repas.map(\.idFiche))
            chargerFiches()
        }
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
        .sheet(item: $ficheChoisie) { fiche in
            // Même page qu'un aliment, préremplie depuis la fiche (dose vide).
            DetailAlimentSheet(fiche: ContexteFicheAliment(fiche: fiche)) { entree in
                alimentsRepas.append(entree)
            }
        }
        .sheet(item: $ficheOuverte, onDismiss: chargerFiches) { fiche in
            PageFicheRepasSheet(fiche: fiche) { ficheOuverte = nil }
        }
        .sheet(isPresented: $creationFichePresentee, onDismiss: chargerFiches) {
            EditionFicheVue(fiche: nil)
        }
        .sheet(isPresented: $toutesFichesPresentees, onDismiss: chargerFiches) {
            NavigationStack {
                ListeFichesSaisie { entree in
                    alimentsRepas.append(entree)
                }
            }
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
                    erreurScan = "Ce code-barres n'est pas dans la base Open Food Facts. Tape le nom du produit puis « Rechercher dans les produits »."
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

    /// Bascule vers les résultats produits avec une recherche par nom (+ marque si
    /// connue, pour affiner) : un produit scanné sans glucides renseignés
    /// (donnée vitale de l'app) n'est pas exploitable tel quel, mais le même
    /// produit apparaît souvent sous une autre fiche OFF (emballage
    /// différent, contribution communautaire plus complète) qui a les
    /// nutriments.
    private func lancerRechercheSecours(nom: String, marque: String?) {
        let terme = [nom, marque].compactMap { $0 }.joined(separator: " ")
        // `termeProduits` avant `recherche` : le changement de texte ne doit
        // pas ramener aux résultats locaux.
        termeProduits = terme
        modeProduits = true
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
                    // Pas d'appel Open Food Facts ici : la touche du clavier
                    // ferme seulement le clavier. OFF passe par le bouton
                    // dédié sous la barre (API sous quota, 10 req/min).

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
                raison: "Le scan de code-barres nécessite un iPhone récent avec caméra. Tape le nom du produit puis « Rechercher dans les produits »."
            )
        }
    }

    /// Le texte saisi peut être envoyé à Open Food Facts
    /// (2 caractères minimum, comme `RechercheProduitsService.rechercher`).
    private var afficheBoutonProduits: Bool {
        recherche.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
    }

    /// Marge basse des listes quand la bulle du repas en cours est affichée :
    /// ~80 pt de bulle + 20 pt de marge, pour ne pas cacher la dernière ligne.
    private var margeBulle: CGFloat { alimentsRepas.isEmpty ? 0 : 100 }

    /// Sous la barre : le bouton « Rechercher dans les produits » (seul appel
    /// réseau de la saisie avec le scan). Une fois les produits affichés, rien
    /// sous la barre : vider ou modifier le texte ramène aux aliments et fiches
    /// (voir le `.onChange(of: recherche)`).
    @ViewBuilder
    private var barreProduits: some View {
        if !modeProduits && afficheBoutonProduits {
            Button(action: lancerRechercheProduits) {
                Label {
                    Text("Rechercher dans les produits")
                        .lineLimit(1)
                } icon: {
                    Image(systemName: "shippingbox")
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    /// Tap sur « Rechercher dans les produits » : seul déclencheur d'une
    /// recherche Open Food Facts par nom. Le cache session du service évite
    /// un nouvel appel si le même terme a déjà été cherché.
    private func lancerRechercheProduits() {
        let terme = recherche.trimmingCharacters(in: .whitespacesAndNewlines)
        guard terme.count >= 2 else { return }
        termeProduits = recherche
        modeProduits = true
        rechercheActive = false
        rechercheProduits.rechercher(terme)
    }

    /// Contenu principal : produits OFF (si demandés), accueil (barre vide)
    /// ou résultats locaux (fiches + aliments bruts).
    @ViewBuilder
    private var contenuPrincipal: some View {
        let prises = prisesFiches
        if modeProduits {
            vueResultatsProduits
        } else if recherche.isEmpty {
            vueAccueil(prises: prises)
        } else {
            vueResultatsLocaux(prises: prises)
        }
    }

    /// Barre vide : « Mes fiches » (les plus reprises, toutes, création) puis
    /// les aliments récents.
    ///
    /// Plus de troncature à 10 pour les récents : la liste est triée du plus
    /// récent au plus ancien et défilante — c'est le stockage
    /// (`AlimentsRecentsService.limiteRecents`) qui borne la profondeur.
    @ViewBuilder
    private func vueAccueil(prises: [UUID: Int]) -> some View {
        let recents = Array(AlimentsRecentsService.shared.alimentsRecents)
        let fichesEnTete = RechercheFiches.plusReprises(fiches, prises: prises)

        if modeAffichage == .grille {
            VueGrilleAliments(
                aliments: recents,
                onSelection: { alimentSelectionne = $0 },
                onMasquer: masquer,
                entete: AnyView(blocFiches(fichesEnTete, prises: prises, accueil: true, titreSuite: recents.isEmpty ? nil : "Récents"))
            )
            .safeAreaPadding(.bottom, margeBulle)
        } else {
            List {
                Section("Mes fiches") {
                    ForEach(fichesEnTete) { fiche in
                        ligneFiche(fiche, prises: prises)
                    }
                    lienToutesLesFiches(affichees: fichesEnTete.count)
                    boutonNouvelleFiche
                }
                if recents.isEmpty {
                    ContentUnavailableView(
                        "Aucun aliment récent",
                        systemImage: "clock",
                        description: Text("Vos aliments récents apparaîtront ici")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    Section("Récents") {
                        ForEach(recents) { aliment in
                            ligneAvecMasquage(aliment) { alimentSelectionne = aliment }
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .safeAreaPadding(.bottom, margeBulle)
            // Désactive l'animation du padding pour éviter un flash de fond
            // système gris pendant la transition d'apparition de la bulle.
            .transaction(value: alimentsRepas.isEmpty) { transaction in
                transaction.animation = nil
            }
        }
    }

    /// Texte saisi : fiches qui correspondent (souvent 0 à 2, en tête pour ne
    /// pas être noyées sous les aliments), puis aliments bruts CIQUAL filtrés
    /// en temps réel. Tout est local — aucun appel réseau.
    @ViewBuilder
    private func vueResultatsLocaux(prises: [UUID: Int]) -> some View {
        let fichesTrouvees = RechercheFiches.filtrer(fiches, terme: recherche, prises: prises)

        if fichesTrouvees.isEmpty && resultats.isEmpty {
            ContentUnavailableView {
                Label("Aucun résultat pour « \(recherche) »", systemImage: "magnifyingglass")
            } description: {
                Text("Aucun aliment brut ni fiche. Essayez « Rechercher dans les produits ».")
            }
        } else if modeAffichage == .grille {
            VueGrilleAliments(
                aliments: resultats.map { .ciqual($0) },
                onSelection: { alimentSelectionne = $0 },
                onMasquer: masquer,
                entete: fichesTrouvees.isEmpty ? nil : AnyView(
                    blocFiches(fichesTrouvees, prises: prises, accueil: false, titreSuite: resultats.isEmpty ? nil : "Aliments bruts")
                )
            )
            .safeAreaPadding(.bottom, margeBulle)
        } else {
            List {
                if fichesTrouvees.isEmpty {
                    lignesCiqual
                } else {
                    Section("Mes fiches") {
                        ForEach(fichesTrouvees) { fiche in
                            ligneFiche(fiche, prises: prises)
                        }
                    }
                    if !resultats.isEmpty {
                        Section("Aliments bruts") {
                            lignesCiqual
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .safeAreaPadding(.bottom, margeBulle)
            .transaction(value: alimentsRepas.isEmpty) { transaction in
                transaction.animation = nil
            }
        }
    }

    /// Lignes des aliments bruts CIQUAL trouvés (swipe pour masquer).
    private var lignesCiqual: some View {
        ForEach(resultats) { aliment in
            ligneAvecMasquage(.ciqual(aliment)) {
                alimentSelectionne = .ciqual(aliment)
            } onMasque: {
                resultats.removeAll { $0.id == aliment.id }
            }
        }
    }

    /// Masquage d'un aliment CIQUAL depuis la grille (appui long).
    private func masquer(_ aliment: AlimentCiqual) {
        AlimentsCachesService.shared.cacher(aliment.id)
        triggerMasquage += 1
        resultats.removeAll { $0.id == aliment.id }
    }

    // MARK: - Fiches

    /// Relit les fiches actives du hub (ouverture, retour d'une sheet qui a
    /// pu en créer, modifier ou archiver une).
    private func chargerFiches() {
        let descripteur = FetchDescriptor<FicheRepas>(
            predicate: #Predicate { !$0.archivee },
            sortBy: [SortDescriptor(\.titre)]
        )
        fiches = (try? modelContext.fetch(descripteur)) ?? []
    }

    private func ligneFiche(_ fiche: FicheRepas, prises: [UUID: Int]) -> some View {
        LigneFicheSaisie(
            fiche: fiche,
            prises: prises[fiche.id] ?? 0,
            onChoisir: { ficheChoisie = fiche },
            onOuvrir: { ficheOuverte = fiche }
        )
    }

    /// « Toutes mes fiches » quand la section n'en montre qu'une partie.
    @ViewBuilder
    private func lienToutesLesFiches(affichees: Int) -> some View {
        if fiches.count > affichees {
            Button {
                toutesFichesPresentees = true
            } label: {
                Label("Toutes mes fiches (\(fiches.count))", systemImage: "menucard")
            }
        }
    }

    private var boutonNouvelleFiche: some View {
        Button {
            creationFichePresentee = true
        } label: {
            Label("Nouvelle fiche", systemImage: "plus.circle")
        }
    }

    /// Équivalent de la section « Mes fiches » au-dessus de la grille (pas de
    /// `List` dans un `ScrollView`) : même contenu, en carte.
    private func blocFiches(_ liste: [FicheRepas], prises: [UUID: Int], accueil: Bool, titreSuite: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mes fiches")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(Array(liste.enumerated()), id: \.element.id) { index, fiche in
                    if index > 0 { Divider() }
                    ligneFiche(fiche, prises: prises)
                        .padding(.vertical, 8)
                }
                if accueil {
                    if fiches.count > liste.count {
                        if !liste.isEmpty { Divider() }
                        lienToutesLesFiches(affichees: liste.count)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                    }
                    if !liste.isEmpty || fiches.count > liste.count { Divider() }
                    boutonNouvelleFiche
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            if let titreSuite {
                Text(titreSuite)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .padding(.top, 8)
            }
        }
    }

    /// Résultats Open Food Facts (après le bouton « Rechercher dans les
    /// produits ») : chargement, erreur, ou liste de produits.
    @ViewBuilder
    private var vueResultatsProduits: some View {
        // Le service passe en chargement depuis sa tâche : tant que le terme
        // affiché n'est pas celui demandé, on montre le chargement plutôt que
        // les produits de la recherche précédente.
        let termeDemande = termeProduits.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if rechercheProduits.enChargement || rechercheProduits.termeAffiche != termeDemande {
            ProgressView("Recherche des produits…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let erreur = rechercheProduits.erreur {
            ContentUnavailableView(
                "Recherche impossible",
                systemImage: "wifi.exclamationmark",
                description: Text(erreur.messageUtilisateur)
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
                    creationFichePresentee = true
                } label: {
                    Label("Nouvelle fiche", systemImage: "plus.circle")
                }
                Divider()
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
