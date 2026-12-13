//
//  AccueilVue.swift
//  diaviz
//
//  Created by Alexandre on 19/04/2026.
//

import SwiftUI
import SwiftData

/// Page d'accueil — carte score du jour (en temps réel, convention
/// 06h-06h) et grille d'aperçu instantané sur l'état courant.
///
/// Header App Store style (titre + avatar sur la même ligne) géré par
/// le composant partagé `EnTetePage`, présent à l'identique sur
/// les quatre onglets racines.
///
/// Push de `DetailScoreVue` au tap sur la carte score, via
/// `navigationDestination(item:)`.
struct AccueilVue: View {

    /// Binding piloté par la racine (`AppTabVues`). Local par défaut quand
    /// la vue est instanciée sans binding (previews).
    @Binding var jourDetailScore: Date?

    /// Service **réel** des métriques d'accueil (hypos du jour, dernière
    /// injection, dernier repas) calculées depuis le hub. La carte IOB est
    /// alimentée à part par `iobService`.
    @State private var metriquesService = MetriquesAccueilService()

    /// Service IOB **réel** — calcule l'insuline active depuis le hub (injections
    /// rapides + DIA du profil). Alimente la carte « Insuline active » ; les 3
    /// autres cartes restent sur le mock pour l'instant.
    @State private var iobService = IOBService()

    /// Service réel du score du jour et de son historique. Lit le hub
    /// `GlucoseReading` (injecté via `modelContext` au boot) et calcule le GRI
    /// à la volée. Expose `scoreDuJour` / `heuresDataDuJour` (live) +
    /// `historiqueSept`. API identique à l'ancien mock.
    @State private var scoreService = ScoreService()

    /// Service réel des resucrages — alimente `CarteResucrageRecent`,
    /// affichée sur l'accueil uniquement dans la fenêtre réglée au profil
    /// (`fenetreAffichageResucrageAccueilHeures`). Instance propre à cette
    /// vue, comme les autres services d'accueil ci-dessus — pas de partage
    /// via environnement.
    @State private var resucragesService = ResucragesService()

    /// Redirection vers la page Resucrage au tap sur `CarteResucrageRecent`.
    @State private var afficherResucrages = false

    /// Contexte du hub — injecté dans les services (IOB, Score) au boot.
    @Environment(\.modelContext) private var modelContext

    /// Assembleur B1 réel — instance partagée (injectée par `AppTabVues`),
    /// utilisée ici pour ajouter l'observation « nouvelle tendance basale »
    /// en tête de la pile d'insights quand le verdict vient de changer.
    @Environment(AnalyseBasaleService.self) private var analyseBasaleService

    /// Mining R1 réel — alimente l'observation « écart de ratio détecté »
    /// dans la pile d'insights (voir `insightsAffiches`).
    @Environment(AnalyseRatioService.self) private var analyseRatioService

    /// Analyses du coucher — nécessaires pour ouvrir la page « Analyse du
    /// coucher » depuis la carte de tendance nocturne (mêmes instances que
    /// l'onglet Analyses).
    @Environment(AnalyseEndormissementService.self) private var endormissementService
    @Environment(AnalyseCorrectionsService.self) private var correctionsService

    /// Pilote l'ouverture de la page « Analyse du coucher » au tap sur la
    /// carte de tendance nocturne.
    @State private var afficherDetailBasale = false

    /// Activités Apple Santé en attente d'import — carte « Activité à importer ».
    @Environment(HealthKitImportService.self) private var importService

    /// Épisodes de charge (C1) — carte « Nouvel épisode de charge ». Instance
    /// partagée avec l'onglet Analyses.
    @Environment(CorrelationChargeTIRService.self) private var correlationChargeService

    /// Séances du hub — courbe d'une séance et import. Instance propre à cette
    /// vue, comme les autres services d'accueil.
    @State private var activitesService = ActivitesSportService()

    /// Cartes « réponse de la séance » : leur courbe vient d'une lecture du
    /// hub, calculée au chargement de la page et non à chaque rendu.
    @State private var insightsSeances: [Insight] = []

    /// Destinations des cartes d'événement.
    @State private var repasOuvert: Repas?
    @State private var activiteOuverte: ActiviteSportive?
    @State private var afficherImportSport = false
    @State private var afficherChargeEtGlycemie = false

    /// Tendance hebdomadaire de glucides — alimente `CarteGlucidesSemaine`.
    @Environment(GlucidesHebdoService.self) private var glucidesHebdoService

    /// Service hub des repas — source réelle de « Repas à revoir » et
    /// « Repas avec contexte » (courbes CGM encore en mémoire pour les repas
    /// récents).
    @Environment(RepasService.self) private var repasService

    /// Identifiants des insights supprimés par l'utilisateur (swipe gauche /
    /// appui long + confirmation). Persisté en UserDefaults : un insight au
    /// même contenu (même `id`, dérivé du contenu de l'observation, jamais
    /// aléatoire) reste masqué tant que rien n'a changé.
    @State private var idsInsightsSupprimes: Set<UUID> = InsightsAccueilPersistance.chargerSupprimes()

    /// Insight en attente de confirmation de suppression (alert). `nil` =
    /// aucune confirmation en cours.
    @State private var insightASupprimer: Insight?

    /// Pilote l'ouverture de la sheet de détail « Écart de ratio » — deux
    /// points d'entrée (carte insight R1 et `CarteAnalyseRatio`), même sheet.
    @State private var afficherDetailEcartRatio = false

