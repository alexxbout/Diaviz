//
//  PageFicheRepas.swift
//  diaviz
//

import SwiftUI
import SwiftData

/// Page d'une fiche repas : « Que s'est-il passé chaque fois que j'ai pris
/// ce plat ? ». Photos, glucides déclarés et leur source, plage des doses
/// prises (historique, pas une consigne), courbes de toutes les prises
/// alignées sur le repas et tableau des prises.
///
/// Médianes et plages seulement : aucune phrase de recommandation. Les
/// prises dont la courbe ne mesure pas que ce repas (mêmes exclusions que
/// « Repas à revoir ») restent listées, repérées par un cercle en
/// pointillé, et sortent des statistiques.
struct PageFicheRepas: View {

    let fiche: FicheRepas

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(RepasService.self) private var repasService

    @State private var prises: [PriseFiche]?
    @State private var editionPresentee = false
    @State private var confirmationSuppression = false

    var body: some View {
        // Après « Supprimer », la page peut se redessiner une fois avant de
        // se refermer : ne plus lire la fiche à ce moment-là.
        if fiche.estEncoreDansLeHub {
            contenu
        }
    }

    private var contenu: some View {
        let lignes = CalculFicheRepas.lignes(prises ?? [])
        let resume = CalculFicheRepas.resume(prises ?? [])
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if fiche.premierePhoto != nil { sectionPhotos }
                sectionGlucides(resume)
                sectionPrises(lignes, resume: resume)
            }
            .padding(.vertical, 16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(fiche.titre)
        .navigationBarTitleDisplayMode(.large)
        .toolbar { menuActions }
        .task(id: repasService.repas.count) {
            prises = await FichesRepasService.chargerPrises(ficheId: fiche.id, contexte: modelContext)
        }
        .sheet(isPresented: $editionPresentee) {
            EditionFicheVue(fiche: fiche)
        }
        .alert("Supprimer cette fiche ?", isPresented: $confirmationSuppression) {
            Button("Supprimer", role: .destructive) {
                FichesRepasService.supprimer(fiche, contexte: modelContext)
                dismiss()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("La fiche et ses photos sont supprimées. Les repas pris depuis elle restent dans le journal.")
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var menuActions: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    editionPresentee = true
                } label: {
                    Label("Modifier", systemImage: "pencil")
                }
                Button {
                    FichesRepasService.archiver(fiche, archivee: !fiche.archivee, contexte: modelContext)
                } label: {
                    if fiche.archivee {
                        Label("Remettre dans « Mes fiches »", systemImage: "tray.and.arrow.up")
                    } else {
                        Label("Archiver", systemImage: "archivebox")
                    }
                }
                Button(role: .destructive) {
                    confirmationSuppression = true
                } label: {
                    Label("Supprimer", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .accessibilityLabel("Actions sur la fiche")
            }
        }
    }

    // MARK: - Photos

    /// Photos personnelles d'abord, puis celle de l'enseigne. Une seule
    /// photo s'affiche directement, sans carrousel.
    private var photosLisibles: [(photo: PhotoFiche, image: UIImage)] {
        fiche.photos.compactMap { photo in
            photo.donnees.flatMap(UIImage.init(data:)).map { (photo, $0) }
        }
    }

    @ViewBuilder
    private var sectionPhotos: some View {
        let photos = photosLisibles
        Group {
            if photos.count == 1, let seule = photos.first {
                imagePhoto(seule.image, deLEnseigne: seule.photo.deLEnseigne)
            } else if !photos.isEmpty {
                TabView {
                    ForEach(photos, id: \.photo.id) { element in
                        imagePhoto(element.image, deLEnseigne: element.photo.deLEnseigne)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
            }
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .padding(.horizontal, 16)
        .accessibilityLabel("Photos du plat")
    }

    /// Cadre fixe (220 pt de haut) : rognée pour un ratio courant, entière
    /// sur fond neutre pour un ratio extrême (voir `PhotoFicheCadree`).
    private func imagePhoto(_ image: UIImage, deLEnseigne: Bool) -> some View {
        PhotoFicheCadree(image: image, hauteur: 220, coinArrondi: 0)
            .overlay(alignment: .bottomLeading) {
                if deLEnseigne {
                    Text("Photo de l'enseigne")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(10)
                }
            }
    }

    // MARK: - Glucides et doses

    private func sectionGlucides(_ resume: ResumeFicheRepas) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let enseigne = fiche.enseigne {
                Text(enseigne)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 32)
            }
            CarteRegroupee {
                LigneMetrique(
                    libelle: fiche.poidsPortion.map { "Glucides par prise (\(FormatFiche.poids($0)))" } ?? "Glucides par prise",
                    valeur: "\(fiche.glucidesEstimes) g",
                    sousValeur: fiche.sourceGlucides.libelle
                )
                .padding(.vertical, 12)
                if let pour100g = fiche.glucidesPour100g {
                    Divider().padding(.leading, 16)
                    LigneMetrique(
                        libelle: "Glucides pour 100 g",
                        valeur: FormatFiche.glucides(pour100g),
                        sousValeur: fiche.sourceGlucides.libelle
                    )
                    .padding(.vertical, 12)
                }
                if fiche.sourceGlucides == .web {
                    Divider().padding(.leading, 16)
                    sourceWeb
                }
                Divider().padding(.leading, 16)
                LigneMetrique(
                    libelle: "Doses prises (min–max)",
                    valeur: plageDoses(resume),
                    sousValeur: "Historique, pas une consigne"
                )
                .padding(.vertical, 12)
                if let note = fiche.note {
                    Divider().padding(.leading, 16)
                    Text(note)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(16)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var sourceWeb: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let extrait = fiche.sourceExtrait {
                Text(extrait)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(liensSource, id: \.self) { lien in
                if let url = URL(string: lien) {
                    Button {
                        openURL(url)
                    } label: {
                        Text(url.host() ?? lien)
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .buttonStyle(.borderless)
                }
            }
            if let date = fiche.sourceDateConsultation {
                Text("Consultées le \(FormatFiche.date(date))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var liensSource: [String] {
        (fiche.sourceURL ?? "")
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func plageDoses(_ resume: ResumeFicheRepas) -> String {
        guard let mini = resume.doseMin, let maxi = resume.doseMax else { return "—" }
        if mini == maxi { return mini.doseInsulineFormatee }
        return "\(mini.formatted(.number.precision(.fractionLength(0...1))))–\(maxi.doseInsulineFormatee)"
    }

    // MARK: - Prises

    @ViewBuilder
    private func sectionPrises(_ lignes: [LignePriseFiche], resume: ResumeFicheRepas) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titrePrises(resume))
                .font(.title3.bold())
                .padding(.horizontal, 32)

            if prises == nil {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else if lignes.isEmpty {
                CarteRegroupee {
                    Text("Aucune prise pour l'instant. Choisissez cette fiche dans « Mes fiches » à la saisie d'un repas.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(16)
                }
                .padding(.horizontal, 16)
            } else {
                if lignes.contains(where: { !$0.courbe.isEmpty }) {
                    CarteRegroupee {
                        GraphiquePrisesFiche(
                            lignes: lignes,
                            seuils: ProfilService.shared.profil.seuilsGlycemiques
                        )
                        .padding(16)
                    }
                    .padding(.horizontal, 16)
                }
                if resume.nombreRetenues > 0 {
                    CarteRegroupee {
                        LigneMetrique(libelle: "Glycémie avant", valeur: FormatFiche.glycemie(resume.medianeAvant), sousValeur: "médiane")
                            .padding(.vertical, 10)
                        Divider().padding(.leading, 16)
                        LigneMetrique(libelle: "Pic", valeur: FormatFiche.glycemie(resume.medianePic), sousValeur: "médiane")
                            .padding(.vertical, 10)
                        Divider().padding(.leading, 16)
                        LigneMetrique(libelle: "À 3 h", valeur: FormatFiche.glycemie(resume.medianeTroisHeures), sousValeur: "médiane")
                            .padding(.vertical, 10)
                    }
                    .padding(.horizontal, 16)
                }
                tableau(lignes)
            }
        }
    }

    private func titrePrises(_ resume: ResumeFicheRepas) -> String {
        guard resume.nombrePrises > 0 else { return "Prises" }
        if resume.nombreRetenues == resume.nombrePrises {
            return FormatFiche.nombrePrises(resume.nombrePrises)
        }
        return "\(FormatFiche.nombrePrises(resume.nombrePrises)) · \(resume.nombreRetenues) comptée\(resume.nombreRetenues > 1 ? "s" : "")"
    }

    private func tableau(_ lignes: [LignePriseFiche]) -> some View {
        CarteRegroupee {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Prise").gridColumnAlignment(.leading)
                    Text("Avant")
                    Text("Pic")
                    Text("+3 h")
                    Text("Dose")
                }
                .font(.caption.bold())
                .foregroundStyle(.secondary)

                ForEach(lignes) { ligne in
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                if ligne.prise.polluee {
                                    Image(systemName: "circle.dashed")
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel("Hors statistiques")
                                }
                                Text(FormatFiche.dateCourte(ligne.prise.heure))
                            }
                            if let raison = raison(ligne.prise) {
                                Text(raison)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .gridColumnAlignment(.leading)
                        Text(FormatFiche.glycemie(ligne.glycemieAvant))
                        Text(FormatFiche.glycemie(ligne.pic))
                            .foregroundStyle(ligne.horsCible ? .orange : .primary)
                        Text(FormatFiche.glycemie(ligne.aTroisHeures))
                        Text(ligne.prise.dose > 0 ? ligne.prise.dose.doseInsulineFormatee : "—")
                    }
                    .font(.callout)
                    .monospacedDigit()
                }
            }
            .padding(16)
        }
        .padding(.horizontal, 16)
    }

    private func raison(_ prise: PriseFiche) -> String? {
        if prise.exclueManuellement { return "exclue des analyses" }
        let raisons = RaisonExclusionFenetre.allCases.filter { prise.raisonsExclusion.contains($0) }
        guard !raisons.isEmpty else { return nil }
        return raisons.map(\.libelle).joined(separator: ", ")
    }
}
