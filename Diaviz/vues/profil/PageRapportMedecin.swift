//
//  PageRapportMedecin.swift
//  diaviz
//

import MessageUI
import QuickLook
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
    @Environment(AnalyseBasaleService.self) private var analyseBasale
    @Environment(AnalyseEndormissementService.self) private var analyseEndormissement
    @Environment(AnalyseCorrectionsService.self) private var analyseCorrections

    @State private var periode: PeriodeRapport = .deuxSemaines
    @State private var detail = ModeDetailRapport.parDefaut(pour: .deuxSemaines)
    @State private var apercu: URL?
    @State private var mailOuvert = false
    @State private var partageMailOuvert = false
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

                Picker("Détail jour par jour", selection: $detail) {
                    ForEach(ModeDetailRapport.allCases) { mode in
                        Text(mode.libelle).tag(mode)
                    }
                }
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
                    Button {
                        apercu = fichier.url
                    } label: {
                        Label("Aperçu", systemImage: "eye")
                    }
                    if MFMailComposeViewController.canSendMail() {
                        Button {
                            mailOuvert = true
                        } label: {
                            Label("Envoyer par mail", systemImage: "envelope")
                        }
                    } else {
                        // App de mail tierce (Gmail, Outlook…) : Mail d'Apple
                        // n'est pas configuré, et un lien mailto: ne peut pas
                        // joindre de fichier. La feuille de partage transmet
                        // le PDF, le texte et l'objet à l'app choisie.
                        Button {
                            partageMailOuvert = true
                        } label: {
                            Label("Envoyer par mail", systemImage: "envelope")
                        }
                    }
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
        .quickLookPreview($apercu)
        .sheet(isPresented: $partageMailOuvert) {
            if let fichier {
                PartageMailRapport(fichier: fichier)
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
        }
        .sheet(isPresented: $mailOuvert) {
            if let fichier {
                RedactionMailRapport(fichier: fichier)
                    .ignoresSafeArea()
            }
        }
        .onChange(of: periode) { _, nouvelle in
            detail = ModeDetailRapport.parDefaut(pour: nouvelle)
            fichier = nil
        }
        .onChange(of: detail) { _, _ in
            fichier = nil
        }
    }

    private var resumeContenu: String {
        let base = "Sommaire, synthèse et AGP, charge d'activité, séances de sport (de 30 min avant à 6 h après), repas, nuits et paramètres, résumé d'une ligne par jour"
        switch detail {
        case .aucun:
            return "\(base)."
        case .marquants:
            return "\(base), puis le détail des seuls jours marquants : hypo sévère, hypo de nuit ou après le sport, changement de réglage, scores extrêmes."
        case .tous:
            return "\(base), puis une page par jour, du plus récent au plus ancien. Environ \(8 + periode.jours) pages."
        }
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
            let basale = analyseBasale.analyse
            let soirs = CalculHyposCoucher.analyser(
                endormissement: analyseEndormissement.analyse,
                corrections: analyseCorrections.analyse,
                timeline: basale.timeline,
                changementDoseRecent: basale.changementDoseRecent
            ).soirs
            let nuits = AnalysesNuitsApp(
                timeline: basale.timeline,
                soirs: soirs,
                verdict: ConstatVerdictBasale(analyse: basale)
            )
            let donnees = RapportMedecinDonnees.construire(
                contexte: modelContext, periode: periode, detail: detail, nuitsApp: nuits
            )
            let html = try RapportMedecinDonnees.html(donnees)
            let pdf = try await RapportMedecinPDF.generer(html: html) { page, total in
                progression = (page, total)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(nomFichier())
            try pdf.write(to: url, options: .atomic)
            let pages = progression?.total
            let mail = MailRapport(
                periode: donnees.meta.periode,
                jours: periode.jours,
                detail: detail,
                prenom: donnees.meta.prenom
            )
            fichier = FichierRapport(
                url: url,
                resume: "Rapport \(periode.libelleCourt) prêt" + (pages.map { " · \($0) pages" } ?? "")
                    + " · \(ByteCountFormatter.string(fromByteCount: Int64(pdf.count), countStyle: .file))",
                objetMail: mail.objet,
                corpsMail: mail.corps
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
    let objetMail: String
    let corpsMail: String
}

/// Mail prérempli qui accompagne le PDF. Texte validé par l'utilisateur le
/// 5 déc. 2026 : « Bonjour, » sans titre, destinataire laissé vide.
private struct MailRapport {
    let periode: String
    let jours: Int
    let detail: ModeDetailRapport
    let prenom: String

    /// « 01/12/2026 – 14/12/2026 » → (« 01/12/2026 », « 14/12/2026 »).
    private var bornes: (debut: String, fin: String) {
        let parties = periode.components(separatedBy: " – ")
        return parties.count == 2 ? (parties[0], parties[1]) : (periode, periode)
    }

    var objet: String {
        "Rapport glycémique du \(bornes.debut) au \(bornes.fin)"
    }

    var corps: String {
        var contenu = [
            "la synthèse du capteur (temps dans la cible, profil glycémique ambulatoire, GMI, variabilité) ;",
            "mon activité physique et son effet sur la glycémie ;",
        ]
        switch detail {
        case .tous:      contenu.append("le détail jour par jour : repas, insuline, resucrages et courbe ;")
        case .marquants: contenu.append("le détail des jours marquants : repas, insuline, resucrages et courbe ;")
        case .aucun:     break
        }
        contenu.append("mes paramètres de traitement actuels.")
        let signature = prenom == "Patient" || prenom.isEmpty ? "" : "\n\(prenom)"
        return """
        Bonjour,

        Vous trouverez en pièce jointe mon rapport glycémique pour la période du \(bornes.debut) au \(bornes.fin) (\(jours) jours), en vue de notre prochaine consultation.

        Il regroupe :
        \(contenu.map { "- \($0)" }.joined(separator: "\n"))

        Les glycémies viennent de mon capteur Dexcom, via Apple Santé. Les repas, l'insuline et l'activité sont saisis par moi dans Diaviz, une application personnelle. Ce n'est pas un dispositif médical, et le rapport ne contient aucune recommandation de dose.

        Le sommaire est cliquable pour aller directement à une partie.

        Bien cordialement,\(signature)
        """
    }
}

/// Écran de rédaction de Mail, PDF joint. Rien ne part sans « Envoyer ».
private struct RedactionMailRapport: UIViewControllerRepresentable {
    let fichier: FichierRapport
    @Environment(\.dismiss) private var fermer

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let vue = MFMailComposeViewController()
        vue.mailComposeDelegate = context.coordinator
        vue.setSubject(fichier.objetMail)
        vue.setMessageBody(fichier.corpsMail, isHTML: false)
        if let donnees = try? Data(contentsOf: fichier.url) {
            vue.addAttachmentData(donnees, mimeType: "application/pdf", fileName: fichier.url.lastPathComponent)
        }
        return vue
    }

    func updateUIViewController(_ vue: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinateur { Coordinateur(fermer: fermer) }

    final class Coordinateur: NSObject, MFMailComposeViewControllerDelegate {
        let fermer: DismissAction
        init(fermer: DismissAction) { self.fermer = fermer }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            fermer()
        }
    }
}


/// Feuille de partage pour une app de mail tierce. L'objet est fourni
/// explicitement à chaque élément (`subjectForActivityType`) : sans lui,
/// certaines apps prennent la première ligne du texte (« Bonjour, ») comme
/// objet.
private struct PartageMailRapport: UIViewControllerRepresentable {
    let fichier: FichierRapport

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(
            activityItems: [
                // Spark (et d'autres) ignorent l'objet transmis et prennent
                // la première ligne du texte : on l'y place.
                ElementPartageMail(contenu: .texte("\(fichier.objetMail)\n\n\(fichier.corpsMail)"), objet: fichier.objetMail),
                ElementPartageMail(contenu: .fichier(fichier.url), objet: fichier.objetMail),
            ],
            applicationActivities: nil
        )
    }

    func updateUIViewController(_ vue: UIActivityViewController, context: Context) {}
}

/// `nonisolated` : UIKit appelle ces méthodes sur une file d'arrière-plan ;
/// isolées au MainActor (réglage par défaut du projet), elles arrêtaient l'app.
nonisolated private final class ElementPartageMail: NSObject, UIActivityItemSource, Sendable {
    enum Contenu: Sendable {
        case texte(String)
        case fichier(URL)
    }

    let contenu: Contenu
    let objet: String

    init(contenu: Contenu, objet: String) {
        self.contenu = contenu
        self.objet = objet
    }

    private var valeur: Any {
        switch contenu {
        case .texte(let texte): texte
        case .fichier(let url): url
        }
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { valeur }

    func activityViewController(_ controller: UIActivityViewController,
                                itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { valeur }

    func activityViewController(_ controller: UIActivityViewController,
                                subjectForActivityType activityType: UIActivity.ActivityType?) -> String { objet }
}