    /// Pile affichée : uniquement des observations **réelles**, moins celles
    /// déjà supprimées par l'utilisateur, sans plafond. Ordre :
    /// 1. l'alerte temps sous 70 mg/dL, toujours en premier ;
    /// 2. les événements (réponse d'un repas ou d'une séance, activité à
    ///    importer, épisode de charge, repas à revoir, données de ratio), du
    ///    plus récent au plus ancien — chacun a une durée de vie
    ///    (`CalculInsightsEvenements`) ;
    /// 3. les cartes d'état (tendance nocturne, écart de ratio).
    ///
    /// Les insights mockés (`InsightsAccueilServiceMock`) ne sont
    /// volontairement plus branchés ici — voir de vraies fausses données sur
    /// un écran de suivi de santé était trompeur.
    private var insightsAffiches: [Insight] {
        let etats = [
            analyseBasaleService.insightNouvelleTendance,
            analyseRatioService.insightEcartDetecte,
        ].compactMap { $0 }
        return CalculInsightsEvenements.ordonner(
            alerte: scoreService.insightTempsSousSeuil,
            evenements: insightsEvenements(maintenant: instantCourant),
            etats: etats
        ).filter { !idsInsightsSupprimes.contains($0.id) }
    }

    /// Événements du moment. Chaque carte n'existe que dans sa durée de vie.
    private func insightsEvenements(maintenant: Date) -> [Insight] {
        let seuils = ProfilService.shared.profil.seuilsGlycemiques
        var cartes: [Insight] = []

        if ProfilService.shared.profil.preferencesAvancees.cartesCourbesInsightsActives ?? true {
            for repas in repasService.repas where maintenant.timeIntervalSince(repas.heure) < 36 * 3600 {
                guard case .disponible(let reponse)? = repas.etatAnalyse,
                      let carte = CalculInsightsEvenements.reponseRepas(
                          id: repas.id, heure: repas.heure, reponse: reponse, seuils: seuils, maintenant: maintenant
                      ) else { continue }
                cartes.append(carte)
            }
            cartes += insightsSeances
        }

        let candidats = importService.workoutsEnAttente.map {
            CalculInsightsEvenements.CandidatImport(
                id: $0.id, libelleType: $0.typeSport.rawValue, icone: $0.typeSport.icone,
                debut: $0.dateDebut, fin: $0.dateDebut.addingTimeInterval(Double($0.dureeMinutes) * 60)
            )
        }
        cartes += [CalculInsightsEvenements.activitesAImporter(candidats)].compactMap { $0 }

        cartes += [CalculInsightsEvenements.nouveauxRepasARevoir(
            repasARevoir.map { .init(idRepasSource: $0.idRepasSource, heure: $0.heureDerniereOccurrence) },
            maintenant: maintenant
        )].compactMap { $0 }

        cartes += CalculInsightsEvenements.donneesRatio(
            analyseRatioService.apercusChangementRatio, maintenant: maintenant
        )
        cartes += [CalculInsightsEvenements.transitionCharge(correlationChargeService.suivi?.transitions)].compactMap { $0 }
        return cartes
    }

    /// Recalcule les cartes de séance (une lecture du hub par séance récente).
    private func rafraichirInsightsSeances() {
        let maintenant = Date()
        let seuils = ProfilService.shared.profil.seuilsGlycemiques
        insightsSeances = activitesRecentes
            .filter(\.estEncoreDansLeHub)
            .filter { maintenant.timeIntervalSince($0.dateFin) < 36 * 3600 }
            .compactMap { activite in
                guard let reponse = activitesService.reponse(pour: activite) else { return nil }
                return CalculInsightsEvenements.reponseSeance(
                    id: activite.id, libelleType: activite.type.rawValue,
                    debut: activite.dateDebut, fin: activite.dateFin, dureeMinutes: activite.dureeMinutes,
                    reponse: reponse, seuils: seuils, maintenant: maintenant
                )
            }
    }

    /// Ouvre la destination d'une carte de la pile.
    private func ouvrir(_ destination: DestinationInsight?) {
        switch destination {
        case .basale:            afficherDetailBasale = true
        case .ecartRatio:        afficherDetailEcartRatio = true
        case .detailRepas(let id): repasOuvert = repasService.repas.first { $0.id == id }
        case .detailSeance(let id): activiteOuverte = activitesRecentes.first { $0.estEncoreDansLeHub && $0.id == id }
        case .importSport:       afficherImportSport = true
        case .repasARevoir:      afficherTousRepasARevoir = true
        case .chargeEtGlycemie:  afficherChargeEtGlycemie = true
        case nil:                break
        }
    }

    /// Injections et activités du hub — servent uniquement à superposer les
    /// faits (bolus, correction, lente, sport) sur les courbes des cartes
    /// « Repas à revoir ». Relues seulement quand le hub a changé.
    @State private var injectionsRecentes: [Injection] = []
    @State private var activitesRecentes: [ActiviteSportive] = []
    /// Repas dont la courbe ne mesure pas que lui — exclus des récurrences
    /// « Repas à revoir », comme de l'analyse des ratios.
    /// Faits chargés avec les courbes ; la liste des repas y est remplacée
    /// à chaque calcul par celle, à jour, de `repasService`.
    @State private var faitsFenetre = FaitsFenetreRepas()

    private var idsRepasPollues: Set<UUID> {
        let tousRepas = repasService.repas
        var faits = faitsFenetre
        faits.repas = tousRepas.map { .init(id: $0.id, heure: $0.heure) }
        return Set(tousRepas.filter {
            !CalculExclusionsFenetre.raisons(
                repasId: $0.id, heure: $0.heure, doseCorrection: $0.doseCorrection, faits: faits
            ).isEmpty
        }.map(\.id))
    }

    /// Faits d'activité (séances + marche soutenue) — contexte partagé de
    /// charge active, lu tel quel : l'accueil n'interprète pas.
    private var chargeActive: ChargeActiveService { ChargeActiveService.shared }

