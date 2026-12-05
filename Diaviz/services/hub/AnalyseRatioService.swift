//
//  AnalyseRatioService.swift
//  diaviz
//

import CryptoKit
import Foundation
import Observation
import SwiftData

/// Service **réel** du mining du ratio observé (cœur ML de R1) — cache en
/// mémoire, recalculé sur mutation du hub plutôt qu'à chaque frappe de
/// saisie. Lit directement `RepasService.repas` (déjà chargé et annoté, pas
/// de fetch SwiftData séparé) et délègue à `CalculRatioObserve` (pur).
///
/// Pattern de démarrage aligné sur `AnalyseBasaleService` : `analyse` prêt à
/// l'affichage dès l'init (état « données insuffisantes »), recalculé via
/// `recalculer(depuis:)` après chaque mutation connue du hub.
/// Ce qu'affiche le bloc « depuis le changement de ratio » d'une section :
/// date + effectif toujours peuplés (alimentent le badge même sous le seuil
/// de comparaison), `comparaison` `nil` tant que l'effectif après changement
/// n'atteint pas `CalculDoseRatioChangement.effectifMinimalComparaison`.
nonisolated struct ApercuChangementRatio: Sendable, Equatable {
    let dateChangement: Date
    let effectifDepuis: Int
    let comparaison: ComparaisonChangementRatio?
    /// Heure du repas qui a rendu la comparaison calculable (le
    /// `effectifMinimalComparaison`-ième depuis le changement). `nil` tant
    /// qu'elle ne l'est pas. Sert de date à la carte d'accueil.
    var dateComparaisonDisponible: Date? = nil
}

