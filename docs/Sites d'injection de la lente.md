# Sites d'injection de la lente — Rotation fine

> Proposer à chaque lente un site **et** une case repère, pour remplacer la liste « cuisse D / cuisse G / fesse D / fesse G » tenue à côté de l'app et gagner en précision sur la cuisse. **Descriptif** : l'app mémorise et propose, l'utilisateur décide (il palpe avant de piquer).

**Statut** : 🟠 Version B codée (2026-12-12), à valider sur device · Maquette : ![Version B](images/sites-lente-v2-B.png)

---

## Décisions

| Sujet | Décision |
| ----- | ----- |
| Périmètre | **Lente uniquement.** Les rapides gardent `SiteInjectionPicker`. |
| Sites | 4 : cuisse D, cuisse G, fesse D, fesse G (`SiteLente`). Ventre exclu (déjà pris par la rapide), bras exclu (plus recommandé en auto-injection). |
| Précision | Cases repères plutôt qu'un point libre sur un dessin : 1 cm réel = quelques pixels à l'écran, un point libre afficherait une précision qu'il n'a pas. Cuisse : 3 rangées × avant/externe (intérieur exclu). Fesse : haut de la fesse seulement, côté sillon / côté hanche. |
| Orientation | Grille vue par l'utilisateur sur son propre corps : face externe à droite côté droit, à gauche côté gauche (miroir). |
| Proposition | Site le moins récemment utilisé, puis case la moins récemment utilisée (`CalculRotationLente`). Pré-remplie : un tap pour valider. |
| Passer | Motif facultatif (plaque sentie, accès difficile, pas envie) puis site de secours (cuisses/fesses seulement). Un saut **consomme le tour** du site (pas reproposé dès le lendemain) et met la case **en pause** jusqu'au prochain passage sur ce site. Persisté seulement à l'enregistrement. |
| À éviter | Bouton « Modifier les zones à éviter » puis tap sur la case (l’appui long visait toujours la première case dans un Form). « Plaque sentie » au saut la marque directement. Réactivation manuelle, aucune expiration automatique. |
| Couleurs | Ancienneté de la dernière injection : rouge < 7 j, orange < 14 j, vert au-delà ou jamais. Hachures = à éviter. |
| Live Activity | Envisagée (version E) puis écartée. |

## Données

- `Injection.caseInjection: CaseInjection?` — `nil` pour les rapides et l'historique antérieur (compte pour la rotation des sites, pas des cases).
- `MarqueSiteInjection` (`@Model`, synchronisé CloudKit) : `nature` = `.aEviter` (état, supprimé à la réactivation) ou `.saut` (événement daté, avec motif facultatif).
- Inclus dans l'archive JSON (`marquesSites`, champ facultatif) et dans « Effacer mon historique ».

## Sources

- Rotation : au moins 1 cm entre deux injections, zones en moitiés (cuisse, fesse) ou quadrants (ventre) — recommandations FITTER (Mayo Clin Proc 2016), synthèse [diaTribe](https://diatribe.org/optimizing-insulin-injection-expert-recommendations-fitter).
- Lipohypertrophies : 64 % des patients, 5 % seulement chez ceux qui font une rotation correcte — Blanco 2013, [PubMed 23886784](https://pubmed.ncbi.nlm.nih.gov/23886784/).
- Analogues basaux : absorption similaire quel que soit le site recommandé — [revue PMC6640874](https://pmc.ncbi.nlm.nih.gov/articles/PMC6640874).

---

## Rapide : ventre en 6 cases (2026-12-12, maquette R1a)

- `SiteInjectionPicker` (bolus repas, corrections) : chips Ventre / Bras / Cuisse / Fesse. Ventre : grille 2 × 3 (gauche / droite × près du nombril, milieu, flanc). Autres zones : côté seulement.
- Mesure : **nombre d'injections par case sur 7 jours** (`CalculSitesRapide`), pas l'ancienneté : à 4-5 rapides par jour, chaque case revient tous les 1 à 2 jours.
- Case la moins chargée pré-remplie à la création (étoile), rien d'imposé. Alerte douce si une case a ≥ 4 injections et ≥ 2 × la moyenne des autres.
- « Près du nombril » commence à 5 cm minimum du nombril ([Alberta Health](https://myhealth.alberta.ca/Health/pages/conditions.aspx?hwid=aa128295)).
- Cases à éviter du ventre : même mécanisme que la lente (`MarqueSiteInjection`, sites `ventreGauche` / `ventreDroite`).
- La case voyage dans `SiteInjection.caseInjection` jusqu'au bolus (`RepasService`) et à la correction.
- Réglages des zones par type d'insuline (R2) et carte 30 jours (R3) : non retenus pour l'instant.
