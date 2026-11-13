# Charge active — ce qui reste de sensibilité gagnée

>   Métrique descriptive. **Estimation** d'un contexte, **jamais** un calcul ni une suggestion de dose. Diaviz n'est pas un dispositif médical.

**Statut** : 🟢 Livré le 2026-09-23, révisé le 2026-09-26 (FC max personnelle, lecture journalière, performance). **Seul calcul de charge de l'app**, socle des épisodes C1 (livrés le 2026-10-18).

**Implémentation** : `Diaviz/services/derivation/CalculChargeActive.swift` (calcul pur), `CalculFCMax.swift` (FC max), `Diaviz/services/hub/ChargeActiveService.swift` (orchestration, caches), `Diaviz/services/sante/HealthKitChargeActiveLecteur.swift` (lectures Santé), `CalculCorrelationChargeTIR.swift` (chronologie hebdomadaire). Constantes et journal : [Paramètres à calibrer](Diaviz%20—%20Paramètres%20à%20calibrer.md).

Ce document décrit **l'état actuel**. L'historique des décisions est en annexe A.

---

## 1. Pourquoi cette métrique

L'activité physique ne se comporte pas comme un événement isolé mais comme un **régime de fond** qui dure des jours ou des semaines. Quand ce régime change, la dose de lente et les ratios doivent être réajustés — et tant qu'ils ne le sont pas, les symptômes apparaissent : resucrages en série, corrections qui n'aboutissent pas, temps dans la cible qui baisse.

```
la charge change (ex : moins de sport)
      ↓
déséquilibre → symptômes (resucrages ↑, corrections ↑, TIR ↓)
      ↓
ajustement (lente ou ratio)
      ↓
période de transition (2-3 j, données peu fiables)
      ↓
nouvel équilibre — ou nouvel ajustement
```

La charge active représente la variable de tête de cette boucle. Sans elle, chaque changement de régime est vécu comme le premier, alors que le même chemin d'essais et d'erreurs a déjà été parcouru. Ce que l'app en fait — retrouver ce qui marchait à charge comparable — est décrit dans [C1 — Frise des périodes](../analyses/C1%20—%20Frise%20des%20périodes.md).

---

## 2. Définition

**Impact résiduel des séances passées sur la sensibilité à l'insuline.**

Ce que cette définition exclut, volontairement :

- ce **n'est pas** un volume d'activité ni un score de forme ;
- ce **n'est pas** la réponse glycémique pendant ou juste après une séance — traitée ailleurs (S1, verdicts de resucrage, courbe autour de la séance).

Sur la réponse aiguë, endurance et renforcement divergent : l'endurance fait plutôt baisser la glycémie, le travail en force peut la faire monter (adrénaline). Sur la **sensibilité résiduelle**, les deux poussent dans le même sens : déplétion du glycogène, captation musculaire accrue du glucose. Un scalaire unique est donc cohérent pour cette dimension-là, et seulement pour elle.

| | Ce que ça représente |
| ----- | ----- |
| **Insuline active** (IOB) | ce qui reste d'insuline en action |
| **Charge active** | ce qui reste de sensibilité gagnée |

Deux stocks résiduels, même math, même logique de lecture.

---

## 3. Le calcul

### 3.1 Le stock

Un stock qui monte à chaque activité et décroît en continu. Pas de pic différé : l'effet démarre immédiatement.

```
charge_active(T) = Σ_i  charge_i · exp(−λ · (T − t_i))

λ = ln(2) / demi_vie        demi_vie = 24 h
```

- Chaque apport est daté de la **fin** de la séance ou du bout de marche.
- **Dérivation** pure : recalculée depuis le hub et Apple Santé, jamais persistée. Aucun `@Model`, rien à déployer côté CloudKit.

Ce que laisse une séance de 120 points : 120 → 60 à +24 h → 30 à +48 h → 15 à +72 h. La durée utile correspond à 3-4 demi-vies. Le vécu rapporté (effet prolongé sur au moins 48 h après une course isolée) est cohérent avec 24 h ; une demi-vie de 48 h ferait encore compter une séance du dimanche pour un tiers le mercredi.

L'intérêt est l'**empilement** : à trois séances par semaine, le stock monte tant qu'elles s'enchaînent. Un régime de charge haute est une accumulation, pas une séance.

### 3.2 Les apports