    /// Repas signalés « à revoir » : les groupes **récurrents** dont la
    /// dernière occurrence est sortie de cible (`CalculRepasARevoir`) et les
    /// repas **isolés** (contexte libre et/ou ajustement, verdict mauvais,
    /// `CalculRepasIsoles`), fusionnés en une seule liste triée par
    /// sévérité — une seule section les affiche désormais.
    ///
    /// Les deux calculateurs restent distincts (recherche de récurrence vs
    /// fait isolé, seuils de fiabilité différents) : seule la présentation
    /// fusionne.
    private func calculerRepasARevoir() -> [RepasARevoir] {
        let horaires = ProfilService.shared.profil.horairesRepas
        let occurrencesMinimales = ProfilService.shared.profil.preferencesAvancees.occurrencesMinimalesRepasARevoir
            ?? CalculRepasARevoir.occurrencesMinimalesParDefaut
        let idsMasques = RepasARevoirMasquesService.shared.idsMasques
        let seuils = ProfilService.shared.profil.seuilsGlycemiques
        // Supprimer un repas supprime son bolus : ce calcul peut repartir
        // avant la prochaine relecture de ces deux listes.
        let injections = injectionsRecentes.filter(\.estEncoreDansLeHub)
        let activites = activitesRecentes.filter(\.estEncoreDansLeHub)
        let recurrents = CalculRepasARevoir.analyser(
            repas: repasService.repas,
            injections: injections,
            activites: activites,
            horairesRepas: horaires,
            seuils: seuils,
            occurrencesMinimales: occurrencesMinimales,
            idsMasques: idsMasques,
            idsPollues: idsRepasPollues
        )
        let isoles = CalculRepasIsoles.analyser(
            repas: repasService.repas,
            injections: injections,
            activites: activites,
            horairesRepas: horaires,
            seuils: seuils,
            idsMasques: idsMasques
        )
        return (recurrents + isoles)
            .sorted(by: CalculRepasARevoir.plusSevereEnPremier)
    }

    /// Résultat de `calculerRepasARevoir`, conservé hors du `body` : le calcul
    /// parcourt tous les repas pour chacun d'eux, et le `body` lit cette
    /// liste plusieurs fois à chaque rendu.
    @State private var repasARevoir: [RepasARevoir] = []

    /// Avance à chaque relecture des faits superposés aux courbes.
    @State private var revisionFaitsCourbes = 0

    /// Tout ce dont dépend « Repas à revoir ». La liste n'est recalculée que
    /// si l'une de ces valeurs change.
    private struct CleRepasARevoir: Equatable {
        let revisionCourbes: Int
        let revisionFaits: Int
        let idsMasques: Set<UUID>
        let horaires: HorairesRepas
        let seuils: SeuilsGlycemiques
        let occurrencesMinimales: Int
    }

    private var cleRepasARevoir: CleRepasARevoir {
        let profil = ProfilService.shared.profil
        return CleRepasARevoir(
            revisionCourbes: repasService.revisionCourbes,
            revisionFaits: revisionFaitsCourbes,
            idsMasques: RepasARevoirMasquesService.shared.idsMasques,
            horaires: profil.horairesRepas,
            seuils: profil.seuilsGlycemiques,
            occurrencesMinimales: profil.preferencesAvancees.occurrencesMinimalesRepasARevoir
                ?? CalculRepasARevoir.occurrencesMinimalesParDefaut
        )
    }

    /// Données sur lesquelles la page a été chargée pour la dernière fois.
    @State private var fraicheurDonnees: MarqueurFraicheur?
    @State private var servicesDemarres = false

    /// Lecture du score en cours (hors du thread principal) : aucune autre
    /// n'est lancée tant qu'elle n'a pas fini.
    @State private var lectureScoreEnCours = false

    /// Relit le hub si quelque chose a changé depuis le dernier passage (un
    /// repas ou une injection ajoutés depuis un autre onglet, de nouvelles
    /// glycémies Apple Santé…), ou si le dernier passage date de plus de
    /// 15 min. Sinon la page garde ce qu'elle affiche déjà.
    private func rafraichirDonneesSiNecessaire() {
        guard !lectureScoreEnCours else { return }
        let marqueur = FraicheurHub.shared.marqueur()
        guard fraicheurDonnees?.resteValable(par: marqueur) != true else { return }
        fraicheurDonnees = marqueur
        contexteLente = construireContexteLente()
        chargerFaitsPourCourbes()
        resucragesService.demarrer(contexte: modelContext)
        lectureScoreEnCours = true
        Task {
            await scoreService.demarrerEnFond(contexte: modelContext)
            lectureScoreEnCours = false
            chargement.signalerScore()
        }
    }

    // MARK: - Rafraîchissement automatique

    /// Instant de référence de la page, avancé à chaque minute pendant que
    /// l'accueil est à l'écran : fenêtres de rappel (lente, resucrage) et
    /// durée de vie des cartes de tendance se réévaluent sans changer d'écran.
    @State private var instantCourant = Date()

    /// Accueil à l'écran (onglet actif, rien de poussé par-dessus).
    @State private var ecranVisible = false

    @Environment(\.scenePhase) private var scenePhase

    /// Révision du hub au dernier rechargement des métriques et des analyses
    /// de repas : rien n'est relu tant qu'elle n'a pas bougé.
    @State private var revisionMetriques: Int?
    @State private var revisionAnalysesRepas: Int?

    /// Rythme du rafraîchissement automatique.
    private static let periodeRafraichissement: Duration = .seconds(60)

    /// Vrai quand la page est visible et l'app au premier plan : seul cas où
    /// le rafraîchissement automatique tourne.
    private var rafraichissementActif: Bool {
        ecranVisible && scenePhase == .active
    }

