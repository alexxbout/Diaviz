//
//  ComparaisonHubReelTests.swift
//  DiavizTests
//
//  Comparaison, sur une **copie locale** d'un vrai hub, des calculs accélérés
//  pour le démarrage (12 décembre 2026) avec leur version d'origine :
//  courbe de chaque repas (tranche dichotomique) et raisons d'exclusion
//  (IOB limitée aux injections encore actives).
//
//  Test à la demande : ne tourne que si `HUB_COPIE` désigne le fichier
//  `default.store` d'une copie (xcodebuild : `TEST_RUNNER_HUB_COPIE=…`).
//  La copie est ouverte en lecture seule, sans iCloud.
//

import Foundation
import SwiftData
import Testing
@testable import Diaviz

@MainActor
struct ComparaisonHubReelTests {

    nonisolated private static let chemin = ProcessInfo.processInfo.environment["HUB_COPIE"]

    private func ouvrir() throws -> ModelContext {
        let schema = Schema([
            GlucoseReading.self, Injection.self, Repas.self, Aliment.self, ActiviteSportive.self,
            EtatDeclare.self, Medicament.self, PeriodePause.self, EpisodeDeclare.self, Resucrage.self,
            ProfilUtilisateur.self, ChangementParametre.self, PreferenceAlimentCiqual.self,
            AlimentRecentEnregistre.self, ContexteNormaliseEnregistre.self, RepasARevoirMasque.self,
            FicheRepas.self, PhotoFiche.self,
        ])
        let url = URL(fileURLWithPath: try #require(Self.chemin))
        let config = ModelConfiguration(schema: schema, url: url, allowsSave: false, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: [config]))
    }

    @Test("Courbe de chaque repas : tranche dichotomique = filtre d'origine", .enabled(if: chemin != nil))
    func courbesIdentiques() throws {
        let contexte = try ouvrir()
        let repas = try contexte.fetch(FetchDescriptor<Repas>(sortBy: [SortDescriptor(\.heure)]))
        var lecture = FetchDescriptor<GlucoseReading>(sortBy: [SortDescriptor(\.date, order: .forward)])
        lecture.propertiesToFetch = [\.date, \.valeur]
        let mesures = try contexte.fetch(lecture).map { (date: $0.date, valeur: $0.valeur) }
        let maintenant = Date()
        var differences = 0
        var disponibles = 0
        for r in repas {
            let ancien = AssembleurReponseRepas.analyser(
                heureRepas: r.heure, aUneInjection: r.aUneInjection, echantillons: mesures, maintenant: maintenant
            )
            let nouveau = AssembleurReponseRepas.analyser(
                heureRepas: r.heure, aUneInjection: r.aUneInjection,
                echantillons: AssembleurReponseRepas.fenetre(mesures, autourDe: r.heure), maintenant: maintenant
            )
            if case .disponible = nouveau { disponibles += 1 }
            if Self.signature(ancien) != Self.signature(nouveau) { differences += 1 }
        }
        print("COMPARAISON courbes : \(repas.count) repas, \(mesures.count) mesures, \(disponibles) courbes disponibles, \(differences) différence(s)")
        #expect(differences == 0)
    }

    /// Description d'un état sans les identifiants des points de courbe,
    /// tirés au hasard à chaque calcul (ils ne servent qu'à l'affichage).
    nonisolated static func signature(_ etat: EtatAnalyse) -> String {
        String(describing: etat).replacingOccurrences(
            of: #"[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}"#, with: "id", options: .regularExpression
        )
    }