/// Ventilation des repas d'un moment de la journée entre ce qui alimente
/// réellement le mining R1 et ce qui en est écarté, **avec la raison**.
///
/// La carte de saisie ne disposait que du total retenu, et disait donc
/// « aucun repas encore analysé sur ce moment » aussi bien quand rien n'avait
/// été saisi que quand quinze dîners attendaient leurs glycémies ou avaient
/// été écartés pour cause d'ajustement. Quatre situations sans rapport sous
/// une seule phrase : l'utilisateur en concluait que ses saisies étaient
/// ignorées.
///
/// Chaque repas est compté **une seule fois**, dans la première catégorie qui
/// le capture — l'ordre suit exactement celui des `guard` de `mapperEntrees`.
/// Un repas à la fois ajusté et antérieur au changement de ratio compte donc
/// comme « ajusté », jamais dans les deux.
nonisolated struct RepartitionRepasMoment: Sendable, Equatable {
    /// Repas retenus par le mining — le seul décompte qui alimente une
    /// comparaison de ratio.
    var analyses = 0
    /// Fenêtre CGM pas encore complète (T+4h, plus le délai capteur).
    var enAttente = 0
    /// CGM absent ou couverture insuffisante sur la fenêtre.
    var donneesManquantes = 0
    /// Repas sans dose d'insuline : réponse glycémique non interprétable.
    var sansInjection = 0
    /// Dose volontairement déviée du ratio (`Repas.ajustements`).
    var ajustes = 0
    /// Événement en texte libre, jamais interprété par une analyse.
    var contexteLibre = 0
    /// Un ratio post-sport était en vigueur au moment du repas : la dose a été
    /// jugée sur **ce** ratio à la saisie, la comparer au ratio du moment
    /// mesurerait un écart qui n'existe pas.
    var ratioSportEnVigueur = 0
    /// Courbe polluée par un autre fait dans la fenêtre (autre repas,
    /// insuline active, correction, resucrage, sport) — compté **une fois**
    /// ici, quelle que soit le nombre de raisons.
    var pollues = 0
    /// Décompte **par raison** : un repas pollué pour deux raisons apparaît
    /// dans les deux. La somme peut donc dépasser `pollues`.
    var parRaisonFenetre: [RaisonExclusionFenetre: Int] = [:]
    /// Repas écartés rangés par **ratio appliqué** (g/u arrondi) puis par
    /// raison — la page de détail dit, gélule par gélule, ce qui a été
    /// écarté à ce ratio. Repas sans dose ou sans glucides : absents.
    var ecartesParRatio: [Int: [String: Int]] = [:]
    /// Nombre de **repas** écartés par ratio — un repas à deux raisons
    /// compte une fois ici, deux fois dans `ecartesParRatio`.
    var repasEcartesParRatio: [Int: Int] = [:]

    /// Range un repas écarté sous son ratio appliqué, une entrée par raison.
    mutating func noterEcarte(_ repas: Repas, raisons: [String]) {
        noterEcarte(
            glucides: repas.totalGlucides,
            dose: repas.totalInsuline - (repas.doseCorrection ?? 0),
            raisons: raisons
        )
    }

    /// Variante pure (testable sans `Repas`). `dose` = dose couvrant les
    /// glucides, correction déduite. Ratio = g/u arrondi, comme les gélules.
    mutating func noterEcarte(glucides: Int, dose: Double, raisons: [String]) {
        guard dose > 0, glucides > 0, !raisons.isEmpty else { return }
        let g = Int((Double(glucides) / dose).rounded())
        repasEcartesParRatio[g, default: 0] += 1
        for raison in raisons { ecartesParRatio[g, default: [:]][raison, default: 0] += 1 }
    }
    /// Toggle « Exclure des analyses » posé à la main sur le repas.
    var exclusManuellement = 0
    /// Pris pendant un épisode déclaré (ou une pause) exclu des analyses.
    var pendantEpisode = 0
    /// Antérieurs au dernier changement de ratio de ce moment : plus
    /// comparables au ratio actuel.
    var avantChangementRatio = 0
    /// Date de ce changement de ratio, quand il y en a eu un.
    var dateChangementRatio: Date?
    /// Nom du moment au singulier (« dîner », « en-cas », « repas » en mode
    /// ratio unique) — porté ici parce que seul le service connaît la section
    /// réelle, et que le libellé du profil vaut « post-musculation » dès qu'un
    /// ratio sport prend la main.
    var libelleMoment = "repas"
    /// Pluriel du même libellé (« dîners », « en-cas » invariable).
    var libelleMomentPluriel = "repas"

    /// Total de repas rattachés à ce moment, toutes situations confondues.
    var total: Int {
        analyses + enAttente + donneesManquantes + sansInjection
            + ajustes + contexteLibre + exclusManuellement + pendantEpisode + avantChangementRatio
            + ratioSportEnVigueur + pollues
    }

    /// Repas mis de côté sur décision de l'utilisateur (ajustement, contexte
    /// libre, exclusion manuelle) — par opposition aux repas simplement pas
    /// encore analysables.
    var ecartes: Int { ajustes + contexteLibre + exclusManuellement + pendantEpisode + pollues }

    /// Classe un repas sans verdict exploitable d'après son `EtatAnalyse`
    /// (dérivation `@Transient` posée par `RepasService` sur les repas
    /// récents). Sans état — repas trop ancien pour être ré-annoté —, on
    /// retombe sur « données manquantes » : c'est ce qui est vrai côté
    /// mining, la courbe n'existe plus en mémoire.
    mutating func compterVerdictIndisponible(etat: EtatAnalyse?) {
        switch etat {
        case .enAttente:     enAttente += 1
        case .sansInjection: sansInjection += 1
        default:             donneesManquantes += 1
        }
    }
}

@Observable
@MainActor
final class AnalyseRatioService {

    private(set) var analyse: AnalyseRatioObserve = .vide

    /// Comparaison dose/verdict avant-après le dernier changement de ratio,
    /// par section — seulement les sections dont le ratio a déjà changé une
    /// fois (`nil` = jamais modifié, rien à comparer). Alimente le bloc
    /// « depuis le changement de ratio » de `PageEcartRatio`.
    private(set) var apercusChangementRatio: [SectionRepas?: ApercuChangementRatio] = [:]

    /// Ventilation des repas par moment — dit à la carte de saisie *pourquoi*
    /// un moment n'a pas (encore) de repas analysé.
    private(set) var repartitions: [SectionRepas?: RepartitionRepasMoment] = [:]

