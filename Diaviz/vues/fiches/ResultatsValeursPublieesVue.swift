//
//  ResultatsValeursPublieesVue.swift
//  diaviz
//

import SwiftUI

/// Résultat de la recherche des glucides publiés par l'enseigne : chaque
/// élément trouvé avec sa portion, l'extrait de la source et le lien ; les
/// éléments introuvables **sans chiffre** ; le total sourcé face à
/// l'estimation de l'utilisateur. L'écart est affiché, jamais arbitré :
/// l'utilisateur choisit.
struct ResultatsValeursPublieesVue: View {

    let titre: String
    let enseigne: String
    let estimation: Int?
    /// Résultat retenu et photos de l'enseigne choisies (une par élément au
    /// plus, déjà téléchargées).
    let onUtiliser: (RechercheValeursPubliees.Resultat, [Data]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var resultat: RechercheValeursPubliees.Resultat?
    @State private var erreur: String?
    @State private var tentative = 0
    /// Photos candidates par valeur (`ValeurPubliee.id`), chargées après la
    /// recherche. Une valeur sans candidat n'a pas d'entrée.
    @State private var candidats: [String: [PhotoProduitTrouvee]] = [:]
    /// Choix par valeur : absent = première image, `.some(nil)` = aucune.
    @State private var choix: [String: URL?] = [:]
    @State private var valeurEnChoix: ValeurPubliee?

    var body: some View {
        NavigationStack {
            Group {
                if let resultat {
                    contenu(resultat)
                } else if let erreur {
                    ContentUnavailableView {
                        Label("Recherche impossible", systemImage: "exclamationmark.magnifyingglass")
                    } description: {
                        Text(erreur)
                    } actions: {
                        Button("Réessayer") {
                            self.erreur = nil
                            tentative += 1
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Recherche des valeurs publiées…")
                            .foregroundStyle(.secondary)
                        Text("Peut prendre une minute.")
                            .font(.footnote)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Valeurs publiées")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", role: .cancel) { dismiss() }
                }
            }
            .task(id: tentative) { await rechercher() }
            .task(id: resultat?.dateConsultation) { await chargerImages() }
            .sheet(item: $valeurEnChoix) { valeur in
                ChoixImageProduit(
                    nom: valeur.nom,
                    images: candidats[valeur.id] ?? [],
                    choisie: imageChoisie(valeur.id)?.url
                ) { url in
                    choix[valeur.id] = .some(url)
                }
            }
        }
    }

    private func rechercher() async {
        do {
            resultat = try await RechercheValeursPubliees.rechercher(
                titre: titre,
                enseigne: enseigne.isEmpty ? nil : enseigne
            )
        } catch is CancellationError {
            return
        } catch {
            self.erreur = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func chargerImages() async {
        guard let resultat else { return }
        await withTaskGroup(of: (String, [PhotoProduitTrouvee]).self) { groupe in
            for valeur in resultat.valeurs.valeurs {
                groupe.addTask {
                    (valeur.id, await ImagesProduit.candidats(pour: valeur, urlsConsultees: resultat.urlsConsultees))
                }
            }
            for await (id, images) in groupe where !images.isEmpty {
                candidats[id] = images
            }
        }
    }

    private func imageChoisie(_ id: String) -> PhotoProduitTrouvee? {
        guard let images = candidats[id], !images.isEmpty else { return nil }
        guard let selection = choix[id] else { return images.first }
        guard let url = selection else { return nil }
        return images.first { $0.url == url }
    }

    private func photosChoisies(_ resultat: RechercheValeursPubliees.Resultat) -> [Data] {
        var vues: Set<URL> = []
        return resultat.valeurs.valeurs.compactMap { imageChoisie($0.id) }
            .filter { vues.insert($0.url).inserted }
            .map(\.donnees)
    }

    // MARK: - Contenu

    private func contenu(_ resultat: RechercheValeursPubliees.Resultat) -> some View {
        let valeurs = resultat.valeurs
        let sansChiffre = valeurs.introuvables + valeurs.rejetes
        return List {
            if !valeurs.valeurs.isEmpty {
                Section {
                    ForEach(valeurs.valeurs) { valeur in
                        ligne(valeur)
                    }
                } header: {
                    Text(enseigne.isEmpty ? titre : "\(titre) · \(enseigne)")
                        .textCase(nil)
                }
            }

            if !sansChiffre.isEmpty {
                Section {
                    ForEach(sansChiffre) { element in
                        ligneIntrouvable(element, incomplete: valeurs.rechercheIncomplete)
                    }
                } header: {
                    Text(valeurs.rechercheIncomplete ? "Sans valeur" : "Introuvables")
                } footer: {
                    if valeurs.rechercheIncomplete {
                        Text("La limite de recherche a été atteinte avant la fin : une valeur publiée peut exister. Pas de chiffre proposé.")
                    } else {
                        Text("Aucune valeur publiée vérifiable : pas de chiffre proposé.")
                    }
                }
            }

            if valeurs.estVide {
                Section {
                    Text("Aucune valeur publiée n'a pu être vérifiée pour ce repas.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    LabeledContent("Total sourcé, par portion", value: valeurs.totalGlucides > 0 ? FormatFiche.glucides(valeurs.totalGlucides) : "—")
                    LabeledContent("Votre estimation", value: estimation.map { "\($0) g" } ?? "—")
                    if let estimation, valeurs.totalGlucides > 0 {
                        let ecart = Int(valeurs.totalGlucides.rounded()) - estimation
                        LabeledContent("Écart", value: ecart == 0 ? "aucun" : (ecart > 0 ? "+\(ecart) g" : "\(ecart) g"))
                    }
                } footer: {
                    Text(piedTotal(valeurs, sansChiffre: !sansChiffre.isEmpty, date: resultat.dateConsultation))
                }

                Section {
                    Button {
                        onUtiliser(resultat, photosChoisies(resultat))
                        dismiss()
                    } label: {
                        Text("Utiliser ces valeurs")
                            .frame(maxWidth: .infinity)
                    }
                    Button {
                        dismiss()
                    } label: {
                        Text("Garder mon estimation")
                            .frame(maxWidth: .infinity)
                    }
                }
            }

            #if DEBUG
            if let cout = resultat.cout {
                Section {
                } footer: {
                    Text(cout.libelle)
                        .font(.caption2)
                        .monospacedDigit()
                }
            }
            #endif
        }
    }

    private func piedTotal(_ valeurs: ResultatValeursPubliees, sansChiffre: Bool, date: Date) -> String {
        var phrases: [String] = []
        let n = valeurs.sansPortion.count
        if n > 0 {
            phrases.append(n == 1
                ? "1 élément n'a de valeur que pour 100 g : il n'est pas compté dans le total."
                : "\(n) éléments n'ont de valeur que pour 100 g : ils ne sont pas comptés dans le total.")
        }
        if sansChiffre { phrases.append("Le total sourcé ne compte pas les éléments introuvables.") }
        if phrases.isEmpty { phrases.append("Consultées le \(FormatFiche.date(date)).") }
        return phrases.joined(separator: " ")
    }

    private func ligneIntrouvable(_ element: ElementIntrouvable, incomplete: Bool) -> some View {
        let rejete = element.raison == ValidationValeursPubliees.raisonSourceNonConsultee
            || element.raison == ValidationValeursPubliees.raisonRecopieNonVerifiable
        return HStack(alignment: .firstTextBaseline) {
            Image(systemName: "circle.dashed")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(ValidationValeursPubliees.tronquer(element.nom, a: ValidationValeursPubliees.longueurMaxNom))
                    .lineLimit(2)
                if let raison = element.raison {
                    Text(ValidationValeursPubliees.tronquer(raison, a: ValidationValeursPubliees.longueurMaxRaison))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer()
            Text(incomplete && !rejete ? "Recherche incomplète" : "Introuvable")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func ligne(_ valeur: ValeurPubliee) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if let images = candidats[valeur.id], !images.isEmpty {
                vignette(valeur, images: images)
            }
            detail(valeur)
        }
    }

    /// Photo choisie pour l'élément ; toucher ouvre le choix parmi les
    /// candidates (ou « Aucune »).
    private func vignette(_ valeur: ValeurPubliee, images: [PhotoProduitTrouvee]) -> some View {
        Button {
            valeurEnChoix = valeur
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let image = imageChoisie(valeur.id), let ui = UIImage(data: image.donnees) {
                        Image(uiImage: ui).resizable().scaledToFill()
                    } else {
                        Image(systemName: "photo.badge.plus")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(.tertiarySystemFill))
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))

                if images.count > 1 {
                    Text("\(images.count)")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(3)
                }
            }
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Photo du produit, \(images.count) proposée\(images.count > 1 ? "s" : "")")
    }

    private func detail(_ valeur: ValeurPubliee) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(valeur.nom)
            LigneValeurPubliee(libelle: FormatFiche.libellePortion(valeur.portionLibelle, grammes: valeur.portionGrammes),
                               valeur: valeur.glucidesPortion)
            if valeur.portionCalculee {
                Text("Calculé à partir du poids de la portion publié")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            LigneValeurPubliee(libelle: "Pour 100 g", valeur: valeur.glucides100g)
            if let extrait = valeur.extrait {
                Text("« \(extrait) »")
                    .font(.caption)
                    .italic()
                    .foregroundStyle(.secondary)
            }
            if let url = URL(string: valeur.sourceURL) {
                Button {
                    openURL(url)
                } label: {
                    Text(url.host() ?? valeur.sourceURL)
                        .font(.caption)
                        .lineLimit(1)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
    }
}

/// « Par portion (150 g) ……… 46 g » ou « Pour 100 g ……… non publié ».
private struct LigneValeurPubliee: View {
    let libelle: String
    let valeur: Double?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(libelle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            if let valeur {
                Text(FormatFiche.glucides(valeur))
                    .font(.subheadline.bold())
                    .monospacedDigit()
            } else {
                Text("non publié")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

/// Choix de la photo d'un élément parmi les images trouvées, ou « Aucune ».
private struct ChoixImageProduit: View {
    let nom: String
    let images: [PhotoProduitTrouvee]
    let choisie: URL?
    let onChoisir: (URL?) -> Void

    @Environment(\.dismiss) private var dismiss

    private let colonnes = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: colonnes, spacing: 8) {
                    ForEach(images) { image in
                        Button {
                            onChoisir(image.url)
                            dismiss()
                        } label: {
                            case_(selectionnee: image.url == choisie) {
                                if let ui = UIImage(data: image.donnees) {
                                    Image(uiImage: ui).resizable().scaledToFill()
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        onChoisir(nil)
                        dismiss()
                    } label: {
                        case_(selectionnee: choisie == nil) {
                            Label("Aucune", systemImage: "nosign")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color(.tertiarySystemFill))
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding()
            }
            .navigationTitle(nom)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", role: .cancel) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func case_<Contenu: View>(selectionnee: Bool, @ViewBuilder contenu: () -> Contenu) -> some View {
        contenu()
            .frame(height: 110)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(selectionnee ? Color.accentColor : .clear, lineWidth: 3)
            }
            .overlay(alignment: .topTrailing) {
                if selectionnee {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .font(.title3)
                        .padding(6)
                }
            }
            .contentShape(Rectangle())
    }
}
