//
//  SheetEpisode.swift
//  diaviz
//

import SwiftData
import SwiftUI

/// Saisie d'un épisode déclaré : démarrer maintenant, ajouter un épisode
/// passé (dates libres), ou modifier un épisode existant.
struct SheetEpisode: View {

    enum Mode {
        /// Épisode en cours, début réglable dans le passé.
        case demarrer
        /// Épisode déjà terminé, début et fin libres.
        case passe
        case modifier(EpisodeDeclare)
    }

    enum DureePrevue: String, CaseIterable, Identifiable {
        case indeterminee = "Indéterminée"
        case trois = "3 j"
        case cinq = "5 j"
        case sept = "7 j"
        case autre = "Autre"

        var id: String { rawValue }

        var jours: Int? {
            switch self {
            case .trois: 3
            case .cinq:  5
            case .sept:  7
            default:     nil
            }
        }
    }

    let mode: Mode

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var categorie: CategorieEpisode = .medicament
    @State private var titre = ""
    @State private var note = ""
    @State private var bilan = ""
    @State private var debut = Date()
    @State private var fin = Date()
    @State private var duree: DureePrevue = .indeterminee
    @State private var finPrevueAutre = Date().addingTimeInterval(10 * 86_400)
    @State private var exclure = true
    /// L'utilisateur a touché au switch : changer de catégorie ne l'écrase
    /// plus avec la valeur par défaut.
    @State private var exclureTouche = false
    @State private var inclureAuRapport = true
    @State private var initialise = false

    private var episodeModifie: EpisodeDeclare? {
        if case .modifier(let e) = mode, e.estEncoreDansLeHub { return e }
        return nil
    }

    /// L'épisode saisi a une fin (passé, ou modification d'un épisode clos).
    private var aUneFin: Bool {
        switch mode {
        case .demarrer:          false
        case .passe:             true
        case .modifier(let e):   e.estEncoreDansLeHub && e.fin != nil
        }
    }

    private var titreNavigation: String {
        switch mode {
        case .demarrer: "Nouvel épisode"
        case .passe:    "Épisode passé"
        case .modifier: "Modifier l'épisode"
        }
    }

    private var libelleBouton: String {
        switch mode {
        case .demarrer: "Démarrer l'épisode"
        case .passe:    "Ajouter l'épisode"
        case .modifier: "Enregistrer"
        }
    }

    private var datesValides: Bool {
        !aUneFin || fin > debut
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    selecteurCategorie
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    TextField(categorie.titreParDefaut, text: $titre)
                    TextField("Note (facultatif)", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                } header: {
                    Text("Titre")
                }

                Section("Début") {
                    DatePicker(selection: $debut, in: ...Date(), displayedComponents: .date) {
                        Label("Date", systemImage: "calendar")
                    }
                    DatePicker(selection: $debut, in: ...Date(), displayedComponents: .hourAndMinute) {
                        Label("Heure", systemImage: "clock")
                    }
                }

                if aUneFin {
                    Section {
                        DatePicker(selection: $fin, in: debut...Date(), displayedComponents: .date) {
                            Label("Date", systemImage: "calendar")
                        }
                        DatePicker(selection: $fin, in: debut...Date(), displayedComponents: .hourAndMinute) {
                            Label("Heure", systemImage: "clock")
                        }
                    } header: {
                        Text("Fin")
                    } footer: {
                        if !datesValides { Text("La fin doit suivre le début.") }
                    }
                    Section("Bilan") {
                        TextField("En une phrase (facultatif)", text: $bilan, axis: .vertical)
                            .lineLimit(1...4)
                    }
                } else {
                    Section("Durée prévue") {
                        Picker("Durée prévue", selection: $duree) {
                            ForEach(DureePrevue.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.large)
                        .labelsHidden()
                        if duree == .autre {
                            DatePicker(selection: $finPrevueAutre, in: debut..., displayedComponents: .date) {
                                Label("Fin prévue", systemImage: "flag.checkered")
                            }
                        }
                    }
                }

                Section {
                    Toggle("Exclure des analyses", isOn: Binding(
                        get: { exclure },
                        set: { exclure = $0; exclureTouche = true }
                    ))
                } footer: {
                    Text("Exclusion activée par défaut pour Médicament et Maladie : les ratios, la basale et les tendances n'apprennent pas de cette période.")
                }

                Section {
                    Toggle("Inclure au rapport médecin", isOn: $inclureAuRapport)
                }

                Section {
                    Button(action: valider) {
                        Text(libelleBouton)
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!datesValides)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(titreNavigation)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
            }
            .onChange(of: categorie) { _, nouvelle in
                if !exclureTouche { exclure = nouvelle.exclutParDefaut }
            }
            .onAppear(perform: initialiser)
        }
    }

