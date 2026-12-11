//
//  PagePronostics.swift
//  diaviz
//

import SwiftUI

// MARK: - Données

extension CalculPronostics {

    /// Pronostics des repas du hub, hors repas exclus des analyses.
    @MainActor
    static func entrees(depuis repas: [Repas]) -> [Entree] {
        repas.compactMap { r in
            guard let direction = r.pronostic, !r.exclureDesAnalyses else { return nil }
            return Entree(
                id: r.id, heure: r.heure, direction: direction,
                confiance: r.confiancePronostic, issue: r.issuePronosticPersistee
            )
        }
    }
}

// MARK: - Carte sommaire

/// Carte d'entrée de `PagePronostics` sur l'onglet Analyses — même patron
/// que les deux autres cartes sommaires (badge cerclé, titre, chevron, une
/// ligne glance).
struct CarteAnalysePronostics: View {

    private static let accent = DomaineDiaviz.repas.couleur

    let synthese: CalculPronostics.Synthese

    var body: some View {
        NavigationLink {
            PagePronostics()
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                enTete
                HStack(spacing: 12) {
                    Image(systemName: "target")
                        .font(.subheadline)
                        .foregroundStyle(Self.accent)
                        .frame(width: 22)
                    Text(ligneGlance)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                }
                .padding(.vertical, 10)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCarte()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Vos pronostics. \(ligneGlance)")
        .accessibilityHint("Ouvre la page des pronostics")
        .accessibilityAddTraits(.isButton)
    }

    private var enTete: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(
                    LinearGradient(
                        colors: [Self.accent, Self.accent.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                Image(systemName: "scope")
                    .font(.title3)
                    .foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)
            .accessibilityHidden(true)

            Text("Vos pronostics")
                .font(.title3.bold())
                .foregroundStyle(.primary)

            Spacer()

            Image(systemName: "chevron.right")
                .font(.body)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
    }

    private var ligneGlance: String {
        if synthese.juges == 0 && synthese.enAttente == 0 {
            return "Notez un pronostic à la saisie d'un repas"
        }
        if !synthese.assezPourStats {
            return "\(synthese.juges) sur \(CalculPronostics.minimumPourStats) avant les premiers chiffres"
        }
        return "\(synthese.justes) justes sur \(synthese.juges)"
    }
}

// MARK: - Page

/// Page « Vos pronostics » : deux chiffres, le reste replié. Volontairement
/// sobre : le total de pronostics justes, et les hypos que l'utilisateur
/// n'a pas vues venir — le seul signal qui compte pour sa sécurité.
///
/// Que des « x sur y », pas de pourcentages : avec quelques dizaines de
/// repas, un pourcentage donne une précision qui n'existe pas.
struct PagePronostics: View {

    @Environment(RepasService.self) private var repasService

    private var synthese: CalculPronostics.Synthese {
        CalculPronostics.synthese(CalculPronostics.entrees(depuis: repasService.repas))
    }

    private var hyposNonVues: [Repas] {
        let ids = synthese.hyposNonVues
        let parId = Dictionary(repasService.repas.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return ids.compactMap { parId[$0] }
    }

    var body: some View {
        let s = synthese
        ScrollView {
            VStack(spacing: 16) {
                if s.assezPourStats {
                    carteChiffre(
                        valeur: "\(s.justes) sur \(s.juges)",
                        libelle: "pronostics justes",
                        couleur: .primary
                    )
                } else {
                    carteProgression(s)
                }

                carteHyposNonVues(s)

                if s.assezPourStats {
                    detail(s)
                }

                if s.enAttente > 0 {
                    Text(s.enAttente == 1
                         ? "1 pronostic attend encore ses 4 h de capteur."
                         : "\(s.enAttente) pronostics attendent encore leurs 4 h de capteur.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Vos pronostics")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Blocs

    private func carteChiffre(valeur: String, libelle: String, couleur: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(valeur)
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(couleur)
            Text(libelle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
    }

    private func carteProgression(_ s: CalculPronostics.Synthese) -> some View {
        let minimum = CalculPronostics.minimumPourStats
        return VStack(alignment: .leading, spacing: 10) {
            Text("\(s.juges) sur \(minimum)")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
            Text("pronostics jugés avant les premiers chiffres. En dessous, un écart ne voudrait rien dire.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ProgressView(value: Double(min(s.juges, minimum)), total: Double(minimum))
                .tint(DomaineDiaviz.repas.couleur)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
    }

    /// Visible même sous le seuil : chaque hypo non vue est un fait, pas
    /// une statistique.
    @ViewBuilder
    private func carteHyposNonVues(_ s: CalculPronostics.Synthese) -> some View {
        let repas = hyposNonVues
        if s.juges > 0 {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(repas.count)")
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .foregroundStyle(repas.isEmpty ? Color.primary : Color.red)
                    Text(repas.count == 1 ? "hypo que vous n'avez pas vue venir" : "hypos que vous n'avez pas vues venir")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(18)

                ForEach(repas, id: \.id) { r in
                    Divider().padding(.leading, 18)
                    ligneRepas(r)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCarte()
        }
    }

    private func ligneRepas(_ r: Repas) -> some View {
        let titre = r.section(horaires: ProfilService.shared.profil.horairesRepas).titre
        return NavigationLink {
            DetailRepasVue(repas: r, titreSection: titre, onSupprimer: { repasService.supprimer(r) })
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.aliments.map(\.nomAffiche).joined(separator: " + "))
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("\(titre) · \(r.heure.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())) · annoncé \(r.pronostic?.libelle.lowercased() ?? "—")")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func detail(_ s: CalculPronostics.Synthese) -> some View {
        DisclosureGroup("Tout le détail") {
            VStack(spacing: 0) {
                ForEach(s.parDirection, id: \.direction) { ligne in
                    HStack {
                        Label(libelleAnnonce(ligne.direction), systemImage: ligne.direction.symbole)
                            .foregroundStyle(ligne.direction.couleur)
                        Spacer()
                        Text(ligne.total == 0 ? "—" : "\(ligne.justes) sur \(ligne.total)")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 10)
                    if ligne.direction != DirectionPronostic.allCases.last {
                        Divider()
                    }
                }
            }
            .padding(.top, 8)
        }
        .padding(18)
        .surfaceCarte()
    }

    private func libelleAnnonce(_ d: DirectionPronostic) -> String {
        switch d {
        case .hypo: "Hypo annoncée"
        case .stable: "Stable annoncé"
        case .hyper: "Hyper annoncée"
        }
    }
}
