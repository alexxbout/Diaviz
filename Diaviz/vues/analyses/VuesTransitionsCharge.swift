//
//  VuesTransitionsCharge.swift
//  diaviz
//

import SwiftUI

// MARK: - Formats

/// Libellés de la page « Charge et glycémie ». Vouvoiement, faits datés,
/// jamais le nombre brut de charge.
enum FormatTransition {
    static let locale = Locale(identifier: "fr_FR")

    static func date(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }

    static func heure(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return "\(c.hour ?? 0) h \(String(format: "%02d", c.minute ?? 0))"
    }

    static func nombre(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    static func ecart(_ e: Double) -> String {
        let pct = Int((e * 100).rounded())
        if pct == 0 { return "0 %" }
        return "\(pct > 0 ? "+" : "\u{2212}")\(abs(pct)) %"
    }

    static func mgdl(_ v: Int) -> String {
        "\(v > 0 ? "+" : v < 0 ? "\u{2212}" : "")\(abs(v)) mg/dL"
    }

    static func dose(_ v: Double?) -> String {
        v.map(CalculSuiviReglages.Format.dose) ?? "—"
    }

    static func valeur(_ v: Double?, _ r: ReglageSuivi) -> String {
        guard let v else { return "—" }
        switch r {
        case .lente:               return dose(v)
        case .ratio, .ratioSport:  return "1 U / \(nombre(v)) g"
        }
    }

    static func nom(_ r: ReglageSuivi) -> String {
        switch r {
        case .lente:              "Lente"
        case .ratio(.unique):     "Ratio"
        case .ratio(.matin):      "Matin"
        case .ratio(.midi):       "Midi"
        case .ratio(.gouter):     "Goûter"
        case .ratio(.soir):       "Ratio du soir"
        case .ratioSport(let t):  t
        }
    }

    static func compte(_ n: Int, _ mot: String) -> String { CalculSuiviReglages.Format.compte(n, mot) }

    static func duree(jours: Int) -> String {
        jours >= 14 ? "\(Int((Double(jours) / 7).rounded())) sem." : compte(jours, "jour")
    }

    static func ordinal(_ n: Int) -> String { n == 1 ? "1er" : "\(n)e" }
    static func ordinalFeminin(_ n: Int) -> String { n == 1 ? "1re" : "\(n)e" }

    static func jourDe(_ date: Date, depuis debut: Date) -> Int {
        let cal = Calendar.current
        return (cal.dateComponents([.day], from: cal.startOfDay(for: debut), to: cal.startOfDay(for: date)).day ?? 0) + 1
    }

    static func sens(_ s: SensTransition) -> String { s == .hausse ? "Hausse" : "Baisse" }

    static func changement(_ c: ChangementReglageDate) -> String {
        let nom = nom(c.reglage)
        guard let nouvelle = c.nouvelle else { return "\(nom) retiré" }
        let n: String
        switch c.reglage {
        case .lente:              n = dose(nouvelle)
        case .ratio, .ratioSport: n = "1 U / \(nombre(nouvelle)) g"
        }
        guard let ancienne = c.ancienne else { return "\(nom) → \(n)" }
        switch c.reglage {
        case .lente:              return "\(nom) \(nombre(ancienne)) → \(n)"
        case .ratio, .ratioSport: return "\(nom) \(nombre(ancienne)) → \(nombre(nouvelle)) g"
        }
    }

    static func couleur(_ n: NatureFrise) -> Color {
        switch n {
        case .hausse:          .orange
        case .baisse:          .blue.opacity(0.55)
        case .stable:          Color(.systemGray3)
        case .debutHistorique: Color(.systemGray5)
        }
    }

    static func libelle(_ n: NatureFrise) -> String {
        switch n {
        case .hausse:          "Hausse"
        case .baisse:          "Baisse"
        case .stable:          "Stable"
        case .debutHistorique: "Début de l'historique"
        }
    }

    static func titreNuit(_ d: Date) -> String {
        let cal = Calendar.current
        let lendemain = cal.date(byAdding: .day, value: 1, to: d) ?? d
        let memeMois = cal.component(.month, from: d) == cal.component(.month, from: lendemain)
        let debut = memeMois ? "\(cal.component(.day, from: d))" : date(d)
        return "Nuit du \(debut) au \(date(lendemain))"
    }
}

// MARK: - Pastille

/// Un point de « Au jour le jour » : couleurs des capteurs (vert en cible,
/// jaune pic, rouge hypo), pointillé pour l'observation et l'écarté.
struct PastilleNature: View {
    let nature: NaturePoint
    var taille: CGFloat = 12

    var body: some View {
        Group {
            switch nature {
            case .enCible:     Circle().fill(Color.green)
            case .pic:         Circle().fill(Color.yellow)
            case .hypo:        Circle().fill(Color.red)
            case .observation: Circle().strokeBorder(Color.blue, style: StrokeStyle(lineWidth: 2, dash: [2.5, 2]))
            case .ecarte:      Circle().strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 2, dash: [2.5, 2]))
            }
        }
        .frame(width: taille, height: taille)
        .accessibilityHidden(true)
    }
}

struct LegendePastilles: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { contenu }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) { element(.enCible, "En cible"); element(.pic, "Pic ou dérive"); element(.hypo, "Hypo") }
                HStack(spacing: 12) { element(.observation, "Nouvelle dose"); element(.ecarte, "Écarté") }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
    }

    @ViewBuilder private var contenu: some View {
        element(.enCible, "En cible")
        element(.pic, "Pic ou dérive")
        element(.hypo, "Hypo")
        element(.observation, "Nouvelle dose")
        element(.ecarte, "Écarté")
    }

    private func element(_ n: NaturePoint, _ texte: String) -> some View {
        HStack(spacing: 4) { PastilleNature(nature: n, taille: 10); Text(texte) }.fixedSize()
    }
}

// MARK: - En ce moment

/// Teintes de la carte : une couleur par nature de période (orange hausse,
/// bleu baisse — paire lisible par la plupart des daltonismes), la période
/// en cours sans couleur propre.
enum TeintesCharge {
    static let seance = Color(red: 0.76, green: 0.37, blue: 0.0)
    static let barre = Color.orange
    static let reglage = Color.blue

    static func fond(_ n: NatureFrise) -> Color {
        switch n {
        case .hausse:                  Color.orange.opacity(0.18)
        case .baisse:                  Color.blue.opacity(0.14)
        case .stable, .debutHistorique: Color(.systemGray6)
        }
    }

    static func texte(_ n: NatureFrise) -> Color {
        switch n {
        case .hausse:                  Color(red: 0.63, green: 0.32, blue: 0.04)
        case .baisse:                  Color(red: 0.12, green: 0.36, blue: 0.66)
        case .stable, .debutHistorique: Color.secondary
        }
    }
}

