//
//  EditionFicheVue.swift
//  diaviz
//

import SwiftUI
import SwiftData
import PhotosUI

/// Valeurs de départ d'une fiche créée depuis un repas enregistré.
struct BrouillonFiche {
    var titre: String
    var emoji: String?
    var glucides: Int
    var source: SourceGlucidesFiche
}

/// Création ou modification d'une fiche repas : titre, enseigne, photos,
/// glucides estimés, note. **Pas de champ dose** : une fiche ne porte jamais
/// de dose. Les glucides publiés par l'enseigne peuvent être cherchés si une
/// clé d'API est configurée.
///
/// Rien n'est écrit dans le hub avant « Enregistrer » : les photos ajoutées
/// ou retirées restent en attente jusque-là.
struct EditionFicheVue: View {

    private let fiche: FicheRepas?
    private let onEnregistree: ((FicheRepas) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var titre: String
    @State private var emoji: String
    @State private var enseigne: String
    @State private var note: String
    @State private var glucides: Int?
    @State private var glucides100g: Double?
    @State private var poidsPortion: Double?
    @State private var source: SourceGlucidesFiche
    @State private var sourceURL: String?
    @State private var sourceExtrait: String?
    @State private var sourceDate: Date?

    @State private var nouvellesPhotos: [PhotoEnAttente] = []
    @State private var photosRetirees: Set<UUID> = []
    @State private var selectionPhotos: [PhotosPickerItem] = []
    @State private var appareilPresente = false
    @State private var recherchePresentee = false

    struct PhotoEnAttente: Identifiable {
        let id = UUID()
        let donnees: Data
        var deLEnseigne = false
    }

    init(fiche: FicheRepas?, brouillon: BrouillonFiche? = nil, onEnregistree: ((FicheRepas) -> Void)? = nil) {
        self.fiche = fiche
        self.onEnregistree = onEnregistree
        _titre = State(initialValue: fiche?.titre ?? brouillon?.titre ?? "")
        _emoji = State(initialValue: fiche?.emoji ?? brouillon?.emoji ?? "")
        _enseigne = State(initialValue: fiche?.enseigne ?? "")
        _note = State(initialValue: fiche?.note ?? "")
        _glucides = State(initialValue: fiche?.glucidesEstimes ?? brouillon?.glucides)
        _glucides100g = State(initialValue: fiche?.glucidesPour100g)
        _poidsPortion = State(initialValue: fiche?.poidsPortion)
        _source = State(initialValue: fiche?.sourceGlucides ?? brouillon?.source ?? .estimation)
        _sourceURL = State(initialValue: fiche?.sourceURL)
        _sourceExtrait = State(initialValue: fiche?.sourceExtrait)
        _sourceDate = State(initialValue: fiche?.sourceDateConsultation)
    }

    private var titreNettoye: String { titre.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var peutEnregistrer: Bool { !titreNettoye.isEmpty && glucides != nil }

    private var photosExistantes: [PhotoFiche] {
        (fiche?.photos ?? []).filter { !photosRetirees.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                sectionIdentite
                sectionPhotos
                sectionGlucides
                sectionNote
            }
            .navigationTitle(fiche == nil ? "Nouvelle fiche" : "Modifier la fiche")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { enregistrer() }
                        .disabled(!peutEnregistrer)
                }
            }
            .onChange(of: selectionPhotos) { _, items in
                chargerPhotos(items)
            }
            .fullScreenCover(isPresented: $appareilPresente) {
                AppareilPhoto { donnees in
                    nouvellesPhotos.append(PhotoEnAttente(donnees: donnees))
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $recherchePresentee) {
                ResultatsValeursPublieesVue(
                    titre: titreNettoye,
                    enseigne: enseigne,
                    estimation: glucides
                ) { resultat, photos in
                    appliquer(resultat)
                    // Photos de l'enseigne après les photos personnelles.
                    nouvellesPhotos.append(contentsOf: photos.map { PhotoEnAttente(donnees: $0, deLEnseigne: true) })
                }
            }
        }
    }

    // MARK: - Sections

