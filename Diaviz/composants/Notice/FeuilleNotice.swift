//
//  FeuilleNotice.swift
//  diaviz
//

import SwiftUI

/// **Format commun des notices explicatives** (« Comment lire… »).
///
/// Une notice explique ce que *cette app* calcule, avec des schémas
/// fabriqués — aucune donnée personnelle n'est lue. Elle reste hors de la
/// Bibliothèque (qui porte des faits de la littérature, jamais du
/// comportement applicatif).
///
/// Structure imposée, dans cet ordre :
/// 1. **En bref** — la réponse en deux phrases, lisible sans le reste.
/// 2. **Ce qui est mesuré** — la donnée regardée, avec un schéma.
/// 3. **Comment le résultat est rendu** — les règles chiffrées, cas par cas,
///    chacun avec son schéma ou sa pastille, dans le vocabulaire exact de
///    l'écran.
/// 4. **Ce qui est écarté** (si l'analyse exclut des données).
/// 5. **Ce que ça ne dit pas** — les limites.
/// 6. La mention « décrit, ne prescrit pas », ajoutée automatiquement.
///
/// Point d'entrée unique : `BoutonNotice`, en pied de page.
///
/// Règle de contenu : chaque seuil cité doit être celui du code. Une notice
/// qui cite un chiffre le prend dans la configuration du calcul quand elle
/// existe, plutôt que de le recopier.
struct FeuilleNotice<Contenu: View>: View {

    let titre: String
    let enBref: String
    let contenu: Contenu

    @Environment(\.dismiss) private var dismiss

    init(
        titre: String = "Comment lire cette analyse",
        enBref: String,
        @ViewBuilder contenu: () -> Contenu
    ) {
        self.titre = titre
        self.enBref = enBref
        self.contenu = contenu()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    EnBrefNotice(texte: enBref)
                    contenu
                    MentionNotice()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(titre)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}

// MARK: - En bref

/// Bloc d'ouverture : la réponse avant l'explication.
private struct EnBrefNotice: View {
    let texte: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("En bref", systemImage: "lightbulb")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tint)
            Text(markdownNotice: texte)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
    }
}

// MARK: - Section

/// Une carte de notice : titre, paragraphe d'introduction (Markdown
/// accepté), puis contenu libre (schéma, règles, puces).
struct SectionNotice<Contenu: View>: View {

    let titre: String
    let texte: String?
    let contenu: Contenu

    init(_ titre: String, texte: String? = nil, @ViewBuilder contenu: () -> Contenu) {
        self.titre = titre
        self.texte = texte
        self.contenu = contenu()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(titre)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let texte {
                Text(markdownNotice: texte)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            contenu
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCarte()
    }
}

extension SectionNotice where Contenu == EmptyView {
    init(_ titre: String, texte: String) {
        self.init(titre, texte: texte) { EmptyView() }
    }
}

// MARK: - Éléments

/// Une règle : icône teintée, libellé tel qu'il apparaît à l'écran, détail.
struct RegleNotice: View {
    let icone: String
    let couleur: Color
    let titre: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icone)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(couleur)
                .frame(width: 22)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre)
                    .font(.subheadline.weight(.medium))
                Text(markdownNotice: detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Étiquette de verdict, même rendu que les capsules de l'écran.
struct EtiquetteNotice: View {
    let titre: String
    let icone: String
    let couleur: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icone)
                .font(.footnote.weight(.semibold))
            Text(titre)
                .font(.subheadline.weight(.medium))
        }
        .foregroundStyle(couleur)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(couleur.opacity(0.13), in: Capsule())
    }
}

/// Puce de limite (« Ce que ça ne dit pas »).
struct PointNotice: View {
    let texte: String

    init(_ texte: String) { self.texte = texte }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(.tertiary)
                .frame(width: 4, height: 4)
                .padding(.top, 7)
            Text(markdownNotice: texte)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Légende sous un schéma — rappelle qu'il est fabriqué.
struct LegendeSchemaNotice: View {
    let texte: String

    init(_ texte: String) { self.texte = texte }

    var body: some View {
        Text(markdownNotice: texte)
            .font(.caption)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Mention de fin, identique sur toutes les notices.
private struct MentionNotice: View {
    var body: some View {
        Label {
            Text("Diaviz décrit ce qui s'est passé, il ne propose jamais de dose. Toute décision de traitement se prend avec votre médecin.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "stethoscope")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }
}

// MARK: - Point d'entrée

/// Bouton de pied de page qui ouvre une notice. Même libellé et même icône
/// partout, pour qu'on le reconnaisse d'un écran à l'autre.
struct BoutonNotice<Feuille: View>: View {

    let libelle: String
    let feuille: Feuille

    @State private var ouverte = false

    init(_ libelle: String = "Comment lire cette analyse", @ViewBuilder feuille: () -> Feuille) {
        self.libelle = libelle
        self.feuille = feuille()
    }

    var body: some View {
        Button {
            ouverte = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "questionmark.circle")
                Text(libelle)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $ouverte) {
            feuille
        }
    }
}

// MARK: - Markdown

extension Text {
    /// Texte de notice avec Markdown inline (**gras**). Passe par
    /// `AttributedString` plutôt que `LocalizedStringKey` : un « % » dans le
    /// texte (« 80 % des mesures ») serait lu comme un format.
    init(markdownNotice texte: String) {
        if let attribue = try? AttributedString(
            markdown: texte,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            self.init(attribue)
        } else {
            self.init(verbatim: texte)
        }
    }
}
