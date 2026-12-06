//
//  CarteJourneeJournal.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Carte « Journée » en tête du Journal : temps dans la cible du jour et la
/// courbe en mode compact. Mène à l'écran Journée.
///
/// Teinte neutre : la glycémie n'est pas un domaine de saisie, et une
/// couleur de statut (vert) n'habille jamais une carte (`PaletteDiaviz`).
struct CarteJourneeJournal: View {

    /// Change à chaque saisie du jour : relit la journée.
    let cle: Int

    @Environment(\.modelContext) private var modelContext
    @State private var journee: Journee?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EnTeteResumeDomaine(icone: "waveform.path.ecg", titre: "Journée", couleur: DomaineDiaviz.neutre.couleur,
                                heure: nil, badgeImport: nil)
            CorpsResume(resume: resume, couleur: DomaineDiaviz.neutre.couleur)
            if let journee, !journee.glycemies.isEmpty {
                GraphiqueJournee(journee: journee, mode: .compact)
                    .frame(height: 84)
                    .padding(.top, 10)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .surfaceCarte()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CarteResumeJour.libelle(titre: "Journée", resume: resume))
        .accessibilityAddTraits(.isButton)
        .task(id: cle) {
            journee = ChargeurJournee.charger(jour: .now, contexte: modelContext)
        }
    }

    private var resume: ResumeDomaine {
        guard let journee, !journee.glycemies.isEmpty else {
            return .init(valeur: "—", etat: .aucun, detail: "Aucune glycémie aujourd'hui")
        }
        let n = journee.evenements.count
        let valeur = journee.score.map { "\(Int($0.tir.rounded())) %" }
            ?? journee.moyenne.map { "\(Int($0.rounded())) mg/dL" } ?? "—"
        let quoi = journee.score != nil ? "Dans la cible" : "Moyenne"
        return .init(valeur: valeur, etat: .aujourdhui,
                     detail: "\(quoi) · \(n) événement\(n > 1 ? "s" : "")")
    }
}
