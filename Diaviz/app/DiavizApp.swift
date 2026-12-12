//
//  diavizApp.swift
//  diaviz
//
//  Created by Alexandre on 19/04/2026.
//

import SwiftUI
import SwiftData

@main
struct DiavizApp: App {
    /// Masque d'orientation écran par écran (`VerrouOrientation`).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    /// Hub d'événements SwiftData. Toutes les entités du hub sont modélisées et
    /// enregistrées d'un bloc (évite les migrations de schéma ultérieures), même
    /// si la saisie de certaines (état, médicament, pause) n'est pas encore
    /// branchée. L'écriture réelle migre depuis les services mock étape par étape.
    ///
    /// Container explicite (pas le raccourci `.modelContainer(for:)`) : le sync
    /// CloudKit exige de choisir `cloudKitDatabase` sur la configuration, ce que
    /// le raccourci ne permet pas. `.automatic` réutilise le container iCloud
    /// déclaré dans les entitlements (`iCloud.fr.al3xdre.diaviz`) sans dupliquer
    /// son identifiant ici.
    ///
    /// Chaque `@Model` du hub respecte les contraintes CloudKit (aucun
    /// `@Attribute(.unique)`, toute propriété stockée optionnelle ou par
    /// défaut) — voir les commentaires sur `GlucoseReading` pour le détail.
    static let modelContainer: ModelContainer = {
        let schema = Schema([
            GlucoseReading.self,
            Injection.self,
            MarqueSiteInjection.self,
            Repas.self,
            Aliment.self,
            ActiviteSportive.self,
            EtatDeclare.self,
            Medicament.self,
            PeriodePause.self,
            EpisodeDeclare.self,
            Resucrage.self,
            ProfilUtilisateur.self,
            ChangementParametre.self,
            PreferenceAlimentCiqual.self,
            AlimentRecentEnregistre.self,
            ContexteNormaliseEnregistre.self,
            RepasARevoirMasque.self,
            FicheRepas.self,
            PhotoFiche.self,
        ])
        #if DEMO
        // App « Diaviz Démo » : hub en mémoire, sans iCloud, rempli au
        // lancement par le jeu fictif (`DemarrageDemo`).
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        #else
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        #endif
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Impossible de créer le ModelContainer : \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            AppTabVues()
                // App mono-utilisateur en français : on force la locale
                // fr_FR pour toute l'app (date pickers, formats de date,
                // etc.) au lieu de dépendre de la langue du device.
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .modelContainer(Self.modelContainer)
    }
}