    /// Version d'origine (avant 1849f4f) de `CalculExclusionsFenetre.raisons`.
    private func raisonsOrigine(
        repasId: UUID, heure: Date, doseCorrection: Double?, faits: FaitsFenetreRepas
    ) -> Set<RaisonExclusionFenetre> {
        let debut = heure.addingTimeInterval(AssembleurReponseRepas.debutFenetre)
        let fin = heure.addingTimeInterval(AssembleurReponseRepas.finFenetre)
        let dansFenetre = { (d: Date) in d >= debut && d <= fin }
        var raisons: Set<RaisonExclusionFenetre> = []
        if faits.repas.contains(where: { $0.id != repasId && dansFenetre($0.heure) }) { raisons.insert(.autreRepas) }
        if (doseCorrection ?? 0) > 0
            || faits.injections.contains(where: { $0.estCorrection && dansFenetre($0.heure) }) {
            raisons.insert(.correction)
        }
        let precedentes = faits.injections
            .filter { $0.estRapide && $0.heure < heure && $0.repasAssocieId != repasId }
            .map { InjectionPourIOB(heure: $0.heure, dose: $0.dose) }
        let iob = IOBCalculateur.iob(a: heure, injections: precedentes, diaHeures: faits.diaHeures, picMinutes: faits.picMinutes)
        if iob >= CalculExclusionsFenetre.seuilInsulineActive { raisons.insert(.insulineActive) }
        if faits.resucrages.contains(where: dansFenetre) { raisons.insert(.resucrage) }
        if faits.seances.contains(where: { $0.debut <= fin && $0.fin >= debut }) { raisons.insert(.sport) }
        return raisons
    }

    @Test("Raisons d'exclusion de chaque repas identiques, pour plusieurs durées d'action", .enabled(if: chemin != nil))
    func exclusionsIdentiques() throws {
        let contexte = try ouvrir()
        let repas = try contexte.fetch(FetchDescriptor<Repas>(sortBy: [SortDescriptor(\.heure)]))
        let activites = try contexte.fetch(FetchDescriptor<ActiviteSportive>())
        let profil = try contexte.fetch(FetchDescriptor<ProfilUtilisateur>()).first
        let diaProfil = profil?.dureeActionInsulineHeures ?? 4
        let pic = profil?.insulineRapide.picActionMinutes ?? 75
        for dia in Set([diaProfil, 3, 4, 5, 6, 8]).sorted() {
            let faits = AnalyseRatioService.faitsFenetre(
                repas: repas, contexte: contexte, activites: activites, diaHeures: dia, picMinutes: pic
            )
            var differences = 0, exclus = 0
            for r in repas {
                let ancien = raisonsOrigine(repasId: r.id, heure: r.heure, doseCorrection: r.doseCorrection, faits: faits)
                let nouveau = CalculExclusionsFenetre.raisons(
                    repasId: r.id, heure: r.heure, doseCorrection: r.doseCorrection, faits: faits
                )
                if !nouveau.isEmpty { exclus += 1 }
                if ancien != nouveau { differences += 1 }
            }
            print("COMPARAISON exclusions DIA \(dia) h\(dia == diaProfil ? " (profil)" : "") : \(repas.count) repas, \(faits.injections.count) injections, \(exclus) exclus, \(differences) différence(s)")
            #expect(differences == 0)
        }
    }

