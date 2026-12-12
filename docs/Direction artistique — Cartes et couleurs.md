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

**Domaines** (pastille, nom de section, bandeau, bouton d'ajout) :

| Domaine | Couleur | Pages |
|---|---|---|
| Repas | bleu | Repas, Glucides, Écart de ratio, Repas à revoir |
| Médications | violet | Médications (sarcelle écartée le 6 décembre 2026) |
| Sport | orange | Activités sportives, Charge d'activité, Charge et glycémie |
| Resucrage | rouge | Resucrage (même sens que « bas ») |
| Nuit | indigo | Tendance basale, Hypos au coucher |
| Épisodes | jaune ambré | Épisodes |
| Neutre | gris | Mes données, Bibliothèque, Profil, Rapport |

**Exception assumée : l'orange** est à la fois le statut « haut » et le domaine Sport. Les deux conventions sont plus fortes que la collision. L'orange Sport reste une identité (pastille, bandeau, icône) et n'apparaît jamais sur une courbe ou une barre de glycémie.

**Exception : le score du jour** garde son dégradé qui suit la valeur. C'est le seul endroit où la couleur est la donnée. Depuis le 12 décembre 2026, ce dégradé s'étend au **halo de l'accueil**, en haut de l'écran (voir « Refonte de l'accueil — Directions »). Sans aucun score, il est bleu (plus de gris).

**Verre ou opaque** : sur le halo coloré, les petits éléments (pastilles du score) sont **en verre**, qui laisse passer la couleur. Sur le fond de page, les cartes restent **opaques** (`surfaceCarte()`). Jamais de verre sur une carte de contenu.

## Cartes

- Fond de carte **opaque standard** (`surfaceCarte()`) sur le fond groupé, sans teinte, y compris sur le Journal. Une teinte posée seule laissait voir le noir de la page en mode sombre.
- **Le Journal est un résumé du jour** (choix du 6 décembre 2026, maquette 6a), façon app Santé. Captures : `docs/images/journal-resume/`.
  - Repas, Médications, Activités sportives en **pleine largeur**, même hauteur minimale (environ 130 pt, qui grandit avec la taille de texte) : en-tête (pastille, nom du domaine en couleur, heure de la dernière saisie si elle est d'aujourd'hui, chevron), valeur du jour (glucides et nombre de repas, unités d'insuline toutes confondues et nombre d'injections, durée cumulée et nombre de séances), **frise 24 h** avec un point par saisie.
  - Rien aujourd'hui : la dernière saisie, même typographie, valeur en gris secondaire, à la même place que dans l'état plein (l'espace libre va en bas) (« 38 g » / « Hier à 21:40 · 1 repas »), sans frise. Aucune saisie du tout : « — » et « Aucune saisie ».
  - Resucrage et Épisodes en **demi-largeur**, sans chevron (une colonne en très grande taille de texte) : nombre du jour et heure ou jour du dernier ; épisode en cours (« J3 ») ou « — » et « Démarrer un épisode » en couleur.
  - Plus de ligne Mes données : la page vit dans Profil → Données (retirée le 6 décembre 2026).
  - **Une seule échelle de texte** : nom du domaine en titre 3 semi-gras avec une pastille de 34 pt, valeur en titre gras, ligne secondaire en sous-titre.
  - Le libellé « Aujourd'hui · … » reste fixe sous le grand titre, hors du défilement.
  - Nom du domaine : couleur système en mode sombre ; en mode clair, assombrie juste assez pour atteindre 4,5:1 sur blanc.
  - La journée est le jour calendaire local.
- **Pas d'ombre colorée** sous une carte de contenu.
- La couleur du domaine vit dans la pastille (badge plein, icône blanche) et les icônes. Titre en couleur de texte principale, chevron gris tertiaire. Exception : sur le Journal, le nom du domaine est en couleur, comme dans Santé.
- Les icônes de la liste du Profil restent multicolores, comme Réglages : ce sont des repères, pas des domaines.

## Accueil : halo, verre et fondu (12 décembre 2026, corrections sur iPhone)

- **Règle unique de surface** : ce qui est posé sur le halo est en verre (pastilles, cartes « Maintenant » : rappel de lente, dernier resucrage, épisode en cours) ; ce qui est sur le fond de page est opaque.
- Verre des cartes « Maintenant » : verre régulier avec un voile (noir sous du texte blanc, blanc sous du texte sombre), **calculé** pour que le texte secondaire atteigne 4,5:1 sur toute la surface du halo, avec une marge de 10 % ; jamais sous 0,26 (plus couvrant que les pastilles). Texte de la carte : même couleur calculée que le texte du halo. L'urgence reste portée par l'icône et le bouton +, pleins. « Réduire la transparence » : carte opaque habituelle.
- Le verre est dessiné **derrière** le contenu : posé autour, il rendait l'icône et le bouton + pâles en mode sombre.
- **Fondu** : il commence sous le dernier élément du halo et se termine avant la section suivante ; aucun titre de la page (« À regarder », « Résumé ») n'est posé dessus. Clair : transparence en courbe en S sur 150 pt. Sombre : 110 pt, sans transparence — le halo est assombri jusqu'au noir dans un espace perceptuel (OKLCH), les jaunes glissant vers l'ambre : jaune → ambre profond → noir, jamais par l'olive ; les verts deviennent vert sapin.
- **Cartes d'état** de « À regarder » (une conclusion en toutes lettres, sans chiffre ni courbe : « Tendance nocturne · Stable ») : une ligne — icône, titre, valeur en couleur de statut, chevron. Une seule tendance : pleine largeur, à la hauteur de son contenu.
- **Tuiles du Résumé** : pastille, nom du domaine et chevron sur la première ligne ; valeur en gras puis ligne secondaire ; mini graphique en bas de la tuile.
- Lignes « Maintenant » lente et resucrage : même structure en une ligne, même hauteur ; sous-titre sur une ligne (« 22:41 · 20 g » aujourd'hui), valeur à droite en taille titre, « À l'instant » sous une minute.
