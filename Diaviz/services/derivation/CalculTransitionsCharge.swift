//
//  CalculTransitionsCharge.swift
//  diaviz
//

import Foundation

// MARK: - Historique des réglages

/// Changement effectif d'un réglage (lente ou ratio), daté.
nonisolated struct ChangementReglageDate: Sendable, Equatable, Identifiable {
    let date: Date
    let reglage: ReglageSuivi
    /// `nil` = valeur précédente inconnue (ratio antérieur à l'enregistreur).
    let ancienne: Double?
    let nouvelle: Double?

    var id: String { "\(date.timeIntervalSince1970)|\(reglage)" }
}

/// Valeurs successives des réglages suivis : chaque entrée vaut à partir de
/// sa date. La lente vient des injections, les ratios de l'historique des
/// paramètres (`ChangementParametre`).
nonisolated struct HistoriqueReglages: Sendable, Equatable {

    nonisolated struct Entree: Sendable, Equatable {
        let date: Date
        /// `nil` = valeur inconnue à partir de cette date.
        let valeur: Double?
    }

    /// Entrées chronologiques par réglage.
    let entrees: [ReglageSuivi: [Entree]]

    static let vide = HistoriqueReglages(entrees: [:])

    func valeur(_ reglage: ReglageSuivi, a date: Date) -> Double? {
        entrees[reglage]?.last { $0.date <= date }?.valeur ?? nil
    }

    /// Valeur → autre valeur, tous réglages, chronologiques. La toute
    /// première entrée d'un réglage n'est pas un changement.
    var changements: [ChangementReglageDate] {
        entrees.flatMap { reglage, liste -> [ChangementReglageDate] in
            zip(liste, liste.dropFirst()).compactMap { avant, apres in
                guard avant.valeur != apres.valeur else { return nil }
                return ChangementReglageDate(date: apres.date, reglage: reglage, ancienne: avant.valeur, nouvelle: apres.valeur)
            }
        }
        .sorted { $0.date < $1.date }
    }
}

// MARK: - Entrées

/// Séance réduite à ce que racontent les écrans (jour par jour).
nonisolated struct SeanceResumee: Sendable, Equatable {
    let debut: Date
    let minutes: Int
    /// `TypeSport.rawValue` (libellé affichable).
    let type: String
}

/// Hypo retenue (épisode sous le seuil d'au moins 15 min, ou sous 54) :
/// heure du point le plus bas et sa valeur.
nonisolated struct HypoDatee: Sendable, Equatable {
    let date: Date
    let valeur: Int
}

// MARK: - Résultat

nonisolated enum SensTransition: String, Sendable, Equatable {
    case hausse, baisse
}

/// Faits d'une période : activité réelle et conséquences glycémiques.
nonisolated struct FaitsPeriode: Sendable, Equatable {
    /// Début du premier jour.
    let debut: Date
    /// Début du jour qui suit le dernier (exclu).
    let fin: Date
    let jours: Int
    let seances: Int
    let minutesSeances: Double
    let minutesMarche: Double
    /// Moyenne du stock de charge active sur la période, unité absolue.
    /// Sert aux comparaisons ; jamais affichée.
    let chargeMoyenne: Double
    let resucrages: Int
    let hypos: Int

    var seancesParSemaine: Double { jours > 0 ? Double(seances) / Double(jours) * 7 : 0 }
    var resucragesParJour: Double { jours > 0 ? Double(resucrages) / Double(jours) : 0 }
    /// Dernier jour inclus.
    func dernierJour(_ cal: Calendar) -> Date { cal.date(byAdding: .day, value: -1, to: fin) ?? fin }
}

/// Une semaine d'une transition (1re, 2e…).
nonisolated struct SemaineTransition: Sendable, Equatable, Identifiable {
    let rang: Int
    let jours: Int
    let hypos: Int
    let resucragesParJour: Double
    /// Score quotidien moyen (100 − GRI) — `nil` sans assez de CGM.
    let score: Double?
    var id: Int { rang }
}

