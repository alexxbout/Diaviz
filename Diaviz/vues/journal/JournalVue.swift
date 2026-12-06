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
/// pleine largeur, les plus rares (Resucrage, Épisodes) en demi-largeur.
/// Mes données n'y figure plus : la page vit dans Profil → Données.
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

                // Libellé du jour fixe, hors du défilement : il passait à
                // moitié sous le grand titre en défilant.
                Text("Aujourd'hui · \(Self.libelleJour(.now))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {

                        NavigationLink(destination: PageJournee()) {
                            CarteJourneeJournal(cle: repas.count &+ injections.count &* 31 &+ resucrages.count &* 961
                                                &+ activites.count &* 29_791)
                        }
                        .buttonStyle(.plain)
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
                    }
                    .padding(.horizontal)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
                // La barre d'onglets réduite en bouton flottant (iOS 26)
                // recouvrait la dernière carte : marge pour la faire remonter.
                .contentMargins(.bottom, 56, for: .scrollContent)
            }
            .background(Color(.systemGroupedBackground))
        }
    }

    // MARK: - Cartes

    private var carteRepas: some View {
        let vivants = repas.filter { $0.estEncoreDansLeHub && $0.heure <= .now }
        let jour = vivants.filter { Self.estAujourdhui($0.heure) }
        let resume: ResumeDomaine
        if let dernier = jour.first {
            let n = jour.count
            resume = .init(valeur: "\(jour.reduce(0) { $0 + $1.totalGlucides }) g", etat: .aujourdhui,
                           detail: "Glucides · \(n) repas", heure: Self.heure(dernier.heure),
                           saisies: jour.map(\.heure))
        } else if let dernier = vivants.first {
            // Les repas de ce jour-là, pour « · 2 repas ».
            let memeJour = vivants.filter { Calendar.current.isDate($0.heure, inSameDayAs: dernier.heure) }
            resume = .init(valeur: "\(memeJour.reduce(0) { $0 + $1.totalGlucides }) g", etat: .passe,
                           detail: "\(Self.quand(dernier.heure)) · \(memeJour.count) repas")
        } else {
            resume = .vide
        }
        return CarteResumeJour(icone: "fork.knife", titre: "Repas", couleur: DomaineDiaviz.repas.couleur, resume: resume)
    }

    private var carteMedications: some View {
        let vivants = injections.filter { $0.estEncoreDansLeHub && $0.heure <= .now }
        let jour = vivants.filter { Self.estAujourdhui($0.heure) }
        let resume: ResumeDomaine
        if let dernier = jour.first {
            let n = jour.count
            // Toutes insulines confondues : lente, bolus repas et corrections.
            resume = .init(valeur: "\(Self.unites(jour.reduce(0) { $0 + $1.dose })) U", etat: .aujourdhui,
                           detail: "\(n) injection\(n > 1 ? "s" : "")", heure: Self.heure(dernier.heure),
                           saisies: jour.map(\.heure))
        } else if let dernier = vivants.first {
            resume = .init(valeur: "\(Self.unites(dernier.dose)) U", etat: .passe, detail: Self.quand(dernier.heure))
        } else {
            resume = .vide
        }
        return CarteResumeJour(icone: "syringe", titre: "Médications", couleur: DomaineDiaviz.medications.couleur, resume: resume)
    }

    private var carteSport: some View {
        let vivants = activites.filter { $0.estEncoreDansLeHub && $0.dateDebut <= .now }
        let jour = vivants.filter { Self.estAujourdhui($0.dateDebut) }
        let resume: ResumeDomaine
        if let dernier = jour.first {
            let n = jour.count
            resume = .init(valeur: Self.duree(jour.reduce(0) { $0 + $1.dureeMinutes }), etat: .aujourdhui,
                           detail: "\(n) séance\(n > 1 ? "s" : "")", heure: Self.heure(dernier.dateDebut),
                           saisies: jour.map(\.dateDebut))
        } else if let dernier = vivants.first {
            resume = .init(valeur: Self.duree(dernier.dureeMinutes), etat: .passe,
                           detail: "\(Self.jourRelatif(dernier.dateDebut, majuscule: true)) · \(dernier.type.rawValue.lowercased())")
        } else {
            resume = .vide
        }
        return CarteResumeJour(
            icone: "figure.run",
            titre: "Activités sportives",
            couleur: DomaineDiaviz.sport.couleur,
            resume: resume,
            badgeImport: importService.aDesImportsEnAttente ? importService.nombreEnAttente : nil
        )
    }

    private var carteResucrage: some View {
        let vivants = resucrages.filter { $0.estEncoreDansLeHub && $0.date <= .now }
        let n = vivants.count { Self.estAujourdhui($0.date) }
        let resume: ResumeDomaine
        if let dernier = vivants.first, Self.estAujourdhui(dernier.date) {
            resume = .init(valeur: "\(n)", etat: .aujourdhui, detail: "à \(Self.heure(dernier.date))")
        } else if let dernier = vivants.first {
            resume = .init(valeur: "0", etat: .passe, detail: "Dernier : \(Self.jourRelatif(dernier.date))")
        } else {
            resume = .init(valeur: "0", etat: .passe, detail: "Aucun enregistré")
        }
        return CarteResumeCompacte(icone: "cross.case", titre: "Resucrage", couleur: DomaineDiaviz.resucrage.couleur, resume: resume)
    }

    private var carteEpisodes: some View {
        let enCours = episodes.filter { $0.estEncoreDansLeHub && $0.estEnCours }
        let resume: ResumeDomaine
        if let e = enCours.first {
            let jour = CalculEpisodesDeclares.avancement(e.bornes, maintenant: .now).jour
            let autres = enCours.count - 1
            resume = .init(valeur: "J\(jour)", etat: .aujourdhui,
                           detail: "\(e.titreAffiche), en cours" + (autres > 0 ? " · +\(autres)" : ""))
        } else {
            resume = .init(valeur: "—", etat: .aucun, detail: "Démarrer un épisode", detailEnCouleur: true)
        }
        return CarteResumeCompacte(icone: "calendar.badge.clock", titre: "Épisodes", couleur: DomaineDiaviz.episodes.couleur, resume: resume)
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

    /// « Hier à 21:40 », « Jeudi à 08:10 », « 12 nov. à 08:10 ».
    private static func quand(_ date: Date) -> String {
        "\(jourRelatif(date, majuscule: true)) à \(heure(date))"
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
