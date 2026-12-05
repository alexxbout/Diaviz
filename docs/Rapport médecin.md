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

1. **Synthèse** : score moyen, temps par zone, moyenne, GMI, CV, port du capteur, évolution du score du jour avec la décomposition GRI, AGP, hypos par heure, glucides par jour.
2. **Sport** : séances superposées de −30 min à fin + 6 h, stats par type et intensité, tableau par séance (glycémie −30 min / début / fin, IOB au départ, resucrages et verdicts, minimum sur 6 h), puis une courbe annotée par séance.
3. **Nuits et traitement** : tendance nocturne brute 00 h–06 h, nuits avec hypo (glycémie et IOB à 23 h, sport la veille), changements de paramètres et de dose de lente, tableau jour par jour (ou semaine par semaine au-delà de 16 jours).
4. **Détail jour par jour** (optionnel) : courbe de minuit à minuit colorée par zone avec repas, bolus, resucrages et verdicts, lente, corrections, sport et fenêtre post-effort, changements de paramètres, trous de capteur, IOB, charge d'activité, et journal horodaté.

## Limites connues (V1)

- La tendance nocturne est un écart brut 00 h → 06 h, pas le verdict de l'analyse basale B1.
- Les hypos « au coucher » sont repérées sur la nuit (minimum < 70), pas via `CalculHyposCoucher`.
- Le journal d'une journée est tronqué à 22 lignes.

## Tester la mise en page sans l'app

Remplacer `<!--DONNEES-->` dans le gabarit par `<script>window.DONNEES = {…};</script>` (format : `DonneesRapport`), ouvrir dans un navigateur, puis `empiler()` dans la console pour voir toutes les pages.
