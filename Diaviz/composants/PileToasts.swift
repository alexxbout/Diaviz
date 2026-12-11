//
//  PileToasts.swift
//  diaviz
//

import SwiftUI

/// Pile de pilules Liquid Glass posée en bas de l'écran, juste au-dessus de
/// la barre d'onglets, qui confirme les enregistrements (repas, insuline,
/// sport, resucrage) puis s'efface seule. Se ferme d'un toucher ou en la
/// glissant vers le bas.
///
/// **En bas, près du pouce** : la confirmation apparaît là où l'on vient
/// d'agir, et « Annuler » reste à portée de main. Le haut de l'écran
/// appartient au système (Dynamic Island, notifications).
///
/// **Posée par `.pileToasts()` sur le contenu de chaque onglet**, pas sur la
/// `TabView` : seul le contenu d'un onglet a une safe area basse qui s'arrête
/// au-dessus de la barre d'onglets — et la suit quand elle se réduit au
/// défilement, quand un accessoire (`tabViewBottomAccessory`) s'y ajoute ou
/// quand le clavier monte. Aucune hauteur codée en dur.
///
/// Glass et non `surfaceCarte` : c'est une couche de chrome qui flotte
/// au-dessus du contenu, exactement l'usage pour lequel le matériau existe.
/// Un seul `GlassEffectContainer` réunit les pilules — plusieurs
/// `.glassEffect()` indépendants ne se mélangent pas et coûtent plus cher.
struct PileToasts: View {

    @Environment(ToastsService.self) private var service
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Réduction appliquée à chaque rang derrière le premier.
    private static let reductionParRang: CGFloat = 0.06
    /// Décalage vertical entre deux rangs — la pile reste visible en
    /// « épaisseur » sans qu'aucune pilule ne se lise en entier. Les rangs
    /// arrière dépassent vers le haut, la pile étant posée en bas.
    private static let decalageParRang: CGFloat = 11
    /// Distance de glissement vers le bas qui ferme la pilule de tête.
    private static let seuilFermeture: CGFloat = 40

    /// Glissement en cours de la pilule de tête (vers le bas seulement).
    @State private var glissement: CGFloat = 0

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            ZStack(alignment: .bottom) {
                ForEach(Array(service.toasts.enumerated()), id: \.element.id) { rang, toast in
                    // Seule la pilule de tête porte son texte : les suivantes
                    // ne gardent que leur capsule. Deux libellés visibles en
                    // même temps se lisaient l'un par-dessus l'autre et
                    // rendaient le plus récent — celui qui compte —
                    // illisible. La pile garde son épaisseur, pas son bruit.
                    PilluleToast(toast: toast, contenuMasque: rang > 0)
                        .scaleEffect(1 - Self.reductionParRang * CGFloat(rang), anchor: .bottom)
                        .offset(y: -Self.decalageParRang * CGFloat(rang) + (rang == 0 ? glissement : 0))
                        .opacity(rang == 0 ? 1 : 0.55)
                        // Le plus récent devant : il porte l'information
                        // qu'on vient de produire.
                        .zIndex(Double(service.toasts.count - rang))
                        // Une pilule porteuse d'une action ne se referme pas
                        // au tap : le geste viserait « Annuler » et détruirait
                        // au passage la seule occasion de l'utiliser.
                        .onTapGesture { if toast.action == nil { service.retirer(toast.id) } }
                        // Glisser vers le bas ferme, y compris une pilule à
                        // action : c'est un geste délibéré, qu'on ne fait pas
                        // en visant « Annuler ».
                        .gesture(rang == 0 ? fermetureParGlissement(toast) : nil)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .padding(.bottom, 8)
        .animation(
            reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.82),
            value: service.toasts
        )
        // Laisse passer les gestes vers le contenu : seule la pilule elle-même
        // est tappable (`onTapGesture`), pas la bande transparente autour.
        .allowsHitTesting(!service.toasts.isEmpty)
    }

    private func fermetureParGlissement(_ toast: ToastEvenement) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { glissement = max(0, $0.translation.height) }
            .onEnded { valeur in
                if valeur.translation.height > Self.seuilFermeture
                    || valeur.predictedEndTranslation.height > Self.seuilFermeture * 2 {
                    service.retirer(toast.id)
                }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { glissement = 0 }
            }
    }
}

extension View {
    /// Pose la pile de toasts en bas du contenu d'un onglet, au-dessus de la
    /// barre d'onglets, de son accessoire et du clavier (safe area réelle).
    /// À appliquer au contenu de chaque `Tab`, sous la `TabView` qui injecte
    /// `ToastsService`.
    func pileToasts() -> some View {
        overlay(alignment: .bottom) { PileToasts() }
    }
}