/// Un fait du récit jour par jour d'une transition.
nonisolated enum FaitTransition: Sendable, Equatable {
    case seance(SeanceResumee)
    case hypo(HypoDatee)
    case changement(ChangementReglageDate)

    var date: Date {
        switch self {
        case .seance(let s):     s.debut
        case .hypo(let h):       h.date
        case .changement(let c): c.date
        }
    }
}

/// Transition : changement d'activité détecté sur la charge seule.
nonisolated struct TransitionCharge: Sendable, Equatable, Identifiable {
    let sens: SensTransition
    /// Début du premier jour.
    let debut: Date
    /// Début du jour qui suit le dernier — `nil` tant qu'elle est en cours.
    let fin: Date?
    /// Les 3 semaines qui précèdent (moins en début d'historique).
    let avant: FaitsPeriode
    /// Depuis le début (jusqu'à aujourd'hui si en cours).
    let pendant: FaitsPeriode
    /// Changements de lente et de ratios pendant la transition.
    let changements: [ChangementReglageDate]
    let semaines: [SemaineTransition]
    let faits: [FaitTransition]
    /// Valeurs en place à la fin (ou maintenant) — lente et ratios.
    let reglagesFin: [ReglageSuivi: Double]

    var id: Date { debut }
    var enCours: Bool { fin == nil }

    /// Jour (1 = premier) du dernier changement de réglage.
    func jourDernierChangement(_ cal: Calendar) -> Int? {
        changements.last.map { (cal.dateComponents([.day], from: debut, to: cal.startOfDay(for: $0.date)).day ?? 0) + 1 }
    }
}

/// Nature d'un morceau de la frise.
nonisolated enum NatureFrise: Sendable, Equatable {
    case hausse, baisse, stable
    /// Pas encore assez d'historique pour comparer.
    case debutHistorique
}

nonisolated struct PeriodeFrise: Sendable, Equatable, Identifiable {
    let debut: Date
    /// Exclu.
    let fin: Date
    let nature: NatureFrise
    var id: Date { debut }
}

/// Un jour de la frise : ce qui s'est passé, pour la vue par jours, le
/// calendrier et le détail au toucher.
nonisolated struct JourFrise: Sendable, Equatable, Identifiable {
    let jour: Date
    let nature: NatureFrise
    let seances: [SeanceResumee]
    let minutesSeances: Double
    let minutesMarche: Double
    let resucrages: Int
    let hypos: Int
    /// Lente en place à la fin du jour (ou maintenant).
    let lente: Double?
    /// Changements de lente ou de ratio ce jour-là.
    let changements: [ChangementReglageDate]

    var id: Date { jour }
}

/// Lecture de la situation actuelle (carte « En ce moment »).
nonisolated struct ComparaisonActuelle: Sendable, Equatable {
    /// Charge des jours récents / charge de la période d'avant − 1. `nil`
    /// quand la période d'avant ne compte aucune activité.
    let ecart: Double?
    /// Nombre de jours récents comparés (4 en transition, 7 sinon).
    let joursRecents: Int
    /// Période d'avant (colonne de gauche du tableau).
    let avant: FaitsPeriode
    /// Période en cours (colonne de droite).
    let courant: FaitsPeriode
    /// La période d'avant est plus courte que prévu (début d'historique).
    let historiqueCourt: Bool
    /// Lente en place à la fin de la période d'avant, au début de la période
    /// en cours et maintenant.
    var lenteAvant: Double? = nil
    var lenteDebut: Double? = nil
    var lenteActuelle: Double? = nil
}