    /// Un passage du rafraîchissement automatique.
    ///
    /// - Chaque minute : instant de référence et insuline active (lecture
    ///   des seules injections de la durée d'action, légère).
    /// - Seulement si le hub a changé : métriques du jour (hypos, dernière
    ///   injection, dernier repas), puis score, rappel lente, resucrage et
    ///   courbes via `rafraichirDonneesSiNecessaire` (qui relit aussi au plus
    ///   tard toutes les 15 min).
    private func rafraichirAutomatiquement() {
        instantCourant = Date()
        iobService.rafraichir()
        let revision = FraicheurHub.shared.revision
        if revisionMetriques != revision {
            revisionMetriques = revision
            metriquesService.recharger()
        }
        rafraichirDonneesSiNecessaire()
    }

    /// Au retour à l'écran ou au premier plan, si le hub a changé (nouvelles
    /// glycémies synchronisées en arrière-plan) : recalcule les réponses
    /// glycémiques des repas, le ratio et les glucides — d'où les tendances
    /// et « Repas à revoir ». Plus lourd : jamais à chaque minute.
    private func rafraichirAnalysesRepasSiNecessaire() {
        let revision = FraicheurHub.shared.revision
        guard revisionAnalysesRepas != revision else { return }
        // Premier passage : le démarrage de l'app (`AppTabVues`) fait déjà
        // ce calcul.
        guard revisionAnalysesRepas != nil else {
            revisionAnalysesRepas = revision
            return
        }
        repasService.rafraichirAnalyses()
        analyseRatioService.recalculer(depuis: repasService.repas, contexte: modelContext)
        glucidesHebdoService.recalculer(depuis: repasService.repas)
        // Le recalcul enregistre lui-même des verdicts : la révision
        // retenue est celle d'après, pour ne pas le relancer pour rien.
        revisionAnalysesRepas = FraicheurHub.shared.revision
    }

    /// Progression affichée sous le placeholder « Glucides » — jours avec
    /// repas cette semaine vers `joursMinimumParSemaine`. `nil` tant qu'aucun
    /// repas n'a été enregistré cette semaine.
    private var progressionGlucides: CartePlaceholderAccueil.Progression? {
        let jours = glucidesHebdoService.joursAvecRepasCetteSemaine
        let requis = CalculGlucidesHebdo.joursMinimumParSemaine
        guard jours > 0, jours < requis else { return nil }
        return .init(
            actuel: jours, requis: requis,
            libelle: "\(jours) jour\(jours > 1 ? "s" : "") avec repas cette semaine sur \(requis)"
        )
    }

    /// Charge les faits du hub utilisés en superposition des courbes. Fenêtre
    /// alignée sur celle des cartes (`CalculRepasARevoir.fenetreJours`) : rien
    /// à remonter au-delà, les courbes CGM n'existent plus en mémoire.
    private func chargerFaitsPourCourbes() {
        let borne = Date().addingTimeInterval(-Double(CalculRepasARevoir.fenetreJours) * 86_400)
        let descripteurInjections = FetchDescriptor<Injection>(
            predicate: #Predicate { $0.heure >= borne },
            sortBy: [SortDescriptor(\.heure)]
        )
        let descripteurActivites = FetchDescriptor<ActiviteSportive>(
            predicate: #Predicate { $0.dateDebut >= borne },
            sortBy: [SortDescriptor(\.dateDebut)]
        )
        injectionsRecentes = (try? modelContext.fetch(descripteurInjections)) ?? []
        activitesRecentes = (try? modelContext.fetch(descripteurActivites)) ?? []
        faitsFenetre = AnalyseRatioService.faitsFenetre(
            repas: [], contexte: modelContext, activites: activitesRecentes
        )
        Task { await ChargeActiveService.shared.actualiserSeances(contexte: modelContext) }
        rafraichirInsightsSeances()
        revisionFaitsCourbes += 1
    }

    /// Contexte de la carte « Insuline lente » — **réel**, construit depuis la
    /// dernière injection lente du hub + le profil (`construireContexteLente()`).
    /// `nil` tant que pas chargé → carte masquée.
    @State private var contexteLente: ContexteLente?

    /// Pilote le push de `PageTousRepasARevoir` (bouton « Tout voir » de
    /// `SectionRepasARevoir`).
    @State private var afficherTousRepasARevoir = false

    /// Pilote l'ouverture de la sheet d'enregistrement de la lente.
    @State private var sheetLenteOuverte: Bool = false

    /// Pilote le push de `PageGlucides` — porte la synthèse plutôt qu'un
    /// simple booléen (même pattern que `jourDetailScore`), pour ne jamais
    /// pousser la page avec des données obsolètes ou absentes.
    @State private var syntheseGlucidesPourPage: SyntheseGlucidesHebdo?

    /// Pilote le push de `PageChargeActivite` — la page relit le contexte
    /// partagé de charge active au moment du push.
    @State private var afficherPageCharge = false

    /// Pilote la sheet Profil ouverte depuis le placeholder « aucun ratio
    /// configuré ». `EnTetePage` porte déjà sa propre sheet pour l'avatar :
    /// les deux points d'entrée sont indépendants, aucun état partagé (le
    /// composant d'en-tête est réutilisé tel quel sur les 4 onglets).
    @State private var afficherProfil = false

    /// `false` jusqu'au premier remplissage des données. Tant qu'il est faux,
    /// l'`.animation` de la carte lente est neutralisée : le passage initial
    /// `nil`→valeur d'`etatLente` (données async au boot) n'anime rien — évite le
    /// « morphing » des cartes au lancement.
    @State private var animationsLente: Bool = false

    /// Respecte « Réduire les animations » système — l'`.animation`
    /// d'apparition/disparition de la carte lente la désactive alors.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Première lecture locale prête — pilote la bascule squelette → page.
    @Environment(ChargementAccueil.self) private var chargement

