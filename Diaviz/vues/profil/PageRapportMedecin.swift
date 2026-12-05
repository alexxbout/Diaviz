//
//  PageRapportMedecin.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Génère un rapport PDF à montrer en consultation (diabétologue, médecin
/// traitant) : synthèse type AGP, score du jour, sport avant / pendant /
/// après, nuits, traitement, puis le détail jour par jour.
///
/// Tout est calculé et mis en page sur l'iPhone. Le PDF sort de l'app
/// seulement quand l'utilisateur le partage lui-même (AirDrop, Mail,
/// Fichiers → iCloud Drive, qui permet ensuite d'en partager un lien).
struct PageRapportMedecin: View {

    @Environment(\.modelContext) private var modelContext

    @State private var periode: PeriodeRapport = .deuxSemaines
    @State private var avecDetail = PeriodeRapport.deuxSemaines.detailParDefaut
    @State private var enCours = false
    @State private var progression: (page: Int, total: Int)?
    @State private var fichier: FichierRapport?
    @State private var erreur: String?

    var body: some View {
        Form {
            Section {
                Picker("Période", selection: $periode) {
                    ForEach(PeriodeRapport.allCases) { p in
                        Text(p.libelleCourt).tag(p)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Détail jour par jour", isOn: $avecDetail)
            } header: {
                Text("Contenu")
            } footer: {
                Text(resumeContenu)
            }

            Section {
                Button {
                    Task { await generer() }
                } label: {
                    HStack {
                        Label("Générer le PDF", systemImage: "doc.richtext")
                        Spacer()
                        if enCours {
                            if let progression {
                                Text("\(progression.page)/\(progression.total)")
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            ProgressView()
                        }
                    }
                }
                .disabled(enCours)

                if let fichier {
                    ShareLink(item: fichier.url) {
                        Label("Partager le PDF", systemImage: "square.and.arrow.up")
                    }
                    Text(fichier.resume)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let erreur {
                    Text(erreur)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } footer: {
                Text("""
                Le PDF est créé sur cet iPhone. Pour obtenir un lien, \
                enregistrez-le dans Fichiers → iCloud Drive, puis \
                « Partager » → « Collaborer » en limitant l'accès aux \
                personnes invitées. Pensez à retirer le partage après la \
                consultation. Diaviz n'envoie rien sur Internet et ne \
                donne aucune recommandation de dose.
                """)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Rapport pour le médecin")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: periode) { _, nouvelle in
            avecDetail = nouvelle.detailParDefaut
            fichier = nil
        }
        .onChange(of: avecDetail) { _, _ in
            fichier = nil
        }
    }

    private var resumeContenu: String {
        let pagesDetail = avecDetail ? periode.jours : 0
        let base = "Sommaire, synthèse et AGP, charge d'activité, séances de sport (de 30 min avant à 6 h après), nuits et paramètres"
        let detail = avecDetail ? ", puis une page par jour, du plus récent au plus ancien" : ""
        return "\(base)\(detail). Environ \(6 + pagesDetail) pages."
    }

    private func generer() async {
        enCours = true
        erreur = nil
        fichier = nil
        progression = nil
        defer {
            enCours = false
            progression = nil
        }
        do {
            let donnees = RapportMedecinDonnees.construire(
                contexte: modelContext, periode: periode, avecDetail: avecDetail
            )
            let html = try RapportMedecinDonnees.html(donnees)
            let pdf = try await RapportMedecinPDF.generer(html: html) { page, total in
                progression = (page, total)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(nomFichier())
            try pdf.write(to: url, options: .atomic)
            let pages = progression?.total
            fichier = FichierRapport(
                url: url,
                resume: "Rapport \(periode.libelleCourt) prêt" + (pages.map { " · \($0) pages" } ?? "")
                    + " · \(ByteCountFormatter.string(fromByteCount: Int64(pdf.count), countStyle: .file))"
            )
        } catch {
            erreur = "Génération impossible : \(error.localizedDescription)"
        }
    }

    private func nomFichier() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "fr_FR")
        format.dateFormat = "yyyy-MM-dd"
        return "Diaviz-rapport-\(format.string(from: Date()))-\(periode.jours)j.pdf"
    }
}

private struct FichierRapport {
    let url: URL
    let resume: String
}