    // MARK: - Catégories

    /// Une seule ligne qui défile horizontalement, sans retour à la ligne.
    private var selecteurCategorie: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CategorieEpisode.allCases) { c in
                        let choisie = c == categorie
                        Button {
                            categorie = c
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: c.icone)
                                    .foregroundStyle(choisie ? Color.white : c.teinte)
                                Text(c.libelle)
                                    .foregroundStyle(choisie ? Color.white : Color.primary)
                            }
                            .font(.subheadline.weight(choisie ? .bold : .medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(choisie ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(c)
                        .accessibilityAddTraits(choisie ? .isSelected : [])
                    }
                }
                .fixedSize()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .sensoryFeedback(.selection, trigger: categorie)
            .task {
                try? await Task.sleep(for: .milliseconds(150))
                withAnimation(.snappy) { proxy.scrollTo(categorie, anchor: .center) }
            }
            .onChange(of: categorie) { _, c in
                withAnimation(.snappy) { proxy.scrollTo(c, anchor: .center) }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Actions

    private func initialiser() {
        guard !initialise else { return }
        initialise = true
        switch mode {
        case .demarrer:
            exclure = categorie.exclutParDefaut
        case .passe:
            debut = Date().addingTimeInterval(-7 * 86_400)
            fin = Date().addingTimeInterval(-2 * 86_400)
            exclure = categorie.exclutParDefaut
        case .modifier(let e):
            guard e.estEncoreDansLeHub else { return }
            categorie = e.categorie
            titre = e.titre
            note = e.note ?? ""
            bilan = e.bilan ?? ""
            debut = e.debut
            fin = e.fin ?? Date()
            exclure = e.exclureDesAnalyses
            exclureTouche = true
            inclureAuRapport = e.inclureAuRapport
            if let prevue = e.finPrevue {
                let jours = Int((prevue.timeIntervalSince(e.debut) / 86_400).rounded())
                duree = DureePrevue.allCases.first { $0.jours == jours } ?? .autre
                finPrevueAutre = prevue
            } else {
                duree = .indeterminee
            }
        }
    }

    private var finPrevueChoisie: Date? {
        if let jours = duree.jours { return debut.addingTimeInterval(Double(jours) * 86_400) }
        return duree == .autre ? max(finPrevueAutre, debut.addingTimeInterval(3600)) : nil
    }

    private func texteOuNil(_ s: String) -> String? {
        let propre = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return propre.isEmpty ? nil : propre
    }

    private func valider() {
        let titrePropre = titre.trimmingCharacters(in: .whitespacesAndNewlines)
        if let e = episodeModifie {
            e.categorie = categorie
            e.titre = titrePropre
            e.note = texteOuNil(note)
            e.debut = debut
            if e.fin != nil {
                e.fin = fin
                e.bilan = texteOuNil(bilan)
            } else {
                e.finPrevue = finPrevueChoisie
            }
            e.exclureDesAnalyses = exclure
            e.inclureAuRapport = inclureAuRapport
            EpisodesDeclaresService.enregistrer(contexte: modelContext)
        } else {
            let passe = aUneFin
            let episode = EpisodeDeclare(
                debut: debut,
                fin: passe ? fin : nil,
                finPrevue: passe ? nil : finPrevueChoisie,
                categorie: categorie,
                titre: titrePropre,
                note: texteOuNil(note),
                bilan: passe ? texteOuNil(bilan) : nil,
                exclureDesAnalyses: exclure,
                inclureAuRapport: inclureAuRapport
            )
            EpisodesDeclaresService.demarrer(episode, contexte: modelContext)
        }
        dismiss()
    }
}

#if DEBUG
#Preview("Démarrer") {
    SheetEpisode(mode: .demarrer)
        .modelContainer(for: EpisodeDeclare.self, inMemory: true)
}

#Preview("Épisode passé") {
    SheetEpisode(mode: .passe)
        .modelContainer(for: EpisodeDeclare.self, inMemory: true)
}
#endif
