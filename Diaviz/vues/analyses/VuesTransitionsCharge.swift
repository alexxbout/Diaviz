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

struct CarteEnCeMoment: View {
    let suivi: SyntheseSuiviCharge?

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
            Divider()
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(c.ecart.map(FormatTransition.ecart) ?? "—")
                    .font(.title.bold())
                    .monospacedDigit()
                Text(legende(c, enTransition: t.enCours != nil))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if c.historiqueCourt {
                Text("Comparaison sur \(FormatTransition.compte(c.avant.jours, "jour")) seulement : votre historique commence le \(FormatTransition.date(c.avant.debut)).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if !t.frise.isEmpty {
            FriseCharge(transitions: t)
                .frame(height: 104)
            HStack(spacing: 14) {
                HStack(spacing: 5) { Circle().fill(Color.orange).frame(width: 8, height: 8); Text("Séance") }
                HStack(spacing: 5) {
                    Rectangle().fill(Color.blue).frame(width: 7, height: 7).rotationEffect(.degrees(45))
                    Text("Lente ou ratio sport modifié")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func legende(_ c: ComparaisonActuelle, enTransition: Bool) -> String {
        guard c.ecart != nil else {
            return "aucune activité du \(FormatTransition.date(c.avant.debut)) au \(FormatTransition.date(c.avant.dernierJour(.current)))"
        }
        let recents = c.joursRecents == 1 ? "aujourd'hui" : "les \(c.joursRecents) derniers jours"
        if enTransition {
            return "de charge \(c.joursRecents == 1 ? "aujourd'hui" : "sur " + recents), comparés au \(FormatTransition.date(c.avant.debut)) → \(FormatTransition.date(c.avant.dernierJour(.current)))"
        }
        return "de charge sur \(recents), comparés aux \(FormatTransition.compte(c.avant.jours, "jour")) d'avant"
    }
}

// MARK: - Frise

/// Les 31 derniers jours : périodes en couleur, séances, changements de
/// lente ou de ratio sport, aujourd'hui.
struct FriseCharge: View {
    let transitions: SyntheseTransitions

    var body: some View {
        Canvas { ctx, size in
            let cal = Calendar.current
            let debut = transitions.debutFrise
            let fin = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
            let total = max(fin.timeIntervalSince(debut), 1)
            let marge: CGFloat = 2
            let largeur = size.width - 2 * marge
            func x(_ d: Date) -> CGFloat { marge + CGFloat(d.timeIntervalSince(debut) / total) * largeur }

            let yLibelle: CGFloat = 10, yBarre: CGFloat = 20, hBarre: CGFloat = 14
            let ySeance: CGFloat = 46, yChangement: CGFloat = 64, yDates: CGFloat = 94

            // Périodes et leur nom.
            var finLibelle: CGFloat = -.infinity
            for (index, p) in transitions.frise.enumerated() {
                let x0 = x(p.debut), x1 = x(p.fin)
                let rect = CGRect(x: x0, y: yBarre, width: max(x1 - x0, 1), height: hBarre)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(FormatTransition.couleur(p.nature)))
                let estEnCours = index == transitions.frise.count - 1 && transitions.enCours != nil
                let nom = estEnCours && p.nature == .hausse ? "Reprise" : FormatTransition.libelle(p.nature)
                let texte = ctx.resolve(Text(nom).font(.caption2.weight(estEnCours ? .semibold : .regular))
                    .foregroundStyle(estEnCours ? Color.orange : Color.secondary))
                let l = texte.measure(in: size).width
                if estEnCours, x1 - l >= finLibelle + 6 {
                    ctx.draw(texte, at: CGPoint(x: x1, y: yLibelle), anchor: .trailing)
                    finLibelle = x1
                } else if x1 - x0 >= l + 4, x0 >= finLibelle + 6 {
                    ctx.draw(texte, at: CGPoint(x: x0, y: yLibelle), anchor: .leading)
                    finLibelle = x0 + l
                }
            }

            // Séances.
            for jour in transitions.joursSeancesFrise {
                let cx = x(jour.addingTimeInterval(12 * 3600))
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 3.5, y: ySeance - 3.5, width: 7, height: 7)), with: .color(.orange))
            }

            // Changements de lente ou de ratio sport.
            for c in transitions.changementsFrise {
                let cx = x(c.date)
                var losange = Path()
                losange.move(to: CGPoint(x: cx, y: yChangement - 5))
                losange.addLine(to: CGPoint(x: cx + 5, y: yChangement))
                losange.addLine(to: CGPoint(x: cx, y: yChangement + 5))
                losange.addLine(to: CGPoint(x: cx - 5, y: yChangement))
                losange.closeSubpath()
                ctx.fill(losange, with: .color(.blue))
            }
            if let dernier = transitions.changementsFrise.last {
                let cx = x(dernier.date)
                let texte = ctx.resolve(Text(FormatTransition.changement(dernier)).font(.caption2).foregroundStyle(Color.blue))
                let l = texte.measure(in: size).width
                if cx - 9 - l >= 0 {
                    ctx.draw(texte, at: CGPoint(x: cx - 9, y: yChangement + 13), anchor: .trailing)
                } else {
                    ctx.draw(texte, at: CGPoint(x: cx + 9, y: yChangement + 13), anchor: .leading)
                }
            }

            // Aujourd'hui.
            let xAuj = x(Date())
            var trait = Path()
            trait.move(to: CGPoint(x: xAuj, y: yBarre - 3))
            trait.addLine(to: CGPoint(x: xAuj, y: ySeance + 8))
            ctx.stroke(trait, with: .color(.primary), lineWidth: 1.5)

            // Dates : début, débuts de période, aujourd'hui.
            let auj = ctx.resolve(Text("Auj.").font(.caption2.weight(.semibold)))
            let lAuj = auj.measure(in: size).width
            ctx.draw(auj, at: CGPoint(x: size.width, y: yDates), anchor: .trailing)
            var finDate: CGFloat = -.infinity
            let reperes = [debut] + transitions.frise.dropFirst().map(\.debut)
            for (index, d) in reperes.enumerated() {
                let texte = ctx.resolve(Text(FormatTransition.date(d)).font(.caption2).foregroundStyle(Color.secondary))
                let l = texte.measure(in: size).width
                let px = index == 0 ? marge : min(max(x(d) - l / 2, marge), size.width - l)
                guard px >= finDate + 6, px + l <= size.width - lAuj - 6 else { continue }
                ctx.draw(texte, at: CGPoint(x: px, y: yDates), anchor: .leading)
                finDate = px + l
            }
        }
        .accessibilityElement()
        .accessibilityLabel(description)
    }

