//
//  GraphiqueJournee.swift
//  diaviz
//

import Charts
import SwiftUI

/// Graphique d'une journée complète, de minuit à minuit : courbe de glycémie
/// colorée par zone, rangées d'événements, sport en fond, réglages, épisodes,
/// IOB. Un seul composant pour trois usages :
///
/// - `.compact` : cartes (Journal…). Courbe et symboles posés sur la courbe,
///   sans axe ni texte.
/// - `.portrait` : écran Journée. Rangées de symboles **sans texte** (14 pt
///   par heure : deux repas à 30 min se toucheraient), détail au toucher.
/// - `.paysage` : plein écran. Rangées étiquetées comme la page du rapport
///   médecin, pincer pour zoomer de 24 h à 2 h.
///
/// Tout est dans **un seul `Chart`** : les rangées sont posées au-dessus de la
/// plage de glycémie et l'IOB en dessous, sur le même axe Y. Rangées, courbe
/// et IOB restent ainsi alignés, y compris pendant le zoom et le défilement.
///
/// Symboles = ceux du rapport : carré repas, triangle insuline (plein pour
/// une correction, contour pour la lente), rond resucrage, losange réglage.
/// Couleurs = domaines de `PaletteDiaviz`. Le sport n'est jamais orange sur
/// le graphique (l'orange y veut dire « haut ») : fond gris, pastille orange.
struct GraphiqueJournee: View {

    enum Mode { case compact, portrait, paysage }

    let journee: Journee
    var mode: Mode = .portrait
    var filtres: Set<FiltreJournee> = Set(FiltreJournee.allCases)
    /// Instant sélectionné au toucher (`nil` = aucune sélection).
    var selection: Binding<Date?>? = nil

    /// Durée affichée (3, 6, 12 ou 24 h), partagée par l'écran entre portrait
    /// et paysage. Sous 24 h, le graphique défile.
    var duree: Binding<TimeInterval>? = nil
    @State private var dureeLocale: TimeInterval = 86_400
    private var dureeVisible: TimeInterval { duree?.wrappedValue ?? dureeLocale }
    private var defilable: Bool { mode != .compact && dureeVisible < 86_400 }
    @State private var dureeAuDebutDuPincement: TimeInterval?

    /// Début de la fenêtre visible, tenu par le graphique pendant que
    /// l'utilisateur fait défiler.
    @State private var positionDefilement: Date = .distantPast
    /// Dernière position imposée par l'app (recentrage, défilement au bord) :
    /// seule elle oblige la couche dessinée à se mettre à jour.
    @State private var positionProgrammee: Date = .distantPast

    /// Données dérivées de la journée, recalculées seulement quand la
    /// journée, les filtres ou la durée changent.
    @State private var derivees: DeriveesGraphiqueJournee?
    /// Instant du curseur, observé par la seule couche du curseur.
    @State private var curseur = EtatCurseurJournee()

    private var finJour: Date { journee.debut.addingTimeInterval(86_400) }

    private var cle: DeriveesGraphiqueJournee.Cle {
        let seuils = ProfilService.shared.profil.seuilsGlycemiques
        return .init(journee: journee, filtres: filtres, mode: mode, duree: dureeVisible,
                     hypo: seuils.hypoglycemie, hyper: seuils.hyperglycemie)
    }

    private var d: DeriveesGraphiqueJournee {
        let c = cle
        if let derivees, derivees.cle == c { return derivees }
        return DeriveesGraphiqueJournee(cle: c)
    }

    // MARK: Corps

    var body: some View {
        CoucheGraphiqueJournee(
            journee: journee, mode: mode, filtres: filtres, dureeVisible: dureeVisible,
            d: d, positionProgrammee: positionProgrammee,
            position: $positionDefilement, duree: duree ?? $dureeLocale,
            dureeAuDebut: $dureeAuDebutDuPincement,
            selection: selectionAimantee, geste: gesteSelection, curseur: curseur
        )
        .equatable()
        .sensoryFeedback(.selection, trigger: evenementAimante)
        .onChange(of: cle, initial: true) { _, c in derivees = DeriveesGraphiqueJournee(cle: c) }
        .onChange(of: journee.debut, initial: true) { recentrer() }
        .onChange(of: dureeVisible) { recentrer() }
        .onChange(of: selection?.wrappedValue, initial: true) { _, v in curseur.instant = v }
        .task(id: vitesseBord) { await defilerAuBord() }
    }

    /// Place la fenêtre visible ; la couche dessinée suit.
    private func placer(_ debut: Date) {
        positionDefilement = debut
        positionProgrammee = debut
    }

    // MARK: Défilement au bord

    /// Pendant un appui long + glisser, le doigt près d'un bord fait défiler
    /// le graphique tout seul, le curseur avec lui. -1 à 1 : sens et vitesse
    /// (plus le doigt est près du bord, plus ça va vite). 0 = immobile.
    @State private var vitesseBord: Double = 0
    /// Position du doigt dans la fenêtre visible (0 = bord gauche, 1 = droit).
    @State private var fractionDoigt: Double = 0.5

