//
//  HaloAccueil.swift
//  diaviz
//

import SwiftUI

/// Ce que montre le halo de l'accueil. Assemblé par `AccueilVue` depuis les
/// services existants (score, métriques, insuline active) : le halo n'en lit
/// aucun lui-même.
struct ContenuHalo: Equatable {
    /// Score du jour en cours, `nil` tant qu'il n'est pas représentatif
    /// (« — »).
    let score: Int?
    /// Score dont le halo prend la couleur : celui du jour, sinon le dernier
    /// score connu. `nil` (halo bleu) seulement sans aucune donnée.
    let scoreCouleur: Int?
    /// « Bonne », « Moyenne »… ou « En cours » sans score.
    let libelle: String
    /// « 9 h de données », ou « 1 h de données · hier 84 ».
    let sousTexte: String
    /// 7 derniers scores (J-6 → aujourd'hui), barres du halo.
    let historique: [Int?]
    /// Part de la journée écoulée (0…1), remplissage de la barre du jour.
    let pourcentageJour: Double
    /// Temps dans la cible du jour (%), `nil` sans score représentatif.
    let tempsDansCible: Double?
    let hypos: Int
    /// Insuline active (unités).
    let insulineActive: Double
    let libelleAccessibilite: String

    /// Pendant le premier chargement : rien d'affirmé, mais le halo garde
    /// la couleur mémorisée au lancement précédent.
    static func chargement(scoreCouleur: Int?) -> ContenuHalo { ContenuHalo(
        score: nil, scoreCouleur: scoreCouleur, libelle: "En cours", sousTexte: " ",
        historique: Array(repeating: nil, count: 7), pourcentageJour: 0,
        tempsDansCible: nil, hypos: 0, insulineActive: 0,
        libelleAccessibilite: "Score du jour, chargement"
    ) }
}

/// Couleur du halo d'un lancement à l'autre.
///
/// Le halo ne part plus du bleu à chaque lancement : il démarre dans la
/// couleur du dernier score affiché, mémorisée ici, et ne glisse vers une
/// autre couleur que si le score a changé. Le bleu reste réservé à l'absence
/// totale de données.
///
/// Mémorisé en `UserDefaults` : valeur d'affichage **dérivée** du hub, propre
/// à l'appareil, recalculée à chaque lecture — pas une saisie (CLAUDE.md).
nonisolated enum CouleurHalo {

    private static let cle = "accueil.halo.scoreCouleur"

    /// Score qui donne sa couleur au halo : celui du jour s'il est
    /// représentatif, sinon le dernier score connu (dernier jour complet).
    /// `nil` seulement sans aucun score : halo bleu.
    static func scoreCouleur(scoreDuJour: Int?, dernierScoreConnu: Int?) -> Int? {
        scoreDuJour ?? dernierScoreConnu
    }

    /// Une transition de couleur n'a lieu que si la couleur change.
    static func doitTransitionner(depuis memorise: Int?, vers actuel: Int?) -> Bool {
        memorise != actuel
    }

    static func lire(_ defaults: UserDefaults = .standard) -> Int? {
        defaults.object(forKey: cle) as? Int
    }

    static func enregistrer(_ score: Int?, _ defaults: UserDefaults = .standard) {
        if let score { defaults.set(score, forKey: cle) } else { defaults.removeObject(forKey: cle) }
    }
}

/// Haut de l'accueil : le mesh du score remplit l'écran derrière le grand
/// titre, puis se fond dans le fond de page. Porte le score du jour (sans
/// carte autour), les 7 derniers jours et trois pastilles en verre.
///
/// **Premier chargement de la session** : le halo est déjà là, bleu, pendant
/// le squelette. Quand le score arrive, la couleur glisse vers celle du score
/// (mélange perceptuel, jamais par le vert), le chiffre monte, les barres
/// montent en cascade, puis les pastilles apparaissent. Une seule fois :
/// l'accueil reste en vie d'un onglet à l'autre, et `pret` ne repasse jamais
/// à faux. « Réduire les animations » : simple fondu de couleur.
struct HaloAccueil<Maintenant: View>: View {

    let contenu: ContenuHalo
    /// Première lecture locale prête (`ChargementAccueil.pret`).
    let pret: Bool
    let onTap: () -> Void
    /// Cartes « Maintenant » (rappel de lente, resucrage, épisodes) : posées
    /// sur le halo, donc en verre, avec le texte calculé du halo. Le halo les
    /// couvre entièrement ; son fondu commence sous elles.
    let maintenant: Maintenant