| Source | Charge | Détail |
| ----- | ----- | ----- |
| Séance (saisie ou importée) | `coefficient_type × facteur_intensité × durée_minutes` | Coefficient de type = 1,0 partout (§ 3.3) |
| Bout de marche soutenue | `0,75 × durée_minutes` | Facteur d'intensité faible (1,0) |

**Séances** : `ActiviteSportive` du hub. Le type (`HKWorkoutActivityType`) est relu à la volée depuis le workout Apple Santé par `workoutUUID`, pas persisté.

**Marche non enregistrée comme séance.** Les pas sont comptés en continu par l'iPhone et la montre, hors de toute séance. Tous les pas ne comptent pas (une journée à 4 000 pas relève du métabolisme de base) : seuls les **bouts de marche soutenue** sont retenus.

- Bout = au moins **100 pas/min** pendant au moins **10 minutes consécutives**, minute par minute.
- **Dédoublonnage** : un bout qui chevauche une séance du hub ou un workout Apple Santé (même jamais importé) est écarté **en entier**. Les pas faits pendant une séance ne comptent jamais comme marche.
- Limite : une séance saisie à la main avec une mauvaise heure ne chevauche rien ; ses pas peuvent alors compter comme marche.
- Seuil de 100 pas/min vérifié sur de vraies marches (2026-09-26), conservé.

### 3.3 Intensité et type

**Intensité**, par ordre de priorité :

