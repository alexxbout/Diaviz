# Refonte de l'accueil — Directions

> Pistes notées le 2026-11-08. **Direction retenue et livrée le 2026-12-12 : « halo + grille »** (section suivante). Les directions 1 à 3 plus bas restent comme historique de la réflexion.

## Direction retenue — Halo + grille (livrée le 2026-12-12)

Mélange des maquettes A et B. Captures : `docs/images/accueil-halo/` (le clair et le sombre datent d'un essai de halo assombri, depuis abandonné : la luminosité réelle est celle d'origine).

**Mise en page**
- **Halo du score** : le dégradé animé du score remplit le haut de l'écran derrière le grand titre et se fond dans la page. Dessus : le score sans carte, les 7 derniers jours en barres et trois pastilles en verre (dans la cible, hypos, insuline active).
- Sous le halo : lente, resucrage et épisode en cours en lignes compactes, puis les tendances, puis le Résumé en grille de tuiles (activité, glucides, repas à revoir, ratios).
- **Tendances** : une seule tendance s'affiche en pleine largeur ; le carrousel horizontal n'apparaît qu'à partir de deux.

**Score et couleur**
- Le score ne s'affiche que si le jour en cours a **au moins 6 h de CGM** (même seuil que le reste de l'app). En dessous : « — », « En cours », les heures de données et le score d'hier en rappel. Jamais de score partiel trompeur le matin.
- Couleur du halo : celle du score du jour, sinon celle du dernier jour complet. **Bleu seulement quand il n'existe aucun score**. Le gris de l'ancien dégradé sans score passe aussi au bleu.
- **Couleur mémorisée** sur l'appareil : au lancement, le halo part de la dernière couleur affichée, pas du bleu. Il glisse vers la nouvelle couleur seulement si le score a changé, avec un mélange perceptuel qui ne passe jamais par une teinte étrangère.
- Nuances du dégradé plus marquées, bornées à **± 24,5°** autour de la teinte du score, pour rester lisible comme « la couleur du score ».
- **Grain** léger, le même que sur les bandeaux d'analyse. **Fondu en S** vers le fond de page, sans ligne de coupure.
- **Chiffre blanc ou noir choisi automatiquement** par le calcul de contraste (norme WCAG) sur toutes les positions de l'animation. À contraste presque égal, le blanc est préféré. Un écart minimal évite que la couleur du texte hésite d'un lancement à l'autre. Essai d'un halo assombri pour forcer le blanc : rejeté (« très très moche »).
- Chiffre en SF Pro très gras, interlettrage serré.

