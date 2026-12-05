//
//  JournalVue.swift
//  diaviz
//
//  Created by Alexandre on 19/04/2026.
//

import SwiftData
import SwiftUI

/// Onglet Journal : un **résumé du jour** façon app Santé. Chaque domaine
/// dit ce qui a été enregistré aujourd'hui (chiffre du jour, frise 24 h) et
/// mène à sa page.
///
/// Hiérarchie : les domaines du quotidien (Repas, Médications, Sport) en
/// pleine largeur, les plus rares (Resucrage, Épisodes) en demi-largeur,
/// Mes données en simple ligne.
///
/// La journée est le jour calendaire local, comme avant la refonte : le
/// « jour métabolique » qui démarre plus tard sert au score, pas au Journal.
struct JournalVue: View {

    /// Service d'import HealthKit — alimente la pastille rouge de la carte
    /// « Activités sportives » quand des séances attendent leur import.
    @Environment(HealthKitImportService.self) private var importService

    @Environment(\.dynamicTypeSize) private var tailleTexte

    /// Toutes les familles lues en `@Query` : une saisie peut s'écrire depuis
    /// plusieurs écrans (accueil, page dédiée, séance en direct), chacun avec
    /// sa propre instance de service. `@Query` observe le store directement,
    /// donc le résumé est toujours à jour, quel que soit l'écrivain. Volumes
    /// triviaux (quelques milliers de lignes sur des années).
    @Query(sort: \Repas.heure, order: .reverse) private var repas: [Repas]
    @Query(sort: \Injection.heure, order: .reverse) private var injections: [Injection]
    @Query(sort: \ActiviteSportive.dateDebut, order: .reverse) private var activites: [ActiviteSportive]
    @Query(sort: \Resucrage.date, order: .reverse) private var resucrages: [Resucrage]
    @Query(sort: \EpisodeDeclare.debut, order: .reverse) private var episodes: [EpisodeDeclare]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                EnTetePage(titre: "Journal")

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Aujourd'hui · \(Self.libelleJour(.now))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        NavigationLink(destination: ListeRepasParSection()) { carteRepas }
                            .buttonStyle(.plain)
                        NavigationLink(destination: MedicationsVue()) { carteMedications }
                            .buttonStyle(.plain)
                        NavigationLink(destination: SportVue()) { carteSport }
                            .buttonStyle(.plain)

                        // Une colonne en très grande taille de texte : deux
                        // demi-cartes n'y tiennent plus.
                        let disposition = tailleTexte >= .accessibility1
                            ? AnyLayout(VStackLayout(spacing: 12))
                            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                        disposition {
                            NavigationLink(destination: ListeResucrages()) { carteResucrage }
                                .buttonStyle(.plain)
                            NavigationLink(destination: PageEpisodes()) { carteEpisodes }
                                .buttonStyle(.plain)
                        }
                        .fixedSize(horizontal: false, vertical: true)

