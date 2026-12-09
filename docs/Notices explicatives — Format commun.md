# Notices explicatives — Format commun

## Inventaire (9 déc. 2026)

| Écran | Notice actuelle | Forme | État |
|---|---|---|---|
| Tendance basale (B1) | `SheetGuideTendanceBasale` | Sheet, cartes + courbes | **Refaite** sur `FeuilleNotice`, alignée sur `CalculAnalyseBasale` |
| Tendance basale (B1) | `SheetExplicativeBasale` | Sheet texte | Code mort, contenu faux (« 00h-06h ») → supprimée |
| Score du jour (GRI) | `SheetNoticeScore` (ex-`DisclosureGroup`) | Format commun | **Fait** |
| Sport, resucrages | `SheetExplicativeVerdictsResucrage` | Sheet texte | À migrer |
| Repas, alertes | sheet de `InsightsSection` | Sheet | À vérifier |
| Graphe journée repas | `InfoLectureGraphe` | Sheet medium | À vérifier |
| Corrélation charge/glycémie | `DisclosureGroup` « Comment lire ce graphique » | Dépliable | À migrer |
| Transitions de charge | `FeuilleCriteresTransitions` (bouton barre « Critères ») | Sheet | À migrer |
| Glucides, Activité | `Label` footnote ⓘ | Note d'une ligne | OK tel quel (pas une notice) |
| Ratios (écart ratio) | `SheetNoticeRatio` | Format commun | **Créée** |
| Détail repas, verdict de réponse glycémique | `SheetNoticeVerdictRepas` | Format commun | **Créée** |

## Format commun (`Diaviz/composants/Notice/FeuilleNotice.swift`)

Point d'entrée unique : `BoutonNotice` en pied de page, « ⓘ Comment lire cette analyse ».

Ordre fixe des sections :

1. **En bref** : la réponse en deux phrases, lisible seule.
2. **Ce qui est mesuré** : la donnée regardée + un schéma.
3. **Comment le résultat est rendu** : règles chiffrées, cas par cas, chacun avec schéma ou pastille, dans le vocabulaire exact de l'écran.
4. **Ce qui est écarté** (si l'analyse exclut des données), libellés identiques à l'écran.
5. **Ce que ça ne dit pas** : limites.
6. Mention « décrit, ne prescrit pas » (automatique).

Règles de contenu :

- Tout seuil cité est lu dans la config du calcul (`ConfigBasale`, etc.), jamais recopié.
- Schémas fabriqués, jamais de données personnelles.
- Hors Bibliothèque : la notice explique l'app, la Bibliothèque porte la littérature.

Briques : `FeuilleNotice`, `SectionNotice`, `RegleNotice`, `EtiquetteNotice`, `PointNotice`, `LegendeSchemaNotice`, `BoutonNotice`.

## Incohérences relevées (non corrigées, à trancher)

- Hypo : le verdict repas compte **une seule mesure** sous le seuil ; l'analyse basale exige **15 min** (consensus CGM). Même mot, deux règles.
- Libellé : le verdict « Pic revenu en cible » s'appelle « pic modéré » dans la légende de la page Écart de ratio.
- Seuils 220 / 250 mg/dL du verdict repas fixes, alors que 70 / 180 viennent du profil.