    init(
        contenu: ContenuHalo, pret: Bool, onTap: @escaping () -> Void,
        @ViewBuilder maintenant: () -> Maintenant
    ) {
        self.contenu = contenu
        self.pret = pret
        self.onTap = onTap
        self.maintenant = maintenant()
    }

    /// Police du grand chiffre. Changer ici pour comparer.
    static var policeScore: PoliceScoreHalo { .standard }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .largeTitle) private var tailleScore: CGFloat = 96
    /// Hauteur des cartes « Maintenant » (0 sans carte).
    @State private var hauteurMaintenant: CGFloat = 0

    /// Début de la transition couleur mémorisée → couleur du score. `nil` :
    /// pas de transition (même couleur, ou page déjà prête).
    @State private var debutTransition: Date?
    /// Couleur au lancement : celle du dernier score affiché.
    @State private var scoreDepart: Int? = CouleurHalo.lire()
    /// Barres et pastilles visibles.
    @State private var apparu = false
    /// Le chiffre compte de 0 à sa valeur (premier chargement seulement).
    @State private var compter = false
    /// Cascade des barres et entrée des pastilles en cours.
    @State private var animerArrivee = false
    /// Contenu du score révélé (après la phase rapide du mesh à l'ouverture).
    @State private var revele = false
    /// Ouverture par la vitesse : instant d'apparition pendant le chargement
    /// (premier affichage de la session seulement), et délai du chargement.
    @State private var ouverture: Date?
    @State private var chargementTermine: TimeInterval?

    /// Hauteur de mesh ajoutée au-dessus (zone de statut, rebond du défilement).
    private static var debordHaut: CGFloat { 420 }

    /// Longueur du fondu vers la page. Il se termine au bas du halo, avant la
    /// section suivante (« À regarder », « Résumé ») : aucun texte de la page
    /// n'est jamais posé dessus. Plus court en sombre, où il passe par l'ambre
    /// jusqu'au noir (`fonduSombreHalo`).
    private var hauteurFondu: CGFloat { colorScheme == .dark ? 110 : 150 }
    /// Le fondu commence juste avant le bas du dernier élément du halo
    /// (pastilles ou dernière carte « Maintenant »), dans sa marge intérieure.
    private static var chevauchementFondu: CGFloat { 14 }

    private var affiche: ContenuHalo { revele ? contenu : .chargement(scoreCouleur: scoreDepart) }

    /// Couleur du texte, calculée par contraste sur les vraies couleurs du
    /// halo. Pendant la transition du lancement, elle est décidée sur la
    /// couleur **finale** et bascule une seule fois, en fondu.
    @State private var texte: TexteSurHalo = MeshScore.texteSurHalo(score: CouleurHalo.lire())

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EnTetePage(titre: "Accueil", couleurSurHalo: texte.couleur)

            Button(action: onTap) { blocScore }
                .buttonStyle(.plain)
                .disabled(!revele)
                .padding(.horizontal)
                .padding(.top, 18)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(affiche.libelleAccessibilite)
                .accessibilityHint(revele ? "Ouvre les détails du score" : "")
                .accessibilityAddTraits(.isButton)

            pastilles
                .padding(.horizontal)
                .padding(.top, 20)
                .opacity(apparu ? 1 : 0)
                .offset(y: apparu || reduceMotion ? 0 : 10)
                .animation(
                    animerArrivee ? (reduceMotion ? .easeInOut(duration: 0.4) : .spring(duration: 0.5).delay(0.65)) : nil,
                    value: apparu
                )

            cartesMaintenant
        }
        .padding(.bottom, hauteurFondu - Self.chevauchementFondu)
        .foregroundStyle(texte.couleur)
        .animation(.easeInOut(duration: 0.3), value: texte)
        .background(alignment: .top) {
            FondHalo(
                depart: scoreDepart, arrivee: affiche.scoreCouleur, debutTransition: debutTransition,
                ouverture: ouverture, chargementTermine: chargementTermine,
                debordHaut: Self.debordHaut,
                fonduSombre: colorScheme == .dark ? hauteurFondu : nil
            )
                .mask(masqueFondu)
                .padding(.top, -Self.debordHaut)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onAppear {
            // Page déjà prête (retour sur l'onglet, aperçus) : tout est en
            // place, sans animation.
            if pret {
                revele = true
                apparu = true
            } else if !reduceMotion, ouverture == nil {
                // Premier affichage, chargement en cours : le mesh tourne vite.
                ouverture = .now
            }
        }
        .onChange(of: pret) { _, estPret in
            guard estPret else { return }
            guard let ouverture else { return demarrerArrivee() }
            // Le score arrive tout de suite ; le mesh garde sa vitesse encore
            // un instant, puis ralentit pendant que le chiffre monte.
            chargementTermine = Date().timeIntervalSince(ouverture)
            demarrerArrivee()
        }
        .onChange(of: affiche.scoreCouleur, initial: true) { _, couleur in
            texte = MeshScore.texteSurHalo(score: couleur, precedent: texte)
            guard revele else { return }
            CouleurHalo.enregistrer(couleur)
        }
    }

    // MARK: Cartes « Maintenant »

    /// Verre des cartes : texte du halo et voile calculé pour qu'il se lise
    /// (secondaire compris) partout sur le halo. Opaque avec « Réduire la
    /// transparence ».
    private var verre: VerreSurHalo? {
        guard !reduceTransparency else { return nil }
        return VerreSurHalo(texte: texte, voile: MeshScore.voileVerre(texte, score: affiche.scoreCouleur))
    }

    private var cartesMaintenant: some View {
        let verre = verre
        // Pas de `GlassEffectContainer` : le verre est dessiné en arrière-plan
        // de chaque carte (contenu plein), et un conteneur le recomposerait
        // par-dessus le contenu.
        return maintenant
        .environment(\.verreSurHalo, verre)
        .padding(.horizontal)
        .padding(.top, hauteurMaintenant > 0 ? 14 : 0)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { hauteurMaintenant = $0 }
    }

    // MARK: Arrivée du score

    private func demarrerArrivee() {
        // Glissement de couleur seulement si le score a changé depuis le
        // dernier lancement ; sinon le halo reste tel quel.
        debutTransition = CouleurHalo.doitTransitionner(depuis: scoreDepart, vers: contenu.scoreCouleur) ? .now : nil
        animerArrivee = true
        compter = !reduceMotion && contenu.score != nil
        revele = true
        apparu = true
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            animerArrivee = false
            compter = false
        }
    }

    // MARK: Score

    private var blocScore: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("Score du jour")
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(texte.secondaire)

            HStack(alignment: .lastTextBaseline, spacing: 14) {
                chiffre
                    .font(Self.policeScore.police(taille: tailleScore))
                    .tracking(Self.policeScore.interlettrage)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)

                VStack(alignment: .leading, spacing: 2) {
                    Text(affiche.libelle)
                        .font(.system(size: 22, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(affiche.sousTexte)
                        .font(.subheadline)
                        .foregroundStyle(texte.secondaire)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 8)

                BarresHistorique(
                    historique: affiche.historique,
                    scoreActuel: affiche.score,
                    pourcentageJourActuel: affiche.pourcentageJour,
                    estEnCours: true,
                    style: .gradient,
                    teinte: texte.couleur,
                    apparu: apparu,
                    animerCascade: animerArrivee && !reduceMotion
                )
                .alignmentGuide(.lastTextBaseline) { $0[.bottom] - 14 }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var chiffre: some View {
        if let score = affiche.score {
            if compter {
                ChiffreAnime(cible: score, duree: 0.9)
            } else {
                Text("\(score)")
                    .contentTransition(.numericText(value: Double(score)))
            }
        } else {
            Text("—")
                .opacity(pret ? 1 : 0.6)
        }
    }

    // MARK: Pastilles

    private var pastilles: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                pastille(
                    valeur: affiche.tempsDansCible.map { "\(Int($0.rounded()))\u{202F}%" } ?? "—",
                    titre: "Dans la cible",
                    accessibilite: affiche.tempsDansCible.map { "Dans la cible : \(Int($0.rounded())) pour cent aujourd'hui" }
                        ?? "Dans la cible : pas encore assez de données aujourd'hui"
                )
                pastille(
                    valeur: "\(affiche.hypos)",
                    titre: affiche.hypos > 1 ? "Hypos" : "Hypo",
                    accessibilite: "\(affiche.hypos) hypo\(affiche.hypos > 1 ? "s" : "") aujourd'hui"
                )
                pastille(
                    valeur: "\(affiche.insulineActive.formatted(.number.precision(.fractionLength(1))))\u{202F}u",
                    titre: "Insuline active",
                    accessibilite: "Insuline active : \(affiche.insulineActive.formatted(.number.precision(.fractionLength(1)))) unité"
                )
            }
        }
    }

    private func pastille(valeur: String, titre: String, accessibilite: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(valeur)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(titre)
                .font(.caption)
                .foregroundStyle(texte.secondaire)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Verre légèrement assombri sous du texte blanc (éclairci sous du
        // texte sombre) : sur un mesh très lumineux, le verre seul
        // s'éclaircit et le texte blanc ne se lit plus.
        .glassEffect(
            .regular.tint(texte == .clair ? .black.opacity(0.14) : .white.opacity(0.22)),
            in: NiveauCarte.imbriquee.forme
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilite)
    }

    // MARK: Fondu vers la page

    /// Fondu du bas du halo vers le fond de page.
    ///
    /// Clair : transparence en courbe en S (smootherstep, échantillonnée
    /// finement), sans cassure de pente — la « ligne droite » de la première
    /// version venait d'une cassure. Le grain masque le reste du banding.
    ///
    /// Sombre : pas de transparence. Un jaune rendu transparent sur du noir
    /// tourne à l'olive ; le shader `fonduSombreHalo` assombrit lui-même le
    /// halo jusqu'au noir de la page, en passant par l'ambre.
    @ViewBuilder
    private var masqueFondu: some View {
        if colorScheme == .dark {
            Rectangle().fill(.black)
        } else {
            VStack(spacing: 0) {
                Rectangle().fill(.black)
                LinearGradient(stops: Self.arretsFondu, startPoint: .top, endPoint: .bottom)
                    .frame(height: hauteurFondu)
            }
        }
    }

    /// Opacité 1 → 0 en courbe smoothstep, 16 arrêts.
    private static var arretsFondu: [Gradient.Stop] { ArretsFonduHalo.arrets }
}