    @Test("Données synthétiques : IOB limitée = IOB d'origine, DIA de 3 à 8 h", arguments: [3.0, 4.0, 5.0, 6.0, 8.0])
    func exclusionsSynthetiques(dia: Double) {
        let debut = Date(timeIntervalSince1970: 1_790_000_000)
        // Bolus irréguliers sur 3 jours, dont des corrections et des doses
        // liées aux repas testés.
        let repas = (0..<30).map { i in (id: UUID(), heure: debut.addingTimeInterval(Double(i) * 7_919)) }
        var injections: [FaitsFenetreRepas.InjectionFait] = []
        for i in 0..<200 {
            let heure = debut.addingTimeInterval(Double(i) * 1_313 - 20_000)
            injections.append(.init(
                heure: heure, dose: Double(i % 7) * 0.5 + 0.5,
                estRapide: i % 5 != 0, estCorrection: i % 11 == 0,
                repasAssocieId: i % 9 == 0 ? repas[i % repas.count].id : nil
            ))
        }
        let faits = FaitsFenetreRepas(
            repas: repas.map { .init(id: $0.id, heure: $0.heure) },
            injections: injections, diaHeures: dia, picMinutes: 75
        )
        for r in repas {
            #expect(
                raisonsOrigine(repasId: r.id, heure: r.heure, doseCorrection: nil, faits: faits)
                    == CalculExclusionsFenetre.raisons(repasId: r.id, heure: r.heure, doseCorrection: nil, faits: faits)
            )
        }
    }

    @Test("Courbe d'un repas au changement d'heure : tranche = filtre d'origine")
    func changementHeure() {
        // Nuit du 25 octobre 2026 (heure d'été → hiver à Paris), puis
        // 29 mars 2026 (hiver → été). Mesures toutes les 5 min, avec un trou
        // de 40 min et un doublon.
        for bascule in [Date(timeIntervalSince1970: 1_792_890_000), Date(timeIntervalSince1970: 1_774_746_000)] {
            var mesures = (-150..<150).map { i in
                (date: bascule.addingTimeInterval(Double(i) * 300), valeur: 100 + (i * 13) % 90)
            }
            mesures.removeSubrange(160..<168)
            mesures.insert(mesures[100], at: 100)
            for decalage in stride(from: -6.0, through: 6.0, by: 0.5) {
                let heure = bascule.addingTimeInterval(decalage * 3600)
                let a = AssembleurReponseRepas.analyser(heureRepas: heure, aUneInjection: true, echantillons: mesures, maintenant: bascule.addingTimeInterval(86_400))
                let b = AssembleurReponseRepas.analyser(heureRepas: heure, aUneInjection: true,
                    echantillons: AssembleurReponseRepas.fenetre(mesures, autourDe: heure), maintenant: bascule.addingTimeInterval(86_400))
                #expect(Self.signature(a) == Self.signature(b))
            }
        }
    }
}

/// Le nom d'origine d'un aliment renommé se retrouve dès que les
/// personnalisations changent, y compris quand elles arrivent d'iCloud.
@MainActor
struct IndexNomsPersonnalisesTests {

    @Test("Renommage, synchro entrante et suppression : l'index mémorisé suit")
    func invalidation() throws {
        let service = NomsPersonnalisesService.shared
        let aliments = CiqualService.shared.aliments
        try #require(aliments.count > 2)
        // Le service est déjà branché sur le hub de l'app hôte des tests
        // (simulateur) : la synchro entrante y écrit par un autre contexte.
        let container = DiavizApp.modelContainer
        service.demarrer(contexte: container.mainContext)
        service.recharger()
        let libres = aliments.filter { service.nomPersonnalise(pour: $0.id) == nil && service.emojiPersonnalise(pour: $0.id) == nil }
        try #require(libres.count > 2)
        let a = libres[0], b = libres[1]
        #expect(service.idCiqual(pourNomOrigine: a.nom) == nil)

        // Renommage sur cet appareil.
        service.renommer(a.id, en: "Mon aliment A")
        #expect(service.idCiqual(pourNomOrigine: a.nom) == a.id)

        // Synchro entrante : la ligne arrive par un autre contexte (comme
        // l'import CloudKit), puis l'app recharge ses préférences.
        let autre = ModelContext(container)
        let ligne = PreferenceAlimentCiqual(idCiqual: b.id)
        ligne.nomPersonnalise = "Renommé ailleurs"
        autre.insert(ligne)
        try autre.save()
        service.recharger()
        #expect(service.idCiqual(pourNomOrigine: b.nom) == b.id)

        // Suppression : le nom d'origine ne résout plus rien.
        service.restaurerNom(a.id)
        #expect(service.idCiqual(pourNomOrigine: a.nom) == nil)
        let lignesB = try autre.fetch(FetchDescriptor<PreferenceAlimentCiqual>()).filter { $0.idCiqual == b.id }
        for l in lignesB { autre.delete(l) }
        try autre.save()
        service.recharger()
        #expect(service.idCiqual(pourNomOrigine: b.nom) == nil)
    }
}