// MARK: - Pilule

private struct PilluleToast: View {

    @Environment(ToastsService.self) private var service

    let toast: ToastEvenement
    /// Pilule d'arrière-plan : la capsule de verre reste, son contenu
    /// s'efface. `.opacity(0)` et non une vue absente — la capsule garde
    /// ainsi exactement la taille qu'elle aurait avec son texte, donc la pile
    /// ne se déforme pas quand la pilule de tête disparaît.
    var contenuMasque: Bool = false

    /// Gabarit fixe : toutes les pilules ont la même largeur, quelle que soit
    /// la longueur du texte. La pile reste alignée et le toast se lit comme
    /// une bannière, pas comme une étiquette qui change de taille.
    private static let largeur: CGFloat = 330

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.categorie.icone)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(teinte)
                .frame(width: 38, height: 38)
                .background(teinte.opacity(0.18), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(toast.titre)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                if let detail = toast.detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .lineLimit(1)

            if let action = toast.action {
                Spacer(minLength: 8)
                Button {
                    action.executer()
                    service.retirer(toast.id)
                } label: {
                    Text(action.libelle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(teinte)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(teinte.opacity(0.14), in: Capsule())
                        // Cible tactile de 44 pt sans grandir la pilule : la
                        // zone touchable déborde de 4 pt autour de la capsule.
                        .contentShape(Rectangle().inset(by: -4))
                }
                .buttonStyle(.plain)
            }
        }
        .opacity(contenuMasque ? 0 : 1)
        .padding(.leading, 11)
        .padding(.trailing, 12)
        .padding(.vertical, 11)
        .frame(width: Self.largeur, alignment: .leading)
        // Teinte seulement pour un ajout ou une suppression, verre nu sinon.
        .glassEffect(.regular.tint(estNeutre ? nil : teinte.opacity(0.12)), in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([toast.titre, toast.detail].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isStaticText)
        // Les capsules d'arrière-plan sont décoratives : VoiceOver ne doit
        // annoncer que l'événement lisible.
        .accessibilityHidden(contenuMasque)
    }

    /// La couleur dit la nature de l'action, jamais le domaine : vert pour un
    /// ajout, rouge pour une suppression, neutre pour le reste.
    private var teinte: Color {
        switch toast.categorie {
        case .repas, .insuline, .sport, .resucrage: .green
        // Rouge pour une suppression : ce n'est pas une alerte mais un fait
        // irréversible, et c'est la couleur que porte déjà l'action qui l'a
        // produite (bouton « Supprimer », swipe destructif).
        case .suppression: .red
        case .reglage, .donnees, .modification: .primary
        }
    }

    private var estNeutre: Bool {
        switch toast.categorie {
        case .reglage, .donnees, .modification: true
        default: false
        }
    }
}

// MARK: - Aperçus

#if DEBUG
private func _toasts() -> [ToastEvenement] {
    [
        ToastEvenement(categorie: .repas, titre: "Repas enregistré", detail: "62 g · 6u"),
        ToastEvenement(categorie: .insuline, titre: "Insuline lente enregistrée", detail: "22u"),
        ToastEvenement(categorie: .sport, titre: "Séance enregistrée", detail: "Musculation · 1h05"),
    ]
}

private func _toastSuppression() -> ToastEvenement {
    ToastEvenement(
        categorie: .suppression, titre: "Repas supprimé", detail: "62 g · 6u",
        action: ActionToast(libelle: "Annuler", executer: {})
    )
}

#Preview("Pile de trois") {
    ZStack(alignment: .bottom) {
        LinearGradient(colors: [.indigo, .pink], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
        PileToasts()
    }
    .environment(ToastsService.apercu(_toasts()))
}

#Preview("Suppression annulable") {
    ZStack(alignment: .bottom) {
        Color(.systemGroupedBackground).ignoresSafeArea()
        PileToasts()
    }
    .environment(ToastsService.apercu([_toastSuppression()]))
}

#Preview("Une seule") {
    ZStack(alignment: .bottom) {
        Color(.systemGroupedBackground).ignoresSafeArea()
        PileToasts()
    }
    .environment(ToastsService.apercu([_toasts()[0]]))
}

#Preview("Texte agrandi") {
    ZStack(alignment: .bottom) {
        Color(.systemGroupedBackground).ignoresSafeArea()
        PileToasts()
    }
    .environment(ToastsService.apercu(_toasts()))
    .environment(\.dynamicTypeSize, .accessibility2)
}
#endif