**Ouverture**
- **Ouverture par la vitesse** : pendant le chargement, le dégradé reste en place mais ses couleurs bougent vite et amplement sur toute la partie haute. Puis il ralentit jusqu'à sa vitesse de repos (0,8 s au moins, 3 s au plus, une demi-seconde après la fin du chargement).
- Le squelette suit la nouvelle mise en page, avec un fondu unique.
- Réduire les animations : simple fondu de couleur, sans mouvement.
- **Démarrage sans blocage** : les calculs non urgents (analyses du coucher, charge d'activité) attendent 2 s après l'ouverture du halo. Mesuré sur l'iPhone : sans ce report, blocages de 255 à 350 ms en pleine ouverture. Trois calculs refaits inutilement à chaque repas ont aussi été supprimés, à résultats identiques, vérifiés sur 388 vrais repas.

**Question de l'écran** : « Que s'est-il passé depuis ma dernière visite, et qu'est-ce qui demande mon regard ? »

## Constat sur l'accueil actuel
- Tout a le même poids : score, activité et glucides occupent chacun une grande carte, alors que ce qui compte (un repas à revoir, un sport à importer) est enfoui.
- Le retard d'environ 3 h du capteur n'est dit nulle part : l'app est rétrospective, l'écran ne le montre pas.

## Les directions

### Direction 1 — La journée comme une frise (retenue, avec la 2)
- Titre « Aujourd'hui », date, et « glycémie lue jusqu'à 11:26 ».
- Score de la veille en une seule ligne en haut.
- Frise du plus récent au plus ancien : import à faire, repas, séance, lente, nuit.
- Chaque repas ou séance porte sa mini-courbe.
- Un repas dont la réponse n'est pas prête se repère à son icône en pointillé : « Sa courbe arrive vers 13:40 ».
- La pile de cartes disparaît : ses cartes deviennent des lignes de la frise.

### Direction 2 — Une seule grande courbe (retenue, avec la 1)
- Les dernières 24 h dans un seul graphique, lignes d'hypo et d'hyper, repères repas, séance et lente.
- Zone grisée à droite pour les 3 dernières heures « non reçues ».
- Dessous : quatre chiffres (dans la cible hier, score hier, glucides en moyenne, activité sur 7 jours), puis une liste « À regarder ».
- La courbe de 24 h n'existe pas encore dans l'app : c'est un chantier à part.
- Avec peu de données, la courbe est trouée : il faudra dire pourquoi.

### Direction 3 — Un tri par ce qui demande le regard (non retenue)
- Trois blocs en listes natives : « À regarder », « Réponses disponibles », « En ordre ».
- Quand tout va bien, l'écran est presque vide.
- La moins coûteuse, mais la moins différente de l'existant.

## Où les mettre
Un quatrième onglet a été envisagé, mais il créerait un deuxième accueil. Le Journal reste l'endroit où l'on saisit, l'accueil l'endroit où l'on lit.

**Proposition : l'accueil devient courbe + frise, en deux étages.**
1. Haut de page : la courbe des dernières 24 h (direction 2).
2. Dessous : la frise (direction 1), avec les cartes d'insight devenues des lignes.

Le reste de l'accueil actuel :
- Score, activité, glucides : bandeau de quatre chiffres sous la courbe.
- Ratios : onglet Analyses, où ils ont déjà leur page. La frise remonte un verdict quand il change (« Ratio petit déjeuner : comparaison disponible »).
- « Aperçu du jour » : absorbé par la courbe.

Ce qu'on perd : un accueil plus long, et la carte « Analyse des ratios » moins visible.

**Alternative moins risquée** : garder l'accueil tel quel et ouvrir un grand écran « Aujourd'hui » depuis le titre « Nouvelles tendances », sans nouvel onglet. La pile de cartes resterait.

## Décisions ouvertes
1. Remplacer l'accueil par courbe + frise, ou ajouter la frise derrière le titre ?
2. Cadrer la courbe de 24 h comme un chantier à part, ou commencer par la frise seule ?

Avant tout développement : maquette complète de la direction retenue, avec les trois cas limites (jour presque vide, juste après un changement, historique riche).

## Autres pistes sur les cartes (non décidées)
- Fusionner « Repas à revoir » et la courbe du même repas en une seule carte, avec une pastille « À revoir ».
- Point bleu sur les cartes pas encore ouvertes, et compteur « 3 nouvelles » au lieu du total.
- Séance : durée dans le titre, variation (−55) écrite sur la courbe au lieu du pic.
- Journée chargée : à partir de 3 repas, une carte « 3 repas aujourd'hui » avec trois mini-courbes.
- Notification à l'heure du repas + 4 h : l'app n'a aucune tâche de fond, à décider explicitement.

## Essai — variante « carte héros » (piste B, 13 décembre 2026)

Branche `claude/project-thread-kk9pat-carte-heros`, à l'essai sur l'iPhone. La version « halo » reste sur `claude/project-thread-kk9pat` (commit `5787907`).

- Plus de halo en fond de page : en-tête « Accueil » standard, comme les autres onglets, sur le fond groupé.
- Le score devient une grande carte en tête (coins de 28 pt) avec le dégradé du score : mêmes couleurs, grain, ouverture par la vitesse, couleur mémorisée, bleu sans score. Chiffre de 72 pt, libellé, heures de données, barres des 7 jours ; en bas, une bande de verre unique avec les trois valeurs du jour, séparées par de fins traits. Texte calculé par contraste. Toute la carte ouvre le détail du score.
- Cartes « Maintenant » sur le fond de page, donc opaques, juste sous la carte du score. Plus de fondu.

## Score du jour : chiffre provisoire dès 3 h (13 décembre 2026)

Constat : avec le retard de ~3 h des glycémies Dexcom dans Apple Santé, le seuil de 6 h de données repoussait le score du jour vers 15 h. Décision : afficher un chiffre provisoire plus tôt, sans couleur.

| Glycémies reçues depuis 06 h | Carte de l'accueil | Détail du score |
| --- | --- | --- |
| moins de 3 h | bleue, « — », « En cours », rappel du score d'hier | cercle « — », « Indisponible » |
| de 3 h à moins de 6 h | **bleue**, chiffre du score, « Provisoire », « 4 h 50 de données · hier 84 », « Dans la cible » provisoire | chiffre, « Provisoire » |
| 6 h et plus | couleur du score, qualificatif (« Bonne »…), glissement du bleu vers la couleur | chiffre, qualificatif |

- Heures comptées = mesures réellement reçues × 5 min (un trou ne compte pas), pas les heures écoulées.
- Seuils nommés dans le service du score : 3 h (provisoire), 6 h (fiable).
- La barre du jour dans le mini-graphique reste vide tant que le score n'est pas fiable.
- La fenêtre du jour en cours s'arrête à la dernière glycémie reçue, mais jamais avant « maintenant − 3 h » (retard Dexcom) : rapportée à l'heure présente, la couverture rejetait à tort un début de journée complet ; sans cette borne, un capteur coupé à 14 h ferait passer la journée pour complète à 22 h (le trou de 14 h à 19 h compte comme manquant).
- Détail du score : en provisoire, le cercle et la barre du jour sont bleus comme la carte. Le tap sur la carte ouvre toujours le jour en cours, et sa barre reste sélectionnable même sans score (« — », « En cours »).
- Accessibilité : « Score provisoire : 96 sur 100, 4 heures 50 de données ».