nonisolated struct SyntheseTransitions: Sendable, Equatable {
    /// Transition en cours, `nil` si l'activité est stable.
    let enCours: TransitionCharge?
    /// Début de l'état actuel (transition ou activité stable).
    let depuis: Date?
    let comparaison: ComparaisonActuelle?
    /// Transitions terminées, plus récente d'abord.
    let passees: [TransitionCharge]
    /// Frise des 31 derniers jours.
    let frise: [PeriodeFrise]
    let debutFrise: Date
    /// Jours avec au moins une séance, dans la fenêtre de la frise.
    let joursSeancesFrise: [Date]
    /// Changements de lente et de ratios sport dans la fenêtre de la frise.
    let changementsFrise: [ChangementReglageDate]
    /// Les 31 jours de la frise, du plus ancien à aujourd'hui.
    var joursFrise: [JourFrise] = []
    /// Toutes les périodes de l'horizon (frise non bornée).
    var periodesHorizon: [PeriodeFrise] = []
    /// Tous les jours de l'horizon (90 jours), du plus ancien à aujourd'hui :
    /// pour consulter les semaines précédentes.
    var joursHorizon: [JourFrise] = []

    static let vide = SyntheseTransitions(
        enCours: nil, depuis: nil, comparaison: nil, passees: [], frise: [],
        debutFrise: .distantPast, joursSeancesFrise: [], changementsFrise: []
    )

    /// Avec une transition en cours : la dernière transition terminée de même
    /// sens, montée (ou descendue) à un niveau d'activité semblable ou plus
    /// marqué. Sans transition : la dernière transition terminée.
    var reference: TransitionCharge? {
        guard let enCours else { return passees.first }
        return passees.first { CalculTransitionsCharge.estComparable($0, a: enCours) }
    }

    /// Toutes les transitions, plus récente d'abord.
    var toutes: [TransitionCharge] { (enCours.map { [$0] } ?? []) + passees }
}

// MARK: - Calculateur

