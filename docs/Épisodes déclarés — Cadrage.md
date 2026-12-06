# Épisodes déclarés — Cadrage

> Borner à la main une période particulière (traitement, maladie, voyage), puis la consulter et la comparer à l'habituel. **Descriptif strict** : aucune suggestion de dose. Diaviz n'est pas un dispositif médical.

**Statut** : 🟠 Cadrage validé le 2026-12-05 (maquettes v2), développement lancé dans Diaviz-Dev · **Voir** : [C1 — Frise des périodes](analyses/C1%20—%20Frise%20des%20périodes.md) (affichage des réglages), [Assembleur Score quotidien (GRI)](architecture/Diaviz%20—%20Assembleur%20Score%20quotidien%20(GRI).md), [Hub d'événements](architecture/Architecture%20données%20—%20Hub%20d'événements.md)

---

## 1. Le besoin

Certaines périodes (un traitement par corticoïdes, une maladie) dérèglent la glycémie. L'utilisateur veut :

1. démarrer un épisode d'un bouton et l'arrêter plus tard ;
2. voir sur l'accueil qu'un épisode est en cours ;
3. retrouver ensuite l'épisode dans une nouvelle section du Journal : glycémies, repas, et ce qu'il a fait pour le gérer.

**Pas de Live Activity** (demande explicite).

---

## 2. Décisions actées (2026-12-05)

| Sujet | Décision |
| ----- | ----- |
| `PeriodePause` | **Pas développé.** Le mode pause cadré au début du projet reste sans écran. L'épisode est un modèle à part. |
| Nom de code | `EpisodeDeclare`, pour ne pas confondre avec `EpisodeCharge` (C1). |
| Titre | Catégorie et titre posés **au démarrage**, modifiables. La fin sert à un bilan libre. Un titre donné seulement à la fin laisserait l'accueil afficher « Épisode sans nom » pendant des jours. |
| Durée prévue | Choix : **Indéterminée**, 3 j, 5 j, 7 j, autre. Fixée : rappel le jour prévu. Indéterminée : rappel « Toujours en cours ? » tous les 7 jours. Rien ne s'arrête automatiquement. |
| Saisie a posteriori | Début réglable au démarrage, fin réglable dans le passé, et création d'un épisode passé depuis le « + » de la liste. |
| Chevauchements | Autorisés (maladie et traitement vont souvent ensemble). Le détail les signale. |
| Rapport médecin | **Switch « Inclure au rapport médecin », coché par défaut**, au démarrage et dans le détail. Pas de bouton. L'export PDF devra être mis à jour (§ 6). |
| Ton | Vouvoiement. Aucun médicament nommé dans les textes de l'app. |

---

## 3. Écrans (maquettes v2)

| Écran | Contenu |
| ----- | ----- |
| **Accueil** | Encart en tête tant qu'un épisode tourne : titre, « Jour 3 sur 5 », depuis quand, barre de progression (absente si durée indéterminée), trois chiffres face à l'habituel (moyenne, temps dans la cible, rapide par jour), boutons « Voir le détail » et « Terminer ». |
| **Démarrer** (sheet) | Catégorie (Médicament, Maladie, Voyage, Cycle, Autre) sur une seule ligne qui défile horizontalement, titre, note, début, durée prévue, switches « Exclure des analyses » et « Inclure au rapport médecin ». |
| **Terminer** (sheet) | Fin : maintenant, date prévue ou autre. Bandeau si la durée prévue est dépassée. Titre, bilan en une phrase. |
| **Journal** | Nouvelle carte « Épisodes » entre Resucrage et Mes données. Teinte jaune ambré, sans bordure, même pendant un épisode. |
| **Liste** | Carte de présentation, épisode en cours, épisodes passés. À droite de chaque ligne : temps dans la cible sur l'épisode et écart avec l'habituel. Sous le titre : barre bas / cible / haut. Pas de courbe : illisible sur plusieurs jours à cette taille. |
| **Détail** | Voir § 4. |

