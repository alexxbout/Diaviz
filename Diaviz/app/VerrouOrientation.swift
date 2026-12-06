//
//  VerrouOrientation.swift
//  diaviz
//

import SwiftUI
import UIKit

/// L'app reste en portrait sur iPhone. Seul l'écran Journée ouvre le paysage,
/// le temps qu'il est affiché.
///
/// La cible déclare portrait + paysage (sinon iOS refuse toute rotation) ;
/// c'est ce masque, lu par `AppDelegate`, qui décide écran par écran. Il
/// revient à portrait dès que l'écran Journée disparaît : si ce retour était
/// oublié, tout le reste de l'app pivoterait.
@MainActor
enum VerrouOrientation {

    private(set) static var masque: UIInterfaceOrientationMask = .portrait

    /// Autorise le paysage (écran Journée affiché).
    static func ouvrirPaysage() { appliquer(.allButUpsideDown, forcer: nil) }

    /// Revient au portrait et y ramène l'écran s'il était tourné.
    static func verrouillerPortrait() { appliquer(.portrait, forcer: .portrait) }

    /// Bouton de rotation de l'écran Journée : tourne l'écran sans attendre
    /// que l'iPhone soit pivoté, le paysage restant ouvert.
    static func tourner(versPaysage: Bool) {
        appliquer(.allButUpsideDown, forcer: versPaysage ? .landscapeRight : .portrait)
    }

    private static func appliquer(_ nouveau: UIInterfaceOrientationMask, forcer: UIInterfaceOrientationMask?) {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        masque = nouveau
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            if let forcer {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: forcer)) { _ in }
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .phone ? VerrouOrientation.masque : .all
    }
}