    /// Même analyse **sans** filtre de date de changement de ratio — vue
    /// « Tout » de la page de détail. Jamais lue par l'accueil : un verdict
    /// ne se confirme pas avec des repas faits sous un autre réglage.
    private(set) var analyseComplete: AnalyseRatioObserve = .vide
    private(set) var repartitionsCompletes: [SectionRepas?: RepartitionRepasMoment] = [:]

    /// Entrées du dernier calcul, gardées pour le mode avancé de la page de
    /// détail (`analyser(raisonsIgnorees:toutHistorique:)`).
    private var derniersRepas: [Repas] = []
    private var dernieresActivites: [ActiviteSportive] = []
    private var derniersFaits = FaitsFenetreRepas()

    /// **Mode avancé de la page de détail uniquement** : même calcul, avec
    /// certaines raisons de fenêtre désactivées (les repas concernés
    /// reviennent). Jamais lu par l'accueil, qui reste strict.
    func analyser(
        raisonsIgnorees: Set<RaisonExclusionFenetre>, toutHistorique: Bool
    ) -> (sections: [ObservationRatioSection], repartitions: [SectionRepas?: RepartitionRepasMoment]) {
        var ventilation: [SectionRepas?: RepartitionRepasMoment] = [:]
        let entrees = mapperEntrees(
            derniersRepas, activites: dernieresActivites, faits: derniersFaits,
            profil: ProfilService.shared.profil, repartitions: &ventilation,
            ignorerChangementRatio: toutHistorique, raisonsIgnorees: raisonsIgnorees
        )
        return (CalculRatioObserve.analyser(entrees: entrees).sections, ventilation)
    }

    /// Recalcule depuis les repas déjà chargés/annotés par `RepasService` —
    /// aucun fetch CGM ni régression ici, juste un mapping en value types et
    /// un comptage : volume trivial (quelques milliers de repas au grand
    /// maximum), pas besoin de `Task.detached`.
    /// - Parameter activites: séances sportives du hub, nécessaires pour
    ///   écarter les repas où un **ratio post-sport** faisait foi. Injectées
    ///   plutôt que fetchées ici : le service reste sans `ModelContext`, et
    ///   le mapping garde des entrées entièrement contrôlables en test.
    /// Variante appelée par les vues : récupère les séances du hub avant de
    /// déléguer. Le volume est trivial (quelques centaines de séances au
    /// grand maximum), pas de bornage nécessaire — et en borner une fenêtre
    /// risquerait de rater une séance couvrant un repas ancien.
    func recalculer(depuis repas: [Repas], contexte: ModelContext?) {
        let activites = contexte.flatMap {
            try? $0.fetch(FetchDescriptor<ActiviteSportive>())
        } ?? []
        let faits = Self.faitsFenetre(repas: repas, contexte: contexte, activites: activites)
        recalculer(depuis: repas, activites: activites, faits: faits)
    }

    /// - Parameter faits: `nil` = déduits des seuls repas (autre repas,
    ///   correction saisie avec le repas) — previews et tests sans hub.
    func recalculer(
        depuis repas: [Repas], activites: [ActiviteSportive] = [], faits: FaitsFenetreRepas? = nil
    ) {
        let profil = ProfilService.shared.profil
        let faits = faits ?? Self.faitsFenetre(repas: repas, contexte: nil, activites: activites)
        derniersRepas = repas
        dernieresActivites = activites
        derniersFaits = faits
        var ventilation: [SectionRepas?: RepartitionRepasMoment] = [:]
        let entrees = mapperEntrees(
            repas, activites: activites, faits: faits, profil: profil, repartitions: &ventilation
        )
        analyse = CalculRatioObserve.analyser(entrees: entrees)
        var ventilationComplete: [SectionRepas?: RepartitionRepasMoment] = [:]
        let entreesCompletes = mapperEntrees(
            repas, activites: activites, faits: faits, profil: profil,
            repartitions: &ventilationComplete, ignorerChangementRatio: true
        )
        analyseComplete = CalculRatioObserve.analyser(entrees: entreesCompletes)
        repartitionsCompletes = ventilationComplete
        apercusChangementRatio = construireApercusChangementRatio(repas, activites: activites, faits: faits, profil: profil)
        repartitions = ventilation
    }

