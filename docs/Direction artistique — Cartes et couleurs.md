# Direction artistique — Cartes et couleurs

Règle de présentation de l'app, posée le 6 décembre 2026. Maquettes : artefact « Diaviz – Cartes et couleurs (cadrage DA) ».

## Bandeaux (`EnTeteAnalyse`)

**Une page a un bandeau si, et seulement si, elle répond à une question sur vos données.**

| Type de page | Pages | En-tête |
|---|---|---|
| Onglet | Accueil, Journal, Analyses, Recherche | `EnTetePage` (grand titre + avatar) |
| Analyse | Détail du score, Glucides, Écart de ratio, Repas à revoir, Charge d'activité, Charge et glycémie, Tendance basale, Hypos au coucher, détail d'un épisode | Bandeau `EnTeteAnalyse` |
| Registre et détail | Repas, Médications, Activités sportives, Resucrage, liste des Épisodes, détail d'un repas ou d'une séance | Grand titre système, pas de bandeau |
| Réglages et contenu | Profil, Mes données, Bibliothèque, Rapport médecin | Grand titre système, liste groupée |

Le bandeau prend la couleur du **domaine** de la page, jamais une teinte propre à la page. **Exception : le détail du score** garde un bandeau vert-jaune fixe (choix d'Alexandre, 6 décembre 2026). Il résume tous les domaines et ne suit pas la valeur du score.

## Couleurs (`PaletteDiaviz.swift`)

**Statuts** (courbes, barres, verdicts, jamais pour habiller) : rouge = bas, vert = cible, orange = haut, jaune = pic modéré (R1).

**Domaines** (pastille, bandeau, bouton d'ajout) :

| Domaine | Couleur | Pages |
|---|---|---|
| Repas | bleu | Repas, Glucides, Écart de ratio, Repas à revoir |
| Médications | sarcelle | Médications |
| Sport | orange | Activités sportives, Charge d'activité, Charge et glycémie |
| Resucrage | rouge | Resucrage (même sens que « bas ») |
| Nuit | indigo | Tendance basale, Hypos au coucher |
| Épisodes | jaune ambré | Épisodes |
| Neutre | gris | Mes données, Bibliothèque, Profil, Rapport |

**Exception assumée : l'orange** est à la fois le statut « haut » et le domaine Sport. Les deux conventions sont plus fortes que la collision. L'orange Sport reste une identité (pastille, bandeau, icône) et n'apparaît jamais sur une courbe ou une barre de glycémie.

**Exception : la carte Score du jour** garde son dégradé qui suit la valeur. C'est la seule carte où la couleur est la donnée.

## Cartes

- Fond de carte standard (`surfaceCarte()`) sur le fond groupé. Exception : les cartes du Journal ont un fond teinté léger, à 6 % de la couleur du domaine.
- **Le Journal est un résumé du jour** (choix du 6 décembre 2026, maquette 6a), façon app Santé :
  - Repas, Médications, Activités sportives en **pleine largeur** : en-tête (pastille, nom du domaine en couleur, heure de la dernière saisie, chevron), chiffre du jour en grand avec son unité (glucides du jour et nombre de repas, unités d'insuline toutes confondues et nombre d'injections, durée cumulée et nombre de séances), **frise 24 h** avec un point par saisie et la portion écoulée plus foncée.
  - Journée vide : « Rien aujourd'hui » et la dernière saisie (« · hier : course, 42 min »), sans frise.
  - Resucrage et Épisodes en **demi-largeur** (une colonne en très grande taille de texte) : nombre du jour et dernier resucrage ; épisode en cours (« J3 ») ou « Aucun ».
  - Mes données en **simple ligne**, façon cellule de liste groupée.
  - La journée est le jour calendaire local.
- **Pas d'ombre colorée** sous une carte de contenu.
- La couleur du domaine vit dans la pastille (badge plein, icône blanche) et les icônes. Titre en couleur de texte principale, chevron gris tertiaire.
- Les icônes de la liste du Profil restent multicolores, comme Réglages : ce sont des repères, pas des domaines.