1. **FC moyenne** du workout (relue à la volée, repli sur celle figée à l'import), interpolée en continu : 50 % de la FC max → 1, 70 % → 2, 90 % → 3, bornée [1, 3] ;
2. sinon l'intensité saisie (`IntensiteSport` : faible 1 · modérée 2 · intense 3).

Le score d'effort Apple Watch (`workoutEffortScore`, iOS 18+) n'est **pas utilisé** : il n'existe que si l'effort a été noté sur la montre après la séance, et demande une autorisation et une requête de plus. La FC couvre le besoin.

**Type** : capté, coefficient **1,0 partout**. Calibrer des coefficients par famille (endurance / force / mixte) est hors de portée avec le volume disponible.

**Pourquoi la FC ne suffit pas seule** (et pourquoi le type reste capté) :

- une série lourde dure ~40 s puis repos : la FC moyenne d'une heure de musculation peut valoir celle d'une marche, alors que la déplétion de glycogène est massive ;
- la FC traduit une demande cardiaque, pas une captation de glucose : les deux se découplent en force ;
- la FC monte aussi pour des raisons non métaboliques (chaleur, stress, caféine, déshydratation) ;
- en anaérobie intense, l'adrénaline monte la FC **et** la glycémie.

### 3.4 FC max personnelle

Le rapport FC moyenne / FC max fixe le poids de chaque séance. La FC max est **observée** sur les séances de l'utilisateur plutôt que fixée à 190.

**Définition.** Pour chaque workout Apple Santé des 12 derniers mois (importé ou non) : **pic soutenu** = maximum, sur la séance, de la **médiane** des échantillons FC d'une fenêtre glissante de 60 s. FC max observée = plus haut pic soutenu.

**Pourquoi ce choix.**

- Maximum brut : un seul artefact capteur (230 bpm) fausserait tout. Écarté.
- Percentile élevé de tous les échantillons : mesure surtout la durée des séances faciles, tombe loin sous la vraie FC max. Écarté.
- Pic soutenu : un vrai sommet tient plusieurs échantillons d'affilée (la montre échantillonne toutes les ~5 s en entraînement), un artefact non. Retenu.

| Garde-fou | Valeur | Raison |
| ----- | ----- | ----- |
| Échantillon écarté | hors 30-250 bpm | Erreur de mesure évidente |
| Fenêtre ignorée | < 3 échantillons | Échantillonnage épars : rien ne prouve que la valeur a été tenue |
| Séance écartée | pic soutenu > 220 bpm | Invraisemblable : artefact prolongé |
| Minimum | 10 séances avec pic mesurable | En dessous, repli sur 190, affiché « théorique » |
| Historique | 12 mois | La FC max baisse avec l'âge |

**Limite assumée.** Une FC max observée est une **borne basse** : sans séance proche de l'effort maximal, elle sous-estime la vraie et **surestime** les intensités. L'effet est amorti par la nature relative de l'indice (§ 3.5).

**Une seule valeur** (`ChargeActiveService.fcMax`) pondère les séances et pré-remplit l'intensité à l'import (`intensiteDepuisFC`). Changer la FC max réécrit le poids de **toutes** les séances passées, donc les indices et niveaux historiques.

### 3.5 Référence et indice

`intensité × durée` produit des unités arbitraires : **le nombre brut n'est jamais affiché**. Seule compte la position relative à l'historique de l'utilisateur.

**Référence** (le code dit `normale`) = moyenne **temporelle du stock** sur 28 jours se terminant 7 jours avant l'instant. La semaine juste avant est exclue pour qu'un changement récent ne se dilue pas dans sa propre référence. Calculée analytiquement (intégrale exacte des exponentielles).

**Pourquoi la référence doit être en stock.** En régime établi, un stock alimenté de `c` points par jour oscille autour de `c × τ`, avec `τ = 24 h / ln 2 ≈ 1,44 j`. Rapporter le stock à une somme quotidienne donnerait un indice de 1,44 pour une semaine parfaitement habituelle. Numérateur et dénominateur doivent être le même objet. Vérifié par test (`normaleMemeUnite`).

**Indice affiché** = moyenne du stock **sur la journée** (jusqu'à maintenant pour aujourd'hui) / référence de ce jour. L'indice instantané reste le moteur du stock mais n'est jamais montré : il bondit après chaque séance (~2 le soir d'une séance, ~0,5 au creux du dimanche à trois séances par semaine).

Auto-référencé : aucune norme externe. La forme s'inspire du rapport charge aiguë / chronique du sport de haut niveau, **sans** en reprendre la prétention de validité (méthodologie contestée).

**Début d'historique** = date la **plus tardive** des sources présentes (premier pas, première séance du hub). Avec la plus ancienne, des années de pas ouvraient la référence sur une période sans séance saisie : référence quasi nulle, indices aberrants. Conséquence : le recul part de la première séance saisie, l'historique de pas plus ancien ne le raccourcit pas.

### 3.6 Niveaux et hystérésis

Un niveau par jour : **basse / dans la référence / haute** (code : `basse`, `normale`, `haute`).

| | Entrée | Sortie |
| ----- | ----- | ----- |
| Haute | indice ≥ 1,40 | indice ≤ 1,25 |
| Basse | indice ≤ 0,60 | indice ≥ 0,75 |

- **Bande d'hystérésis** : entre 1,25 et 1,40, on reste où l'on est. Sans elle, un indice qui oscille autour d'un seuil unique produirait une suite de périodes d'un jour, inexploitables.
- **3 jours consécutifs** au-delà du seuil pour **tout** changement de niveau, entrée comme sortie. Assez court pour capter un vrai basculement, assez long pour qu'une grosse sortie du samedi ne fasse pas basculer.
- Un jour sans indice calculable remet le compteur à zéro.
- La date de bascule est le **premier** jour de la série d'écart.
- L'hystérésis est rejouée **une seule fois** sur toute la série (90 jours affichés, précédés de 28 jours de mise en route) : deux écrans qui parlent du même jour lisent forcément le même niveau.

---

## 4. Où la charge apparaît

> **Depuis le 2026-11-13**, le niveau affiché par les badges ci-dessous vient des **transitions de charge** (C1 § 0), plus de l'hystérésis du § 3.6 : « Activité en hausse » (orange), « en baisse » (bleu), « stable » (neutre), « depuis N j » comptés depuis le début de la transition. La page « Charge et glycémie » n'affiche plus de niveau. Le tableau ci-dessous décrit l'emplacement des badges ; leurs libellés ont changé en conséquence.

Un seul contexte, calculé une fois sur 90 jours, alimente tout. **Un jour = un niveau, partout.** À l'écran, « référence », jamais « normale », jamais un nombre brut.

| Écran | Ce qui s'affiche |
| ----- | ----- |
| Accueil — carte et page « Activité » | **Faits bruts seulement** : séances (nombre, minutes) et marche soutenue (minutes), 7 j / 14 j. Jamais un niveau : l'accueil affiche, Analyses interprète |
| Accueil — carte « Nouvel épisode de charge » | Voir C1 |
| Analyses — carte « Charge et glycémie » | Niveau de charge actuel |
| Page « Charge et glycémie » — « En ce moment » | Épisode en cours (C1), avec son niveau de charge |
| Page — « Chronologie » | Charge de chaque semaine rapportée à sa référence (ligne grise en pointillé), face au score GRI (seule échelle graduée, à droite). Au glissement du doigt, une bulle donne la semaine, sa charge, sa référence en faits (« 2,5 séances (2 h 10) + 40 min de marche par semaine ») et son score GRI. Pas de barre pour une semaine sans 5 semaines d'historique avant elle. « Comment lire ce graphique » replié par défaut, avec la FC max retenue (valeur, observée / théorique, nombre de séances) |
| Page — « Vos réglages », « Les fois précédentes » | Voir C1 |
| Détail de la validation d'un repas | Ligne « Charge active » : niveau au moment du repas, depuis combien de jours |
| Verdict de nuit B1 | « Charge active haute / basse depuis N j », seulement hors référence |
| B2/B3, détail de soirée, recherche « Comparer à ce soir » | Pastille et critère « même charge » (niveau du jour), seulement hors référence. Tant que la référence n'est pas établie, un soir n'a pas de niveau : ni pastille, ni critère |

---

## 5. Calcul en pratique

**Autorisations Santé** demandées au démarrage : pas (`stepCount`), fréquence cardiaque (`heartRate`), workouts.

**Quand le calcul tourne.**

- **Passage complet** (relecture Apple Santé) au démarrage, dès l'ouverture si l'autorisation est déjà tranchée, en parallèle du reste. Un second appel attend le passage en cours au lieu d'en relancer un.
- **Retour sur un écran** (Analyses, accueil) : relecture Santé seulement si le dernier passage date de plus de **15 min** ; sinon réassemblage avec les faits en cache, quasi instantané. Les écrans dépendants ne se recalculent que si le contexte a réellement changé.
- **Séance ajoutée ou modifiée** : réassemblage avec les faits Santé en cache.
- Carte d'accueil en placeholder pendant le calcul.

**Lecture de la marche.** Lire des mois de pas à la minute coûtait cher. En trois temps :

1. pas par blocs de 10 min ; une paire de blocs voisins à au moins 1 000 pas est une condition **nécessaire** à un bout (aucun faux négatif, testé) ;
2. plages candidates proches de moins de 3 h fusionnées ;
3. lecture à la minute sur ces plages seulement, 4 requêtes à la fois au plus.

**Caches propres à l'appareil** (`UserDefaults`, clés versionnées). Ce sont des faits **dérivés** d'Apple Santé, pas des saisies : perdus, ils sont recalculés.

| Cache | Contenu | Relu à chaque passage |
| ----- | ----- | ----- |
| `chargeActive.cacheBoutsMarche.v1` | Bouts de marche des jours clos | Les 2 derniers jours (la montre synchronise parfois en retard) |
| `chargeActive.picsFCSeances.v1` | Pic soutenu par séance | Séances terminées depuis moins de 24 h |

Changer la détection des bouts ou du pic impose de changer la clé.

**Temps mesurés sur l'iPhone** (2026-09-26) : ~2,3 s au premier lancement sans cache, ~0,4 s ensuite.

**Mode démo.** L'app « Diaviz Démo » remplace les lectures Apple Santé par un lecteur démo (`LecteurChargeDemo`) qui sert les pas, les workouts et les pics de FC de la personne fictive : le calcul et les écrans sont les mêmes.

---

## 6. Dégradation gracieuse

- **Pas non autorisés** : charge calculée sur les séances seules, **signalée comme partielle**.
- **Aucune séance ni marche dans la référence** : pas de niveau, dit explicitement plutôt que d'annoncer « charge basse » comme un constat.
- **Historique plus court que la fenêtre de référence** : pas d'indice, « pas assez de recul ».

---

## 7. Limites et modes de défaillance

Par profondeur croissante. Les trois premiers sont corrigeables, le quatrième est une hypothèse de modélisation.

1. **Entrées manquantes** : séances non enregistrées, pas non autorisés : charge sous-estimée.
2. **Mauvaise constante de décroissance** : charge attribuée aux mauvais jours.
3. **Mauvaise pondération** : 30 min intenses et 2 h de marche tranquille peuvent peser pareil alors que l'impact diffère.
4. **Forme du modèle** : le coefficient devrait probablement différer selon la famille d'activité ; un effort très traumatisant musculairement peut créer une résistance locale transitoire ; deux séances très rapprochées ne s'additionnent probablement pas de façon linéaire.

**Avertissement** : c'est la brique sous les épisodes C1. Si la charge active est fausse, ce qui s'empile dessus l'est aussi. Elle doit rester confrontée au vécu : « cette semaine-là je me sentais en charge haute, que dit l'indice ? ».

**Ressenti de charge (non implémenté).** Une saisie rapide du ressenti permettrait de recalibrer. Limite : ce ressenti est largement dicté par les conséquences glycémiques observées. L'utiliser pour valider une métrique censée les anticiper est **partiellement circulaire** — c'est un impact métabolique perçu, pas une validation indépendante.

---

## 8. Questions ouvertes

- Recalibrage de la demi-vie (24 h) sur données réelles.
- Coefficients par famille d'activité, quand le volume le permettra.
- Durée de l'hystérésis (3 jours) à revoir après observation.
- Cadence stricte minute par minute : un feu rouge coupe un bout. Tolérer une minute sous le seuil ?

---

## 9. Ce que ce n'est pas

- Pas un score de forme ni de performance — aucune incitation à s'entraîner davantage.
- Pas une prédiction.
- Ne débouche sur **aucune** suggestion de dose, jamais. Strictement descriptif.

---

## Annexe A — Historique des décisions

| Date | Décision |
| ----- | ----- |
| 2026-09-22 | Cadrage. Point de départ : un calcul hebdomadaire existant (séances seules, somme par semaine, normale sur 4 semaines, seuil ±40 %, 3 jours). Cinq évolutions proposées : décroissance, marche, type, hystérésis, définition. |
| 2026-09-23 | Livraison. Seuils existants conservés plutôt que ceux proposés au cadrage (1,30 / 1,15, 4-5 jours) : ils avaient déjà été confrontés à l'usage. |
| 2026-09-23 | **Un seul calcul de charge.** Trois calculs coexistaient (charge hebdomadaire, paliers de séances sur 7 jours pour B2/B3, charge active) avec le même vocabulaire et des résultats différents. Les deux premiers sont supprimés ; tous les écrans lisent le même contexte. |
| 2026-09-23 | Pas d'excédent de pas au-dessus d'une ligne de base : bouts de marche soutenue, plus proches du vécu « j'ai marché aujourd'hui ». |
| 2026-09-23 | Type d'activité relu par l'identifiant du workout plutôt que persisté : un nouveau champ aurait imposé un déploiement de schéma pour une valeur sans effet sur le calcul. |
| 2026-09-26 | Indice affiché = moyenne de la journée, plus l'instantané : « dans la référence » à côté de « +53 % » se contredisait. |
| 2026-09-26 | Début d'historique = source la plus tardive, plus la plus ancienne. |
| 2026-09-26 | FC max personnelle observée, à la place de 190 pour tous. |
| 2026-09-26 | Chronologie : un seul graphique, seule l'échelle du score graduée ; repères de dose de lente retirés (la mise en relation avec les réglages revient à C1) ; colonne grise essayée puis retirée ; % retiré du dessus des barres ; référence par semaine dans une bulle au glissement, pas en légende (une valeur unique y était fausse pour les autres semaines). |
| 2026-09-26 | Vocabulaire : « référence » remplace « normale » à l'écran. |
| 2026-09-26 | Performance : ~9 s puis ~0,4 s (préfiltre par blocs de 10 min, requêtes limitées en parallèle, caches). L'ancien préfiltre par heures ne trouvait aucun bout là où le nouveau en trouve des dizaines, vérifiés comme de vraies marches. |
| 2026-10-18 | Classement du TIR par niveau de charge remplacé par les épisodes C1. Carte « Charge active » en tête de page remplacée par « En ce moment ». |
| 2026-10-19 | Horizon de 90 jours conservé (voir C1). |

## Annexe B — Pistes écartées

**Apprentissage automatique** (détection des paramètres qui co-varient). Écarté, et pas pour une raison de volume : la charge, la lente et les ratios bougent **toujours ensemble**, puisqu'ils sont ajustés en réaction au même déclencheur. Aucun modèle ne peut séparer leurs effets dans ces conditions — problème d'**identifiabilité**, que davantage de données ne résout jamais. L'unité d'observation est en outre la période, pas le jour : quelques dizaines d'observations au total.

Écartés avec lui : inférence causale (exigerait un instrument ou une randomisation inexistants), modèles bayésiens hiérarchiques (répondent « incertain », ce que la lecture descriptive dit déjà, en plus lisible), protocole N-of-1 (alterner délibérément ses doses relève d'une décision médicale, hors du rôle de l'app).

Le besoin réel n'est pas une prédiction mais une **mémoire** : « la dernière fois que j'étais dans cette situation, qu'est-ce qui avait marché ? ». C'est une consultation d'historique — c'est ce que fait C1.