    /// Bande sensible de chaque côté, en part de la fenêtre visible.
    private static let bandeBord = 0.12

    /// Met à jour la vitesse selon la position du doigt dans la fenêtre.
    private func suivreBord(date: Date) {
        guard defilable else { vitesseBord = 0; return }
        let f = date.timeIntervalSince(positionDefilement) / dureeVisible
        fractionDoigt = min(max(f, 0), 1)
        let v: Double
        if f < Self.bandeBord { v = -(1 - max(f, 0) / Self.bandeBord) }
        else if f > 1 - Self.bandeBord { v = 1 - max(1 - f, 0) / Self.bandeBord }
        else { v = 0 }
        // Paliers de 0,25 : évite de relancer la boucle à chaque point du geste.
        let palier = (v * 4).rounded() / 4
        if palier != vitesseBord { vitesseBord = palier }
    }

    /// Boucle de défilement, ~60 images/s, tant que la vitesse n'est pas nulle.
    /// Au plus vite, la fenêtre avance de sa largeur en ~1,5 s.
    private func defilerAuBord() async {
        guard vitesseBord != 0 else { return }
        while !Task.isCancelled {
            let pas = vitesseBord * dureeVisible / 90
            let maxi = finJour.addingTimeInterval(-dureeVisible)
            let nouvelle = min(max(positionDefilement.addingTimeInterval(pas), journee.debut), maxi)
            if nouvelle == positionDefilement { return } // bord de la journée atteint
            placer(nouvelle)
            selectionAimantee.wrappedValue = nouvelle.addingTimeInterval(fractionDoigt * dureeVisible)
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    // MARK: Sélection

    /// Événement sur lequel le curseur s'est aimanté (retour haptique).
    @State private var evenementAimante: UUID?

    /// Distance d'aimantation : un événement à moins de ce délai du doigt
    /// attire le curseur, comme sur la frise d'une séance de sport.
    private var seuilAimantation: TimeInterval { min(10 * 60, dureeVisible / 140) }

    /// Après un changement de durée ou de jour : la fenêtre se centre sur le
    /// curseur s'il y en a un, sinon sur « maintenant » pour le jour en cours,
    /// sinon sur midi.
    private func recentrer() {
        let maintenant = Date()
        let centre = selection?.wrappedValue
            ?? (maintenant < finJour && maintenant > journee.debut ? maintenant.addingTimeInterval(-dureeVisible / 4) : journee.debut.addingTimeInterval(12 * 3600))
        let debutFenetre = centre.addingTimeInterval(-dureeVisible / 2)
        placer(min(max(debutFenetre, journee.debut), finJour.addingTimeInterval(-dureeVisible)))
    }

    /// Le curseur **reste posé** après le geste : on lit la journée en
    /// relâchant le doigt. Il s'efface par la croix du panneau.
    private var selectionAimantee: Binding<Date?> {
        Binding(
            get: { selection?.wrappedValue },
            set: { brut in
                guard let selection else { return }
                guard let brut else { return } // un geste qui se termine ne l'efface pas
                let borne = min(max(brut, journee.debut), finJour)
                let proche = d.evenements.min {
                    abs($0.date.timeIntervalSince(borne)) < abs($1.date.timeIntervalSince(borne))
                }
                if let proche, abs(proche.date.timeIntervalSince(borne)) <= seuilAimantation {
                    selection.wrappedValue = proche.date
                    if evenementAimante != proche.id { evenementAimante = proche.id }
                } else {
                    selection.wrappedValue = borne
                    if evenementAimante != nil { evenementAimante = nil }
                }
            }
        )
    }

    /// Journée entière (24 h, portrait) : glisser pose et déplace le curseur.
    /// Dès que le graphique défile (zoom, ou paysage), le glissement fait
    /// défiler ; un toucher pose le curseur, un appui long puis glisser le
    /// déplace. C'est ce qui permet d'avoir les deux sans conflit.
    private func gesteSelection(_ proxy: ChartProxy) -> AnyGesture<Void> {
        let glisser = DragGesture(minimumDistance: 0)
            .onChanged { proxy.selectXValue(at: $0.location.x) }
        let toucher = SpatialTapGesture()
            .onEnded { proxy.selectXValue(at: $0.location.x) }
        let appuiGlisser = LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { valeur in
                if case .second(true, let drag?) = valeur {
                    proxy.selectXValue(at: drag.location.x)
                    if let date: Date = proxy.value(atX: drag.location.x) { suivreBord(date: date) }
                }
            }
            .onEnded { _ in vitesseBord = 0 }
        let enDefilement = appuiGlisser.map { _ in () }.exclusively(before: toucher.map { _ in () }).map { _ in () }
        return (mode == .portrait && !defilable) ? AnyGesture(glisser.map { _ in () }) : AnyGesture(enDefilement)
    }

}

// MARK: - Couche dessinée

/// Le graphique lui-même. Vue `Equatable` : elle n'est redessinée que si la
/// journée, les filtres, la durée ou une position imposée changent — jamais
/// parce que le doigt bouge ou que l'utilisateur fait défiler. Le curseur est
/// dessiné à part, dans `CurseurJourneeOverlay`.
private struct CoucheGraphiqueJournee: View, @MainActor Equatable {

    let journee: Journee
    let mode: GraphiqueJournee.Mode
    let filtres: Set<FiltreJournee>
    let dureeVisible: TimeInterval
    let d: DeriveesGraphiqueJournee
    let positionProgrammee: Date
    @Binding var position: Date
    @Binding var duree: TimeInterval
    @Binding var dureeAuDebut: TimeInterval?
    let selection: Binding<Date?>
    let geste: (ChartProxy) -> AnyGesture<Void>
    let curseur: EtatCurseurJournee

    static func == (a: Self, b: Self) -> Bool {
        a.d.cle == b.d.cle && a.dureeVisible == b.dureeVisible && a.positionProgrammee == b.positionProgrammee
    }

    private var defilable: Bool { mode != .compact && dureeVisible < 86_400 }
    /// Étiquettes dans les rangées dès qu'il y a la place : paysage, ou
    /// portrait zoomé à 6 h ou moins.
    private var avecEtiquettes: Bool { DeriveesGraphiqueJournee.avecEtiquettes(mode: mode, duree: dureeVisible) }

    private var seuils: SeuilsGlycemiques { ProfilService.shared.profil.seuilsGlycemiques }

    // MARK: Géométrie de l'axe Y

    static let glyMin = 40.0
    /// Haut de la plage de glycémie : juste au-dessus du maximum du jour
    /// (au moins 260 pour garder le repère 250), pour ne pas laisser de vide
    /// sous les rangées une journée calme.
    private var glyMax: Double { d.glyMax }

    private var rangees: [Rangee] {
        guard mode != .compact else { return [] }
        return Rangee.allCases.filter { filtres.contains($0.filtre) }
    }
    private var hauteurRangee: Double { avecEtiquettes ? 28 : 22 }
    private var debutRangees: Double { glyMax + 8 }
    /// Première rangée (Repas) en haut, comme sur le rapport.
    private func centre(_ r: Rangee) -> Double {
        let i = Double(rangees.firstIndex(of: r) ?? 0)
        return debutRangees + hauteurRangee * (Double(rangees.count) - i - 0.5)
    }
    private var hautEpisode: Double {
        debutRangees + hauteurRangee * Double(rangees.count) + (rangees.isEmpty ? 0 : 4)
    }
    private var yMax: Double { journee.episodes.isEmpty ? hautEpisode : hautEpisode + 12 }
    private var avecIOB: Bool { mode != .compact && filtres.contains(.iob) }
    private var yMin: Double { avecIOB ? -44 : Self.glyMin }
    /// IOB de 0 à `iobMax` dessiné entre -40 et -4.
    private var iobMax: Double { d.iobMax }
    private func yIOB(_ v: Double) -> Double { -40 + 36 * min(v, iobMax) / iobMax }

    private func clamp(_ v: Double) -> Double { min(max(v, Self.glyMin), glyMax) }

    private var finJour: Date { journee.debut.addingTimeInterval(86_400) }

    // MARK: Corps

    var body: some View {
        Chart {
            fonds
            seuilsEtCible
            if filtres.contains(.sport) { sport }
            reperesVerticaux
            courbe
            symbolesSurCourbe
            rangeesContent
            if avecIOB { iob }
            episodes
        }
        .chartXScale(domain: journee.debut...finJour)
        .chartYScale(domain: yMin...yMax)
        .chartXAxis { axeX }
        .chartYAxis { axeY }
        .chartLegend(.hidden)
        .chartXSelection(value: selection)
        .chartGesture { proxy in geste(proxy) }
        .chartOverlay { proxy in
            CurseurJourneeOverlay(proxy: proxy, curseur: curseur, journee: journee,
                                  bas: Self.glyMin, haut: glyMax)
        }
        .modifier(Interactions(mode: mode,
                               defilable: defilable,
                               dureeVisible: $duree,
                               dureeAuDebut: $dureeAuDebut,
                               position: $position))
        .accessibilityChartDescriptor(DescripteurJournee(journee: journee))
    }

    // MARK: Fonds

    @ChartContentBuilder
    private var fonds: some ChartContent {
        ForEach(rangees) { r in
            RectangleMark(
                xStart: .value("Début", journee.debut), xEnd: .value("Fin", finJour),
                yStart: .value("Bas", centre(r) - hauteurRangee / 2 + 1),
                yEnd: .value("Haut", centre(r) + hauteurRangee / 2 - 1)
            )
            .foregroundStyle(Color(.secondarySystemFill).opacity(r.index % 2 == 0 ? 0.7 : 0.35))
        }
        ForEach(journee.trous, id: \.start) { trou in
            RectangleMark(
                xStart: .value("Début", trou.start), xEnd: .value("Fin", trou.end),
                yStart: .value("Bas", Self.glyMin), yEnd: .value("Haut", glyMax)
            )
            .foregroundStyle(Color(.systemGray3).opacity(0.3))
        }
    }

    @ChartContentBuilder
    private var seuilsEtCible: some ChartContent {
        StyleGrapheGlycemie.zoneCible(de: journee.debut, a: finJour, seuils: seuils)
        StyleGrapheGlycemie.lignesSeuils(seuils)
        if mode != .compact {
            RuleMark(y: .value("Très haut", 250))
                .foregroundStyle(StyleGrapheGlycemie.couleurSeuilHaut.opacity(0.3))
                .lineStyle(StyleGrapheGlycemie.traitSeuil)
        }
    }

    @ChartContentBuilder
    private var sport: some ChartContent {
        ForEach(journee.seances) { s in
            RectangleMark(
                xStart: .value("Début", s.debut), xEnd: .value("Fin", max(s.fin, s.debut.addingTimeInterval(60))),
                yStart: .value("Bas", Self.glyMin), yEnd: .value("Haut", glyMax)
            )
            .foregroundStyle(Color.gray.opacity(0.16))
            .annotation(position: .overlay, alignment: .topLeading, spacing: 0) {
                if mode != .compact { PastilleSport(seance: s, avecTexte: mode == .paysage) }
            }
            RectangleMark(
                xStart: .value("Début", s.fin), xEnd: .value("Fin", min(s.finObservation, finJour)),
                yStart: .value("Bas", Self.glyMin), yEnd: .value("Haut", glyMax)
            )
            .foregroundStyle(Color.gray.opacity(0.06))
        }
    }

    // MARK: Événements

    @ChartContentBuilder
    private var reperesVerticaux: some ChartContent {
        if mode != .compact {
            ForEach(d.evenements) { e in
                if !e.lente {
                    RuleMark(x: .value("Heure", e.date),
                             yStart: .value("Bas", Self.glyMin), yEnd: .value("Haut", glyMax))
                        .foregroundStyle(e.symbole.couleur.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
        }
    }

    @ChartContentBuilder
    private var symbolesSurCourbe: some ChartContent {
        ForEach(d.evenements) { e in
            if let v = e.glycemie {
                PointMark(x: .value("Heure", e.date), y: .value("Glycémie", clamp(v)))
                    .symbol { PastilleIcone(symbole: e.symbole, taille: mode == .compact ? 12 : 18) }
            }
        }
    }

    @ChartContentBuilder
    private var rangeesContent: some ChartContent {
        ForEach(d.placements) { p in
            PointMark(x: .value("Heure", p.evt.date), y: .value("Rangée", y(p)))
                .symbol { PastilleIcone(symbole: p.evt.symbole, taille: 16) }
                .annotation(position: .trailing, alignment: .leading, spacing: 3) {
                    if let texte = p.texte {
                        Text(texte)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(p.evt.symbole.couleurTexte)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
        }
    }

    /// Hauteur d'un événement dans sa rangée : au centre, ou dans l'un des
    /// deux couloirs quand il porte une étiquette.
    private func y(_ p: DeriveesGraphiqueJournee.Placement) -> Double {
        guard let k = p.couloir else { return centre(p.rangee) }
        return centre(p.rangee) + (k == 0 ? hauteurRangee / 4 : -hauteurRangee / 4)
    }

    @ChartContentBuilder
    private var courbe: some ChartContent {
        ForEach(d.troncons) { t in
            ForEach(t.points, id: \.date) { p in
                LineMark(x: .value("Heure", p.date), y: .value("Glycémie", clamp(p.valeur)),
                         series: .value("Tronçon", t.id))
                    .foregroundStyle(t.couleur)
                    .lineStyle(StrokeStyle(lineWidth: mode == .compact ? 1.8 : StyleGrapheGlycemie.epaisseurCourbe,
                                           lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.linear)
            }
        }
        // Extrêmes étiquetés seulement hors de la cible : une journée calme
        // n'a pas besoin de chiffres sur la courbe (et le minimum venait
        // chevaucher le « 70 » de l'axe).
        if mode != .compact, let haut = d.haut {
            PointMark(x: .value("Heure", haut.date), y: .value("Glycémie", clamp(haut.valeur)))
                .symbolSize(0)
                .annotation(position: .top, spacing: 2) {
                    Text("\(Int(haut.valeur))").font(.caption2.bold()).foregroundStyle(couleurTexte(haut.valeur))
                }
        }
        if mode != .compact, let bas = d.bas {
            PointMark(x: .value("Heure", bas.date), y: .value("Glycémie", clamp(bas.valeur)))
                .symbolSize(0)
                .annotation(position: .bottom, spacing: 2) {
                    Text("\(Int(bas.valeur))").font(.caption2.bold()).foregroundStyle(couleurTexte(bas.valeur))
                }
        }
    }

    private func couleurTexte(_ v: Double) -> Color {
        v < seuils.hypoglycemie ? .red : (v > seuils.hyperglycemie ? Color(red: 0.76, green: 0.42, blue: 0) : Color(red: 0.12, green: 0.6, blue: 0.28))
    }

    // MARK: IOB, épisodes

    @ChartContentBuilder
    private var iob: some ChartContent {
        ForEach(journee.iob, id: \.date) { p in
            AreaMark(x: .value("Heure", p.date),
                     yStart: .value("Base", yIOB(0)), yEnd: .value("IOB", yIOB(p.valeur)))
                .foregroundStyle(DomaineDiaviz.medications.couleur.opacity(0.22))
                .interpolationMethod(.linear)
        }
        RuleMark(y: .value("Base IOB", yIOB(0)))
            .foregroundStyle(Color(.separator))
            .lineStyle(StrokeStyle(lineWidth: 0.5))
    }

    @ChartContentBuilder
    private var episodes: some ChartContent {
        ForEach(journee.episodes) { e in
            RectangleMark(
                xStart: .value("Début", max(e.debut, journee.debut)),
                xEnd: .value("Fin", min(e.fin ?? journee.fin, finJour)),
                yStart: .value("Bas", yMax - 7), yEnd: .value("Haut", yMax - 1)
            )
            .foregroundStyle(DomaineDiaviz.episodes.couleur)
            .cornerRadius(3)
        }
    }

    // MARK: Axes

    private var pasHeures: Int {
        switch mode {
        case .compact: 6
        case .portrait: dureeVisible <= 6 * 3600 ? 1 : (dureeVisible <= 12 * 3600 ? 2 : 3)
        case .paysage: dureeVisible <= 12 * 3600 ? 1 : 2
        }
    }

    @AxisContentBuilder
    private var axeX: some AxisContent {
        if mode != .compact {
            AxisMarks(values: .stride(by: .hour, count: pasHeures)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: StyleGrapheGlycemie.epaisseurGrille))
                AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)), centered: false, anchor: .top)
                    .font(StyleGrapheGlycemie.policeAxe)
            }
        }
    }

    @AxisContentBuilder
    private var axeY: some AxisContent {
        if mode != .compact {
            AxisMarks(position: .leading, values: [seuils.hypoglycemie, seuils.hyperglycemie, 250]) { v in
                AxisValueLabel {
                    if let n = v.as(Double.self) { Text("\(Int(n))").font(StyleGrapheGlycemie.policeAxe) }
                }
            }
            AxisMarks(position: .leading, values: rangees.map { centre($0) }) { v in
                AxisValueLabel {
                    if let n = v.as(Double.self), let r = rangees.first(where: { abs(centre($0) - n) < 0.5 }) {
                        Text(mode == .paysage ? r.libelle : r.libelleCourt)
                            .font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }
            }
            if avecIOB {
                AxisMarks(position: .leading, values: [yIOB(iobMax / 2)]) { _ in
                    AxisValueLabel { Text("IOB").font(.system(size: 9)).foregroundStyle(.secondary) }
                }
            }
        }
    }
}

// MARK: - Interactions (sélection, zoom, défilement)

private struct Interactions: ViewModifier {
    let mode: GraphiqueJournee.Mode
    let defilable: Bool
    @Binding var dureeVisible: TimeInterval
    @Binding var dureeAuDebut: TimeInterval?
    @Binding var position: Date

    /// Durées proposées ; un pincement se cale sur la plus proche.
    static let durees: [TimeInterval] = [3, 6, 12, 24].map { $0 * 3600 }

    @ViewBuilder
    func body(content: Content) -> some View {
        switch mode {
        case .compact:
            content.allowsHitTesting(false)
        case .portrait:
            if defilable {
                content
                    .chartScrollableAxes(.horizontal)
                    .chartXVisibleDomain(length: dureeVisible)
                    .chartScrollPosition(x: $position)
            } else {
                content
            }
        case .paysage:
            content
                .chartScrollableAxes(.horizontal)
                .chartXVisibleDomain(length: dureeVisible)
                .chartScrollPosition(x: $position)
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { g in
                            let base = dureeAuDebut ?? dureeVisible
                            if dureeAuDebut == nil { dureeAuDebut = dureeVisible }
                            dureeVisible = min(86_400, max(3 * 3600, base / g.magnification))
                        }
                        .onEnded { _ in
                            dureeAuDebut = nil
                            let v = dureeVisible
                            dureeVisible = Self.durees.min { abs($0 - v) < abs($1 - v) } ?? 86_400
                        }
                )
        }
    }
}

/// Sélecteur de durée affichée, commun au portrait et au paysage.
struct SelecteurDureeJournee: View {
    @Binding var duree: TimeInterval
    var body: some View {
        Picker("Durée affichée", selection: $duree) {
            Text("3 h").tag(3.0 * 3600)
            Text("6 h").tag(6.0 * 3600)
            Text("12 h").tag(12.0 * 3600)
            Text("24 h").tag(24.0 * 3600)
        }
        .pickerStyle(.segmented)
    }
}

// MARK: - Rangées et symboles

fileprivate enum Rangee: Int, CaseIterable, Identifiable {
    case repas, insuline, resucrage, reglages
    var id: Int { rawValue }
    var index: Int { rawValue }

    init?(_ e: Journee.Evenement) {
        switch e {
        case .repas: self = .repas
        case .injection: self = .insuline
        case .resucrage: self = .resucrage
        case .reglage: self = .reglages
        case .seance: return nil
        }
    }

    var filtre: FiltreJournee {
        switch self {
        case .repas: .repas
        case .insuline: .insuline
        case .resucrage: .resucrage
        case .reglages: .reglages
        }
    }
    var libelle: String {
        switch self {
        case .repas: "Repas"
        case .insuline: "Insuline"
        case .resucrage: "Resucrage"
        case .reglages: "Réglage"
        }
    }
    var libelleCourt: String {
        switch self {
        case .repas: "Repas"
        case .insuline: "Insul."
        case .resucrage: "Resuc."
        case .reglages: "Régl."
        }
    }
}

/// Icône, couleur et étiquette d'un événement — partagées par le graphique,
/// le panneau de sélection et le journal. Icônes = celles du rapport PDF.
struct Symbole {
    /// Nom SF Symbol.
    let icone: String
    /// Pastille blanche cerclée (insuline lente) au lieu de pleine.
    let contour: Bool
    let couleur: Color
    let couleurTexte: Color
    let etiquette: String
    let titre: String

    init(_ e: Journee.Evenement) {
        let violet = DomaineDiaviz.medications.couleur
        switch e {
        case .repas(let r):
            icone = "fork.knife"
            contour = false
            couleur = DomaineDiaviz.repas.couleur
            couleurTexte = couleur
            etiquette = "\(r.glucides) g" + (r.bolus.map { " · \(FormatJournee.dose($0)) U" } ?? "")
            titre = r.libelle
        case .injection(let i):
            icone = "syringe.fill"
            switch i.type {
            case .lente:
                contour = true
                etiquette = "Lente \(FormatJournee.dose(i.dose)) U"
                titre = "Insuline lente"
            case .correction:
                contour = false
                etiquette = "Corr. \(FormatJournee.dose(i.dose)) U"
                titre = "Correction"
            case .bolus:
                contour = false
                etiquette = "Bolus \(FormatJournee.dose(i.dose)) U"
                titre = "Bolus"
            }
            couleur = violet
            couleurTexte = violet
        case .resucrage(let r):
            icone = r.intention.icone
            contour = false
            couleur = DomaineDiaviz.resucrage.couleur
            couleurTexte = couleur
            etiquette = "\(r.glucides) g" + (r.verdict.map { " · \($0.libelle)" } ?? "")
            titre = "Resucrage"
        case .reglage(let r):
            icone = "gearshape.fill"
            contour = false
            couleur = Color(.label)
            couleurTexte = Color(.label)
            etiquette = "\(r.libelle) \(r.avant) → \(r.apres)"
            titre = "Réglage modifié"
        case .seance(let s):
            icone = s.type.icone
            contour = false
            couleur = DomaineDiaviz.sport.couleur
            couleurTexte = couleur
            etiquette = "\(s.type.rawValue) \(s.dureeMinutes) min"
            titre = s.type.rawValue
        }
    }
}

/// Pastille ronde d'un événement : glyphe blanc sur fond de couleur (ou
/// glyphe coloré sur fond blanc cerclé pour la lente), liseré clair pour se
/// détacher de la courbe. Sert au graphique, au panneau et au journal.
struct PastilleIcone: View {
    let symbole: Symbole
    var taille: CGFloat = 16

    var body: some View {
        let fond = Color(.systemBackground)
        ZStack {
            Circle().fill(fond)
            Circle().fill(symbole.contour ? fond : symbole.couleur).padding(1)
            if symbole.contour {
                Circle().strokeBorder(symbole.couleur, lineWidth: max(1.2, taille / 11)).padding(1)
            }
            Image(systemName: symbole.icone)
                .font(.system(size: taille * 0.5, weight: .bold))
                .foregroundStyle(symbole.contour ? symbole.couleur : fond)
        }
        .frame(width: taille, height: taille)
        .accessibilityHidden(true)
    }
}

// MARK: - Données dérivées et curseur

/// Tout ce que le graphique tire de la journée : événements affichés avec
/// leur symbole, tronçons de courbe, placements dans les rangées, échelle.
/// Calculé une fois par journée / filtres / durée.
fileprivate struct DeriveesGraphiqueJournee {

    struct Cle: Equatable {
        let journee: Journee
        let filtres: Set<FiltreJournee>
        let mode: GraphiqueJournee.Mode
        let duree: TimeInterval
        let hypo: Double
        let hyper: Double
    }

    struct EvtAffiche: Identifiable {
        let evenement: Journee.Evenement
        let symbole: Symbole
        /// Glycémie à l'heure de l'événement (symbole posé sur la courbe).
        let glycemie: Double?
        let lente: Bool
        var id: UUID { evenement.id }
        var date: Date { evenement.date }
    }

    /// Tronçons de même zone, reliés entre eux (le dernier point d'un tronçon
    /// ouvre le suivant) et coupés aux trous capteur.
    struct Troncon: Identifiable {
        let id: Int
        let points: [Journee.Point]
        let couleur: Color
    }

    /// Placement d'un événement dans sa rangée. Avec étiquettes, deux couloirs
    /// par rangée : une étiquette prend le premier libre ; sans couloir libre,
    /// le symbole reste mais sans texte (comme le rapport).
    struct Placement: Identifiable {
        let evt: EvtAffiche
        let rangee: Rangee
        let couloir: Int?
        let texte: String?
        var id: UUID { evt.id }
    }

    let cle: Cle
    let evenements: [EvtAffiche]
    let troncons: [Troncon]
    let placements: [Placement]
    let glyMax: Double
    let iobMax: Double
    /// Extrêmes étiquetés seulement hors de la cible.
    let haut: Journee.Point?
    let bas: Journee.Point?

    static func avecEtiquettes(mode: GraphiqueJournee.Mode, duree: TimeInterval) -> Bool {
        mode == .paysage || (mode == .portrait && duree <= 6 * 3600)
    }

    init(cle: Cle) {
        self.cle = cle
        let j = cle.journee
        let glyMax = min(400, max(260, ((j.glycemies.map(\.valeur).max() ?? 0) + 25).rounded()))
        self.glyMax = glyMax
        iobMax = max(2, j.iob.map(\.valeur).max() ?? 0)
        let maxi = j.glycemies.max { $0.valeur < $1.valeur }
        let mini = j.glycemies.min { $0.valeur < $1.valeur }
        haut = maxi.flatMap { $0.valeur > cle.hyper ? $0 : nil }
        bas = mini.flatMap { $0.valeur < cle.hypo ? $0 : nil }

        let evts: [EvtAffiche] = j.evenements.compactMap { e in
            if case .seance = e { return nil }
            guard cle.filtres.contains(e.filtre) else { return nil }
            var lente = false
            if case .injection(let i) = e, i.type == .lente { lente = true }
            return EvtAffiche(evenement: e, symbole: Symbole(e), glycemie: j.glycemie(a: e.date), lente: lente)
        }
        evenements = evts

        // Courbe : journée entière = au plus un point toutes les 5 min (min et
        // max de chaque tranche gardés : les pics restent) ; en zoom, tout.
        let points = (cle.mode == .compact || cle.duree >= 86_400) ? Self.reduire(j.glycemies) : j.glycemies
        troncons = Self.troncons(points, hypo: cle.hypo, hyper: cle.hyper)

        // Placements dans les rangées.
        guard cle.mode != .compact else { placements = []; return }
        let etiquettes = Self.avecEtiquettes(mode: cle.mode, duree: cle.duree)
        let largeurTrace: Double = cle.mode == .paysage ? 720 : 310
        let ptsParSeconde = largeurTrace / cle.duree
        var finCouloirs: [Rangee: [Date]] = [:]
        placements = evts.compactMap { e in
            guard let r = Rangee(e.evenement) else { return nil }
            guard etiquettes else { return Placement(evt: e, rangee: r, couloir: nil, texte: nil) }
            let texte = e.symbole.etiquette
            let largeur = TimeInterval(14 + Double(texte.count) * 5.6) / ptsParSeconde
            var couloirs = finCouloirs[r] ?? [.distantPast, .distantPast]
            if let k = couloirs.firstIndex(where: { $0 < e.date }) {
                couloirs[k] = e.date.addingTimeInterval(largeur)
                finCouloirs[r] = couloirs
                return Placement(evt: e, rangee: r, couloir: k, texte: texte)
            }
            return Placement(evt: e, rangee: r, couloir: nil, texte: nil)
        }
    }

    /// Un point toutes les 5 min au plus : dans chaque tranche, le minimum et
    /// le maximum, dans l'ordre du temps.
    static func reduire(_ points: [Journee.Point]) -> [Journee.Point] {
        guard points.count > 288 else { return points }
        var res: [Journee.Point] = []
        res.reserveCapacity(600)
        var tranche: [Journee.Point] = []
        var idTranche = -1
        func vider() {
            guard !tranche.isEmpty else { return }
            if tranche.count <= 2 { res += tranche; return }
            let mn = tranche.min { $0.valeur < $1.valeur }!
            let mx = tranche.max { $0.valeur < $1.valeur }!
            res += mn.date <= mx.date ? [mn, mx] : [mx, mn]
        }
        for p in points {
            let id = Int(p.date.timeIntervalSinceReferenceDate / 300)
            if id != idTranche { vider(); tranche = []; idTranche = id }
            tranche.append(p)
        }
        vider()
        return res
    }

    static func troncons(_ points: [Journee.Point], hypo: Double, hyper: Double) -> [Troncon] {
        var res: [Troncon] = []
        var courant: [Journee.Point] = []
        var zone: Int?
        func zoneDe(_ v: Double) -> Int { v < hypo ? 0 : (v > hyper ? 2 : 1) }
        func couleur(_ z: Int) -> Color {
            [StatutGlycemie.bas, StatutGlycemie.cible, StatutGlycemie.haut][z]
        }
        func clore() {
            if let z = zone, !courant.isEmpty { res.append(.init(id: res.count, points: courant, couleur: couleur(z))) }
        }
        var precedent: Journee.Point?
        for p in points {
            let z = zoneDe(p.valeur)
            if let prec = precedent, p.date.timeIntervalSince(prec.date) > CalculJournee.trouCapteur {
                clore(); courant = [p]; zone = z
            } else if zone == nil {
                courant = [p]; zone = z
            } else if z != zone {
                // Le point de bascule ferme le tronçon et ouvre le suivant.
                courant.append(p); clore(); courant = [p]; zone = z
            } else {
                courant.append(p)
            }
            precedent = p
        }
        clore()
        return res
    }
}

/// Instant du curseur. Objet observé : seule la couche du curseur se
/// redessine quand le doigt bouge.
@Observable
final class EtatCurseurJournee {
    var instant: Date?
}

/// Curseur (trait vertical + cercle sur la courbe), dessiné par-dessus le
/// graphique à partir de la géométrie du `Chart`.
private struct CurseurJourneeOverlay: View {
    let proxy: ChartProxy
    let curseur: EtatCurseurJournee
    let journee: Journee
    let bas: Double
    let haut: Double

    var body: some View {
        GeometryReader { geo in
            if let instant = curseur.instant, let cadre = proxy.plotFrame,
               let x = proxy.position(forX: instant) {
                let rect = geo[cadre]
                let px = rect.minX + x
                if px >= rect.minX - 1, px <= rect.maxX + 1 {
                    Rectangle()
                        .fill(Color.primary)
                        .frame(width: 1, height: rect.height)
                        .position(x: px, y: rect.midY)
                    if let v = journee.glycemie(a: instant),
                       let y = proxy.position(forY: min(max(v, bas), haut)) {
                        Circle()
                            .strokeBorder(Color.primary, lineWidth: 2.5)
                            .frame(width: 11, height: 11)
                            .position(x: px, y: rect.minY + y)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct PastilleSport: View {
    let seance: Journee.SeanceJ
    let avecTexte: Bool
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: seance.type.icone).font(.system(size: 9, weight: .bold))
            if avecTexte {
                Text("\(seance.type.rawValue) \(seance.dureeMinutes) min · \(seance.intensite.rawValue.lowercased())")
                    .font(.system(size: 10, weight: .semibold))
                    .fixedSize()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 4).padding(.vertical, 2)
        .background(DomaineDiaviz.sport.couleur, in: RoundedRectangle(cornerRadius: 4))
        .padding(2)
    }
}

enum FormatJournee {
    static func dose(_ d: Double) -> String {
        d.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR")))
    }
    static let heure: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "HH:mm"; return f
    }()
    static let jourLong: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "EEEE d MMMM"; return f
    }()
}

// MARK: - VoiceOver (Audio Graphs)

private struct DescripteurJournee: AXChartDescriptorRepresentable {
    let journee: Journee

    func makeChartDescriptor() -> AXChartDescriptor {
        let x = AXNumericDataAxisDescriptor(
            title: "Heure", range: 0...24, gridlinePositions: [6, 12, 18]
        ) { "\(Int($0)) h" }
        let y = AXNumericDataAxisDescriptor(
            title: "Glycémie", range: 40...320, gridlinePositions: [70, 180]
        ) { "\(Int($0)) mg/dL" }
        let points = journee.glycemies.enumerated()
            .filter { $0.offset % 3 == 0 }
            .map { AXDataPoint(x: $0.element.date.timeIntervalSince(journee.debut) / 3600, y: $0.element.valeur) }
        let serie = AXDataSeriesDescriptor(name: "Glycémie", isContinuous: true, dataPoints: points)
        return AXChartDescriptor(
            title: "Journée du \(FormatJournee.jourLong.string(from: journee.debut))",
            summary: "\(journee.evenements.count) événements",
            xAxis: x, yAxis: y, additionalAxes: [], series: [serie]
        )
    }
}
