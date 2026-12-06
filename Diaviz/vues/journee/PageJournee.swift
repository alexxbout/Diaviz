//
//  PageJournee.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Écran Journée : une journée de minuit à minuit, tous les événements au
/// même endroit. Ouvert depuis le Journal, le détail d'un épisode et le
/// score du jour.
///
/// Portrait : graphique, panneau de sélection (glisser le doigt sur la
/// courbe), filtres, journal de la journée. Paysage (iPhone pivoté) :
/// graphique plein écran, rangées étiquetées, zoom ; les commandes flottent
/// au-dessus en Liquid Glass. Seul cet écran ouvre le paysage
/// (`VerrouOrientation`).
///
/// Le changement de jour passe par les chevrons et non par un glissement :
/// sur le graphique, le doigt sert déjà à la sélection.
struct PageJournee: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.verticalSizeClass) private var classeVerticale

    @State private var jour: Date
    @State private var cache: [Date: Journee] = [:]
    @State private var selection: Date?
    /// Durée affichée, gardée en tournant l'écran.
    @State private var duree: TimeInterval = 86_400

    /// Filtres mémorisés d'une ouverture à l'autre. Réglages masqués par
    /// défaut : rares, et longs à lire.
    @AppStorage("journee.filtresMasques") private var filtresMasquesBruts: String = FiltreJournee.reglages.rawValue

    init(jour: Date = .now) {
        _jour = State(initialValue: Calendar.current.startOfDay(for: jour))
    }

    private var paysage: Bool { classeVerticale == .compact }
    private var aujourdhui: Date { Calendar.current.startOfDay(for: .now) }

    private var filtres: Set<FiltreJournee> {
        let masques = Set(filtresMasquesBruts.split(separator: ",").compactMap { FiltreJournee(rawValue: String($0)) })
        return Set(FiltreJournee.allCases).subtracting(masques)
    }

    private func basculer(_ f: FiltreJournee) {
        var masques = Set(FiltreJournee.allCases).subtracting(filtres)
        if masques.contains(f) { masques.remove(f) } else { masques.insert(f) }
        filtresMasquesBruts = masques.map(\.rawValue).sorted().joined(separator: ",")
    }

    private var journee: Journee {
        cache[jour] ?? ChargeurJournee.charger(jour: jour, contexte: modelContext)
    }

    var body: some View {
        Group {
            if paysage { vuePaysage } else { vuePortrait }
        }
        .toolbarVisibility(paysage ? .hidden : .automatic, for: .navigationBar, .tabBar)
        .statusBarHidden(paysage)
        .persistentSystemOverlays(paysage ? .hidden : .automatic)
        .onAppear { VerrouOrientation.ouvrirPaysage() }
        .onDisappear { VerrouOrientation.verrouillerPortrait() }
        .task(id: jour) { charger() }
    }

    // MARK: Chargement

    /// Jour affiché et ses deux voisins ; le reste du cache est vidé.
    private func charger() {
        let cal = Calendar.current
        let voisins = [-1, 0, 1].compactMap { cal.date(byAdding: .day, value: $0, to: jour) }.filter { $0 <= aujourdhui }
        var nouveau: [Date: Journee] = [:]
        for d in voisins {
            // Le jour en cours est toujours relu : il se remplit pendant qu'on regarde.
            nouveau[d] = (d == aujourdhui ? nil : cache[d]) ?? ChargeurJournee.charger(jour: d, contexte: modelContext)
        }
        cache = nouveau
    }

    private func changerDeJour(_ delta: Int) {
        guard let d = Calendar.current.date(byAdding: .day, value: delta, to: jour), d <= aujourdhui else { return }
        selection = nil
        jour = d
    }

    // MARK: Portrait

    private var vuePortrait: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                enteteJour
                ResumeJourneeCarte(journee: journee)
                if let e = journee.episodes.first { bandeauEpisode(e) }
                VStack(spacing: 10) {
                    SelecteurDureeJournee(duree: $duree)
                        .padding(.horizontal, 6)
                    GraphiqueJournee(journee: journee, mode: .portrait, filtres: filtres,
                                     selection: $selection, duree: $duree)
                        .frame(height: 320)
                    if duree < 86_400 {
                        Text("Glissez pour faire défiler · touchez pour placer le curseur · appui long pour le déplacer")
                            .font(.caption2).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 12)
                .surfaceCarte()
                PanneauSelectionJournee(journee: journee, instant: selection, effacer: { selection = nil })
                FiltresJourneeVue(actifs: filtres, basculer: basculer)
                JournalJourneeVue(journee: journee, filtres: filtres, selection: $selection)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Journée")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { VerrouOrientation.tourner(versPaysage: true) } label: {
                    Image(systemName: "rectangle.landscape.rotate")
                }
                .accessibilityLabel("Passer en paysage")
            }
        }
    }

    private var enteteJour: some View {
        HStack {
            Button { changerDeJour(-1) } label: {
                Image(systemName: "chevron.left").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Jour précédent")
            Spacer()
            VStack(spacing: 2) {
                Text(FormatJournee.jourLong.string(from: jour).capitalized(with: Locale(identifier: "fr_FR")))
                    .font(.title2.bold())
            }
            Spacer()
            Button { changerDeJour(1) } label: {
                Image(systemName: "chevron.right").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
            }
            .disabled(jour >= aujourdhui)
            .accessibilityLabel("Jour suivant")
        }
    }

    private func bandeauEpisode(_ e: Journee.EpisodeJ) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(DomaineDiaviz.episodes.couleur).frame(width: 4, height: 18)
            Text("\(e.titre) · \(e.jourLibelle)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DomaineDiaviz.episodes.couleur)
            Spacer()
        }
        .padding(.horizontal, 4)
    }

    // MARK: Paysage

    /// Paysage : la courbe prend tout l'écran. Deux commandes flottent en
    /// verre dans la marge du haut, sans recouvrir les rangées : le jour à
    /// gauche, le retour au portrait à droite. Le panneau de sélection flotte
    /// au-dessus de la courbe, du côté opposé au curseur.
    private var vuePaysage: some View {
        ZStack(alignment: .top) {
            Color(.systemBackground).ignoresSafeArea()
            GraphiqueJournee(journee: journee, mode: .paysage, filtres: filtres, selection: $selection, duree: $duree)
                .padding(.top, 46)
                .padding(.horizontal, 4)
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    Button { changerDeJour(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                        .accessibilityLabel("Jour précédent")
                    VStack(alignment: .leading, spacing: 0) {
                        Text(FormatJournee.jourLong.string(from: jour).capitalized(with: Locale(identifier: "fr_FR")))
                            .font(.subheadline.weight(.semibold))
                        Text(resumePaysage).font(.caption2).foregroundStyle(.secondary)
                    }
                    Button { changerDeJour(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                        .disabled(jour >= aujourdhui)
                        .accessibilityLabel("Jour suivant")
                }
                .padding(.horizontal, 6)
                .glassEffect(.regular.interactive(), in: .capsule)
                Spacer()
                SelecteurDureeJournee(duree: $duree)
                    .frame(width: 220)
                Button { VerrouOrientation.tourner(versPaysage: false) } label: {
                    Image(systemName: "rectangle.portrait.rotate").font(.body.weight(.semibold)).frame(width: 40, height: 40)
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Revenir en portrait")
            }
            .padding(.horizontal, 8)

            if let instant = selection {
                PanneauSelectionJournee(journee: journee, instant: instant, flottant: true, effacer: { selection = nil })
                    .frame(width: 260)
                    .frame(maxWidth: .infinity, alignment: panneauAGauche(instant) ? .leading : .trailing)
                    .padding(.top, 50)
                    .padding(.horizontal, 56)
            }
        }
    }

    /// Le panneau se met du côté où le curseur n'est pas.
    private func panneauAGauche(_ instant: Date) -> Bool {
        instant.timeIntervalSince(journee.debut) > 12 * 3600
    }

    private var resumePaysage: String {
        var l: [String] = []
        if let s = journee.score { l.append("Score \(s.score) · \(Int(s.tir.rounded())) % en cible") }
        if let e = journee.episodes.first { l.append("\(e.titre) · \(e.jourLibelle)") }
        return l.joined(separator: " · ")
    }
}

// MARK: - Sous-vues

/// En-tête chiffré de la journée : score et temps par zone en une barre
/// (lecture du rapport), puis moyenne, glucides et insuline sur une ligne.
/// Une seule carte au lieu de quatre petites : le score domine, le reste
/// se lit d'un coup d'œil.
struct ResumeJourneeCarte: View {
    let journee: Journee

    private var zones: (bas: Double, cible: Double, haut: Double)? {
        guard let s = journee.score else { return nil }
        return (s.tbrLevel1 + s.tbrLevel2, s.tir, s.tarLevel1 + s.tarLevel2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(journee.score.map { "\($0.score)" } ?? "–")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(journee.score.map { CouleurScore.couleur(pour: $0.score) } ?? .secondary)
                        .monospacedDigit()
                    Text("Score").font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if let z = zones {
                        Text("\(Int(z.cible.rounded())) % dans la cible").font(.subheadline.weight(.semibold))
                        BarreZonesJournee(bas: z.bas, cible: z.cible, haut: z.haut)
                    } else {
                        Text("Capteur porté moins de 70 % du jour").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            HStack(spacing: 0) {
                chiffre(journee.moyenne.map { "\(Int($0.rounded()))" } ?? "–", "mg/dL moyen")
                chiffre("\(journee.glucidesTotal) g", "glucides")
                chiffre("\(FormatJournee.dose(journee.rapideTotale)) U", "rapide")
                chiffre("\(FormatJournee.dose(journee.lenteTotale)) U", "lente")
            }
        }
        .padding(14)
        .surfaceCarte()
        .accessibilityElement(children: .combine)
    }

    private func chiffre(_ valeur: String, _ libelle: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(valeur).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            Text(libelle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Temps sous / dans / au-dessus de la cible, en une barre.
private struct BarreZonesJournee: View {
    let bas: Double
    let cible: Double
    let haut: Double

    var body: some View {
        GeometryReader { geo in
            let total = max(1, bas + cible + haut)
            HStack(spacing: 2) {
                if bas > 0 { segment(StatutGlycemie.bas, bas / total * geo.size.width) }
                if cible > 0 { segment(StatutGlycemie.cible, cible / total * geo.size.width) }
                if haut > 0 { segment(StatutGlycemie.haut, haut / total * geo.size.width) }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private func segment(_ c: Color, _ w: CGFloat) -> some View {
        Capsule().fill(c).frame(width: max(3, w - 2))
    }
}

/// Ce qui se passe à l'instant touché : heure, glycémie, événements à
/// ± 15 min, IOB. Sous le graphique en portrait ; flottant, en verre, en
/// paysage (seul cas où un élément se superpose à la courbe).
struct PanneauSelectionJournee: View {
    let journee: Journee
    let instant: Date?
    var flottant = false
    var effacer: (() -> Void)? = nil

    private var proches: [Journee.Evenement] {
        guard let instant else { return [] }
        return journee.evenements.filter { abs($0.date.timeIntervalSince(instant)) <= 15 * 60 }
    }

    var body: some View {
        Group {
            if let instant {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(FormatJournee.heure.string(from: instant)).font(.subheadline.bold()).monospacedDigit()
                        Spacer()
                        if let v = journee.glycemie(a: instant) {
                            Text("\(Int(v.rounded())) mg/dL").font(.headline).monospacedDigit()
                        } else {
                            Text("Pas de glycémie").font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let effacer {
                            Button(action: effacer) {
                                Image(systemName: "xmark.circle.fill").font(.title3)
                                    .symbolRenderingMode(.hierarchical).foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Retirer le curseur")
                        }
                    }
                    ForEach(proches) { e in
                        let s = Symbole(e)
                        HStack(spacing: 6) {
                            Circle().fill(s.couleur).frame(width: 8, height: 8)
                            Text("\(FormatJournee.heure.string(from: e.date)) · \(s.titre) · \(s.etiquette)")
                                .font(.footnote).lineLimit(2)
                        }
                    }
                    if let iob = journee.iob(a: instant), iob >= 0.05 {
                        Text("IOB \(FormatJournee.dose(iob)) U").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("Glissez le doigt sur la courbe : le curseur reste là où vous le lâchez.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .modifier(FondPanneau(flottant: flottant))
        .accessibilityElement(children: .contain)
    }
}

private struct FondPanneau: ViewModifier {
    let flottant: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if flottant {
            content.glassEffect(.regular, in: .rect(cornerRadius: 16))
        } else {
            content.surfaceCarte()
        }
    }
}

struct FiltresJourneeVue: View {
    let actifs: Set<FiltreJournee>
    let basculer: (FiltreJournee) -> Void

    private func couleur(_ f: FiltreJournee) -> Color {
        switch f {
        case .repas: DomaineDiaviz.repas.couleur
        case .insuline, .iob: DomaineDiaviz.medications.couleur
        case .resucrage: DomaineDiaviz.resucrage.couleur
        case .sport: DomaineDiaviz.sport.couleur
        case .reglages: .gray
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(FiltreJournee.allCases) { f in
                    let actif = actifs.contains(f)
                    Button { basculer(f) } label: {
                        HStack(spacing: 6) {
                            Circle().fill(couleur(f)).frame(width: 8, height: 8)
                            Text(f.libelle).font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(actif ? Color.primary : Color.secondary)
                        .padding(.horizontal, 12).frame(height: 34)
                        .background(actif ? couleur(f).opacity(0.14) : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(actif ? couleur(f) : Color(.separator), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(actif ? .isSelected : [])
                }
            }
        }
    }
}

/// Liste des événements du jour. Toucher une ligne place le curseur à son
/// heure ; la ligne la plus proche du curseur est mise en avant.
struct JournalJourneeVue: View {
    let journee: Journee
    let filtres: Set<FiltreJournee>
    @Binding var selection: Date?

    private var evenements: [Journee.Evenement] {
        journee.evenements.filter { filtres.contains($0.filtre) }
    }

    private var plusProche: UUID? {
        guard let selection else { return nil }
        return evenements
            .filter { abs($0.date.timeIntervalSince(selection)) <= 15 * 60 }
            .min { abs($0.date.timeIntervalSince(selection)) < abs($1.date.timeIntervalSince(selection)) }?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(evenements.isEmpty ? "Aucun événement ce jour" : "Journal de la journée · \(evenements.count) événement\(evenements.count > 1 ? "s" : "")")
                .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 14).padding(.vertical, 10)
            ForEach(evenements) { e in
                let s = Symbole(e)
                Button { selection = e.date } label: {
                    let actif = plusProche == e.id
                    HStack(spacing: 10) {
                        Text(FormatJournee.heure.string(from: e.date)).font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(actif ? s.couleurTexte : Color.primary)
                            .frame(width: 46, alignment: .leading)
                        RoundedRectangle(cornerRadius: 3).fill(s.couleur).frame(width: 10, height: 10)
                        Text("\(s.titre) · \(s.etiquette)").font(.subheadline).lineLimit(2)
                        Spacer()
                        if let v = journee.glycemie(a: e.date) {
                            Text("\(Int(v.rounded()))").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    // Ligne au curseur : un filet à gauche dans la couleur de
                    // l'événement, pas un fond gris (qui prenait les coins
                    // arrondis de la carte et semblait flotter).
                    .overlay(alignment: .leading) {
                        // Pastille en retrait du bord : elle ne touche jamais
                        // l'arrondi de la carte, même sur la dernière ligne.
                        if actif { Capsule().fill(s.couleur).frame(width: 4).padding(.vertical, 9).padding(.leading, 5) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if e.id != evenements.last?.id { Divider().padding(.leading, 14) }
            }
        }
        .surfaceCarte()
    }
}