/// Vue de la frise choisie : barres par jour ou calendrier.
enum VueFriseCharge: String, CaseIterable {
    case jours, calendrier
    var libelle: String { self == .jours ? "Jours" : "Calendrier" }
}

struct CarteEnCeMoment: View {
    let suivi: SyntheseSuiviCharge?

    /// Préférence d'affichage propre à l'appareil, pas une saisie.
    @AppStorage("chargeEtGlycemie.vueFrise") private var vue: VueFriseCharge = .jours
    @State private var jourChoisi: Date?
    @Environment(\.accessibilityReduceMotion) private var reduireAnimations

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let suivi {
                contenu(suivi.transitions)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Lecture d'Apple Santé…").foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
    }

    static func titre(_ t: SyntheseTransitions) -> String {
        switch t.enCours?.sens {
        case .hausse?: "Reprise d'activité"
        case .baisse?: "Baisse d'activité"
        case nil:      t.comparaison == nil ? "Pas encore de recul" : "Activité stable"
        }
    }

    static func sousTitre(_ t: SyntheseTransitions) -> String? {
        guard let depuis = t.depuis else { return nil }
        let jours = FormatTransition.jourDe(Date(), depuis: depuis)
        if t.enCours != nil {
            return "Depuis le \(FormatTransition.date(depuis)) · \(FormatTransition.ordinal(jours)) jour"
        }
        return "Depuis le \(FormatTransition.date(depuis)) · \(FormatTransition.duree(jours: jours))"
    }

    private func icone(_ t: SyntheseTransitions) -> (nom: String, couleur: Color) {
        switch t.enCours?.sens {
        case .hausse?: ("arrow.up", .orange)
        case .baisse?: ("arrow.down", .blue)
        case nil:      t.comparaison == nil ? ("hourglass", .secondary) : ("equal", .secondary)
        }
    }

    /// Chiffre principal : un fait, pas un pourcentage (un % sur une base
    /// faible explose et bouge au fil de la journée).
    static func faitPrincipal(_ c: ComparaisonActuelle, enTransition: Bool) -> (titre: String, detail: String) {
        let seances = FormatTransition.compte(c.courant.seances, "séance")
        let titre = enTransition
            ? "\(seances) en \(FormatTransition.compte(c.courant.jours, "jour"))"
            : "\(seances) sur \(FormatTransition.compte(c.courant.jours, "jour"))"
        let parSemaine = FormatTransition.nombre(c.avant.seancesParSemaine)
        let detail = enTransition
            ? "contre \(parSemaine) par semaine du \(FormatTransition.date(c.avant.debut)) au \(FormatTransition.date(c.avant.dernierJour(.current)))"
            : "contre \(parSemaine) par semaine les \(FormatTransition.compte(c.avant.jours, "jour")) d'avant"
        return (titre, detail)
    }

