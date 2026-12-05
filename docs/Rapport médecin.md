# Rapport pour le médecin (PDF)

Profil → **Rapport pour le médecin** : choix de la période (3 j, 7 j, 14 j, 1 mois, 3 mois), détail jour par jour optionnel, puis **Générer le PDF** et **Partager** (AirDrop, Mail, Fichiers → iCloud Drive pour obtenir un lien).

Tout reste sur l'iPhone : aucun serveur, aucune requête réseau. Le rapport ne contient aucune recommandation de dose.

## Architecture

| Fichier | Rôle |
|---|---|
| `services/rapport/RapportMedecinDonnees.swift` | Lit le hub SwiftData sur la période et assemble un JSON plat (`DonneesRapport`). Réutilise les calculs de l'app : score du jour (`CalculScoreJournalier`), verdicts de resucrage (`CalculVerdictsResucrage`), IOB (`IOBCalculateur`), charge d'activité (`ChargeActiveService`). |
| `rapport/RapportMedecin.html` | Gabarit autonome (HTML + SVG + JS, sans dépendance). Met en page les données et calcule seulement les statistiques standard du consensus 2019 (TIR/TBR/TAR, CV, GMI, AGP). Chaque page fait 794 × 1123 px. |
| `services/rapport/RapportMedecinPDF.swift` | Charge la page dans un `WKWebView` hors écran, capture chaque page en PDF vectoriel et assemble un document A4 (PDFKit). |
| `vues/profil/PageRapportMedecin.swift` | Écran de génération et de partage. |

## Contenu

0. **Couverture et sommaire** : patient, période, 4 indicateurs clés, sommaire avec numéros de page, sources et méthode.
1. **Synthèse** : score moyen, temps par zone, moyenne, GMI, CV, port du capteur, évolution du score du jour avec la décomposition GRI, AGP, hypos par heure, glucides par jour.
2. **Charge d'activité et glycémie** : indice de charge jour par jour (relatif à la référence personnelle) face au score du jour et aux hypos, puis comparaison par niveau de charge (score, temps dans la cible, temps < 70, hypos et sport par jour).
3. **Activité physique** : 4 indicateurs, puis une carte par séance (de la plus récente à la plus ancienne) : courbe de −30 min à fin + 6 h, glycémie début / fin, minimum sur 6 h, IOB au départ, resucrages et verdicts.
4. **Nuits et paramètres** : tendance nocturne brute 00 h–06 h, nuits avec hypo, changements de ratios, de facteur de correction et de dose de lente.
5. **Journées en détail** (optionnel), du plus récent au plus ancien : courbe de minuit à minuit colorée par zone, événements rangés sans chevauchement (repas, resucrages, insuline, paramètres), mêmes symboles reportés sur la courbe, sport et fenêtre post-effort, trous de capteur, IOB, charge d'activité, et journal horodaté.

## Limites connues (V1)

- La tendance nocturne est un écart brut 00 h → 06 h, pas le verdict de l'analyse basale B1.
- Les hypos « au coucher » sont repérées sur la nuit (minimum < 70), pas via `CalculHyposCoucher`.
- Le journal d'une journée est tronqué à 16 lignes ; au-delà de 4 événements simultanés par rangée, les étiquettes sont omises sur le graphique (symboles toujours sur la courbe).

## Tester la mise en page sans l'app

Remplacer `<!--DONNEES-->` dans le gabarit par `<script>window.DONNEES = {…};</script>` (format : `DonneesRapport`), ouvrir dans un navigateur, puis `empiler()` dans la console pour voir toutes les pages.