    /// Explose chaque repas exploitable en une `EntreeRatioRepas` (une par
    /// repas — plus d'explosion multi-groupe depuis que les ajustements sont
    /// exclus du mining, voir garde ci-dessous).
    ///
    /// Ventile au passage **chaque repas écarté** dans `repartitions`, avec la
    /// raison : la boucle connaissait déjà ce motif à chaque `continue`, elle
    /// l'oubliait simplement. C'est ce qui permet à la carte de saisie de dire
    /// « 4 dîners en attente des glycémies » plutôt que « aucun repas analysé ».
    private func mapperEntrees(
        _ repas: [Repas], activites: [ActiviteSportive], faits: FaitsFenetreRepas,
        profil: ProfilUtilisateur, repartitions: inout [SectionRepas?: RepartitionRepasMoment],
        ignorerChangementRatio: Bool = false,
        raisonsIgnorees: Set<RaisonExclusionFenetre> = []
    ) -> [EntreeRatioRepas] {
        var entrees: [EntreeRatioRepas] = []
        let seancesSport = Self.seancesRatioSport(activites, profil: profil)
        let fenetreSport = profil.ratiosSportEffectifs.fenetreEffetHeures * 3600

        for r in repas {
            // Le groupe est déterminé avant toute exclusion : un repas écarté
            // doit quand même être compté dans le moment auquel il appartient.
            let sectionReelle = r.section(horaires: profil.horairesRepas)
            let groupe = profil.modeRatio == .unique ? nil : sectionReelle
            var repartition = repartitions[groupe] ?? Self.repartitionVierge(groupe: groupe)
            defer { repartitions[groupe] = repartition }

            // Un repas antérieur au dernier changement du ratio de cette
            // section n'est plus comparable au ratio actuel — voir
            // `dateChangement`. Testé **avant** les exclusions : sinon un
            // repas écarté d'avant le changement restait compté dans les
            // « repas écartés » de la vue filtrée, identique à la vue « Tout ».
            let changement = dateChangement(section: sectionReelle, profil: profil)
            repartition.dateChangementRatio = changement
            guard ignorerChangementRatio || r.heure >= (changement ?? .distantPast) else {
                repartition.avantChangementRatio += 1
                continue
            }

            // Règle commune R1 / C1 (`CalculEligibiliteRepas`) : exclu à la
            // main, contexte libre, ajustement, ratio sport en vigueur, courbe
            // qui ne mesure pas que ce repas. Un ratio sport en vigueur écarte
            // le repas du mining : la dose a été jugée sur ce ratio-là à la
            // saisie, la comparer au ratio du moment classerait un repas
            // correctement dosé comme un écart.
            let eligibilite = CalculEligibiliteRepas.evaluer(
                Self.repasAJuger(r), faits: faits,
                seancesRatioSport: seancesSport, fenetreEffetSport: fenetreSport,
                raisonsIgnorees: raisonsIgnorees
            )
            switch eligibilite.raisons.first {
            case .exclusManuellement?:
                repartition.exclusManuellement += 1; repartition.noterEcarte(r, raisons: ["exclu à la main"]); continue
            case .periodeExclue?:
                repartition.pendantEpisode += 1; repartition.noterEcarte(r, raisons: ["pendant un épisode"]); continue
            case .contexteLibre?:
                repartition.contexteLibre += 1; repartition.noterEcarte(r, raisons: ["contexte libre"]); continue
            case .ajuste?:
                repartition.ajustes += 1; repartition.noterEcarte(r, raisons: ["ajusté"]); continue
            case .fenetre?, nil:
                break
            }
            if case .sport = eligibilite.ratio {
                repartition.ratioSportEnVigueur += 1
                repartition.noterEcarte(r, raisons: ["ratio sport"])
                continue
            }
            guard eligibilite.estEligible else {
                repartition.pollues += 1
                for case .fenetre(let raison) in eligibilite.raisons { repartition.parRaisonFenetre[raison, default: 0] += 1 }
                repartition.noterEcarte(r, raisons: eligibilite.raisons.map(\.libelle))
                continue
            }

            guard let verdict = r.verdictPersiste, verdict != .indetermine,
                  r.totalGlucides > 0 else {
                repartition.compterVerdictIndisponible(etat: r.etatAnalyse)
                continue
            }
            let doseCouvrante = r.totalInsuline - (r.doseCorrection ?? 0)
            guard doseCouvrante > 0 else { repartition.sansInjection += 1; continue }

            guard let ratioConfigure = InsightsService.ratioConfigure(section: sectionReelle, profil: profil),
                  ratioConfigure > 0 else {
                // Aucun ratio configuré pour ce moment : rien à comparer, et
                // la carte de validation ne s'affiche pas non plus.
                continue
            }

            let doseSuggeree = Double(r.totalGlucides) / ratioConfigure

            repartition.analyses += 1
            entrees.append(EntreeRatioRepas(
                id: r.id, groupe: groupe, doseAppliquee: doseCouvrante, doseSuggeree: doseSuggeree,
                glucides: r.totalGlucides, verdict: verdict,
                raisonMauvais: r.raisonMauvaisPersistee
            ))
        }

        return entrees
    }