---

## 4. Détail d'un épisode

1. **Face à votre habituel** — temps dans la cible, moyenne, score moyen, au-dessus de 250, insuline rapide par jour, sous 70. Habituel = les 14 jours avant, hors autres épisodes.
2. **Jour par jour** — **score du jour** (100 − GRI, journée 6 h → 6 h, indisponible sous 70 % de couverture capteur), 2 jours avant, l'épisode, 48 h après en hachuré. Repères bleus pointillés « Réglage modifié », comme sur « Charge et glycémie ». Le score est déjà l'indicateur de l'accueil, et il pénalise les hypos plus que les hypers.
3. **Journée type** — médiane sur 24 h, épisode face à l'habituel, plage horaire la plus touchée.
4. **Vos réglages** — inspiré de C1. Une ligne par réglage : changement (valeur avant → après, date, jour de l'épisode) et valeur actuelle. État « Toujours en place N j après la fin » ou « Revenu à la valeur d'avant ». Réglages inchangés en pointillé. Fenêtre : épisode + 48 h.
5. **Résultats** — en taux : corrections par jour, resucrages par jour, repas notés, couverture capteur.
6. **Repas les plus touchés** — les 3 pics les plus hauts.
7. **Votre bilan**, puis **Options** (les deux switches).

### Seuils de lisibilité

- Épisode de moins de 48 h ou couverture capteur sous 70 % : pas de comparaison chiffrée, « trop court ».
- 48 h après l'arrêt suivies à part : l'effet d'un traitement déborde des bornes déclarées.

---

## 5. Données

### `EpisodeDeclare` — proposé

| Champ | Type | Note |
| ----- | ----- | ----- |
| `id` | UUID | |
| `debut` | Date | |
| `fin` | Date? | `nil` = en cours |
| `finPrevue` | Date? | `nil` = durée indéterminée |
| `categorie` | enum | médicament, maladie, voyage, cycle, autre |
| `titre` | String | |
| `note` | String? | |
| `bilan` | String? | saisi à la fin |
| `exclureDesAnalyses` | Bool | défaut `true` pour médicament et maladie (décision ouverte, § 7) |
| `inclureAuRapport` | Bool | défaut `true` |

Contraintes CloudKit du hub : pas d'`@Attribute(.unique)`, tout optionnel ou avec valeur par défaut. Un épisode en cours vit en base (pas en `UserDefaults` comme `SessionSportiveEnCours`) : il dure des jours et doit se synchroniser.

### Sources lues

- `GlucoseReading`, `Injection`, `Repas`, `Resucrage` : filtrés par les bornes.
- `ChangementParametre` : ratios, facteur de correction, ratios sport. **Historique disponible seulement depuis le 2026-09-23.**
- Dose de lente : reconstituée depuis les injections (`CalculAnalyseBasale.doseHistory`).
- Score du jour : `CalculScoreJournalier`.

---

## 6. Rapport médecin

Switch coché par défaut. Un épisode coché qui recoupe la période exportée apparaît dans le PDF. Proposition : une section « Épisodes de la période » (titre, dates, temps dans la cible et insuline rapide face à l'habituel, réglages modifiés) et une bande sur la frise des jours.

⚠️ Le code d'export PDF n'est pas dans ce dépôt (vitrine). La mise à jour se fait dans Diaviz-Dev.

---

## 7. Questions ouvertes

> **2026-12-05** : cadrage validé tel quel. Choix retenus pour la V1 : le switch « Exclure des analyses » est gardé et branché sur les analyses ; l'épisode ne remplace pas `Medicament` ; le nom « Épisodes » est gardé ; démarrage depuis le Journal.

1. **« Exclure des analyses »** — le garder revient à reprendre le rôle de `PeriodePause` : il faut alors brancher sur les épisodes les trois calculs qui filtrent déjà `PeriodePause` (`AnalyseBasaleService`, `CorrelationChargeTIRService`, `ChargeurFaitsCoucher`), plus R1 et les tendances. Le retirer : un épisode sous traitement fausse B1, C1 et les tendances.
2. **Lien avec `Medicament`** — l'épisode liste les prises enregistrées, ou il les remplace ? M1 (impact médicaments) est bloqué faute d'UI de saisie : les épisodes peuvent le débloquer en partie.
3. **Nom dans l'interface** — « Épisodes » recoupe les « épisodes de charge » de la page « Charge et glycémie ».
4. **Point d'entrée** — le démarrage passe par le Journal. Faut-il aussi un accès depuis l'accueil quand rien ne tourne ?

---

## 8. Implémentation (Diaviz-Dev, branche `feature/episodes-declares`, 2026-12-05)

| Élément | Où |
| ----- | ----- |
| Modèle | `EpisodeDeclare` + `CategorieEpisode` (`modeles/hub`), enregistré dans le schéma, l'archive JSON (`episodes`), la suppression, l'inventaire, le jeu de démo (un « Rhume » passé, non exclu). |
| Calculs purs | `CalculEpisodesDeclares` : habituel (14 j avant, moins les autres épisodes **et leurs 48 h d'après**), mesures (TIR, moyenne, score moyen, > 250, < 70, rapide/j, corrections/j, resucrages/j, repas, couverture), « trop court », jour par jour, journée type, plage la plus touchée (3 h, ≥ 15 mg/dL), réglages, repas les plus touchés (pic sur 4 h), chevauchements. Tests : `CalculEpisodesDeclaresTests`. |
| Exclusion des analyses | `PeriodesExclues` : lecture unique des `PeriodePause` et des épisodes exclus, utilisée par B1 (`AnalyseBasaleService`), B2/B3 et la recherche du coucher (`ChargeurFaitsCoucher`), C1 (`CorrelationChargeTIRService`). R1 et C1 côté repas : `FaitsFenetreRepas.periodesExclues`, nouvelle raison « pendant un épisode » dans la règle commune `CalculEligibiliteRepas`. |
| Rappels | `RappelsEpisodes` : notifications locales reprogrammées à chaque écriture et au lancement. Durée fixée : un rappel à la fin prévue. Indéterminée : « Toujours en cours ? » tous les 7 jours depuis le début (8 programmés d'avance). |
| Écrans | `vues/episodes` : `SheetEpisode` (démarrer / épisode passé / modifier), `SheetTerminerEpisode`, `SectionEpisodesEnCours` (accueil), `PageEpisodes` (liste), `PageDetailEpisode`, `GraphiquesEpisode`. Carte « Épisodes » du Journal, bandeau `.episodes` sur le détail d'un épisode (pas sur la liste, voir « Direction artistique — Cartes et couleurs »). |
| Rapport médecin | `DonneesRapport.episodes` : page « Épisodes de la période » et bande teintée sur « Évolution jour par jour ». |

### Choix faits en route

- **Score moyen** d'une période : moyenne des scores des jours métaboliques recoupés sur au moins 12 h (score calculé sur la partie recoupée).
- **Rapport** : jours du rapport = minuit → minuit (convention du rapport existant), la bande couvre les jours calendaires recoupés.
- **Réglages** : fenêtre épisode + 48 h, bornes incluses. « Revenu à la valeur d'avant » compare la valeur actuelle à celle d'avant le premier changement.
- **Accueil** : les trois chiffres de l'épisode s'affichent dès le début ; l'« habituel » n'apparaît qu'une fois la comparaison possible (48 h, 70 % de capteur, habituel suffisant).
- Basculer « Exclure des analyses » s'applique au prochain recalcul des analyses (ouverture d'onglet, lancement), pas instantanément.

### À faire avant la prochaine build TestFlight

Déployer le schéma CloudKit (nouveau type `EpisodeDeclare`) : CloudKit Console → `iCloud.fr.al3xdre.diaviz` → Deploy Schema Changes.
