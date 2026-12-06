//
//  ChargeurJournee.swift
//  diaviz
//

import Foundation
import SwiftData

/// Lit le hub pour un jour et assemble la `Journee` (via `CalculJournee`).
/// Rien n'est écrit. Une lecture par jour affiché : l'écran garde le jour
/// courant et ses voisins en cache, jamais 30 jours d'un coup.
enum ChargeurJournee {

    static func charger(
        jour: Date,
        contexte: ModelContext,
        maintenant: Date = Date(),
        calendrier: Calendar = .current
    ) -> Journee {
        let profil = ProfilService.shared.profil
        let debut = calendrier.startOfDay(for: jour)
        let minuit = calendrier.date(byAdding: .day, value: 1, to: debut) ?? debut.addingTimeInterval(86_400)
        let dia = profil.dureeActionInsulineHeures
        // Avant : l'IOB du matin et les séances de la veille au soir.
        let debutLecture = debut.addingTimeInterval(-max(dia, 6) * 3600)
        // Après : de quoi juger un resucrage du soir.
        let finLecture = minuit.addingTimeInterval(CalculJournee.fenetreApresSeance)

        let lectures = (try? contexte.fetch(FetchDescriptor<GlucoseReading>(
            predicate: #Predicate { $0.date >= debutLecture && $0.date < finLecture },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        let injections = (try? contexte.fetch(FetchDescriptor<Injection>(
            predicate: #Predicate { $0.heure >= debutLecture && $0.heure < finLecture },
            sortBy: [SortDescriptor(\.heure)]
        ))) ?? []
        let repas = (try? contexte.fetch(FetchDescriptor<Repas>(
            predicate: #Predicate { $0.heure >= debutLecture && $0.heure < finLecture },
            sortBy: [SortDescriptor(\.heure)]
        ))) ?? []
        let resucrages = (try? contexte.fetch(FetchDescriptor<Resucrage>(
            predicate: #Predicate { $0.date >= debutLecture && $0.date < finLecture },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        let activites = (try? contexte.fetch(FetchDescriptor<ActiviteSportive>(
            predicate: #Predicate { $0.dateDebut >= debutLecture && $0.dateDebut < finLecture },
            sortBy: [SortDescriptor(\.dateDebut)]
        ))) ?? []
        let changements = (try? contexte.fetch(FetchDescriptor<ChangementParametre>(
            predicate: #Predicate { $0.date >= debut && $0.date < minuit },
            sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        let episodes = (try? contexte.fetch(FetchDescriptor<EpisodeDeclare>(
            predicate: #Predicate { $0.debut < minuit },
            sortBy: [SortDescriptor(\.debut)]
        ))) ?? []

        let horaires = profil.horairesRepas
        var sources = CalculJournee.Sources()
        sources.lectures = lectures.map { (date: $0.date, valeur: $0.valeur) }
        sources.injections = injections.map {
            .init(id: $0.id, date: $0.heure, type: $0.type, dose: $0.dose, repasId: $0.repasAssocieId)
        }
        sources.repas = repas.map {
            .init(id: $0.id, date: $0.heure, libelle: $0.section(horaires: horaires).titre,
                  glucides: $0.totalGlucides, insulineSaisie: $0.totalInsuline)
        }
        sources.resucrages = resucrages.map {
            .init(id: $0.id, date: $0.date, glucides: $0.glucidesTotal, intention: $0.intention)
        }
        sources.seances = activites.map {
            .init(id: $0.id, debut: $0.dateDebut, fin: $0.dateFin, type: $0.type,
                  intensite: $0.intensite, dureeMinutes: $0.dureeMinutes)
        }
        sources.changements = changements.compactMap { c in
            guard let p = c.parametre else { return nil }
            return .init(id: c.id, date: c.date, parametre: p, typeSport: c.typeSport,
                         avant: c.ancienneValeur, apres: c.nouvelleValeur)
        }
        sources.episodes = episodes
            .filter { ($0.fin ?? maintenant) >= debut }
            .map { .init(id: $0.id, titre: $0.titreAffiche, categorie: $0.categorie,
                         debut: $0.debut, fin: $0.fin, finPrevue: $0.finPrevue) }
        sources.diaHeures = dia
        sources.picMinutes = profil.insulineRapide.picActionMinutes
        sources.bornes = BornesVerdict(
            hypoglycemie: profil.seuilsGlycemiques.hypoglycemie,
            hyperglycemie: profil.seuilsGlycemiques.hyperglycemie
        )
        return CalculJournee.construire(jour: debut, sources: sources, maintenant: maintenant, calendrier: calendrier)
    }
}