/// Arrêts du fondu clair, calculés une fois (type générique : pas de
/// propriété statique stockée dans `HaloAccueil`).
private enum ArretsFonduHalo {
    static let arrets: [Gradient.Stop] = (0...16).map { i in
        let x = Double(i) / 16
        let lisse = x * x * x * (x * (x * 6 - 15) + 10)   // smootherstep
        return .init(color: .black.opacity(1 - lisse), location: x)
    }
}

/// Fond animé du halo : le mesh du score (`MeshScore`), en mouvement lent
/// comme sur l'ancienne carte. Pendant la transition du premier chargement,
/// ses couleurs passent de celles du score mémorisé (`depart`) à celles du
/// score calculé (`arrivee`), par mélange perceptuel.
struct FondHalo: View {

    let depart: Int?
    let arrivee: Int?
    let debutTransition: Date?
    /// Ouverture par la vitesse (`VitesseOuvertureHalo`) : `nil` hors premier
    /// affichage, le mesh tourne alors à sa vitesse habituelle.
    var ouverture: Date? = nil
    var chargementTermine: TimeInterval? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// Même règle que les bandeaux d'analyse : grain plus discret en clair.
    @Environment(\.colorScheme) private var colorScheme

    static let dureeTransition: TimeInterval = 0.9
    /// Décale le motif de bruit par rapport aux bandeaux d'analyse.
    private static let graineGrain: Float = 311