    @ViewBuilder
    private func contenu(_ t: SyntheseTransitions) -> some View {
        let i = icone(t)
        HStack(spacing: 12) {
            Image(systemName: i.nom)
                .font(.title3.weight(.semibold))
                .foregroundStyle(i.couleur)
                .frame(width: 44, height: 44)
                .background(i.couleur.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.titre(t)).font(.headline)
                if let sous = Self.sousTitre(t) {
                    Text(sous).font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Il faut \(CalculTransitionsCharge.avantMinimumJours + CalculTransitionsCharge.joursRecentsHausse) jours d'activité enregistrée pour comparer.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        if let c = t.comparaison {
            let fait = Self.faitPrincipal(c, enTransition: t.enCours != nil)
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                Text(fait.titre).font(.title2.bold())
                Text(fait.detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if c.historiqueCourt {
                Text("Comparaison sur \(FormatTransition.compte(c.avant.jours, "jour")) seulement : votre historique commence le \(FormatTransition.date(c.avant.debut)).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if !t.joursHorizon.isEmpty {
            Picker("Affichage", selection: $vue) {
                ForEach(VueFriseCharge.allCases, id: \.self) { Text($0.libelle).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.top, 4)

            let tous = t.joursHorizon
            let index = jourChoisi.flatMap { j in tous.firstIndex { $0.jour == j } } ?? tous.count - 1
            let page = PageFrise.contenant(index, vue: vue, jours: tous)
            NavigationPeriode(
                libelle: page.libelle,
                vue: vue,
                precedente: page.debut > 0 ? { choisir(tous[page.debut - 1].jour) } : nil,
                suivante: page.fin + 1 < tous.count ? { choisir(tous[PageFrise.contenant(page.fin + 1, vue: vue, jours: tous).fin].jour) } : nil
            )
            let joursPage = Array(tous[page.debut...page.fin])
            Group {
                switch vue {
                case .jours:
                    VisuelJoursCharge(jours: joursPage, choisi: tous[index].jour, finAujourdhui: page.fin == tous.count - 1, choisir: choisir)
                case .calendrier:
                    VisuelCalendrierCharge(jours: joursPage, mois: tous[index].jour, choisi: tous[index].jour, choisir: choisir)
                }
            }
            .transaction { $0.animation = nil }
            DetailJourCharge(
                jour: tous[index],
                enCours: t.enCours != nil && tous[index].jour >= (t.enCours?.debut ?? .distantFuture),
                precedent: index > 0 ? { choisir(tous[index - 1].jour) } : nil,
                suivant: index + 1 < tous.count ? { choisir(tous[index + 1].jour) } : nil
            )
        }
    }

    private func choisir(_ jour: Date) {
        jourChoisi = jour
    }
}

/// Page affichée de la frise : 31 jours (vue Jours), un mois (Calendrier).
/// La page suit toujours le jour choisi : changer de période choisit son
/// dernier jour, et les flèches du détail passent d'une page à l'autre.
struct PageFrise: Equatable {
    /// Index inclus dans les jours de l'horizon.
    let debut: Int
    let fin: Int
    let libelle: String

    static let joursParPage = CalculTransitionsCharge.joursFrise

    static func contenant(_ index: Int, vue: VueFriseCharge, jours: [JourFrise]) -> PageFrise {
        let dernier = jours.count - 1
        switch vue {
        case .jours:
            // Pages de 31 jours comptées depuis aujourd'hui ; la plus
            // ancienne est calée sur le premier jour pour rester pleine.
            let rang = (dernier - index) / joursParPage
            var fin = dernier - rang * joursParPage
            var debut = fin - joursParPage + 1
            if debut < 0 { debut = 0; fin = min(joursParPage - 1, dernier) }
            let texte = "\(FormatTransition.date(jours[debut].jour)) – \(fin == dernier ? "aujourd'hui" : FormatTransition.date(jours[fin].jour))"
            return PageFrise(debut: debut, fin: fin, libelle: texte)
        case .calendrier:
            let cal = Calendar.current
            let jour = jours[index].jour
            let debut = jours.firstIndex { cal.isDate($0.jour, equalTo: jour, toGranularity: .month) } ?? index
            let fin = jours.lastIndex { cal.isDate($0.jour, equalTo: jour, toGranularity: .month) } ?? index
            let mois = jour.formatted(.dateTime.month(.wide).year().locale(FormatTransition.locale))
            return PageFrise(debut: debut, fin: fin, libelle: mois.prefix(1).uppercased() + mois.dropFirst())
        }
    }
}

/// Période affichée et flèches pour remonter dans le temps.
struct NavigationPeriode: View {
    let libelle: String
    let vue: VueFriseCharge
    let precedente: (() -> Void)?
    let suivante: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            fleche("chevron.left", vue == .jours ? "31 jours précédents" : "Mois précédent", action: precedente)
            Text(libelle)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            fleche("chevron.right", vue == .jours ? "31 jours suivants" : "Mois suivant", action: suivante)
        }
        .padding(.horizontal, -12)
    }

    private func fleche(_ symbole: String, _ libelle: String, action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            Image(systemName: symbole)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(action == nil ? Color.secondary.opacity(0.4) : Color.accentColor)
        .disabled(action == nil)
        .accessibilityLabel(libelle)
    }
}

// MARK: - Vue par jours

/// Une barre par jour (minutes de séance, marche en gris), fond de la
/// période, trait pointillé quand la lente ou un ratio a changé.
///
/// Un jour fait une dizaine de points de large : trop petit pour être
/// touché seul. Toute la zone du graphique sert donc de cible — toucher ou
/// glisser le doigt choisit le jour sous le doigt (comme Santé ou Bourse) ;
/// un glissement surtout vertical laisse défiler la page. VoiceOver change
/// de jour par balayage vertical.
struct VisuelJoursCharge: View {
    let jours: [JourFrise]
    let choisi: Date?
    /// La page finit aujourd'hui : « En cours » et « Auj. » à droite.
    var finAujourdhui = true
    let choisir: (Date) -> Void

    private let hauteur: CGFloat = 96

    private var maxMinutes: Double {
        max(jours.map { max($0.minutesSeances, $0.minutesMarche) }.max() ?? 0, 60)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            libellesPeriodes.frame(height: 14)
            HStack(spacing: 0) {
                ForEach(jours) { j in colonne(j) }
            }
            .frame(height: hauteur)
            .overlay(alignment: .bottom) { Rectangle().fill(Color(.separator)).frame(height: 1) }
            .overlay {
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Rectangle())
                        .simultaneousGesture(
                            SpatialTapGesture().onEnded { choisir(x: $0.location.x, largeur: geo.size.width) }
                        )
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 6).onChanged { v in
                                guard abs(v.translation.width) > abs(v.translation.height) else { return }
                                choisir(x: v.location.x, largeur: geo.size.width)
                            }
                        )
                }
            }
            .sensoryFeedback(.selection, trigger: choisi)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Charge jour par jour")
            .accessibilityValue(jourChoisi.map(DetailJourCharge.resumeAccessible) ?? "")
            .accessibilityHint("Balayez vers le haut ou le bas pour changer de jour.")
            .accessibilityAdjustableAction { direction in
                guard let index = indexChoisi else { return }
                switch direction {
                case .increment: if index + 1 < jours.count { choisir(jours[index + 1].jour) }
                case .decrement: if index > 0 { choisir(jours[index - 1].jour) }
                @unknown default: break
                }
            }
            dates.frame(height: 14)
            HStack(spacing: 12) {
                HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(TeintesCharge.barre).frame(width: 7, height: 11); Text("Séance") }
                HStack(spacing: 5) { RoundedRectangle(cornerRadius: 1).fill(Color(.systemGray3)).frame(width: 7, height: 6); Text("Marche") }
                HStack(spacing: 5) { TraitPointille().stroke(TeintesCharge.reglage, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: 2, height: 11); Text("Réglage modifié") }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
        }
    }

    private var indexChoisi: Int? { jours.firstIndex { $0.jour == choisi } }
    private var jourChoisi: JourFrise? { indexChoisi.map { jours[$0] } }

    private func choisir(x: CGFloat, largeur: CGFloat) {
        guard !jours.isEmpty, largeur > 0 else { return }
        let index = min(max(Int(x / (largeur / CGFloat(jours.count))), 0), jours.count - 1)
        if jours[index].jour != choisi { choisir(jours[index].jour) }
    }

    private func colonne(_ j: JourFrise) -> some View {
        let estChoisi = j.jour == choisi
        let hSeance = CGFloat(j.minutesSeances / maxMinutes) * (hauteur - 12)
        let hMarche = CGFloat(j.minutesMarche / maxMinutes) * (hauteur - 12) * 0.6
        return ZStack(alignment: .bottom) {
                Rectangle().fill(TeintesCharge.fond(j.nature))
                if !j.changements.isEmpty {
                    TraitPointille()
                        .stroke(TeintesCharge.reglage.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                        .frame(width: 2)
                        .padding(.top, 4)
                }
                if j.minutesSeances > 0 {
                    UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2)
                        .fill(estChoisi ? TeintesCharge.seance : TeintesCharge.barre)
                        .frame(height: max(hSeance, 4))
                        .padding(.horizontal, 1.5)
                } else if j.minutesMarche > 0 {
                    UnevenRoundedRectangle(topLeadingRadius: 1, topTrailingRadius: 1)
                        .fill(Color(.systemGray3))
                        .frame(height: max(hMarche, 3))
                        .padding(.horizontal, 1.5)
                }
            }
            .overlay {
                if estChoisi { Rectangle().strokeBorder(Color.accentColor, lineWidth: 2) }
            }
    }

    /// Nom de chaque période au-dessus de son début ; la période en cours
    /// calée à droite.
    private var libellesPeriodes: some View {
        GeometryReader { geo in
            let largeur = geo.size.width / CGFloat(max(jours.count, 1))
            let segments = SegmentsFrise.segments(jours)
            ZStack(alignment: .topLeading) {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, s in
                    let dernier = index == segments.count - 1
                    let texte = Text(dernier && finAujourdhui && s.nature != .stable && s.nature != .debutHistorique ? "En cours" : FormatTransition.libelle(s.nature))
                        .font(.caption2.weight(dernier ? .semibold : .regular))
                        .foregroundStyle(TeintesCharge.texte(s.nature))
                    if dernier {
                        texte.frame(width: geo.size.width, alignment: .trailing)
                    } else if CGFloat(s.longueur) * largeur >= 44 {
                        texte.offset(x: CGFloat(s.debut) * largeur)
                    }
                }
            }
        }
    }

    private var dates: some View {
        HStack {
            if let premier = jours.first { Text(FormatTransition.date(premier.jour)) }
            Spacer()
            if finAujourdhui {
                Text("Auj.").fontWeight(.semibold).foregroundStyle(.primary)
            } else if let dernier = jours.last {
                Text(FormatTransition.date(dernier.jour))
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

/// Suites de jours de même nature (index de début, longueur).
enum SegmentsFrise {
    static func segments(_ jours: [JourFrise]) -> [(nature: NatureFrise, debut: Int, longueur: Int)] {
        var resultat: [(nature: NatureFrise, debut: Int, longueur: Int)] = []
        for (i, j) in jours.enumerated() {
            if let dernier = resultat.last, dernier.nature == j.nature {
                resultat[resultat.count - 1].longueur += 1
            } else {
                resultat.append((j.nature, i, 1))
            }
        }
        return resultat
    }
}

nonisolated struct TraitPointille: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}

// MARK: - Calendrier

/// Semaines du lundi au dimanche. Dans chaque case, un élément par étage :
/// le numéro du jour (rond orange plein un jour de séance), puis un point
/// bleu si un réglage a changé. Le fond donne la période.
struct VisuelCalendrierCharge: View {
    let jours: [JourFrise]
    /// Un jour du mois affiché.
    let mois: Date
    let choisi: Date?
    let choisir: (Date) -> Void

    private let colonnes = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var cases: [(date: Date, jour: JourFrise?)] {
        var cal = Calendar.current
        cal.firstWeekday = 2
        // Semaines entières du mois : les jours hors du mois, ou hors de
        // l'historique, restent en gris sans être touchables.
        guard let intervalle = cal.dateInterval(of: .month, for: mois),
              let debut = cal.dateInterval(of: .weekOfYear, for: intervalle.start)?.start,
              let finSemaine = cal.dateInterval(of: .weekOfYear, for: intervalle.end.addingTimeInterval(-1))?.end else { return [] }
        let parJour = Dictionary(jours.map { ($0.jour, $0) }, uniquingKeysWith: { a, _ in a })
        var resultat: [(Date, JourFrise?)] = []
        var d = debut
        while d < finSemaine {
            resultat.append((d, parJour[cal.startOfDay(for: d)]))
            d = cal.date(byAdding: .day, value: 1, to: d) ?? finSemaine
        }
        return resultat
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: colonnes, spacing: 4) {
                ForEach(["L", "M", "M", "J", "V", "S", "D"].indices, id: \.self) { i in
                    Text(["L", "M", "M", "J", "V", "S", "D"][i])
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(cases, id: \.date) { c in cellule(date: c.date, jour: c.jour) }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { legende }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) { legendeFond(.hausse, "Hausse"); legendeFond(.baisse, "Baisse") }
                    HStack(spacing: 12) { legendeSeance; legendeReglage }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var legende: some View {
        legendeFond(.hausse, "Hausse")
        legendeFond(.baisse, "Baisse")
        legendeSeance
        legendeReglage
    }

    private func legendeFond(_ n: NatureFrise, _ texte: String) -> some View {
        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(TeintesCharge.fond(n)).frame(width: 12, height: 12); Text(texte) }.fixedSize()
    }

    private var legendeSeance: some View {
        HStack(spacing: 5) { Circle().fill(TeintesCharge.seance).frame(width: 12, height: 12); Text("Séance") }.fixedSize()
    }

    private var legendeReglage: some View {
        HStack(spacing: 5) { Circle().fill(TeintesCharge.reglage).frame(width: 5, height: 5); Text("Réglage modifié") }.fixedSize()
    }

    @ViewBuilder
    private func cellule(date: Date, jour: JourFrise?) -> some View {
        let numero = "\(Calendar.current.component(.day, from: date))"
        if let jour {
            let estChoisi = jour.jour == choisi
            let estAujourdhui = Calendar.current.isDateInToday(jour.jour)
            let seance = !jour.seances.isEmpty || jour.minutesSeances > 0
            Button { choisir(jour.jour) } label: {
                VStack(spacing: 3) {
                    Text(numero)
                        .font(.footnote.weight(seance || estAujourdhui ? .semibold : .regular))
                        .foregroundStyle(seance ? Color.white : Color.primary)
                        .frame(width: 28, height: 28)
                        .background { if seance { Circle().fill(TeintesCharge.seance) } }
                        .overlay { if estAujourdhui { Circle().strokeBorder(Color.primary, lineWidth: 2).padding(-2) } }
                    Circle()
                        .fill(jour.changements.isEmpty ? Color.clear : TeintesCharge.reglage)
                        .frame(width: 5, height: 5)
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .padding(.top, 2)
                .background(TeintesCharge.fond(jour.nature), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    if estChoisi {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: estChoisi)
            .accessibilityLabel(DetailJourCharge.resumeAccessible(jour))
            .accessibilityAddTraits(estChoisi ? .isSelected : [])
        } else {
            Text(numero)
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Détail d'un jour

struct DetailJourCharge: View {
    let jour: JourFrise
    let enCours: Bool
    /// Jour précédent / suivant — `nil` en bout de frise.
    var precedent: (() -> Void)? = nil
    var suivant: (() -> Void)? = nil

    static func titre(_ d: Date) -> String {
        let texte = d.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(FormatTransition.locale))
        return texte.prefix(1).uppercased() + texte.dropFirst()
    }

    static func seances(_ j: JourFrise) -> String {
        guard !j.seances.isEmpty else { return j.minutesSeances > 0 ? DureeActivite.texte(j.minutesSeances) : "Aucune" }
        return j.seances.map { "\($0.type) · \(DureeActivite.texte(Double($0.minutes)))" }.joined(separator: ", ")
    }

    static func resumeAccessible(_ j: JourFrise) -> String {
        var parties = [titre(j.jour), FormatTransition.libelle(j.nature)]
        if !j.seances.isEmpty || j.minutesSeances > 0 { parties.append("séance : \(seances(j))") }
        if !j.changements.isEmpty { parties.append(j.changements.map(FormatTransition.changement).joined(separator: ", ")) }
        return parties.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                fleche("chevron.left", "Jour précédent", action: precedent)
                VStack(spacing: 1) {
                    Text(Self.titre(jour.jour)).font(.subheadline.weight(.semibold))
                    Text(enCours && jour.nature == .hausse ? "Hausse en cours" : enCours && jour.nature == .baisse ? "Baisse en cours" : FormatTransition.libelle(jour.nature))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TeintesCharge.texte(jour.nature))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                fleche("chevron.right", "Jour suivant", action: suivant)
            }
            .padding(.bottom, 2)
            ligne("Séance", Self.seances(jour))
            if jour.minutesMarche >= 1 { ligne("Marche soutenue", DureeActivite.texte(jour.minutesMarche)) }
            ligne("Resucrages", "\(jour.resucrages)")
            ligne("Hypos", "\(jour.hypos)")
            ligne("Lente", FormatTransition.dose(jour.lente))
            ForEach(jour.changements) { c in
                ligne("Réglage modifié", FormatTransition.changement(c), accent: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.tertiarySystemFill).opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func fleche(_ symbole: String, _ libelle: String, action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            Image(systemName: symbole)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(action == nil ? Color.secondary.opacity(0.4) : Color.accentColor)
        .disabled(action == nil)
        .accessibilityLabel(libelle)
    }

    private func ligne(_ titre: String, _ valeur: String, accent: Bool = false) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text(titre)
                Spacer(minLength: 8)
                Text(valeur)
                    .foregroundStyle(accent ? TeintesCharge.reglage : Color.secondary)
                    .fontWeight(accent ? .semibold : .regular)
                    .multilineTextAlignment(.trailing)
            }
            .font(.subheadline)
            .foregroundStyle(accent ? TeintesCharge.reglage : Color.primary)
            .padding(.vertical, 8)
        }
    }
}

// MARK: - Tableau avant / maintenant

/// Une ligne par mesure : la valeur actuelle en gras à droite, l'avant en
/// petit dessous. La période d'avant est datée une fois, au-dessus.
struct TableauComparaison: View {
    let comparaison: ComparaisonActuelle
    let enCours: TransitionCharge?
    var joursFrise: [JourFrise] = []

    var body: some View {
        let c = comparaison
        VStack(alignment: .leading, spacing: 8) {
            SousTitreSectionEpisode(texte: "Comparé au \(FormatTransition.date(c.avant.debut)) → \(FormatTransition.date(c.avant.dernierJour(.current))).")
            ListeEpisode {
                ligne("Séances",
                      "\(c.courant.seances) en \(FormatTransition.compte(c.courant.jours, "jour"))",
                      "avant : \(FormatTransition.nombre(c.avant.seancesParSemaine)) par semaine")
                ligne("Lente", FormatTransition.dose(c.lenteActuelle), avantLente)
                ligne("Resucrages",
                      "\(FormatTransition.nombre(c.courant.resucragesParJour)) par jour",
                      "avant : \(FormatTransition.nombre(c.avant.resucragesParJour)) par jour")
                ligne("Hypos",
                      "\(c.courant.hypos) en \(FormatTransition.compte(c.courant.jours, "jour"))",
                      "avant : \(FormatTransition.nombre(Double(c.avant.hypos) / Double(max(c.avant.jours, 1)) * 7)) par semaine")
            }
        }
    }

    private var avantLente: String {
        let c = comparaison
        var texte = "avant : \(FormatTransition.dose(c.lenteAvant))"
        if let changement = joursFrise.filter({ $0.jour >= c.courant.debut }).flatMap(\.changements).last(where: { $0.reglage == .lente }) {
            texte += " · changée le \(FormatTransition.date(changement.date))"
        }
        return texte
    }

    private func ligne(_ titre: String, _ valeur: String, _ avant: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(titre)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(valeur).font(.body.weight(.semibold)).monospacedDigit()
                Text(avant).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Au jour le jour

struct SectionJourLeJour: View {
    let suivi: SyntheseSuiviCharge

    var body: some View {
        let lignes = suivi.lignes
        let coucher = lignes.filter { $0.reglage == .lente || $0.reglage == .ratio(.soir) }
        let journee = lignes.filter {
            if case .ratio(let m) = $0.reglage { return m != .soir }
            return false
        }
        let sport = lignes.filter {
            if case .ratioSport = $0.reglage { return true }
            return false
        }
        VStack(alignment: .leading, spacing: 6) {
            groupe("Au coucher", coucher)
            groupe("Journée", journee)
            groupe("Après le sport", sport)
            LegendePastilles().padding(.top, 4)
        }
    }

    @ViewBuilder
    private func groupe(_ titre: String, _ lignes: [LigneSuivi]) -> some View {
        if !lignes.isEmpty {
            Text(titre)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.top, 8)
            ListeEpisode {
                ForEach(lignes) { ligne in
                    if ligne.reglage == .lente {
                        NavigationLink { PageLenteSuivi(suivi: suivi) } label: { contenu(ligne, chevron: true) }
                            .buttonStyle(.plain)
                    } else {
                        contenu(ligne, chevron: false)
                    }
                }
            }
        }
    }

    private func contenu(_ ligne: LigneSuivi, chevron: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(FormatTransition.nom(ligne.reglage))
                if ligne.points.isEmpty {
                    Text(ligne.reglage == .lente
                         ? "Aucune nuit analysée depuis le \(FormatTransition.date(suivi.debutSuivi))"
                         : "Aucun repas depuis le \(FormatTransition.date(suivi.debutSuivi))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 5) {
                        ForEach(Array(ligne.points.enumerated()), id: \.offset) { _, n in PastilleNature(nature: n) }
                        if let resume = ligne.resume {
                            Text(resume)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .padding(.leading, 3)
                        }
                    }
                }
            }
            Spacer(minLength: 8)
            Text(FormatTransition.valeur(ligne.valeur, ligne.reglage))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - La dernière hausse comparable

struct SectionTransitionReference: View {
    let suivi: SyntheseSuiviCharge

    static func titre(_ t: SyntheseTransitions) -> String {
        guard let enCours = t.enCours else { return "La dernière transition" }
        return enCours.sens == .hausse ? "La dernière hausse comparable" : "La dernière baisse comparable"
    }

    static func sousTitre(_ t: SyntheseTransitions) -> String? {
        guard let enCours = t.enCours else { return nil }
        return enCours.sens == .hausse
            ? "La dernière fois que votre activité est montée à ce niveau."
            : "La dernière fois que votre activité est descendue à ce niveau."
    }

    var body: some View {
        let t = suivi.transitions
        if let ref = t.reference {
            ListeEpisode {
                LigneEpisode(
                    titre: "\(FormatTransition.sens(ref.sens)) du \(FormatTransition.date(ref.debut))",
                    sousTitre: "De \(FormatTransition.nombre(ref.avant.seancesParSemaine)) à \(FormatTransition.nombre(ref.pendant.seancesParSemaine)) séances / sem. · \(FormatTransition.duree(jours: ref.pendant.jours))"
                )
                ForEach(LignesChangements.lignes(ref), id: \.titre) { l in
                    LigneEpisode(icone: l.inconnue ? ("circle.dashed", .secondary) : nil, titre: l.titre, sousTitre: l.detail)
                }
                if ref.changements.isEmpty {
                    LigneEpisode(titre: "Réglages", sousTitre: "Aucun changement de lente ni de ratio")
                } else if let jour = ref.jourDernierChangement(.current) {
                    LigneEpisode(titre: "Dernier changement", sousTitre: "au \(FormatTransition.ordinal(jour)) jour")
                }
                if !ref.semaines.isEmpty {
                    LigneEpisode(titre: "Hypos", sousTitre: ref.semaines.prefix(2).map {
                        "\($0.hypos) la \(FormatTransition.ordinalFeminin($0.rang)) semaine"
                    }.joined(separator: ", "))
                }
                NavigationLink { PageTransitionCharge(transition: ref, suivi: suivi) } label: {
                    HStack {
                        Text(ref.sens == .hausse ? "Voir cette hausse" : "Voir cette baisse").foregroundStyle(Color.accentColor)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } else if let enCours = t.enCours {
            let dejaVu = t.passees.contains { $0.sens == enCours.sens }
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "circle.dashed").font(.title3).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(dejaVu
                         ? "Aucune \(enCours.sens == .hausse ? "hausse" : "baisse") à ce niveau pour l'instant"
                         : "Première \(enCours.sens == .hausse ? "hausse" : "baisse") enregistrée")
                        .font(.body.weight(.semibold))
                    Text("Ce que vous ajustez ces jours-ci sera retrouvé ici la prochaine fois.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCarte()
        }
    }
}

/// Changements d'une transition regroupés par réglage : première ancienne
/// valeur → dernière nouvelle valeur, au jour du premier changement.
enum LignesChangements {
    struct Ligne { let titre: String; let detail: String; let inconnue: Bool }

    static func lignes(_ t: TransitionCharge) -> [Ligne] {
        let groupes = Dictionary(grouping: t.changements, by: \.reglage)
        return groupes.keys.sorted { $0.rangAffichage < $1.rangAffichage }.compactMap { reglage in
            guard let liste = groupes[reglage]?.sorted(by: { $0.date < $1.date }),
                  let premier = liste.first, let dernier = liste.last else { return nil }
            let jour = FormatTransition.ordinal(FormatTransition.jourDe(premier.date, depuis: t.debut))
            guard let ancienne = premier.ancienne else {
                return Ligne(titre: FormatTransition.nom(reglage), detail: "Valeur précédente non enregistrée, au \(jour) jour", inconnue: true)
            }
            let valeurs = ([ancienne] + liste.compactMap(\.nouvelle)).map(FormatTransition.nombre)
            let unite = reglage == .lente ? " U" : " g"
            let pas = liste.count > 1 ? "du \(jour) au \(FormatTransition.ordinal(FormatTransition.jourDe(dernier.date, depuis: t.debut))) jour" : "au \(jour) jour"
            return Ligne(titre: FormatTransition.nom(reglage), detail: valeurs.joined(separator: " → ") + unite + ", " + pas, inconnue: false)
        }
    }
}

// MARK: - Transitions précédentes

struct SectionTransitionsPrecedentes: View {
    let suivi: SyntheseSuiviCharge

    var body: some View {
        let passees = suivi.transitions.passees
        if passees.isEmpty {
            Text("Aucune pour l'instant.")
                .foregroundStyle(.secondary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCarte()
        } else {
            ListeEpisode {
                ForEach(passees) { t in
                    NavigationLink { PageTransitionCharge(transition: t, suivi: suivi) } label: {
                        LigneEpisode(
                            titre: "\(FormatTransition.sens(t.sens)) · \(FormatTransition.date(t.debut))",
                            sousTitre: "\(FormatTransition.nombre(t.avant.seancesParSemaine)) → \(FormatTransition.nombre(t.pendant.seancesParSemaine)) séances / sem. · \(FormatTransition.duree(jours: t.pendant.jours))",
                            chevron: true
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Écran : la lente

struct PageLenteSuivi: View {
    let suivi: SyntheseSuiviCharge

    private var nuits: [NuitLente] { suivi.nuits.sorted { $0.date < $1.date } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                carteDose
                if nuits.suffix(3).count >= 2 {
                    TitreSectionEpisode(texte: "D'une nuit à l'autre")
                    evolution
                }
                TitreSectionEpisode(texte: "Nuits depuis le \(FormatTransition.date(suivi.debutSuivi))")
                listeNuits(nuits.filter { $0.date >= suivi.debutSuivi }.reversed())
                if let ref = suivi.transitions.reference {
                    TitreSectionEpisode(texte: SectionTransitionReference.titre(suivi.transitions))
                    SousTitreSectionEpisode(texte: "\(FormatTransition.sens(ref.sens)) du \(FormatTransition.date(ref.debut)).")
                    usages(CalculSuiviReglages.usagesDoses(nuits, de: ref.debut, a: ref.fin ?? Date()))
                }
                if let c = suivi.transitions.comparaison {
                    TitreSectionEpisode(texte: "Pendant la période d'avant")
                    SousTitreSectionEpisode(texte: "Du \(FormatTransition.date(c.avant.debut)) au \(FormatTransition.date(c.avant.dernierJour(.current))).")
                    usages(CalculSuiviReglages.usagesDoses(nuits, de: c.avant.debut, a: c.avant.fin))
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Lente")
        .navigationBarTitleDisplayMode(.inline)
        .boutonCriteresTransitions()
    }

    private var carteDose: some View {
        let dose = suivi.valeurs[.lente]
        let changement = suivi.transitions.toutes.flatMap(\.changements).last { $0.reglage == .lente }
            ?? suivi.transitions.changementsFrise.last { $0.reglage == .lente }
        let observation = nuits.last?.nature == .observation
        return VStack(alignment: .leading, spacing: 4) {
            Text("Dose actuelle").font(.footnote).foregroundStyle(.secondary)
            Text(FormatTransition.dose(dose)).font(.largeTitle.bold()).monospacedDigit()
            if let changement, Date().timeIntervalSince(changement.date) < 21 * 86_400 {
                Label(
                    "Nouvelle dose le \(FormatTransition.date(changement.date))" + (observation ? " · nuits en observation" : ""),
                    systemImage: "clock"
                )
                .font(.subheadline)
                .foregroundStyle(.blue)
            } else if let premiere = nuits.last(where: { $0.dose != dose }).flatMap({ d in nuits.first { $0.date > d.date } }) ?? nuits.first {
                Text("Depuis le \(FormatTransition.date(premiere.date))").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
    }

    private var evolution: some View {
        let dernieres = Array(nuits.suffix(3))
        func suite(_ valeurs: [String]) -> String { valeurs.joined(separator: " → ") }
        return ListeEpisode {
            LigneEpisode(titre: "Hypos", sousTitre: suite(dernieres.map { $0.nature == .hypo ? "1" : "0" }), legende: "\(dernieres.count) dernières nuits")
            LigneEpisode(titre: "Écart coucher → réveil", sousTitre: suite(dernieres.map { $0.ecart.map(FormatTransition.mgdl) ?? "—" }))
            LigneEpisode(titre: "Plus bas de la nuit", sousTitre: suite(dernieres.map { $0.plusBas.map { "\($0)" } ?? "—" }) + " mg/dL")
        }
    }

    @ViewBuilder
    private func listeNuits(_ liste: [NuitLente]) -> some View {
        if liste.isEmpty {
            Text("Aucune nuit analysée pour l'instant.")
                .foregroundStyle(.secondary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCarte()
        } else {
            ListeEpisode {
                ForEach(liste) { nuit in
                    HStack(spacing: 12) {
                        PastilleNature(nature: nuit.nature, taille: 14)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FormatTransition.titreNuit(nuit.date))
                            Text(Self.detail(nuit)).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    static func detail(_ n: NuitLente) -> String {
        var parties = [FormatTransition.dose(n.dose)]
        switch n.nature {
        case .hypo:
            if let h = n.hypo {
                parties.append("hypo à \(FormatTransition.heure(h.heure))" + (n.plusBas.map { ", \($0) mg/dL" } ?? "") + " pendant \(h.dureeMin) min")
            } else {
                parties.append("hypo" + (n.plusBas.map { ", \($0) mg/dL au plus bas" } ?? ""))
            }
        case .observation:
            parties.append("nouvelle dose en observation")
            if let e = n.ecart { parties.append(FormatTransition.mgdl(e)) }
        case .enCible:
            parties.append("stable")
            if let e = n.ecart { parties.append(FormatTransition.mgdl(e)) }
        case .pic:
            if let e = n.ecart {
                parties.append(e < 0 ? "descente de \(abs(e)) mg/dL, sans hypo" : "montée de \(e) mg/dL")
            } else {
                parties.append("dérive")
            }
        case .ecarte:
            parties.append("non évaluable")
        }
        return parties.joined(separator: " · ")
    }

    @ViewBuilder
    private func usages(_ liste: [UsageDose]) -> some View {
        if liste.isEmpty {
            Text("Aucune nuit analysée sur cette période.")
                .foregroundStyle(.secondary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCarte()
        } else {
            ListeEpisode {
                ForEach(liste) { u in
                    LigneEpisode(
                        titre: FormatTransition.dose(u.dose),
                        sousTitre: [
                            FormatTransition.compte(u.nuits, "nuit"),
                            FormatTransition.compte(u.hypos, "hypo"),
                            u.ecartMoyen.map { "écart moyen \(FormatTransition.mgdl($0))" }
                        ].compactMap { $0 }.joined(separator: " · "),
                        legende: u.premiereNuit == u.derniereNuit
                            ? FormatTransition.date(u.premiereNuit)
                            : "\(FormatTransition.date(u.premiereNuit)) → \(FormatTransition.date(u.derniereNuit))"
                    )
                }
            }
        }
    }
}

// MARK: - Écran : une transition

struct PageTransitionCharge: View {
    let transition: TransitionCharge
    let suivi: SyntheseSuiviCharge

    var body: some View {
        let t = transition
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 0) {
                        chiffre("\(FormatTransition.nombre(t.avant.seancesParSemaine)) → \(FormatTransition.nombre(t.pendant.seancesParSemaine))", "séances / sem.")
                        Divider().padding(.horizontal, 12)
                        if let jour = t.jourDernierChangement(.current) {
                            chiffre(FormatTransition.compte(jour, "jour"), "jusqu'au dernier changement")
                        } else {
                            chiffre("—", "aucun changement de réglage")
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Text(t.fin.map {
                        "Terminée le \(FormatTransition.date(Calendar.current.date(byAdding: .day, value: -1, to: $0) ?? $0)), après \(FormatTransition.duree(jours: t.pendant.jours))."
                    } ?? "En cours depuis \(FormatTransition.compte(t.pendant.jours, "jour")).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCarte()

                TitreSectionEpisode(texte: "Jour par jour")
                if t.faits.isEmpty {
                    Text("Aucune séance, hypo ni changement de réglage.")
                        .foregroundStyle(.secondary)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .surfaceCarte()
                } else {
                    ListeEpisode {
                        ForEach(Array(t.faits.enumerated()), id: \.offset) { _, fait in
                            ligneFait(fait)
                        }
                    }
                }

                if !t.semaines.isEmpty {
                    TitreSectionEpisode(texte: "Semaine par semaine")
                    ListeEpisode {
                        ForEach(t.semaines) { s in
                            LigneEpisode(
                                titre: "\(FormatTransition.ordinalFeminin(s.rang)) semaine" + (s.jours < 7 ? " (\(FormatTransition.compte(s.jours, "jour")))" : ""),
                                sousTitre: "\(FormatTransition.compte(s.hypos, "hypo")) · \(FormatTransition.nombre(s.resucragesParJour)) resucrage\(s.resucragesParJour >= 2 ? "s" : "") / jour",
                                valeur: s.score.map { "score \(Int($0.rounded()))" }
                            )
                        }
                    }
                }

                TitreSectionEpisode(texte: t.enCours ? "Réglages actuels" : "Réglages à la fin")
                ListeEpisode {
                    ForEach(t.reglagesFin.keys.sorted(by: Self.ordre), id: \.self) { r in
                        LigneEpisode(titre: FormatTransition.nom(r), valeur: FormatTransition.valeur(t.reglagesFin[r], r))
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("\(FormatTransition.sens(t.sens)) du \(FormatTransition.date(t.debut))")
        .navigationBarTitleDisplayMode(.inline)
        .boutonCriteresTransitions()
    }

    private static func ordre(_ a: ReglageSuivi, _ b: ReglageSuivi) -> Bool {
        if a.rangAffichage != b.rangAffichage { return a.rangAffichage < b.rangAffichage }
        return FormatTransition.nom(a) < FormatTransition.nom(b)
    }

    private func chiffre(_ valeur: String, _ legende: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(valeur).font(.title3.weight(.semibold)).monospacedDigit()
            Text(legende).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ligneFait(_ fait: FaitTransition) -> some View {
        let jour = "J\(FormatTransition.jourDe(fait.date, depuis: transition.debut))"
        let (titre, detail, fort): (String, String, Bool) = switch fait {
        case .seance(let s):
            ("\(s.type), \(DureeActivite.texte(Double(s.minutes)))", FormatTransition.date(s.debut), false)
        case .hypo(let h):
            ("Hypo, \(h.valeur) mg/dL", "\(FormatTransition.date(h.date)) à \(FormatTransition.heure(h.date))", false)
        case .changement(let c):
            (FormatTransition.changement(c), FormatTransition.date(c.date), true)
        }
        return HStack(spacing: 12) {
            Text(jour)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre).fontWeight(fort ? .semibold : .regular)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Ratios sport (Analyse des ratios)

struct SectionSuiviRatiosSport: View {
    let suivis: [SuiviRatioSport]
    let fenetreHeures: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TitreSectionEpisode(texte: "Ratios sport")
            SousTitreSectionEpisode(texte: "Repas pris dans les \(FormatTransition.nombre(fenetreHeures)) h qui suivent une séance.")
            if suivis.isEmpty {
                Text("Aucun ratio sport réglé. Réglages → Ratios.")
                    .foregroundStyle(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCarte()
            } else {
                ListeEpisode {
                    ForEach(suivis) { s in ligne(s) }
                }
            }
            ForEach(suivis.filter { !$0.repas.isEmpty || !$0.usages.isEmpty }) { s in
                TitreSectionEpisode(texte: s.type)
                if !s.repas.isEmpty {
                    SousTitreSectionEpisode(texte: "Repas jugés à \(FormatTransition.valeur(s.valeur, .ratioSport(s.type))), depuis le \(FormatTransition.date(s.repas.last?.date ?? Date())).")
                    ListeEpisode {
                        ForEach(s.repas.prefix(CalculSuiviReglages.repasAffichesSport)) { p in
                            HStack(spacing: 12) {
                                PastilleNature(nature: p.nature, taille: 14)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(p.section?.titre ?? "Repas") · \(FormatTransition.date(p.date))")
                                    Text(Self.detail(p)).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if !s.usages.isEmpty {
                    SousTitreSectionEpisode(texte: "Valeurs déjà utilisées")
                    ListeEpisode {
                        ForEach(Array(s.usages.enumerated()), id: \.offset) { index, u in
                            LigneEpisode(
                                titre: FormatTransition.valeur(u.valeur, .ratioSport(s.type)),
                                sousTitre: [
                                    FormatTransition.compte(u.repas, "repas"),
                                    FormatTransition.compte(u.hypos, "hypo"),
                                    u.pics > 0 ? FormatTransition.compte(u.pics, "pic") : nil,
                                    index == 0 && u.valeur == s.valeur ? "actuel" : nil
                                ].compactMap { $0 }.joined(separator: " · "),
                                legende: index == 0 && u.valeur == s.valeur
                                    ? "depuis le \(FormatTransition.date(u.premier))"
                                    : "\(FormatTransition.date(u.premier)) → \(FormatTransition.date(u.dernier))"
                            )
                        }
                    }
                }
            }
        }
    }

    private func ligne(_ s: SuiviRatioSport) -> some View {
        let natures = Array(s.repas.prefix(CalculSuiviReglages.repasAffichesSport).reversed().map(\.nature))
        let manque = CalculSuiviReglages.repasMinimumSport - s.juges
        return HStack(spacing: 12) {
            if s.valeur == nil || manque > 0 {
                Image(systemName: "circle.dashed").foregroundStyle(.secondary).frame(width: 22)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(s.type)
                if s.valeur == nil {
                    Text("Aucun ratio sport réglé").font(.footnote).foregroundStyle(.secondary)
                } else if manque > 0 {
                    Text("\(FormatTransition.compte(s.juges, "repas jugé")) · \(manque) de plus pour un premier constat")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 5) {
                        ForEach(Array(natures.enumerated()), id: \.offset) { _, n in PastilleNature(nature: n) }
                        if let resume = CalculSuiviReglages.resumeRepas(natures) {
                            Text(resume).font(.footnote).foregroundStyle(.secondary).lineLimit(1).padding(.leading, 3)
                        }
                    }
                }
            }
            Spacer(minLength: 8)
            if let v = s.valeur {
                Text(FormatTransition.valeur(v, .ratioSport(s.type))).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    static func detail(_ p: PointReglage) -> String {
        let seance = p.minutesSeance.map { "Après \(DureeActivite.texte(Double($0))) de \(p.typeSport?.lowercased() ?? "sport")" }
        let resultat: String = switch p.nature {
        case .enCible:     "en cible"
        case .pic:         "pic au-dessus de la cible"
        case .hypo:        "hypo"
        case .observation: "en observation"
        case .ecarte:      "écarté"
        }
        return [seance, resultat].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Critères (feuille « i »)

/// Règles de la page, lues dans les constantes du calcul (source unique).
struct FeuilleCriteresTransitions: View {
    @Environment(\.dismiss) private var dismiss

    private typealias C = CalculTransitionsCharge

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    TitreSectionEpisode(texte: "Transition")
                    ListeEpisode {
                        LigneEpisode(
                            titre: "Hausse",
                            sousTitre: "Charge des \(C.joursRecentsHausse) derniers jours au moins +\(Int(((C.seuilHausse - 1) * 100).rounded())) % au-dessus des \(C.fenetreAvantJours / 7) semaines d'avant, avec au moins \(C.joursActifsMinimumHausse) jours d'activité."
                        )
                        LigneEpisode(
                            titre: "Baisse",
                            sousTitre: "Charge des \(C.joursRecentsBaisse) derniers jours au moins \(Int(((1 - C.seuilBaisse) * 100).rounded())) % sous les \(C.fenetreAvantJours / 7) semaines d'avant. Quelques jours de repos ne suffisent pas."
                        )
                        LigneEpisode(
                            titre: "Fin",
                            sousTitre: "Après \(C.dureeMinimumJours) jours au moins, quand les \(C.joursRecentsBaisse) derniers jours reviennent à ±\(Int((C.seuilRetour * 100).rounded())) % des \(C.fenetreAvantJours / 7) semaines d'avant."
                        )
                        LigneEpisode(
                            titre: "Réglages",
                            sousTitre: "Changer la lente ou un ratio n'ouvre jamais une transition : ils apparaissent sur la frise."
                        )
                    }

                    TitreSectionEpisode(texte: "Comparable")
                    ListeEpisode {
                        LigneEpisode(
                            titre: "Hausse comparable",
                            sousTitre: "La dernière hausse montée à au moins \(Int(((1 - C.ecartComparable) * 100).rounded())) % de la charge de celle en cours."
                        )
                        LigneEpisode(titre: "Historique", sousTitre: "\(CalculChargeActive.horizonJours / 30) derniers mois.")
                    }

                    TitreSectionEpisode(texte: "Au jour le jour")
                    ListeEpisode {
                        LigneEpisode(icone: ("circle.fill", .green), titre: "En cible", sousTitre: "Nuit stable, ou repas sans hypo ni pic hors cible.")
                        LigneEpisode(icone: ("circle.fill", .yellow), titre: "Pic ou dérive", sousTitre: "Repas au-dessus de \(Int(ProfilService.shared.profil.seuilsGlycemiques.hyperglycemie)), ou nuit qui monte ou descend de plus de \(Int(ConfigBasale().seuilDeriveStable)) mg/dL.")
                        LigneEpisode(icone: ("circle.fill", .red), titre: "Hypo", sousTitre: "Sous \(Int(ProfilService.shared.profil.seuilsGlycemiques.hypoglycemie)) mg/dL pendant \(Int(ConfigBasale().dureeMinEpisodeHypoMin)) min, ou sous \(ConfigBasale().seuilSevere).")
                        LigneEpisode(icone: ("circle.dashed", .blue), titre: "Nouvelle dose", sousTitre: "Premières nuits après un changement de lente.")
                        LigneEpisode(icone: ("circle.dashed", .secondary), titre: "Écarté", sousTitre: "Courbe qui ne mesure pas que ce repas, ou nuit non analysable.")
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Critères")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }
}

struct BoutonCriteresTransitions: ViewModifier {
    @State private var ouverte = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Critères", systemImage: "info.circle") { ouverte = true }
                }
            }
            .sheet(isPresented: $ouverte) {
                FeuilleCriteresTransitions()
            }
    }
}

extension View {
    func boutonCriteresTransitions() -> some View { modifier(BoutonCriteresTransitions()) }
}