/// **Transitions de charge** : repère quand l'activité change nettement,
/// sur la charge active seule. Les réglages et la glycémie n'ouvrent jamais
/// une transition : ils sont montrés comme ce qui a suivi.
///
/// - Hausse : charge moyenne des 4 derniers jours ≥ +40 % de celle des 3
///   semaines d'avant, avec au moins 2 jours actifs dans ces 4 jours.
/// - Baisse : charge des 7 derniers jours ≤ −40 % des 3 semaines d'avant
///   (fenêtre plus longue : 3 jours de repos ne sont pas une baisse), et au
///   moins 2 jours actifs par semaine en moins.
/// - Fin : après 7 jours au moins, dès que les 7 derniers jours reviennent
///   à ±25 % des 3 semaines d'avant — la nouvelle activité est devenue
///   l'habitude, ou l'activité est revenue à l'ancienne.
/// - Fin d'une hausse quand l'activité retombe : 4 derniers jours sans jour
///   actif, ou à +25 % au plus des 3 semaines d'avant la hausse. Datée au
///   lendemain du dernier jour actif.
///
/// Pas de « jours d'affilée » : un jour de repos ne remet rien à zéro.
/// Doc : `docs/analyses/C1 — Frise des périodes.md`.
nonisolated enum CalculTransitionsCharge {

    static let joursRecentsHausse = 4
    static let joursRecentsBaisse = 7
    static let joursRecentsStable = 7
    static let fenetreAvantJours = 21
    /// Période d'avant minimale pour comparer (début d'historique).
    static let avantMinimumJours = 7
    static let seuilHausse = 1.40
    static let seuilBaisse = 0.60
    static let joursActifsMinimumHausse = 2
    /// Une baisse retire au moins ce nombre de jours actifs par semaine :
    /// sauter la séance d'une semaine à une séance n'est pas une baisse.
    static let joursActifsPerdusMinimumBaisse = 2.0
    static let dureeMinimumJours = 7
    /// Écart sous lequel une transition est terminée.
    static let seuilRetour = 0.25
    /// Une transition terminée ne peut pas se rouvrir dans le même sens
    /// avant ce délai.
    static let delaiReouvertureJours = 7
    /// Marche soutenue minimale pour qu'un jour sans séance compte comme actif.
    static let minutesMarcheJourActif = 10.0
    /// Niveau d'activité semblable : au moins 70 % de la charge de la
    /// transition en cours (hausse), au plus 130 % (baisse).
    static let ecartComparable = 0.30
    static let joursFrise = 31
    static let semainesAffichees = 4

    static func estComparable(_ passee: TransitionCharge, a courante: TransitionCharge) -> Bool {
        guard passee.sens == courante.sens else { return false }
        let ref = courante.pendant.chargeMoyenne
        switch courante.sens {
        case .hausse: return passee.pendant.chargeMoyenne >= ref * (1 - ecartComparable)
        case .baisse: return passee.pendant.chargeMoyenne <= ref * (1 + ecartComparable)
        }
    }

    static func analyser(
        charge: ContexteChargeActive,
        historique: HistoriqueReglages,
        seances: [SeanceResumee],
        resucrages: [Date],
        hypos: [HypoDatee],
        glycemies: [MesureGlycemie],
        maintenant: Date = Date()
    ) -> SyntheseTransitions {
        let cal = charge.calendrier
        let aujourdhui = cal.startOfDay(for: maintenant)
        let horizon = charge.jours.map(\.jour).filter { $0 <= aujourdhui }
        guard let premier = horizon.first, let debutBrut = charge.debutHistorique else { return .vide }
        let debutHisto = cal.startOfDay(for: debutBrut)

        // Jours étendus : la période d'avant des premiers jours de l'horizon
        // déborde avant lui (le stock, lui, y est connu).
        let prefixe = fenetreAvantJours + joursRecentsBaisse
        let etendus: [Date] = (0..<prefixe).compactMap { cal.date(byAdding: .day, value: $0 - prefixe, to: premier) } + horizon
        let n = etendus.count
        let stocks = etendus.map { stockJour($0, contributions: charge.contributions, maintenant: maintenant, cal: cal) }
        let joursParDate = Dictionary(charge.jours.map { ($0.jour, $0) }, uniquingKeysWith: { a, _ in a })
        let actifs = etendus.map { j -> Bool in
            guard let jour = joursParDate[j] else { return false }
            return jour.nombreSeances > 0 || jour.minutesMarche >= minutesMarcheJourActif
        }
        let valide = etendus.map { $0 >= debutHisto }

        /// Charge des `recents` jours finissant en `i` / charge des 3
        /// semaines d'avant. `.infinity` si l'avant est vide d'activité.
        func rapport(recents: Int, a i: Int) -> Double? {
            let debutRecent = i - recents + 1
            guard debutRecent >= 0, (debutRecent...i).allSatisfy({ valide[$0] }) else { return nil }
            let avant = (debutRecent - fenetreAvantJours..<debutRecent).filter { $0 >= 0 && valide[$0] }
            guard avant.count >= avantMinimumJours else { return nil }
            let mA = (debutRecent...i).reduce(0) { $0 + stocks[$1] } / Double(recents)
            let mB = avant.reduce(0) { $0 + stocks[$1] } / Double(avant.count)
            if mB <= 1e-9 { return mA > 1e-9 ? .infinity : nil }
            return mA / mB
        }

        // Rejeu jour par jour.
        var bornes: [(sens: SensTransition, debut: Int, fin: Int?)] = []
        var derniereFermeture: [SensTransition: Int] = [:]
        var premierLisible: Int?
        let offset = prefixe

        func peutOuvrir(_ sens: SensTransition, _ i: Int) -> Bool {
            derniereFermeture[sens].map { i - $0 >= delaiReouvertureJours } ?? true
        }
        func plancher() -> Int {
            max(offset, bornes.last.flatMap(\.fin) ?? offset, bornes.last.map { $0.debut + 1 } ?? offset)
        }
        func debutHausse(_ i: Int) -> Int {
            let k = (i - joursRecentsHausse + 1...i).first { actifs[$0] } ?? i
            return min(i, max(k, plancher()))
        }
        func debutBaisse(_ i: Int) -> Int {
            let k = (i - joursRecentsBaisse + 1...i).last { actifs[$0] }.map { $0 + 1 } ?? (i - joursRecentsBaisse + 1)
            return min(i, max(k, plancher()))
        }
        /// Une transition qui commence avant la fin de la précédente (fermée
        /// la veille par le retour à ±25 %) la raccourcit : sans ça, la
        /// première séance de la reprise restait dans l'ancienne période.
        func raccourcirDerniere(jusqua debut: Int) {
            guard var derniere = bornes.last, let fin = derniere.fin, debut < fin, debut > derniere.debut else { return }
            derniere.fin = debut
            bornes[bornes.count - 1] = derniere
            derniereFermeture[derniere.sens] = debut
        }
        /// Hausse ouverte en `debut` : aucun jour actif sur les 4 derniers
        /// jours (la fenêtre qui l'a ouverte), ou leur charge est retombée à
        /// +25 % au plus des 3 semaines qui précédaient la hausse.
        /// L'activité s'est arrêtée, même si elle n'est pas assez basse pour
        /// une baisse : sans ça, une reprise de quelques séances restait
        /// « en hausse » des jours après la dernière.
        func activiteRetombee(_ debut: Int, a i: Int) -> Bool {
            let debutRecent = i - joursRecentsHausse + 1
            guard debutRecent > debut else { return false }
            if !(debutRecent...i).contains(where: { actifs[$0] }) { return true }
            let avant = (debut - fenetreAvantJours..<debut).filter { $0 >= 0 && valide[$0] }
            guard !avant.isEmpty else { return false }
            let mB = avant.reduce(0) { $0 + stocks[$1] } / Double(avant.count)
            let mA = (debutRecent...i).reduce(0) { $0 + stocks[$1] } / Double(joursRecentsHausse)
            return mB > 1e-9 && mA <= mB * (1 + seuilRetour)
        }
        func fermer(a fin: Int) {
            guard var derniere = bornes.last, derniere.fin == nil else { return }
            derniere.fin = fin
            bornes[bornes.count - 1] = derniere
            derniereFermeture[derniere.sens] = fin
        }

        for i in offset..<n {
            let r4 = rapport(recents: joursRecentsHausse, a: i)
            let r7 = rapport(recents: joursRecentsBaisse, a: i)
            if premierLisible == nil, r4 != nil || r7 != nil { premierLisible = i }
            let actifs4 = (i - joursRecentsHausse + 1...i).filter { actifs[$0] }.count
            let hausse = (r4 ?? 0) >= seuilHausse && actifs4 >= joursActifsMinimumHausse
            let actifs7 = (i - joursRecentsBaisse + 1...i).filter { actifs[$0] }.count
            let avantActifs = (i - joursRecentsBaisse + 1 - fenetreAvantJours..<(i - joursRecentsBaisse + 1))
                .filter { $0 >= 0 && valide[$0] }
            let actifsAvantParSemaine = avantActifs.isEmpty
                ? 0 : Double(avantActifs.filter { actifs[$0] }.count) / Double(avantActifs.count) * 7
            let baisse = (r7.map { $0 <= seuilBaisse } ?? false)
                && actifsAvantParSemaine - Double(actifs7) >= joursActifsPerdusMinimumBaisse

            if let ouverte = bornes.last, ouverte.fin == nil {
                if ouverte.sens == .hausse, baisse {
                    let d = max(debutBaisse(i), ouverte.debut + 1)
                    fermer(a: d)
                    bornes.append((.baisse, d, nil))
                } else if ouverte.sens == .baisse, hausse {
                    let d = max(debutHausse(i), ouverte.debut + 1)
                    fermer(a: d)
                    bornes.append((.hausse, d, nil))
                } else if ouverte.sens == .hausse, activiteRetombee(ouverte.debut, a: i) {
                    // Fin datée au lendemain du dernier jour actif : c'est
                    // là que la hausse s'est arrêtée, pas le jour où on le voit.
                    let dernierActif = (ouverte.debut...i).last { actifs[$0] } ?? ouverte.debut
                    fermer(a: min(i + 1, max(dernierActif + 1, ouverte.debut + 1)))
                } else if i - ouverte.debut + 1 >= dureeMinimumJours, let r7, abs(r7 - 1) <= seuilRetour {
                    fermer(a: i + 1)
                }
            } else if hausse, peutOuvrir(.hausse, i) {
                raccourcirDerniere(jusqua: (i - joursRecentsHausse + 1...i).first { actifs[$0] } ?? i)
                bornes.append((.hausse, debutHausse(i), nil))
            } else if baisse, peutOuvrir(.baisse, i) {
                raccourcirDerniere(jusqua: (i - joursRecentsBaisse + 1...i).last { actifs[$0] }.map { $0 + 1 } ?? (i - joursRecentsBaisse + 1))
                bornes.append((.baisse, debutBaisse(i), nil))
            }
        }

        let demain = cal.date(byAdding: .day, value: 1, to: aujourdhui) ?? aujourdhui
        func date(_ index: Int) -> Date { index < n ? etendus[index] : demain }
        let changements = historique.changements
        let sources = Sources(
            charge: charge, resucrages: resucrages, hypos: hypos, horizonDebut: premier,
            debutHisto: debutHisto, maintenant: maintenant, cal: cal
        )

        let transitions: [TransitionCharge] = bornes.map { b in
            let debut = date(b.debut)
            let fin = b.fin.map(date)
            let finEffective = fin ?? demain
            let avantDebut = cal.date(byAdding: .day, value: -fenetreAvantJours, to: debut) ?? debut
            let dansTransition = changements.filter { $0.date >= debut && $0.date < finEffective }
            return TransitionCharge(
                sens: b.sens,
                debut: debut,
                fin: fin,
                avant: faits(de: avantDebut, a: debut, sources),
                pendant: faits(de: debut, a: finEffective, sources),
                changements: dansTransition,
                semaines: semaines(de: debut, a: finEffective, sources: sources, glycemies: glycemies),
                faits: (seances.filter { $0.debut >= debut && $0.debut < finEffective }.map(FaitTransition.seance)
                        + hypos.filter { $0.date >= debut && $0.date < finEffective }.map(FaitTransition.hypo)
                        + dansTransition.map(FaitTransition.changement))
                    .sorted { $0.date < $1.date },
                reglagesFin: valeurs(historique, a: min(finEffective, maintenant).addingTimeInterval(-1))
            )
        }

        let enCours = transitions.last.flatMap { $0.enCours ? $0 : nil }
        let passees = Array(transitions.filter { !$0.enCours }.reversed())

        // Frise : transitions, activité stable entre elles, début d'historique.
        var periodes: [PeriodeFrise] = []
        let lisible = premierLisible.map(date) ?? demain
        if lisible > premier { periodes.append(PeriodeFrise(debut: premier, fin: lisible, nature: .debutHistorique)) }
        var curseur = lisible
        for t in transitions {
            let debut = max(t.debut, lisible)
            if debut > curseur { periodes.append(PeriodeFrise(debut: curseur, fin: debut, nature: .stable)) }
            let fin = t.fin ?? demain
            if fin > debut { periodes.append(PeriodeFrise(debut: debut, fin: fin, nature: t.sens == .hausse ? .hausse : .baisse)) }
            curseur = max(curseur, fin)
        }
        if curseur < demain { periodes.append(PeriodeFrise(debut: curseur, fin: demain, nature: .stable)) }
        let debutFrise = cal.date(byAdding: .day, value: -(joursFrise - 1), to: aujourdhui) ?? aujourdhui
        let frise = periodes.compactMap { p -> PeriodeFrise? in
            guard p.fin > debutFrise else { return nil }
            return PeriodeFrise(debut: max(p.debut, debutFrise), fin: p.fin, nature: p.nature)
        }

        let depuis: Date? = enCours?.debut ?? passees.first?.fin ?? premierLisible.map(date)

        // Tous les jours de l'horizon, pour remonter dans le temps ; la
        // frise de la carte en est la fin.
        let joursHorizon: [JourFrise] = horizon.compactMap { jour -> JourFrise? in
            guard let lendemain = cal.date(byAdding: .day, value: 1, to: jour) else { return nil }
            let faitsJour = joursParDate[jour]
            return JourFrise(
                jour: jour,
                nature: periodes.last { $0.debut <= jour }?.nature ?? .debutHistorique,
                seances: seances.filter { $0.debut >= jour && $0.debut < lendemain }.sorted { $0.debut < $1.debut },
                minutesSeances: faitsJour?.minutesSeances ?? 0,
                minutesMarche: faitsJour?.minutesMarche ?? 0,
                resucrages: resucrages.filter { $0 >= jour && $0 < lendemain }.count,
                hypos: hypos.filter { $0.date >= jour && $0.date < lendemain }.count,
                lente: historique.valeur(.lente, a: min(lendemain, maintenant).addingTimeInterval(-1)),
                changements: changements.filter { $0.date >= jour && $0.date < lendemain }
            )
        }
        let joursFrise = joursHorizon.filter { $0.jour >= debutFrise }

        return SyntheseTransitions(
            enCours: enCours,
            depuis: depuis,
            comparaison: comparaison(enCours: enCours, historique: historique, sources: sources, aujourdhui: aujourdhui, demain: demain),
            passees: passees,
            frise: frise,
            debutFrise: debutFrise,
            joursSeancesFrise: charge.jours.filter { $0.jour >= debutFrise && $0.jour <= aujourdhui && $0.nombreSeances > 0 }.map(\.jour),
            changementsFrise: changements.filter { c in
                guard c.date >= debutFrise else { return false }
                switch c.reglage {
                case .lente, .ratioSport: return true
                case .ratio:              return false
                }
            },
            joursFrise: joursFrise,
            periodesHorizon: periodes,
            joursHorizon: joursHorizon
        )
    }

    /// État de chaque jour de l'horizon selon les transitions — source des
    /// niveaux de charge affichés ailleurs (badges). Seule la charge compte :
    /// les réglages et la glycémie ne changent pas les bornes.
    static func etatsParJour(charge: ContexteChargeActive, maintenant: Date) -> [Date: EtatTransitionJour] {
        let synthese = analyser(
            charge: charge, historique: .vide, seances: [], resucrages: [], hypos: [], glycemies: [],
            maintenant: maintenant
        )
        var etats: [Date: EtatTransitionJour] = [:]
        for jour in charge.jours {
            guard let p = synthese.periodesHorizon.last(where: { $0.debut <= jour.jour && jour.jour < $0.fin }) else { continue }
            switch p.nature {
            case .hausse:          etats[jour.jour] = EtatTransitionJour(niveau: .haute, depuis: p.debut)
            case .baisse:          etats[jour.jour] = EtatTransitionJour(niveau: .basse, depuis: p.debut)
            case .stable:          etats[jour.jour] = EtatTransitionJour(niveau: .normale, depuis: p.debut)
            case .debutHistorique: continue
            }
        }
        return etats
    }

    // MARK: Faits

    struct Sources {
        let charge: ContexteChargeActive
        let resucrages: [Date]
        let hypos: [HypoDatee]
        /// Les faits d'activité (séances, marche) ne sont connus que dans
        /// l'horizon du contexte de charge.
        let horizonDebut: Date
        let debutHisto: Date
        let maintenant: Date
        let cal: Calendar
    }

    /// Moyenne du stock sur la journée (jusqu'à maintenant pour aujourd'hui).
    static func stockJour(_ jour: Date, contributions: [ContributionCharge], maintenant: Date, cal: Calendar) -> Double {
        let lendemain = cal.date(byAdding: .day, value: 1, to: jour) ?? jour
        let fin = min(lendemain, maintenant)
        guard fin > jour else { return 0 }
        return CalculChargeActive.moyenneChargeActive(de: jour, a: fin, contributions: contributions)
    }

    /// Faits de `[debut, fin[`, ramenés au début d'historique et à l'horizon.
    static func faits(de debutDemande: Date, a fin: Date, _ s: Sources) -> FaitsPeriode {
        let debut = max(debutDemande, s.debutHisto, s.horizonDebut)
        guard fin > debut else {
            return FaitsPeriode(debut: fin, fin: fin, jours: 0, seances: 0, minutesSeances: 0, minutesMarche: 0,
                                chargeMoyenne: 0, resucrages: 0, hypos: 0)
        }
        let jours = s.charge.jours.filter { $0.jour >= debut && $0.jour < fin }
        let finStock = min(fin, s.maintenant)
        return FaitsPeriode(
            debut: debut,
            fin: fin,
            jours: max(jours.count, 1),
            seances: jours.reduce(0) { $0 + $1.nombreSeances },
            minutesSeances: jours.reduce(0) { $0 + $1.minutesSeances },
            minutesMarche: jours.reduce(0) { $0 + $1.minutesMarche },
            chargeMoyenne: finStock > debut
                ? CalculChargeActive.moyenneChargeActive(de: debut, a: finStock, contributions: s.charge.contributions)
                : 0,
            resucrages: s.resucrages.filter { $0 >= debut && $0 < fin }.count,
            hypos: s.hypos.filter { $0.date >= debut && $0.date < fin }.count
        )
    }

    static func semaines(de debut: Date, a fin: Date, sources s: Sources, glycemies: [MesureGlycemie]) -> [SemaineTransition] {
        (0..<semainesAffichees).compactMap { rang -> SemaineTransition? in
            guard let d = s.cal.date(byAdding: .day, value: 7 * rang, to: debut), d < fin else { return nil }
            let f = min(s.cal.date(byAdding: .day, value: 7, to: d) ?? fin, fin)
            let jours = max(s.cal.dateComponents([.day], from: d, to: f).day ?? 1, 1)
            let mesures = glycemies.filter { $0.date >= d && $0.date < f }.map { (date: $0.date, valeur: $0.valeur) }
            let joursCGM = Set(mesures.map { s.cal.startOfDay(for: $0.date) }).count
            return SemaineTransition(
                rang: rang + 1,
                jours: jours,
                hypos: s.hypos.filter { $0.date >= d && $0.date < f }.count,
                resucragesParJour: Double(s.resucrages.filter { $0 >= d && $0 < f }.count) / Double(jours),
                score: joursCGM >= CalculEpisodesCharge.joursMinimumNiveauGlycemie
                    ? CalculCorrelationChargeTIR.scoreGRI(mesures: mesures)
                    : nil
            )
        }
    }

    static func valeurs(_ historique: HistoriqueReglages, a date: Date) -> [ReglageSuivi: Double] {
        historique.entrees.keys.reduce(into: [:]) { acc, r in
            if let v = historique.valeur(r, a: date) { acc[r] = v }
        }
    }

    /// Carte « En ce moment » : en transition, les 4 derniers jours face aux
    /// 3 semaines d'avant la transition ; sinon les 7 derniers jours face aux
    /// 4 semaines d'avant.
    static func comparaison(
        enCours: TransitionCharge?, historique: HistoriqueReglages, sources s: Sources, aujourdhui: Date, demain: Date
    ) -> ComparaisonActuelle? {
        let cal = s.cal
        let avant: FaitsPeriode
        let courant: FaitsPeriode
        let recents: Int
        let attendus: Int
        if let enCours {
            avant = enCours.avant
            courant = enCours.pendant
            recents = min(joursRecentsHausse, courant.jours)
            attendus = fenetreAvantJours
        } else {
            recents = joursRecentsStable
            guard let debutCourant = cal.date(byAdding: .day, value: -(recents - 1), to: aujourdhui),
                  let debutAvant = cal.date(byAdding: .day, value: -28, to: debutCourant) else { return nil }
            courant = faits(de: debutCourant, a: demain, s)
            avant = faits(de: debutAvant, a: debutCourant, s)
            attendus = 28
        }
        guard avant.jours >= avantMinimumJours, avant.fin > avant.debut else { return nil }
        let debutRecent = cal.date(byAdding: .day, value: -(recents - 1), to: aujourdhui) ?? aujourdhui
        let finStock = min(demain, s.maintenant)
        let chargeRecente = finStock > debutRecent
            ? CalculChargeActive.moyenneChargeActive(de: debutRecent, a: finStock, contributions: s.charge.contributions)
            : 0
        let ecart: Double? = avant.chargeMoyenne > 1e-9 ? chargeRecente / avant.chargeMoyenne - 1 : nil
        return ComparaisonActuelle(
            ecart: ecart,
            joursRecents: recents,
            avant: avant,
            courant: courant,
            historiqueCourt: avant.jours < attendus,
            lenteAvant: historique.valeur(.lente, a: avant.fin.addingTimeInterval(-1)),
            lenteDebut: historique.valeur(.lente, a: courant.debut),
            lenteActuelle: historique.valeur(.lente, a: s.maintenant)
        )
    }
}