    /// Ce qui fait apparaître ou disparaître une carte après la bascule :
    /// tendances de la pile (en tête) et « Repas à revoir ».
    private struct CleInsertions: Equatable {
        let idsInsights: [UUID]
        let repasARevoirPresents: Bool
    }

    private var cleInsertions: CleInsertions {
        CleInsertions(
            idsInsights: insightsAffiches.map(\.id),
            repasARevoirPresents: !repasARevoir.isEmpty
        )
    }

    init(jourDetailScore: Binding<Date?> = .constant(nil)) {
        self._jourDetailScore = jourDetailScore
    }

    /// Accès convenance au snapshot courant.
    private var metriques: MetriquesAccueil {
        metriquesService.metriques
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
            // En-tête standard, comme les autres onglets.
            EnTetePage(titre: "Accueil")
            ScrollView {
                VStack(spacing: 0) {
                    // Carte du score : le mesh du score dans une grande carte
                    // en tête. Déjà là (bleu ou couleur mémorisée) pendant le
                    // chargement ; sa propre arrivée animée au premier
                    // chargement de la session.
                    HaloAccueil(
                        contenu: contenuHalo,
                        pret: chargement.pret,
                        onTap: { jourDetailScore = aujourdhui }
                    ) {
                        // Cartes « Maintenant », sur le fond de page (opaques).
                        if chargement.pret {
                            cartesMaintenant
                                .transition(.opacity)
                        }
                    }

                    // Une seule bascule squelette → contenu réel, en fondu
                    // court, quand la première lecture locale est prête
                    // (`ChargementAccueil`) — au lieu de cartes qui se
                    // remplissent en plusieurs vagues au lancement.
                    ZStack(alignment: .top) {
                        if chargement.pret {
                            contenuSousHalo
                                .transition(.opacity)
                        } else {
                            SqueletteAccueil()
                                .padding(.horizontal)
                                .padding(.top, 8)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: chargement.pret)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(Color(.systemGroupedBackground))
            .onChange(of: cleRepasARevoir, initial: true) {
                repasARevoir = calculerRepasARevoir()
            }
            .task {
                // Transitions de charge pour la pile d'insights : calculés une
                // seule fois ici, l'onglet Analyses les rafraîchit ensuite.
                // Après l'ouverture du halo : ce calcul occupait le fil
                // principal ~300 ms et la figeait.
                await chargement.attendreFinOuverture()
                await ChargeActiveService.shared.recalculerSiNecessaire(contexte: modelContext)
                if correlationChargeService.suivi == nil {
                    await correlationChargeService.recalculer(contexte: modelContext)
                }
            }
            .navigationDestination(item: $repasOuvert) { repas in
                DetailRepasVue(
                    repas: repas,
                    titreSection: repas.section(horaires: ProfilService.shared.profil.horairesRepas).titre,
                    onSupprimer: { repasService.supprimer(repas) }
                )
            }
            .navigationDestination(item: $activiteOuverte) { activite in
                DetailActiviteVue(
                    activite: activite,
                    reponse: activitesService.reponse(pour: activite),
                    onEnregistrer: { activitesService.enregistrer($0) },
                    onSupprimer: { activitesService.supprimer(activite) },
                    evenements: activitesService.evenements(pour: activite)
                )
            }
            .navigationDestination(isPresented: $afficherChargeEtGlycemie) {
                PageCorrelationChargeGlycemie(
                    synthese: correlationChargeService.synthese ?? .vide,
                    chargeActive: chargeActive.synthese,
                    suivi: correlationChargeService.suivi
                )
            }
            .sheet(isPresented: $afficherImportSport) {
                SheetImportAppleHealth(
                    service: importService,
                    onImporter: { activitesService.enregistrer($0, notifier: false) }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .navigationDestination(item: $jourDetailScore) { jour in
                DetailScoreVue(jourInitial: jour)
            }
            .navigationDestination(isPresented: $afficherTousRepasARevoir) {
                PageTousRepasARevoir(repas: repasARevoir)
            }
            .navigationDestination(item: $syntheseGlucidesPourPage) { synthese in
                PageGlucides(synthese: synthese)
            }
            .navigationDestination(isPresented: $afficherPageCharge) {
                let contexte = chargeActive.contexte ?? .vide
                PageChargeActivite(jours: contexte.jours, marcheIncluse: contexte.marcheIncluse)
            }
            .navigationDestination(isPresented: $afficherResucrages) {
                ListeResucrages()
            }
            .sheet(isPresented: $afficherProfil) {
                // Même présentation que la sheet de l'avatar
                // (`EnTetePage`) — l'utilisateur doit retrouver le même
                // écran quel que soit le point d'entrée.
                NavigationStack {
                    ProfilVue()
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .alert(
                "Supprimer cette tendance ?",
                isPresented: Binding(
                    get: { insightASupprimer != nil },
                    set: { if !$0 { insightASupprimer = nil } }
                )
            ) {
                Button("Supprimer", role: .destructive) { confirmerSuppressionInsight() }
                Button("Annuler", role: .cancel) { insightASupprimer = nil }
            } message: {
                Text("« \(insightASupprimer?.titre ?? "") » disparaîtra de l'accueil.")
            }
            .navigationDestination(isPresented: $afficherDetailBasale) {
                DetailAnalyseBasaleVue(
                    analyse: analyseBasaleService.analyse,
                    endormissement: endormissementService.analyse,
                    corrections: correctionsService.analyse,
                    // Même effet que depuis l'onglet Analyses : le verdict
                    // ouvert est marqué vu (pastille de l'onglet).
                    onApparition: { analyseBasaleService.marquerVerdictCommeVu(pour: $0) }
                )
            }
            .navigationDestination(isPresented: $afficherDetailEcartRatio) {
                // Tout groupe ayant au moins un repas exploitable — c'est le
                // seuil par tranche (`effectifMinimalBucket`) qui décide seul
                // de ce qui est comparable, la page montre le reste tel quel.
                PageEcartRatio(
                    sections: analyseRatioService.analyse.sections.filter { !$0.entrees.isEmpty },
                    apercusChangementRatio: analyseRatioService.apercusChangementRatio,
                    repartitions: analyseRatioService.repartitions,
                    sectionsCompletes: analyseRatioService.analyseComplete.sections.filter { !$0.entrees.isEmpty },
                    repartitionsCompletes: analyseRatioService.repartitionsCompletes,
                    analyserAvance: { analyseRatioService.analyser(raisonsIgnorees: $0, toutHistorique: $1) },
                    ratiosSport: correlationChargeService.suivi?.ratiosSport ?? [],
                    fenetreSportHeures: ProfilService.shared.profil.ratiosSportEffectifs.fenetreEffetHeures
                )
            }
            .sheet(isPresented: $sheetLenteOuverte) {
                // Sheet d'enregistrement de la lente, préremplie : dose =
                // dernière dose enregistrée (`doseHabituelle` du contexte,
                // si > 0), type = insuline lente du profil. `heure = now`.
                // Le binding bascule `priseAujourdhui` côté `onValider` → la
                // carte disparaît avec animation.
                SheetInsulineLente(
                    historique: historiqueRotationLente(),
                    doseParDefaut: contexteLente.flatMap { $0.doseHabituelle > 0 ? $0.doseHabituelle : nil },
                    nomMedicamentParDefaut: ProfilService.shared.profil.insulineLente.rawValue,
                    onValider: { injection in
                        // Enregistre la lente dans le hub (saisie manuelle), puis
                        // rafraîchit le rappel, les métriques et l'IOB.
                        modelContext.insert(injection)
                        try? modelContext.save()
                        contexteLente = construireContexteLente()
                        metriquesService.recharger()
                        iobService.rafraichir()
                    }
                )
            }
            .task {
                // Un `.task` repart à chaque retour sur l'onglet : les services
                // ne se branchent qu'une fois, `onAppear` gère la fraîcheur.
                guard !servicesDemarres else { return }
                servicesDemarres = true
                iobService.demarrer(contexte: modelContext)
                metriquesService.demarrer(contexte: modelContext)
                activitesService.demarrer(contexte: modelContext)
                rafraichirInsightsSeances()
            }
            // Rafraîchissement automatique : tourne tant que l'accueil est à
            // l'écran et l'app au premier plan, s'arrête sinon. Chaque
            // reprise (retour sur l'onglet, retour au premier plan) commence
            // par un passage immédiat.
            .task(id: rafraichissementActif) {
                guard rafraichissementActif else { return }
                rafraichirAnalysesRepasSiNecessaire()
                rafraichirAutomatiquement()
                while !Task.isCancelled {
                    try? await Task.sleep(for: Self.periodeRafraichissement)
                    guard !Task.isCancelled else { return }
                    rafraichirAutomatiquement()
                }
            }
            .onDisappear { ecranVisible = false }
            .onAppear {
                ecranVisible = true
                iobService.rafraichir()
                metriquesService.recharger()
                revisionMetriques = FraicheurHub.shared.revision
                rafraichirDonneesSiNecessaire()
                // Active l'animation de la carte lente au tick SUIVANT : le
                // changement nil→valeur d'`etatLente` de ce cycle (boot) reste
                // donc non animé ; seuls les changements ultérieurs (prise de
                // lente, fenêtre de rappel qui s'ouvre) le sont.
                if !animationsLente {
                    Task { @MainActor in animationsLente = true }
                }
            }
        }
    }

    /// État courant du rappel lente — `nil` quand la carte doit être
    /// masquée (trop tôt, ou lente déjà prise aujourd'hui).
    private var etatLente: EtatRappelLente? {
        contexteLente.flatMap { EtatRappelLente.calculer(now: instantCourant, contexte: $0) }
    }

    /// Construit le contexte du rappel de lente depuis le hub (dernière injection
    /// lente) et le profil.
    ///
    /// **Ancrage adaptatif** : l'heure habituelle n'est plus une heure de mur
    /// fixe (22h chaque jour) mais `dernière prise + intervalle minimum du
    /// profil` — si la dernière dose a été prise à 23h10, la prochaine est
    /// attendue à 23h10 + intervalle le lendemain, pas à une heure figée. Ça
    /// suit naturellement les horaires réels de l'utilisateur au lieu de
    /// désynchroniser le rappel dès qu'une dose est prise en avance ou en
    /// retard. Tant qu'aucune lente n'a jamais été enregistrée, on retombe
    /// sur 22h comme amorce — pas de dose dont dériver l'ancrage.
    /// Injections récentes pour la rotation des sites de lente. 120 jours
    /// couvrent largement un tour complet des cases (une vingtaine de jours).
    private func historiqueRotationLente() -> [Injection] {
        let debut = Date().addingTimeInterval(-120 * 86_400)
        let descripteur = FetchDescriptor<Injection>(
            predicate: #Predicate { $0.heure >= debut }
        )
        return (try? modelContext.fetch(descripteur)) ?? []
    }

    private func construireContexteLente() -> ContexteLente {
        // Dernière injection lente du hub.
        let descripteur = FetchDescriptor<Injection>(
            sortBy: [SortDescriptor(\.heure, order: .reverse)]
        )
        let derniereLente = (try? modelContext.fetch(descripteur))?.first { $0.type == .lente }

        let profil = ProfilService.shared.profil
        let heureCible = derniereLente
            .map { $0.heure.addingTimeInterval(profil.intervalleMinimumLenteEffectif * 3600) }
            ?? HeureDuJour(heure: 22, minute: 0).date()

        return ContexteLente(
            heureHabituelle: heureCible,
            nomInsuline: derniereLente?.nomMedicament ?? profil.insulineLente.rawValue,
            doseHabituelle: derniereLente?.dose ?? 0,
            dernierePrise: derniereLente?.heure ?? .distantPast,
            dernierSite: derniereLente?.libelleSite ?? "—",
            priseAujourdhui: false
        )
    }

    /// Confirme la suppression de `insightASupprimer` — l'ajoute à l'ensemble
    /// persisté et referme l'alert.
    private func confirmerSuppressionInsight() {
        guard let insight = insightASupprimer else { return }
        idsInsightsSupprimes.insert(insight.id)
        InsightsAccueilPersistance.sauvegarder(idsInsightsSupprimes)
        insightASupprimer = nil
    }

    /// Jour ouvert par le tap sur la carte du score : toujours le jour
    /// métabolique en cours (retour du 13 décembre 2026 : le détail s'ouvrait
    /// sur la veille et le jour provisoire était inaccessible).
    private var aujourdhui: Date {
        // La carte montre toujours le jour en cours (« En cours »,
        // « Provisoire » ou le score) : le détail s'ouvre donc sur lui.
        scoreService.jourCourant
    }

    // MARK: - Halo

    /// Contenu du halo. Le score n'est affiché que pour un jour en cours
    /// **représentatif** (même seuil de 6 h de CGM que le reste de l'app,
    /// `ScoreService.jourCourantSignificatif`) : en dessous, halo bleu, « — »,
    /// « En cours » et le score d'hier en rappel. Jamais de score partiel
    /// trompeur le matin.
    private var contenuHalo: ContenuHalo {
        let etat = scoreService.etatJourCourant
        let significatif = etat == .fiable
        let provisoire = etat == .provisoire
        // Dès 3 h : chiffre provisoire, carte bleue ; dès 6 h : couleur.
        let score: Int? = etat == .enCours ? nil : scoreService.scoreDuJour
        let semaine = scoreService.historiqueSept(jusquA: scoreService.jourCourant).map(\.score)
        var historique = semaine
        // Barre du jour : vide tant que le score n'est pas représentatif.
        if !significatif, !historique.isEmpty { historique[historique.count - 1] = nil }
        let hier = semaine.count >= 2 ? semaine[semaine.count - 2] : nil
        // Heures de CGM réellement reçues aujourd'hui (et non heures écoulées
        // depuis 6 h) : avec le différé de ~3 h, la différence est réelle.
        let heuresDonnees = scoreService.heuresDonneesJourCourant
        let heures = Int(heuresDonnees.rounded(.down))
        let libelleHeures = "\(ContenuHalo.duree(heuresDonnees)) de données"
        let sousTexte = significatif
            ? libelleHeures
            : ([libelleHeures] + [hier.map { "hier \($0)" }].compactMap { $0 }).joined(separator: " · ")
        let libelle = provisoire ? "Provisoire" : (score.map(ContenuCarteScore.libelleQualitatif) ?? "En cours")
        let minutes = Int((heuresDonnees * 60).rounded(.down)) % 60
        let dureeParlee = "\(heures) heure\(heures > 1 ? "s" : "")\(minutes > 0 ? " \(minutes)" : "") de données"
        let accessibilite = score.map {
            provisoire
                ? "Score provisoire : \($0) sur 100, \(dureeParlee)"
                : "Score du jour : \($0) sur 100, \(dureeParlee), journée \(libelle.lowercased())"
        } ?? "Score du jour indisponible, \(dureeParlee)\(hier.map { ", hier \($0) sur 100" } ?? "")"
        return ContenuHalo(
            score: score,
            // Carte héros : couleur du score du jour seulement. Jour « En
            // cours » (le matin, moins de 6 h de données) : bleu, pas la
            // couleur d'hier (retour du 13 décembre 2026).
            scoreCouleur: CouleurHalo.scoreCouleur(scoreDuJour: significatif ? score : nil),
            libelle: libelle,
            sousTexte: sousTexte,
            historique: historique,
            pourcentageJour: scoreService.heuresDataDuJour / 24,
            tempsDansCible: score != nil ? scoreService.partielDuJour.faits.tir : nil,
            hypos: metriques.hyposAujourdhui,
            insulineActive: iobService.iobCourant,
            libelleAccessibilite: accessibilite
        )
    }

    // MARK: - Sous le halo

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Grille du Résumé : deux colonnes, une seule en très grande taille de
    /// texte.
    private var colonnesResume: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 12), GridItem(.flexible())]
    }

    private var contenuSousHalo: some View {
        VStack(spacing: 28) {
            // « À regarder » — mêmes tendances que l'ancienne pile, en
            // carrousel. Masqué quand il n'y a rien.
            CarrouselInsights(
                insights: insightsAffiches,
                onDemandeSuppression: { insightASupprimer = $0 },
                // Chaque carte porte sa destination ; l'alerte temps sous 70
                // n'en a pas.
                onTap: { ouvrir($0.destination) }
            )
            .transition(.move(edge: .top).combined(with: .opacity))

            resume
                .padding(.horizontal)

            VStack(alignment: .leading, spacing: 8) {
                Text("Aperçu du jour")
                    .font(.title2.bold())
                    .foregroundStyle(.primary)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)

                GrilleMetriquesAccueil(
                    metriques: metriques,
                    iobValeur: iobService.iobCourant,
                    iobPoints: iobService.courbe
                )
            }
            .padding(.horizontal)
        }
        // Insertion animée des éléments qui arrivent après coup (tendances,
        // repas à revoir) : la page glisse au lieu de sauter. Sans effet au
        // premier rendu, la valeur n'ayant pas changé.
        .animation(
            reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85),
            value: cleInsertions
        )
    }

    /// Ce qui demande une action maintenant, en lignes compactes juste sous
    /// la carte du score (opaques hors du halo, `surfaceMaintenant`) : rappel
    /// de lente, dernier resucrage, épisodes en cours. Rien n'est affiché
    /// sans objet.
    private var cartesMaintenant: some View {
        VStack(spacing: 10) {
            // Rappel de lente — visible uniquement dans la fenêtre de rappel
            // (≥ heure habituelle − 1 h) sans prise enregistrée
            // (`EtatRappelLente.calculer`). Entre et sort depuis le haut,
            // sans animation si « Réduire les animations ».
            if let etatLente, let contexteLente {
                CarteLenteRappel(
                    etat: etatLente,
                    contexte: contexteLente,
                    onTapAjouter: { sheetLenteOuverte = true },
                    compacte: true
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Dernier resucrage — visible dans la fenêtre réglée au profil
            // après la prise ; toujours visible sur la page Resucrage.
            if CarteResucrageRecent.estDansLaFenetre(
                dernier: resucragesService.dernierResucrage,
                fenetreHeures: ProfilService.shared.profil.preferencesAvancees.fenetreAffichageResucrageAccueilHeures
                    ?? CarteResucrageRecent.fenetreAccueilParDefautHeures,
                now: instantCourant
            ) {
                CarteResucrageRecent(
                    dernier: resucragesService.dernierResucrage,
                    now: instantCourant,
                    onTap: { afficherResucrages = true },
                    compacte: true
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            SectionEpisodesEnCours(afficherTitre: false)
        }
        // Anime UNIQUEMENT l'entrée / sortie de la carte lente, et jamais au
        // premier rendu (`animationsLente`) : sinon le passage nil → valeur
        // d'`etatLente` au boot animait le re-layout de toute la page.
        .animation(
            animationsLente && !reduceMotion
                ? .spring(response: 0.4, dampingFraction: 0.8) : nil,
            value: etatLente
        )
    }

    /// « Résumé » : tuiles carrées sur deux colonnes, mêmes destinations que
    /// les anciennes cartes pleine largeur.
    private var resume: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Résumé")
                .font(.title2.bold())
                .foregroundStyle(.primary)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: colonnesResume, spacing: 12) {
                TuileActivite(
                    jours: chargeActive.contexte.flatMap { $0.jours.isEmpty ? nil : $0.jours },
                    onTap: { afficherPageCharge = true }
                )
                TuileGlucides(
                    synthese: glucidesHebdoService.synthese,
                    progression: progressionGlucides,
                    onTap: { syntheseGlucidesPourPage = $0 }
                )
                if !repasARevoir.isEmpty {
                    TuileRepasARevoir(
                        repas: repasARevoir,
                        onTap: { afficherTousRepasARevoir = true }
                    )
                    .transition(.opacity)
                }
                TuileRatios(
                    onTap: { afficherDetailEcartRatio = true },
                    onOuvrirProfil: { afficherProfil = true }
                )
            }
        }
    }
}


#if DEBUG
#Preview("Avec profil complet") {
    AccueilVue()
        .environment(ProfilService.mockComplet())
        .environment(AnalyseBasaleService())
        .environment(RepasService.apercu())
        .environment(AnalyseRatioService())
        .environment(HealthKitImportService.mockVide())
        .environment(CorrelationChargeTIRService())
        .environment(GlucidesHebdoService.apercu())
        .environment(ChargementAccueil(pret: true))
        .modelContainer(ScoreService.conteneurApercu())
}

#if DEBUG
#Preview("Profil neuf") {
    AccueilVue()
        .environment(ProfilService.mockVide())
        .environment(AnalyseBasaleService())
        .environment(RepasService.apercu())
        .environment(AnalyseRatioService())
        .environment(HealthKitImportService.mockVide())
        .environment(CorrelationChargeTIRService())
        .environment(GlucidesHebdoService.apercu())
        .environment(ChargementAccueil(pret: true))
        .modelContainer(ScoreService.conteneurApercu())
}

