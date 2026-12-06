//
//  FichesRepasService.swift
//  diaviz
//

import Foundation
import SwiftData
import UIKit

/// Écritures des fiches repas et lecture de leurs prises. Toujours `save()` :
/// `LecteurHub` et `MarqueurFraicheur` ne voient que ce qui est enregistré.
///
/// Les fiches elles-mêmes se lisent par `@Query` dans les vues.
@MainActor
enum FichesRepasService {

    // MARK: - Écritures

    static func creer(_ fiche: FicheRepas, contexte: ModelContext) {
        contexte.insert(fiche)
        try? contexte.save()
    }

    /// Enregistre une modification faite sur place.
    static func enregistrer(contexte: ModelContext) {
        try? contexte.save()
    }

    static func archiver(_ fiche: FicheRepas, archivee: Bool, contexte: ModelContext) {
        fiche.archivee = archivee
        try? contexte.save()
    }

    /// Supprime la fiche et ses photos. Ses prises restent des repas
    /// ordinaires : leur `idFiche` est effacé, elles retrouvent le
    /// regroupement par composition de « Repas à revoir ».
    static func supprimer(_ fiche: FicheRepas, contexte: ModelContext) {
        let id = fiche.id
        let descripteur = FetchDescriptor<Repas>(predicate: #Predicate { $0.idFiche == id })
        for repas in (try? contexte.fetch(descripteur)) ?? [] {
            repas.idFiche = nil
        }
        contexte.delete(fiche)
        try? contexte.save()
    }

    /// Rattache des repas existants à une fiche (repas passés de même
    /// composition, proposés à la création depuis un repas).
    static func rattacher(_ repas: [Repas], a fiche: FicheRepas, contexte: ModelContext) {
        for r in repas { r.idFiche = fiche.id }
        try? contexte.save()
    }

    // MARK: - Photos

    /// Plus grand côté d'une photo stockée.
    nonisolated static let dimensionMaxPhoto: CGFloat = 1600

    static func ajouterPhoto(_ donnees: Data, a fiche: FicheRepas, deLEnseigne: Bool = false, contexte: ModelContext) {
        guard let jpeg = reduire(donnees) else { return }
        let ordre = (fiche.photos.map(\.ordre).max() ?? -1) + 1
        let photo = PhotoFiche(donnees: jpeg, ordre: ordre, deLEnseigne: deLEnseigne)
        contexte.insert(photo)
        photo.fiche = fiche
        try? contexte.save()
    }

    /// Suppression objet par objet — la seule que CloudKit exporte.
    static func supprimerPhoto(_ photo: PhotoFiche, contexte: ModelContext) {
        contexte.delete(photo)
        try? contexte.save()
    }

    /// JPEG compressé, 1600 px au plus grand côté. `nil` si les données ne
    /// sont pas une image lisible.
    nonisolated static func reduire(_ donnees: Data, maxDimension: CGFloat = dimensionMaxPhoto) -> Data? {
        guard let image = UIImage(data: donnees) else { return nil }
        let cote = max(image.size.width, image.size.height)
        let echelle = cote > maxDimension ? maxDimension / cote : 1
        let taille = CGSize(width: image.size.width * echelle, height: image.size.height * echelle)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let reduite = UIGraphicsImageRenderer(size: taille, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: taille))
        }
        return reduite.jpegData(compressionQuality: 0.75)
    }

    // MARK: - Lecture des prises

    /// Repas rattachés à une fiche, du plus récent au plus ancien.
    static func repas(de ficheId: UUID, parmi tous: [Repas]) -> [Repas] {
        tous.filter { $0.idFiche == ficheId }.sorted { $0.heure > $1.heure }
    }

    /// Repas passés de même composition qu'un repas donné, pas encore
    /// rattachés à une fiche — proposés au rattachement.
    static func repasSemblables(a reference: Repas, parmi tous: [Repas]) -> [Repas] {
        let signature = CalculRepasARevoir.signature(reference)
        return tous
            .filter { $0.id != reference.id && $0.idFiche == nil && CalculRepasARevoir.signature($0) == signature }
            .sorted { $0.heure > $1.heure }
    }

    /// Prises d'une fiche avec leurs courbes, **calculées à la demande** hors
    /// du thread principal, sans la borne des 45 jours de `RepasService` :
    /// les mesures CGM sont persistées, seule la courbe dérivée ne l'est pas.
    static func chargerPrises(ficheId: UUID, contexte: ModelContext) async -> [PriseFiche] {
        let profil = ProfilService.shared.profil
        let seuils = profil.seuilsGlycemiques
        let diaHeures = profil.dureeActionInsulineHeures
        let picMinutes = profil.insulineRapide.picActionMinutes
        return await LecteurHub.lire(container: contexte.container) { contexte in
            lirePrises(
                ficheId: ficheId, contexte: contexte, seuils: seuils,
                diaHeures: diaHeures, picMinutes: picMinutes, maintenant: Date()
            )
        }
    }

    nonisolated private static func lirePrises(
        ficheId: UUID, contexte: ModelContext, seuils: SeuilsGlycemiques,
        diaHeures: Double, picMinutes: Double, maintenant: Date
    ) -> [PriseFiche] {
        let descripteur = FetchDescriptor<Repas>(predicate: #Predicate { $0.idFiche == ficheId })
        let prises = (try? contexte.fetch(descripteur)) ?? []
        guard !prises.isEmpty else { return [] }

        // Faits autour des repas : mêmes exclusions que « Repas à revoir ».
        let tousRepas = (try? contexte.fetch(FetchDescriptor<Repas>())) ?? []
        let activites = (try? contexte.fetch(FetchDescriptor<ActiviteSportive>())) ?? []
        let faits = AnalyseRatioService.faitsFenetre(
            repas: tousRepas, contexte: contexte, activites: activites,
            diaHeures: diaHeures, picMinutes: picMinutes
        )

        return prises.map { repas in
            let debut = repas.heure.addingTimeInterval(AssembleurReponseRepas.debutFenetre)
            let fin = repas.heure.addingTimeInterval(AssembleurReponseRepas.finFenetre)
            var lecture = FetchDescriptor<GlucoseReading>(
                predicate: #Predicate { $0.date >= debut && $0.date <= fin },
                sortBy: [SortDescriptor(\.date)]
            )
            lecture.propertiesToFetch = [\.date, \.valeur]
            let echantillons = ((try? contexte.fetch(lecture)) ?? []).map { (date: $0.date, valeur: $0.valeur) }
            let points = echantillons.map {
                PointCgm(secondesDepuisRepas: $0.date.timeIntervalSince(repas.heure), valeur: Double($0.valeur))
            }
            let etat = AssembleurReponseRepas.analyser(
                heureRepas: repas.heure,
                // La courbe est montrée même sans bolus saisi : seul le
                // verdict perd son sens, et la prise reste lisible.
                aUneInjection: true,
                echantillons: echantillons,
                maintenant: maintenant,
                seuils: seuils
            )
            var verdict: VerdictGlycemique?
            if case .disponible(let reponse) = etat, repas.aUneInjection { verdict = reponse.verdict }
            let dansPeriodeExclue = faits.periodesExclues.contains {
                repas.heure >= $0.debut && repas.heure <= ($0.fin ?? .distantFuture)
            }
            return PriseFiche(
                id: repas.id,
                heure: repas.heure,
                glucides: repas.totalGlucides,
                dose: repas.totalInjecte,
                points: points,
                verdict: verdict,
                raisonsExclusion: CalculExclusionsFenetre.raisons(
                    repasId: repas.id, heure: repas.heure,
                    doseCorrection: repas.doseCorrection, faits: faits
                ),
                exclueManuellement: repas.exclureDesAnalyses || dansPeriodeExclue
            )
        }
    }
}