    private var sectionIdentite: some View {
        Section {
            HStack(spacing: 12) {
                TextField("🍽", text: $emoji)
                    .frame(width: 40)
                    .multilineTextAlignment(.center)
                    .onChange(of: emoji) { _, nouveau in
                        // Un seul emoji.
                        if nouveau.count > 1 { emoji = String(nouveau.suffix(1)) }
                    }
                TextField("Titre (ex. Menu Big Tasty)", text: $titre)
            }
            TextField("Enseigne (facultatif)", text: $enseigne)
                .textInputAutocapitalization(.words)
        }
    }

    private var sectionPhotos: some View {
        Section {
            if !photosExistantes.isEmpty || !nouvellesPhotos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(photosExistantes.filter { !$0.deLEnseigne }) { photo in
                            miniature(photo.donnees) { photosRetirees.insert(photo.id) }
                        }
                        ForEach(nouvellesPhotos.filter { !$0.deLEnseigne }) { photo in
                            miniature(photo.donnees) { nouvellesPhotos.removeAll { $0.id == photo.id } }
                        }
                        ForEach(photosExistantes.filter(\.deLEnseigne)) { photo in
                            miniature(photo.donnees, deLEnseigne: true) { photosRetirees.insert(photo.id) }
                        }
                        ForEach(nouvellesPhotos.filter(\.deLEnseigne)) { photo in
                            miniature(photo.donnees, deLEnseigne: true) { nouvellesPhotos.removeAll { $0.id == photo.id } }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            PhotosPicker(selection: $selectionPhotos, maxSelectionCount: 6, matching: .images) {
                Label("Choisir des photos", systemImage: "photo.on.rectangle")
            }
            if AppareilPhoto.estDisponible {
                Button {
                    appareilPresente = true
                } label: {
                    Label("Prendre une photo", systemImage: "camera")
                }
            }
        } header: {
            Text("Photos")
        }
    }

    private func miniature(_ donnees: Data?, deLEnseigne: Bool = false, retirer: @escaping () -> Void) -> some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let donnees, let image = UIImage(data: donnees) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color(.tertiarySystemFill)
                }
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            .overlay(alignment: .bottom) {
                if deLEnseigne {
                    Text("Enseigne")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(4)
                }
            }
            .accessibilityLabel(deLEnseigne ? "Photo de l'enseigne" : "Photo")