    /// Répartition vide déjà porteuse des libellés du moment — c'est le
    /// service qui connaît la section réelle, la vue n'a plus qu'à composer sa
    /// phrase.
    private static func repartitionVierge(groupe: SectionRepas?) -> RepartitionRepasMoment {
        var vierge = RepartitionRepasMoment()
        guard let groupe else { return vierge } // mode ratio unique : « repas »
        let singulier = groupe.titre.lowercased()
        vierge.libelleMoment = singulier
        // « en-cas » est invariable, les autres prennent un s.
        vierge.libelleMomentPluriel = singulier.hasSuffix("s") ? singulier : singulier + "s"
        return vierge
    }

    // MARK: - Comparaison avant/après changement de ratio

    /// Explose chaque repas exploitable en `EntreeDoseChangement`, groupé par
    /// section — **tout** l'historique, sans borne de date, contrairement à
    /// `mapperEntrees`. Mêmes exclusions, par la règle commune
    /// `CalculEligibiliteRepas` (ratio sport en vigueur compris), puis verdict
    /// indisponible et dose nulle.
    private func mapperEntreesDoseChangement(
        _ repas: [Repas], activites: [ActiviteSportive], faits: FaitsFenetreRepas, profil: ProfilUtilisateur
    ) -> [SectionRepas?: [EntreeDoseChangement]] {
        var parGroupe: [SectionRepas?: [EntreeDoseChangement]] = [:]
        let seancesSport = Self.seancesRatioSport(activites, profil: profil)
        let fenetreSport = profil.ratiosSportEffectifs.fenetreEffetHeures * 3600
        for r in repas {
            let eligibilite = CalculEligibiliteRepas.evaluer(
                Self.repasAJuger(r), faits: faits, seancesRatioSport: seancesSport, fenetreEffetSport: fenetreSport
            )
            guard eligibilite.estEligible, eligibilite.ratio == .moment else { continue }
            guard let verdict = r.verdictPersiste, verdict != .indetermine, r.totalGlucides > 0 else { continue }
            let doseCouvrante = r.totalInsuline - (r.doseCorrection ?? 0)
            guard doseCouvrante > 0 else { continue }

            let sectionReelle = r.section(horaires: profil.horairesRepas)
            let groupe = profil.modeRatio == .unique ? nil : sectionReelle
            parGroupe[groupe, default: []].append(
                EntreeDoseChangement(heure: r.heure, doseAppliquee: doseCouvrante, verdict: verdict)
            )
        }
        return parGroupe
    }