/// Compte neuf, hub vide : toutes les sections tiennent leur place en
/// placeholder plutôt que de laisser une page quasi blanche.
#Preview("Aucune donnée (placeholders)") {
    AccueilVue()
        .environment(ProfilService.mockVide())
        .environment(AnalyseBasaleService())
        .environment(RepasService())
        .environment(AnalyseRatioService())
        .environment(HealthKitImportService.mockVide())
        .environment(CorrelationChargeTIRService())
        .environment(GlucidesHebdoService.apercu(synthese: nil, joursAvecRepasCetteSemaine: 0))
        .environment(ChargementAccueil(pret: true))
        .modelContainer(ScoreService.conteneurApercu())
}

/// Quelques jours de saisie : les placeholders affichent leur progression
/// chiffrée vers les seuils déjà appliqués par les calculateurs.
#Preview("Collecte en cours (progression)") {
    AccueilVue()
        .environment(ProfilService.mockComplet())
        .environment(AnalyseBasaleService())
        .environment(RepasService())
        .environment(AnalyseRatioService())
        .environment(HealthKitImportService.mockVide())
        .environment(CorrelationChargeTIRService())
        .environment(GlucidesHebdoService.apercu(synthese: nil, joursAvecRepasCetteSemaine: 2))
        .environment(ChargementAccueil(pret: true))
        .modelContainer(ScoreService.conteneurApercu())
}

/// Première lecture locale en cours : la page en squelettes.
#Preview("Chargement") {
    AccueilVue()
        .environment(ProfilService.mockComplet())
        .environment(AnalyseBasaleService())
        .environment(RepasService.apercu())
        .environment(AnalyseRatioService())
        .environment(HealthKitImportService.mockVide())
        .environment(CorrelationChargeTIRService())
        .environment(GlucidesHebdoService.apercu())
        .environment(ChargementAccueil())
        .modelContainer(ScoreService.conteneurApercu())
}
#endif
#endif