    private var description: String {
        let periodes = transitions.frise.map {
            "\(FormatTransition.libelle($0.nature)) à partir du \(FormatTransition.date($0.debut))"
        }
        let changements = transitions.changementsFrise.map {
            "\(FormatTransition.changement($0)) le \(FormatTransition.date($0.date))"
        }
        return (["Frise des 31 derniers jours"] + periodes + ["\(transitions.joursSeancesFrise.count) jours avec séance"] + changements)
            .joined(separator: ". ")
    }
}

// MARK: - Tableau avant / maintenant

struct TableauComparaison: View {
    let comparaison: ComparaisonActuelle
    let enCours: TransitionCharge?

    var body: some View {
        let c = comparaison
        VStack(spacing: 0) {
            ligne(
                "",
                enTete(couleur: FormatTransition.couleur(.stable), texte: "\(FormatTransition.date(c.avant.debut)) → \(FormatTransition.date(c.avant.dernierJour(.current)))", fort: false),
                enTete(
                    couleur: FormatTransition.couleur(enCours.map { $0.sens == .hausse ? .hausse : .baisse } ?? .stable),
                    texte: enCours.map { "Depuis le \(FormatTransition.date($0.debut))" } ?? "7 derniers jours",
                    fort: true
                ),
                entete: true
            )
            Divider().padding(.leading, 16)
            ligne("Séances",
                  Text("\(FormatTransition.nombre(c.avant.seancesParSemaine)) / sem."),
                  Text("\(c.courant.seances) en \(c.courant.jours) j"))
            Divider().padding(.leading, 16)
            ligne("Lente",
                  Text(FormatTransition.dose(c.lenteAvant)),
                  Text(c.lenteDebut != nil && c.lenteDebut != c.lenteActuelle
                       ? "\(FormatTransition.nombre(c.lenteDebut ?? 0)) → \(FormatTransition.dose(c.lenteActuelle))"
                       : FormatTransition.dose(c.lenteActuelle)))
            Divider().padding(.leading, 16)
            ligne("Resucrages",
                  Text("\(FormatTransition.nombre(c.avant.resucragesParJour)) / jour"),
                  Text("\(FormatTransition.nombre(c.courant.resucragesParJour)) / jour"))
            Divider().padding(.leading, 16)
            ligne("Hypos",
                  Text("\(c.avant.hypos) en \(c.avant.jours) j"),
                  Text("\(c.courant.hypos) en \(c.courant.jours) j"))
        }
        .surfaceCarte()
    }

    private func enTete(couleur: Color, texte: String, fort: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(couleur).frame(width: 9, height: 9)
            Text(texte)
                .font(.caption.weight(fort ? .semibold : .regular))
                .foregroundStyle(fort ? Color.primary : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ligne(_ titre: String, _ a: some View, _ b: some View, entete: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(titre).frame(maxWidth: .infinity, alignment: .leading)
            a.foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            b.fontWeight(entete ? nil : .semibold).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .monospacedDigit()
        .padding(.horizontal, 16)
        .padding(.vertical, entete ? 9 : 11)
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
