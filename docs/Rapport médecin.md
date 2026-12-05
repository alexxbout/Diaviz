# Rapport pour le médecin (PDF)

Profil → **Rapport pour le médecin** : choix de la période (3 j, 7 j, 14 j, 1 mois, 3 mois) et du détail jour par jour (aucun, jours marquants, tous), puis **Générer le PDF**, **Aperçu** (Quick Look) et **Partager** (AirDrop, Mail, Fichiers → iCloud Drive pour obtenir un lien).

**Envoyer par mail** joint le PDF à un mail prérempli (objet « Rapport glycémique du … au … », « Bonjour, », liste du contenu selon le détail choisi, mention « pas un dispositif médical »), destinataire vide. Avec Mail d'Apple configuré : écran de rédaction de Mail. Sinon : feuille de partage, l'utilisateur choisit son app (un lien `mailto:` ne peut pas joindre de fichier). L'objet est transmis par `subjectForActivityType` et répété en première ligne du texte, car certaines apps (Spark) l'ignorent et prennent la première ligne. Les éléments partagés sont `nonisolated` : UIKit les lit hors du fil principal.

Tout reste sur l'iPhone : aucun serveur, aucune requête réseau. Le rapport ne contient aucune recommandation de dose.

## Architecture

| Fichier | Rôle |
|---|---|
| `services/rapport/RapportMedecinDonnees.swift` | Lit le hub SwiftData sur la période et assemble un JSON plat (`DonneesRapport`). Réutilise les calculs de l'app : score du jour (`CalculScoreJournalier`), verdicts de resucrage (`CalculVerdictsResucrage`), IOB (`IOBCalculateur`), charge d'activité (`ChargeActiveService`). |
| `rapport/RapportMedecin.html` | Gabarit autonome (HTML + SVG + JS, sans dépendance). Met en page les données et calcule seulement les statistiques standard du consensus 2019 (TIR/TBR/TAR, CV, GMI, AGP). Chaque page fait 794 × 1123 px. |
| `services/rapport/RapportMedecinPDF.swift` | Charge la page dans un `WKWebView` hors écran, capture chaque page en PDF vectoriel et assemble un document A4 (PDFKit). |
| `vues/profil/PageRapportMedecin.swift` | Écran de génération et de partage. |

## Contenu

0. **Couverture et sommaire** : icône de l'app et lien du site, patient, période, 4 indicateurs clés, sommaire avec numéros de page, sources et méthode.
1. **Synthèse** : score moyen, temps par zone, moyenne, GMI, CV, port du capteur, évolution jour par jour : courbe du score du jour, puis barres du temps par zone (0–100 %), AGP, hypos par heure, glucides par jour.
2. **Charge d'activité et glycémie** : indice de charge jour par jour face au score et aux hypos, comparaison par niveau de charge.
3. **Activité physique** : une carte par séance (plus récente d'abord), courbe de −30 min à fin + 6 h avec resucrages, repas, bolus, corrections et lente.
6. **Résumé jour par jour** : une ligne par jour avec une bande 0–24 h colorée par zone, date cliquable vers la page du jour, les motifs « journée marquante » : hypo < 54, hypo de nuit (0 h–6 h), hypo dans les 6 h après le sport, changement de réglage (nommé, avec avant → après), ~10 % des scores les plus bas, meilleur jour.
7. **Journées en détail** (tous les jours ou seulement les marquants), du plus récent au plus ancien ; ligne « tendance basale de la nuit précédente » (analyse de l'app) et coucher du soir (glycémie, IOB, issue) ; journal avec une icône par type d'événement (repas, resucrage selon l'intention, rapide, lente, paramètre, type de sport).
8. **Paramètres configurés** : changements sur la période, puis insulines, durée d'action, ratios (avec date du dernier changement), facteur de correction, ratios sport, seuils, horaires des repas, tels que saisis dans le profil.

Navigation : sommaire cliquable, « ↑ Sommaire » en pied de page, signets PDF (parties puis journées), ajoutés après l'assemblage (PDFAnnotation, PDFOutline). Icônes : SF Symbols rendus en PNG par l'app.

## Limites connues (V1)

- Les nuits reprennent B1 et `CalculHyposCoucher` tels que calculés par les services au moment de la génération ; hors de leur fenêtre (14 nuits), la frise retombe sur la tendance brute 0 h → 6 h.
- Le motif « hypo de nuit » des jours marquants utilise le minimum brut 0 h–6 h.
- Le journal d'une journée est tronqué à 16 lignes ; au-delà de 4 événements simultanés par rangée, les étiquettes sont omises sur le graphique (symboles toujours sur la courbe).

## Tester la mise en page sans l'app

Remplacer `<!--DONNEES-->` dans le gabarit par `<script>window.DONNEES = {…};</script>` (format : `DonneesRapport`), ouvrir dans un navigateur, puis `empiler()` dans la console pour voir toutes les pages.

Pages Repas et Nuits retirées à la demande d'Alexandre (05/12/2026) : les repas restent sur chaque journée, la tendance basale passe sur la page du jour.
