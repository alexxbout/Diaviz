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
                indicateurs
                if let e = journee.episodes.first { bandeauEpisode(e) }
                GraphiqueJournee(journee: journee, mode: .portrait, filtres: filtres, selection: $selection)
                    .frame(height: 320)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 12)
                    .surfaceCarte()
                PanneauSelectionJournee(journee: journee, instant: selection)
                FiltresJourneeVue(actifs: filtres, basculer: basculer)
                JournalJourneeVue(journee: journee, filtres: filtres, selection: $selection)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Journée")
        .navigationBarTitleDisplayMode(.inline)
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
                Text("Tournez l'iPhone pour le détail")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { changerDeJour(1) } label: {
                Image(systemName: "chevron.right").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
            }
            .disabled(jour >= aujourdhui)
            .accessibilityLabel("Jour suivant")
        }
    }

    private var indicateurs: some View {
        HStack(spacing: 6) {
            Indicateur(titre: "Score", valeur: journee.score.map { "\($0.score)" } ?? "–", detail: "/100")
            Indicateur(titre: "Cible", valeur: journee.score.map { "\(Int($0.tir.rounded())) %" } ?? "–", detail: "70–180")
            Indicateur(titre: "Moyenne", valeur: journee.moyenne.map { "\(Int($0.rounded()))" } ?? "–", detail: "mg/dL")
            Indicateur(titre: "Rapide", valeur: "\(FormatJournee.dose(journee.rapideTotale)) U", detail: "\(journee.glucidesTotal) g")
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

    private var vuePaysage: some View {
        ZStack(alignment: .top) {
            Color(.systemBackground).ignoresSafeArea()
            GraphiqueJournee(journee: journee, mode: .paysage, filtres: filtres, selection: $selection)
                .padding(.top, 52)
                .padding(.bottom, 4)
                .padding(.horizontal, 8)
            HStack(spacing: 10) {
                Button { changerDeJour(-1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
                    .accessibilityLabel("Jour précédent")
                Text(FormatJournee.jourLong.string(from: jour).capitalized(with: Locale(identifier: "fr_FR")))
                    .font(.headline)
                Button { changerDeJour(1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
                    .disabled(jour >= aujourdhui)
                    .accessibilityLabel("Jour suivant")
                if let e = journee.episodes.first {
                    Text("\(e.titre) · \(e.jourLibelle)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DomaineDiaviz.episodes.couleur)
                }
                Spacer()
                Text("Pincer pour zoomer").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 8)

            if selection != nil {
                PanneauSelectionJournee(journee: journee, instant: selection, flottant: true)
                    .frame(maxWidth: 280)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 56)
                    .padding(.trailing, 12)
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Sous-vues

private struct Indicateur: View {
    let titre: String
    let valeur: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(titre).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(valeur).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .surfaceCarte()
        .accessibilityElement(children: .combine)
    }
}

/// Ce qui se passe à l'instant touché : heure, glycémie, événements à
/// ± 15 min, IOB. Sous le graphique en portrait ; flottant, en verre, en
/// paysage (seul cas où un élément se superpose à la courbe).
struct PanneauSelectionJournee: View {
    let journee: Journee
    let instant: Date?
    var flottant = false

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
                Text("Glissez le doigt sur la courbe pour lire une heure précise.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .modifier(FondPanneau(flottant: flottant))
        .accessibilityElement(children: .combine)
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
                    HStack(spacing: 10) {
                        Text(FormatJournee.heure.string(from: e.date)).font(.subheadline.weight(.semibold)).monospacedDigit()
                            .frame(width: 46, alignment: .leading)
                        RoundedRectangle(cornerRadius: 3).fill(s.couleur).frame(width: 10, height: 10)
                        Text("\(s.titre) · \(s.etiquette)").font(.subheadline).lineLimit(2)
                        Spacer()
                        if let v = journee.glycemie(a: e.date) {
                            Text("\(Int(v.rounded()))").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(plusProche == e.id ? Color(.tertiarySystemFill) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().padding(.leading, 14)
            }
        }
        .surfaceCarte()
    }
}
