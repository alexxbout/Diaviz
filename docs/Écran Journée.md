# Écran Journée

Une journée de minuit à minuit, avec la courbe et tous les événements au même endroit. Livré le 6 décembre 2026. Maquettes : artefact « Diaviz – Écran Journée ».

## Besoin

Relire une journée d'un seul coup d'œil : glycémie, repas, insuline, resucrages, sport, changements de réglages, épisode en cours et insuline active, alignés sur le même axe du temps. Le graphique est un **composant réutilisable** : la même vue sert l'écran complet et les cartes compactes.

## Décisions (6 décembre 2026)

**Un seul écran Journée.** Il n'existait pas de « vue Jour » à refondre. Trois entrées :

| Entrée | Où | Libellé |
|---|---|---|
| Journal | carte Journée en tête de liste, teinte neutre | — |
| Détail d'un épisode | toucher une barre de « Jour par jour » | — |
| Détail du score | lien sous le calendrier | « Voir la journée complète » |

**Paysage.** L'app reste en portrait ; seul cet écran ouvre le paysage, par rotation réelle de l'iPhone ou par le bouton de rotation en haut à droite. Le verrou est posé écran par écran (`VerrouOrientation`, lu par `AppDelegate`) et revient au portrait dès que l'écran disparaît.

**Liquid Glass seulement sur ce qui flotte en paysage** : la capsule du jour et le bouton de retour au portrait. Jamais sur une carte de contenu.

**Symboles.** Icônes SF Symbols du rapport PDF, en pastilles rondes à liseré clair :

| Événement | Icône | Pastille |
|---|---|---|
| Repas | `fork.knife` | bleu plein |
| Bolus, correction | `syringe.fill` | violet plein |
| Insuline lente | `syringe.fill` | blanche cerclée de violet |
| Resucrage | icône de l'intention | rouge plein |
| Réglage modifié | `gearshape.fill` | couleur du texte |

Le sport est un fond gris avec une pastille orange : sur la courbe, l'orange veut dire « haut ». Les épisodes sont une barre ambrée en haut du graphique.

**Mise en page portrait** : résumé du jour en une carte (score, temps par zone, moyenne, glucides, rapide, lente), filtres en pilules au-dessus du graphique, graphique, panneau du curseur, journal de la journée. Filtres mémorisés ; Réglages masqués par défaut.

**Durée affichée** : 3, 6, 12 ou 24 h, la même en portrait et en paysage. Sous 24 h, le graphique défile ; à 6 h et moins en portrait, les étiquettes apparaissent dans les rangées. En paysage, le pincement se cale sur la durée la plus proche.

**Gestes**

| Situation | Glisser | Toucher | Appui long puis glisser |
|---|---|---|---|
| 24 h, portrait | déplace le curseur | pose le curseur | — |
| Zoomé ou paysage | fait défiler | pose le curseur | déplace le curseur |

- Le curseur **reste posé** au relâcher ; la croix du panneau l'efface.
- Il **s'aimante** aux événements proches (retour haptique), comme sur la frise d'une séance.
- Doigt près d'un bord pendant l'appui long : la journée **défile toute seule**, plus vite près du bord, jusqu'au bout de la journée.
- Toucher une ligne du journal place le curseur à son heure ; la ligne au curseur porte une pastille de sa couleur, en retrait du bord.
- Le mode d'emploi s'affiche dans le panneau du curseur quand il est vide, adapté à la durée.

## Architecture

| Élément | Rôle |
|---|---|
| `Journee` | Modèle d'une journée : points, événements, IOB, trous capteur, épisodes, score |
| `CalculJournee` | Assemblage pur et testé (`CalculJourneeTests`). Partage avec `RapportMedecinDonnees` le dédoublonnage des lectures, les verdicts de resucrage et les libellés de réglages |
| `ChargeurJournee` | Lecture du hub pour un jour ; l'écran garde le jour affiché et ses deux voisins en cache, le jour en cours toujours relu |
| `GraphiqueJournee` | Un seul `Chart`, trois modes (compact, portrait, paysage). Rangées au-dessus de la plage de glycémie, IOB en dessous, sur le même axe Y |
| `PageJournee` | Écran : résumé, filtres, graphique, panneau du curseur, journal |

**Fluidité.** Les données tirées de la journée (événements et symboles, tronçons de courbe, placement des étiquettes, échelle) sont calculées une fois par jour, filtres et durée. La couche dessinée est une vue `Equatable` : bouger le doigt ou faire défiler ne la reconstruit pas ; le curseur est dessiné à part, par-dessus. En 24 h, la courbe garde au plus un point par tranche de 5 min (minimum et maximum de chaque tranche). Interpolation linéaire.

**Constantes** (`CalculJournee`) : trou capteur au-delà de 20 min sans mesure ; fenêtre d'observation de 6 h après une séance ; resucrage rattaché à une séance jusqu'à 1 h avant. Échelle : de 40 à juste au-dessus du maximum du jour (260 au moins, 400 au plus). Extrêmes étiquetés seulement hors cible.

## Limites et suite

- Le rapport PDF n'est pas encore entièrement rebranché sur `CalculJournee` : seules les fonctions citées plus haut sont partagées.
- Le défilement automatique aux bords redessine encore le graphique à chaque image.
- L'historique des réglages ne remonte qu'au 23 septembre 2026 : avant, aucun réglage affiché.
- Fluidité jugée à l'usage sur iPhone ; aucune mesure Instruments faite.
