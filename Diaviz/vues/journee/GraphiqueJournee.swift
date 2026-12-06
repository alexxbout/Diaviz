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
    /// Étiquettes dans les rangées dès qu'il y a la place : paysage, ou
    /// portrait zoomé à 6 h ou moins.
    private var avecEtiquettes: Bool { mode == .paysage || (mode == .portrait && dureeVisible <= 6 * 3600) }
    /// Largeur de tracé estimée, pour placer les étiquettes sans chevauchement.
    private var largeurTrace: Double { mode == .paysage ? 720 : 310 }
    @State private var dureeAuDebutDuPincement: TimeInterval?
    @State private var positionDefilement: Date = .distantPast

    private var seuils: SeuilsGlycemiques { ProfilService.shared.profil.seuilsGlycemiques }

    // MARK: Géométrie de l'axe Y

    private static let glyMin = 40.0
    /// Haut de la plage de glycémie : juste au-dessus du maximum du jour
    /// (au moins 260 pour garder le repère 250), pour ne pas laisser de vide
    /// sous les rangées une journée calme.
    private var glyMax: Double {
        min(400, max(260, ((journee.glycemies.map(\.valeur).max() ?? 0) + 25).rounded()))
    }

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
    private var iobMax: Double { max(2, journee.iob.map(\.valeur).max() ?? 0) }
    private func yIOB(_ v: Double) -> Double { -40 + 36 * min(v, iobMax) / iobMax }

    private func clamp(_ v: Double) -> Double { min(max(v, Self.glyMin), glyMax) }

    private var finJour: Date { journee.debut.addingTimeInterval(86_400) }

    // MARK: Corps

    var body: some View {
        chart
            .chartXScale(domain: journee.debut...finJour)
            .chartYScale(domain: yMin...yMax)
            .chartXAxis { axeX }
            .chartYAxis { axeY }
            .chartLegend(.hidden)
            .chartXSelection(value: selectionAimantee)
            .chartGesture { proxy in gesteSelection(proxy) }
            .sensoryFeedback(.selection, trigger: evenementAimante)
            .modifier(Interactions(mode: mode,
                                   defilable: defilable,
                                   dureeVisible: duree ?? $dureeLocale,
                                   dureeAuDebut: $dureeAuDebutDuPincement,
                                   position: $positionDefilement))
            .accessibilityChartDescriptor(DescripteurJournee(journee: journee))
            .onChange(of: journee.debut, initial: true) { recentrer() }
            .onChange(of: dureeVisible) { recentrer() }
            .task(id: vitesseBord) { await defilerAuBord() }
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
            positionDefilement = nouvelle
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
        positionDefilement = min(max(debutFenetre, journee.debut), finJour.addingTimeInterval(-dureeVisible))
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
                let proche = evenementsAffiches.min {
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
    private func gesteSelection(_ proxy: ChartProxy) -> some Gesture {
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

    private var chart: some View {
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
            curseur
        }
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

    private var evenementsAffiches: [Journee.Evenement] {
        journee.evenements.filter { e in
            if case .seance = e { return false }
            return filtres.contains(e.filtre)
        }
    }

    @ChartContentBuilder
    private var reperesVerticaux: some ChartContent {
        if mode != .compact {
            ForEach(evenementsAffiches) { e in
                if !estLente(e) {
                    RuleMark(x: .value("Heure", e.date),
                             yStart: .value("Bas", Self.glyMin), yEnd: .value("Haut", glyMax))
                        .foregroundStyle(Symbole(e).couleur.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
        }
    }

    private func estLente(_ e: Journee.Evenement) -> Bool {
        if case .injection(let i) = e, i.type == .lente { return true }
        return false
    }

    @ChartContentBuilder
    private var symbolesSurCourbe: some ChartContent {
        ForEach(evenementsAffiches) { e in
            if let v = journee.glycemie(a: e.date) {
                let s = Symbole(e)
                PointMark(x: .value("Heure", e.date), y: .value("Glycémie", clamp(v)))
                    .symbol(s.forme)
                    .symbolSize(mode == .compact ? 30 : 60)
                    .foregroundStyle(s.couleur)
            }
        }
    }

    @ChartContentBuilder
    private var rangeesContent: some ChartContent {
        ForEach(placements) { p in
            let s = Symbole(p.evenement)
            PointMark(x: .value("Heure", p.evenement.date), y: .value("Rangée", p.y))
                .symbol(s.forme)
                .symbolSize(mode == .paysage ? 44 : 38)
                .foregroundStyle(s.couleur)
                .annotation(position: .trailing, alignment: .leading, spacing: 3) {
                    if let texte = p.texte {
                        Text(texte)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(s.couleurTexte)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
        }
    }

    /// Placement d'un événement dans sa rangée. En paysage, deux couloirs par
    /// rangée : une étiquette prend le premier libre ; sans couloir libre, le
    /// symbole reste mais sans texte (comme le rapport).
    private struct Placement: Identifiable {
        let evenement: Journee.Evenement
        let y: Double
        let texte: String?
        var id: UUID { evenement.id }
    }

    private var placements: [Placement] {
        guard mode != .compact else { return [] }
        // Points par seconde, estimés sur ~720 pt de tracé en paysage.
        let ptsParSeconde = largeurTrace / dureeVisible
        var finCouloirs: [Rangee: [Date]] = [:]
        return evenementsAffiches.compactMap { e in
            guard let r = Rangee(e) else { return nil }
            guard avecEtiquettes else { return Placement(evenement: e, y: centre(r), texte: nil) }
            let texte = Symbole(e).etiquette
            let largeur = TimeInterval(14 + Double(texte.count) * 5.6) / ptsParSeconde
            var couloirs = finCouloirs[r] ?? [.distantPast, .distantPast]
            let decalages = [hauteurRangee / 4, -hauteurRangee / 4]
            if let k = couloirs.firstIndex(where: { $0 < e.date }) {
                couloirs[k] = e.date.addingTimeInterval(largeur)
                finCouloirs[r] = couloirs
                return Placement(evenement: e, y: centre(r) + decalages[k], texte: texte)
            }
            return Placement(evenement: e, y: centre(r), texte: nil)
        }
    }

    // MARK: Courbe

    /// Tronçons de même zone, reliés entre eux (le dernier point d'un tronçon
    /// ouvre le suivant) et coupés aux trous capteur.
    private struct Troncon: Identifiable {
        let id: Int
        let points: [Journee.Point]
        let couleur: Color
    }

    private var troncons: [Troncon] {
        var res: [Troncon] = []
        var courant: [Journee.Point] = []
        var zone: Int?
        func zoneDe(_ v: Double) -> Int { v < seuils.hypoglycemie ? 0 : (v > seuils.hyperglycemie ? 2 : 1) }
        func couleur(_ z: Int) -> Color {
            [StatutGlycemie.bas, StatutGlycemie.cible, StatutGlycemie.haut][z]
        }
        func clore() {
            if let z = zone, !courant.isEmpty { res.append(.init(id: res.count, points: courant, couleur: couleur(z))) }
        }
        var precedent: Journee.Point?
        for p in journee.glycemies {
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

    @ChartContentBuilder
    private var courbe: some ChartContent {
        ForEach(troncons) { t in
            ForEach(t.points, id: \.date) { p in
                LineMark(x: .value("Heure", p.date), y: .value("Glycémie", clamp(p.valeur)),
                         series: .value("Tronçon", t.id))
                    .foregroundStyle(t.couleur)
                    .lineStyle(StrokeStyle(lineWidth: mode == .compact ? 1.8 : StyleGrapheGlycemie.epaisseurCourbe,
                                           lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
        }
        // Extrêmes étiquetés seulement hors de la cible : une journée calme
        // n'a pas besoin de chiffres sur la courbe (et le minimum venait
        // chevaucher le « 70 » de l'axe).
        if mode != .compact, let haut = journee.glycemies.max(by: { $0.valeur < $1.valeur }),
           haut.valeur > seuils.hyperglycemie {
            PointMark(x: .value("Heure", haut.date), y: .value("Glycémie", clamp(haut.valeur)))
                .symbolSize(0)
                .annotation(position: .top, spacing: 2) {
                    Text("\(Int(haut.valeur))").font(.caption2.bold()).foregroundStyle(couleurTexte(haut.valeur))
                }
        }
        if mode != .compact, let bas = journee.glycemies.min(by: { $0.valeur < $1.valeur }),
           bas.valeur < seuils.hypoglycemie {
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

    // MARK: IOB, épisodes, curseur

    @ChartContentBuilder
    private var iob: some ChartContent {
        ForEach(journee.iob, id: \.date) { p in
            AreaMark(x: .value("Heure", p.date),
                     yStart: .value("Base", yIOB(0)), yEnd: .value("IOB", yIOB(p.valeur)))
                .foregroundStyle(DomaineDiaviz.medications.couleur.opacity(0.22))
                .interpolationMethod(.monotone)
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

    @ChartContentBuilder
    private var curseur: some ChartContent {
        if let instant = selection?.wrappedValue {
            RuleMark(x: .value("Sélection", instant))
                .foregroundStyle(Color.primary)
                .lineStyle(StrokeStyle(lineWidth: 1))
            if let v = journee.glycemie(a: instant) {
                PointMark(x: .value("Sélection", instant), y: .value("Glycémie", clamp(v)))
                    .symbol(BasicChartSymbolShape.circle.strokeBorder(lineWidth: 2.5))
                    .symbolSize(110)
                    .foregroundStyle(Color.primary)
            }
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

private enum Rangee: Int, CaseIterable, Identifiable {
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

/// Forme, couleur et étiquette d'un événement — partagées par le graphique,
/// le panneau de sélection et le journal.
struct Symbole {
    let forme: AnyChartSymbolShape
    let couleur: Color
    let couleurTexte: Color
    let etiquette: String
    let titre: String

    init(_ e: Journee.Evenement) {
        let violet = DomaineDiaviz.medications.couleur
        switch e {
        case .repas(let r):
            forme = AnyChartSymbolShape(BasicChartSymbolShape.square)
            couleur = DomaineDiaviz.repas.couleur
            couleurTexte = couleur
            etiquette = "\(r.glucides) g" + (r.bolus.map { " · \(FormatJournee.dose($0)) U" } ?? "")
            titre = r.libelle
        case .injection(let i):
            switch i.type {
            case .lente:
                forme = AnyChartSymbolShape(BasicChartSymbolShape.triangle.strokeBorder(lineWidth: 2))
                etiquette = "Lente \(FormatJournee.dose(i.dose)) U"
                titre = "Insuline lente"
            case .correction:
                forme = AnyChartSymbolShape(BasicChartSymbolShape.triangle)
                etiquette = "Corr. \(FormatJournee.dose(i.dose)) U"
                titre = "Correction"
            case .bolus:
                forme = AnyChartSymbolShape(BasicChartSymbolShape.triangle)
                etiquette = "Bolus \(FormatJournee.dose(i.dose)) U"
                titre = "Bolus"
            }
            couleur = violet
            couleurTexte = violet
        case .resucrage(let r):
            forme = AnyChartSymbolShape(BasicChartSymbolShape.circle)
            couleur = DomaineDiaviz.resucrage.couleur
            couleurTexte = couleur
            etiquette = "\(r.glucides) g" + (r.verdict.map { " · \($0.libelle)" } ?? "")
            titre = "Resucrage"
        case .reglage(let r):
            forme = AnyChartSymbolShape(BasicChartSymbolShape.diamond.strokeBorder(lineWidth: 1.8))
            couleur = Color(.label)
            couleurTexte = Color(.label)
            etiquette = "\(r.libelle) \(r.avant) → \(r.apres)"
            titre = "Réglage modifié"
        case .seance(let s):
            forme = AnyChartSymbolShape(BasicChartSymbolShape.circle)
            couleur = DomaineDiaviz.sport.couleur
            couleurTexte = couleur
            etiquette = "\(s.type.rawValue) \(s.dureeMinutes) min"
            titre = s.type.rawValue
        }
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