                        // Même page que Profil → Données : le réflexe « où
                        // sont mes données » mène aussi ici.
                        NavigationLink(destination: PageInventaireDonnees()) {
                            LigneResumeJournal(icone: "externaldrive", titre: "Mes données")
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 8)
                    }
                    .padding(.horizontal)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
            }
            .background(Color(.systemGroupedBackground))
        }
    }

    // MARK: - Cartes

    private var carteRepas: some View {
        let jour = repas.filter { $0.estEncoreDansLeHub && Self.estAujourdhui($0.heure) }
        let avant = repas.first { $0.estEncoreDansLeHub && !Self.estAujourdhui($0.heure) && $0.heure < .now }
        let glucides = jour.reduce(0) { $0 + $1.totalGlucides }
        let n = jour.count
        return CarteResumeJour(
            icone: "fork.knife",
            titre: "Repas",
            couleur: DomaineDiaviz.repas.couleur,
            valeur: n > 0 ? "\(glucides) g" : nil,
            detail: n > 0
                ? "de glucides · \(n) repas"
                : avant.map { "· \(Self.jourRelatif($0.heure)) : \($0.totalGlucides) g" } ?? "",
            entete: jour.first.map { Self.heure($0.heure) } ?? avant.map { Self.jourRelatif($0.heure, majuscule: true) },
            saisies: jour.map(\.heure)
        )
    }

    private var carteMedications: some View {
        let jour = injections.filter { $0.estEncoreDansLeHub && Self.estAujourdhui($0.heure) }
        let avant = injections.first { $0.estEncoreDansLeHub && !Self.estAujourdhui($0.heure) && $0.heure < .now }
        // Toutes insulines confondues : lente, bolus repas et corrections.
        let unites = jour.reduce(0) { $0 + $1.dose }
        let n = jour.count
        return CarteResumeJour(
            icone: "syringe",
            titre: "Médications",
            couleur: DomaineDiaviz.medications.couleur,
            valeur: n > 0 ? "\(Self.unites(unites)) U" : nil,
            detail: n > 0
                ? "\(n) injection\(n > 1 ? "s" : "")"
                : avant.map { "· \(Self.jourRelatif($0.heure)) : \(Self.unites($0.dose)) U" } ?? "",
            entete: jour.first.map { Self.heure($0.heure) } ?? avant.map { Self.jourRelatif($0.heure, majuscule: true) },
            saisies: jour.map(\.heure)
        )
    }

    private var carteSport: some View {
        let jour = activites.filter { $0.estEncoreDansLeHub && Self.estAujourdhui($0.dateDebut) }
        let avant = activites.first { $0.estEncoreDansLeHub && !Self.estAujourdhui($0.dateDebut) && $0.dateDebut < .now }
        let minutes = jour.reduce(0) { $0 + $1.dureeMinutes }
        let n = jour.count
        return CarteResumeJour(
            icone: "figure.run",
            titre: "Activités sportives",
            couleur: DomaineDiaviz.sport.couleur,
            valeur: n > 0 ? Self.duree(minutes) : nil,
            detail: n > 0
                ? "\(n) séance\(n > 1 ? "s" : "")"
                : avant.map { "· \(Self.jourRelatif($0.dateDebut)) : \($0.type.rawValue.lowercased()), \(Self.duree($0.dureeMinutes))" } ?? "",
            entete: jour.first.map { Self.heure($0.dateDebut) } ?? avant.map { Self.jourRelatif($0.dateDebut, majuscule: true) },
            saisies: jour.map(\.dateDebut),
            badgeImport: importService.aDesImportsEnAttente ? importService.nombreEnAttente : nil
        )
    }

    private var carteResucrage: some View {
        let vivants = resucrages.filter { $0.estEncoreDansLeHub && $0.date <= .now }
        let n = vivants.count { Self.estAujourdhui($0.date) }
        let detail: String
        if let dernier = vivants.first {
            detail = "Dernier : " + (Self.estAujourdhui(dernier.date) ? Self.heure(dernier.date) : Self.jourRelatif(dernier.date))
        } else {
            detail = "Aucun récemment"
        }
        return CarteResumeCompacte(
            icone: "cross.case",
            titre: "Resucrage",
            couleur: DomaineDiaviz.resucrage.couleur,
            valeur: "\(n)",
            detail: detail
        )
    }

    private var carteEpisodes: some View {
        let enCours = episodes.filter { $0.estEncoreDansLeHub && $0.estEnCours }
        guard let e = enCours.first else {
            return CarteResumeCompacte(
                icone: "calendar.badge.clock",
                titre: "Épisodes",
                couleur: DomaineDiaviz.episodes.couleur,
                valeur: "Aucun",
                detail: "Démarrer un épisode"
            )
        }
        let jour = CalculEpisodesDeclares.avancement(e.bornes, maintenant: .now).jour
        let autres = enCours.count - 1
        return CarteResumeCompacte(
            icone: "calendar.badge.clock",
            titre: "Épisodes",
            couleur: DomaineDiaviz.episodes.couleur,
            valeur: "J\(jour)",
            detail: "\(e.titreAffiche), en cours" + (autres > 0 ? " · +\(autres)" : "")
        )
    }

    // MARK: - Formats

    private static func estAujourdhui(_ date: Date) -> Bool {
        Calendar.current.isDateInToday(date)
    }

    private static let locale = Locale(identifier: "fr_FR")

    /// « samedi 5 décembre ».
    private static func libelleJour(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }

    /// « 12:40 ».
    private static func heure(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(locale))
    }

    /// « hier », « jeudi » dans la semaine écoulée, sinon « 12 nov. ».
    private static func jourRelatif(_ date: Date, majuscule: Bool = false) -> String {
        let cal = Calendar.current
        let jours = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: .now)).day ?? 0
        let texte: String
        switch jours {
        case 1: texte = "hier"
        case 2...6: texte = date.formatted(.dateTime.weekday(.wide).locale(locale))
        default: texte = date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        }
        return majuscule ? texte.prefix(1).uppercased() + texte.dropFirst() : texte
    }

    /// « 29,5 » ou « 18 » : une décimale seulement si elle existe.
    private static func unites(_ valeur: Double) -> String {
        valeur.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    /// « 42 min », « 1 h 15 ».
    private static func duree(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes) min" }
        let m = minutes % 60
        return m == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(String(format: "%02d", m))"
    }
}

#if DEBUG
#Preview {
    JournalVue()
        .environment(RepasService.apercu())
        .environment(HealthKitImportService.shared)
}
#endif