    /// Part du mesh au-dessus de l'écran (débord sous la zone de statut).
    var debordHaut: CGFloat = 0
    /// Mode sombre : longueur du fondu perceptuel vers le noir, au bas du
    /// mesh (`fonduSombreHalo`). `nil` : pas de fondu ici.
    var fonduSombre: CGFloat? = nil

    var body: some View {
        GeometryReader { geo in
        let debutVisible = Float(geo.size.height > 0 ? min(0.6, debordHaut / geo.size.height) : 0)
        TimelineView(.animation(minimumInterval: nil, paused: enPause)) { contexte in
            // « Réduire les animations » : mesh immobile, seul le fondu de
            // couleur du premier chargement reste.
            let phase = reduceMotion ? 0 : phase(a: contexte.date)
            Rectangle().fill(
                MeshScore.gradientTransition(
                    depart: depart, arrivee: arrivee,
                    progres: progres(a: contexte.date), phase: phase,
                    amplitude: MeshScore.amplitudeHalo,
                    luminosite: MeshScore.luminositeHalo,
                    debutVisible: debutVisible,
                    agitation: reduceMotion ? 1 : agitation(a: contexte.date)
                )
            )
            // Même grain que les bandeaux d'analyse (`EnTeteAnalyse`, shader
            // `grainDiaviz`), mêmes intensités : bruit calculé, stable d'une
            // image à l'autre, appliqué au dégradé et non en calque. Coupé
            // avec « Réduire la transparence ».
            .colorEffect(
                ShaderLibrary.grainDiaviz(
                    .float(reduceTransparency ? 0 : (colorScheme == .dark ? 0.09 : 0.06)),
                    .float(Self.graineGrain)
                )
            )
            // Après le grain : il s'éteint avec le halo, jusqu'au noir pur.
            .colorEffect(
                ShaderLibrary.fonduSombreHalo(
                    .float(Float(geo.size.height - (fonduSombre ?? 0))),
                    .float(Float(fonduSombre == nil ? geo.size.height + 10_000 : geo.size.height))
                ),
                isEnabled: fonduSombre != nil
            )
        }
        }
    }