    /// Un `ApercuChangementRatio` par section dont le ratio a déjà changé —
    /// absente du dictionnaire pour une section jamais modifiée (rien à
    /// comparer, pas d'entrée « nulle » à filtrer côté vue).
    private func construireApercusChangementRatio(
        _ repas: [Repas], activites: [ActiviteSportive], faits: FaitsFenetreRepas, profil: ProfilUtilisateur
    ) -> [SectionRepas?: ApercuChangementRatio] {
        let entreesParGroupe = mapperEntreesDoseChangement(repas, activites: activites, faits: faits, profil: profil)
        var resultat: [SectionRepas?: ApercuChangementRatio] = [:]
        for (groupe, entrees) in entreesParGroupe {
            guard let date = dateChangementEffective(groupe: groupe, profil: profil) else { continue }
            let depuis = entrees.filter { $0.heure >= date }.sorted { $0.heure < $1.heure }
            let minimum = CalculDoseRatioChangement.effectifMinimalComparaison
            resultat[groupe] = ApercuChangementRatio(
                dateChangement: date,
                effectifDepuis: depuis.count,
                comparaison: CalculDoseRatioChangement.comparer(entrees: entrees, dateChangement: date),
                dateComparaisonDisponible: depuis.count >= minimum ? depuis[minimum - 1].heure : nil
            )
        }
        return resultat
    }

    /// Date de changement pour un groupe potentiellement `nil` (mode ratio
    /// unique) — même repli que `CarteAnalyseRatio.dateChangement(_:)`.
    private func dateChangementEffective(groupe: SectionRepas?, profil: ProfilUtilisateur) -> Date? {
        guard let groupe else { return profil.datesChangementRatioEffectives.unique }
        return dateChangement(section: groupe, profil: profil)
    }

    // MARK: - Faits de la fenêtre d'un repas

    /// Rassemble les faits du hub utiles à `CalculExclusionsFenetre`. Sans
    /// contexte, seuls les repas eux-mêmes sont connus. Partagé avec
    /// l'accueil (« Repas à revoir ») : mêmes exclusions des deux côtés.
    static func faitsFenetre(
        repas: [Repas], contexte: ModelContext?, activites: [ActiviteSportive]
    ) -> FaitsFenetreRepas {
        let profil = ProfilService.shared.profil
        return faitsFenetre(
            repas: repas, contexte: contexte, activites: activites,
            diaHeures: profil.dureeActionInsulineHeures,
            picMinutes: profil.insulineRapide.picActionMinutes
        )
    }

    /// Variante sans lecture du profil, utilisable hors du thread principal.
    nonisolated static func faitsFenetre(
        repas: [Repas], contexte: ModelContext?, activites: [ActiviteSportive],
        diaHeures: Double, picMinutes: Double
    ) -> FaitsFenetreRepas {
        let injections = contexte.flatMap { try? $0.fetch(FetchDescriptor<Injection>()) } ?? []
        let resucrages = contexte.flatMap { try? $0.fetch(FetchDescriptor<Resucrage>()) } ?? []
        return FaitsFenetreRepas(
            repas: repas.map { .init(id: $0.id, heure: $0.heure) },
            injections: injections.map {
                .init(
                    heure: $0.heure, dose: $0.dose,
                    estRapide: $0.type != .lente,
                    estCorrection: $0.type == .rapideCorrection || $0.motif == .correction,
                    repasAssocieId: $0.repasAssocieId
                )
            },
            resucrages: resucrages.map(\.date),
            seances: activites.map { .init(debut: $0.dateDebut, fin: $0.dateFin) },
            periodesExclues: contexte.map {
                PeriodesExclues.lire($0, depuis: .distantPast).map { .init(debut: $0.debut, fin: $0.fin) }
            } ?? [],
            diaHeures: diaHeures,
            picMinutes: picMinutes
        )
    }

    /// Séances dont le type a un ratio sport renseigné — sans ratio pour ce
    /// sport, la saisie garde le ratio du moment, le repas reste comparable.
    static func seancesRatioSport(_ activites: [ActiviteSportive], profil: ProfilUtilisateur) -> [SeanceRatioSport] {
        seancesRatioSport(activites, ratios: profil.ratiosSportEffectifs)
    }

    nonisolated static func seancesRatioSport(_ activites: [ActiviteSportive], ratios: RatiosSport) -> [SeanceRatioSport] {
        activites.compactMap { a in
            guard let grammes = ratios.ratio(pour: a.type), grammes > 0 else { return nil }
            return SeanceRatioSport(debut: a.dateDebut, fin: a.dateFin, type: a.type.rawValue)
        }
    }