            Button(action: retirer) {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.6))
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .padding(4)
            .accessibilityLabel("Retirer la photo")
        }
    }

    private var sectionGlucides: some View {
        Section {
            HStack {
                Text("Glucides par prise")
                Spacer()
                TextField("—", value: $glucides, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(maxWidth: 80)
                    .onChange(of: glucides) { ancien, nouveau in
                        // Une saisie à la main redevient une estimation.
                        if ancien != nil, nouveau != ancien, source == .web, !valeurAppliquee {
                            source = .estimation
                            sourceURL = nil
                            sourceExtrait = nil
                            sourceDate = nil
                        }
                        valeurAppliquee = false
                    }
                Text("g").foregroundStyle(.secondary)
            }
            ligneFacultative("Pour 100 g", valeur: $glucides100g, unite: "g de glucides")
            ligneFacultative("Poids d'une prise", valeur: $poidsPortion, unite: "g")
            LabeledContent("Source", value: source.libelle)
            if source == .web, let sourceDate {
                LabeledContent("Consultées le", value: FormatFiche.date(sourceDate))
            }

            if CleAPIAnthropic.estConfiguree {
                Button {
                    recherchePresentee = true
                } label: {
                    Label("Chercher les valeurs publiées", systemImage: "magnifyingglass")
                }
                .disabled(titreNettoye.isEmpty)
            }
        } header: {
            Text("Glucides")
        } footer: {
            if CleAPIAnthropic.estConfiguree {
                Text("Glucides pour 100 g et poids facultatifs : ils permettent de saisir une prise en grammes. La recherche envoie seulement le titre et l'enseigne. Aucune glycémie, aucune dose, aucune photo.")
            }
        }
    }

    private func ligneFacultative(_ libelle: String, valeur: Binding<Double?>, unite: String) -> some View {
        HStack {
            Text(libelle)
            Spacer()
            TextField("facultatif", value: valeur, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 90)
            Text(unite).foregroundStyle(.secondary)
        }
    }

    /// Vrai le temps d'un changement de glucides venu des valeurs publiées
    /// (pour ne pas le prendre pour une saisie à la main).
    @State private var valeurAppliquee = false

    private var sectionNote: some View {
        Section("Note") {
            TextField("Composition, variante, remarque…", text: $note, axis: .vertical)
                .lineLimit(2...6)
        }
    }

    // MARK: - Actions

    private func chargerPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        Task {
            for item in items {
                if let donnees = try? await item.loadTransferable(type: Data.self) {
                    nouvellesPhotos.append(PhotoEnAttente(donnees: donnees))
                }
            }
            selectionPhotos = []
        }
    }

    private func appliquer(_ resultat: RechercheValeursPubliees.Resultat) {
        let valeurs = resultat.valeurs.valeurs
        guard !valeurs.isEmpty else { return }
        // Le total ne compte que les valeurs par portion : sans aucune, la
        // prise garde l'estimation et seule la valeur pour 100 g est reprise.
        if resultat.valeurs.totalGlucides > 0 {
            valeurAppliquee = true
            glucides = Int(resultat.valeurs.totalGlucides.rounded())
        }
        // Pour 100 g et poids : seulement pour un plat d'un seul élément.
        if valeurs.count == 1 {
            if let pour100g = valeurs[0].glucides100g { glucides100g = pour100g }
            if let poids = valeurs[0].portionGrammes { poidsPortion = poids }
        }
        source = .web
        var urls: [String] = []
        for v in valeurs where !urls.contains(v.sourceURL) { urls.append(v.sourceURL) }
        sourceURL = urls.joined(separator: "\n")
        sourceExtrait = valeurs.map { v in
            var morceaux: [String] = []
            if let portion = v.glucidesPortion {
                var texte = "\(FormatFiche.libellePortion(v.portionLibelle, grammes: v.portionGrammes).lowercased()) : \(FormatFiche.glucides(portion))"
                if v.portionCalculee { texte += " (calculé)" }
                morceaux.append(texte)
            }
            if let pour100g = v.glucides100g { morceaux.append("pour 100 g : \(FormatFiche.glucides(pour100g))") }
            var ligne = "\(v.nom) — \(morceaux.joined(separator: " · "))"
            if let extrait = v.extrait { ligne += " — « \(extrait) »" }
            return ligne
        }.joined(separator: "\n")
        sourceDate = resultat.dateConsultation
    }

    private func enregistrer() {
        guard let glucides else { return }
        let emojiNettoye = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        let enseigneNettoyee = enseigne.trimmingCharacters(in: .whitespacesAndNewlines)
        let noteNettoyee = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let cible: FicheRepas
        if let fiche {
            cible = fiche
            cible.titre = titreNettoye
        } else {
            cible = FicheRepas(titre: titreNettoye, glucidesEstimes: glucides)
            FichesRepasService.creer(cible, contexte: modelContext)
        }
        cible.emoji = emojiNettoye.isEmpty ? nil : emojiNettoye
        cible.enseigne = enseigneNettoyee.isEmpty ? nil : enseigneNettoyee
        cible.note = noteNettoyee.isEmpty ? nil : noteNettoyee
        cible.glucidesEstimes = max(0, glucides)
        cible.glucidesPour100g = glucides100g.flatMap { $0 > 0 && $0 <= 100 ? $0 : nil }
        cible.poidsPortion = poidsPortion.flatMap { $0 > 0 ? $0 : nil }
        cible.sourceGlucides = source
        cible.sourceURL = source == .web ? sourceURL : nil
        cible.sourceExtrait = source == .web ? sourceExtrait : nil
        cible.sourceDateConsultation = source == .web ? sourceDate : nil

        for photo in (fiche?.photos ?? []) where photosRetirees.contains(photo.id) {
            FichesRepasService.supprimerPhoto(photo, contexte: modelContext)
        }
        for photo in nouvellesPhotos {
            FichesRepasService.ajouterPhoto(photo.donnees, a: cible, deLEnseigne: photo.deLEnseigne, contexte: modelContext)
        }
        FichesRepasService.enregistrer(contexte: modelContext)
        onEnregistree?(cible)
        dismiss()
    }
}