    /// Phase du mesh. À l'ouverture, intégrale du profil de vitesse : rapide
    /// pendant le chargement, puis décélération continue, sans saut.
    private func phase(a date: Date) -> Double {
        guard let ouverture else { return MeshScore.phase(date: date) }
        let parcouru = VitesseOuvertureHalo.tempsParcouru(
            a: date.timeIntervalSince(ouverture), chargementTermine: chargementTermine
        )
        return MeshScore.phase(date: ouverture) + parcouru / MeshScore.dureeBoucle * 2 * .pi
    }

    private func agitation(a date: Date) -> Float {
        guard let ouverture else { return 1 }
        return Float(VitesseOuvertureHalo.agitation(
            a: date.timeIntervalSince(ouverture), chargementTermine: chargementTermine
        ))
    }

    /// Mesh immobile et transition finie : inutile de redessiner.
    private var enPause: Bool {
        guard reduceMotion else { return false }
        guard let debutTransition else { return true }
        return Date().timeIntervalSince(debutTransition) > Self.dureeTransition + 0.2
    }

    /// Avancement de la transition (0…1), adouci au départ et à l'arrivée.
    private func progres(a date: Date) -> Double {
        guard let debutTransition else { return 1 }
        let t = min(1, max(0, date.timeIntervalSince(debutTransition) / Self.dureeTransition))
        return t * t * (3 - 2 * t)
    }
}

#if DEBUG
#Preview("Halo — score 78") {
    ScrollView {
        HaloAccueil(
            contenu: ContenuHalo(
                score: 78, scoreCouleur: 78, libelle: "Bonne", sousTexte: "9 h de données",
                historique: [65, 78, 71, 55, 88, 73, 78], pourcentageJour: 0.4,
                tempsDansCible: 82, hypos: 0, insulineActive: 0.8,
                libelleAccessibilite: "Score du jour : 78 sur 100"
            ),
            pret: true, onTap: {}
        ) {
            CarteLenteRappel(etat: .doux, contexte: .mockDoux, compacte: true)
        }
        Spacer(minLength: 600)
    }
    .background(Color(.systemGroupedBackground))
    .environment(ProfilService.mockComplet())
}

#Preview("Halo — score 48 (texte sombre)") {
    ScrollView {
        HaloAccueil(
            contenu: ContenuHalo(
                score: 48, scoreCouleur: 48, libelle: "Difficile", sousTexte: "11 h de données",
                historique: [65, 78, 71, 55, 88, 73, 48], pourcentageJour: 0.6,
                tempsDansCible: 54, hypos: 2, insulineActive: 2.4,
                libelleAccessibilite: "Score du jour : 48 sur 100"
            ),
            pret: true, onTap: {}
        ) {
            CarteLenteRappel(etat: .doux, contexte: .mockDoux, compacte: true)
        }
        Spacer(minLength: 600)
    }
    .background(Color(.systemGroupedBackground))
    .environment(ProfilService.mockComplet())
}
#endif

/// Police du grand chiffre du halo. SF Pro uniquement, pas de police tierce.
enum PoliceScoreHalo {
    /// SF Pro heavy, interlettrage serré — comme sur la maquette.
    case standard
    /// SF Pro Expanded heavy, pour comparer.
    case large
    /// SF Pro Rounded heavy — la police des chiffres ailleurs dans l'app.
    case arrondie

    func police(taille: CGFloat) -> Font {
        switch self {
        case .standard: .system(size: taille, weight: .heavy)
        case .large:    .system(size: taille, weight: .heavy).width(.expanded)
        case .arrondie: .system(size: taille, weight: .heavy, design: .rounded)
        }
    }

    /// Interlettrage, proportionnel à la taille de référence de 96 pt.
    var interlettrage: CGFloat {
        switch self {
        case .standard: -3
        case .large:    -2
        case .arrondie: 0
        }
    }
}