    /// Un `Repas` vu par la règle commune d'éligibilité.
    nonisolated static func repasAJuger(_ r: Repas) -> RepasAJuger {
        RepasAJuger(
            id: r.id, heure: r.heure, doseCorrection: r.doseCorrection,
            exclureDesAnalyses: r.exclureDesAnalyses, aUnEvenement: r.aUnEvenement,
            ajuste: !r.ajustements.isEmpty
        )
    }

    /// Date du dernier changement du ratio applicable à cette section — même
    /// règle de repli que `InsightsService.ratioConfigure` (nuit retombe sur
    /// dîner, ils partagent le même ratio donc la même date). `nil` = jamais
    /// changé, tout l'historique reste éligible.
    ///
    /// Exposée (non privée) pour que l'accueil puisse **dire** qu'un compteur
    /// est reparti de zéro : sans ça le filtrage appliqué ici est invisible
    /// côté UI, et un moment qui avait 25 repas retombe à 2 sans explication.
    func dateChangement(section: SectionRepas, profil: ProfilUtilisateur) -> Date? {
        let dates = profil.datesChangementRatioEffectives
        switch profil.modeRatio {
        case .unique:
            return dates.unique
        case .parMoment:
            switch section {
            case .petitDejeuner: return dates.petitDejeuner
            case .dejeuner:      return dates.dejeuner
            case .enCas:         return dates.gouter
            case .diner, .nuit:  return dates.diner
            }
        }
    }

    // MARK: - Insight accueil

    /// Observation « écart de ratio détecté » pour la pile d'insights de
    /// l'accueil — `nil` tant qu'aucun groupe n'a d'écart significatif. Parmi
    /// les groupes concernés, celui à l'écart le plus marqué est retenu (un
    /// seul, pas une carte par groupe). Jamais une dose à utiliser : la
    /// formulation reste factuelle, mêmes dénominateurs bruts que la carte
    /// Validation ratio de la saisie.
    ///
    /// `id` **dérivé de la signature** (groupe + tranche optimale), pas
    /// aléatoire — même pattern que `AnalyseBasaleService.insightNouvelleTendance` :
    /// un écart identique retombe sur le même identifiant, donc une
    /// suppression par l'utilisateur reste valable tant que l'écart ne
    /// change pas.
    var insightEcartDetecte: Insight? {
        let candidats = analyse.sections.compactMap { section -> (SectionRepas?, EcartRatioObserve)? in
            guard let ecart = section.ecart else { return nil }
            return (section.groupe, ecart)
        }
        guard let (groupe, ecart) = candidats.max(by: {
            $0.1.tauxOptimal - $0.1.tauxConfigure < $1.1.tauxOptimal - $1.1.tauxConfigure
        }) else { return nil }

        let optimal = Int((ecart.tauxOptimal * 100).rounded())
        let configure = Int((ecart.tauxConfigure * 100).rounded())
        let libelleGroupe = CalculRatioObserve.libelleGroupe(groupe)
        let signature = "\(libelleGroupe)|\(ecart.trancheOptimale.rawValue)"

        return Insight(
            id: Self.idDeterministe(signature),
            categorie: .informatif,
            titre: libelleGroupe,
            message: "Vos repas à \(ecart.trancheOptimale.libelle) ont \(optimal) % de bons résultats, "
                + "contre \(configure) % à votre ratio actuel.",
            microVisuel: .grandNombre(valeur: "\(optimal) %"),
            lienAnalyse: nil,
            destination: .ecartRatio
        )
    }

    /// UUID stable dérivé d'une chaîne (SHA-256 tronqué à 16 octets) — même
    /// pattern que `AnalyseBasaleService.idDeterministe`, pas de
    /// `String.hashValue` qui varie d'un lancement à l'autre.
    private static func idDeterministe(_ chaine: String) -> UUID {
        let empreinte = SHA256.hash(data: Data(chaine.utf8))
        let octets = Array(empreinte.prefix(16))
        return UUID(uuid: (
            octets[0], octets[1], octets[2], octets[3],
            octets[4], octets[5], octets[6], octets[7],
            octets[8], octets[9], octets[10], octets[11],
            octets[12], octets[13], octets[14], octets[15]
        ))
    }
}
